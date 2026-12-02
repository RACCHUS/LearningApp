// Unit tests for the public read-only MCP endpoint. No network, no secrets.
// The compatibility sections replay the request shapes of the MCP
// specification revisions the endpoint serves (2026-07-28 and the legacy
// handshake revisions), which is what a host such as Claude Code sends.
import { assert, assertEquals, assertFalse, assertStringIncludes } from 'jsr:@std/assert@1';
import { createBackend } from './backend.ts';
import {
  type Backend,
  type BackendResult,
  callerKey,
  type Deps,
  handleRequest,
  LEGACY_VERSIONS,
  MAX_BODY_BYTES,
  MODERN_VERSION,
  normalizeAddress,
  SUPPORTED_VERSIONS,
} from './protocol.ts';
import { MAX_RESULT_BYTES, NOTICE, projectResult, TOOLS } from './tools.ts';

const URL_ = 'https://example.test/functions/v1/mcp-public';
const META = {
  'io.modelcontextprotocol/protocolVersion': MODERN_VERSION,
  'io.modelcontextprotocol/clientInfo': { name: 'ExampleClient', version: '1.0.0' },
  'io.modelcontextprotocol/clientCapabilities': {},
};

interface Fake extends Backend {
  calls: { caller: string; tool: string; args: Record<string, unknown> }[];
}

function fakeBackend(enabled: boolean, answer?: BackendResult | (() => BackendResult)): Fake {
  const calls: Fake['calls'] = [];
  return {
    calls,
    featureEnabled: () => Promise.resolve(enabled),
    callTool: (caller, tool, args) => {
      calls.push({ caller, tool, args });
      const value = typeof answer === 'function' ? answer() : answer;
      return Promise.resolve(value ?? { ok: true, result: { targets: [], more_available: false } });
    },
  };
}

function deps(backend: Backend, allowedOrigins: string[] = []): Deps {
  return { backend, allowedOrigins };
}

/** A request as a 2026-07-28 client sends it. */
function modern(method: string, params: Record<string, unknown> = {}, headers: Record<string, string> = {}) {
  const name: Record<string, string> = typeof params.name === 'string' ? { 'Mcp-Name': params.name } : {};
  return new Request(URL_, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Accept: 'application/json, text/event-stream',
      'MCP-Protocol-Version': MODERN_VERSION,
      'Mcp-Method': method,
      'x-forwarded-for': '203.0.113.7',
      ...name,
      ...headers,
    },
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params: { ...params, _meta: META } }),
  });
}

/** A request as a 2025-era client sends it. */
function legacy(method: string, params?: Record<string, unknown>, id: number | null = 1, version?: string) {
  return new Request(URL_, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Accept: 'application/json, text/event-stream',
      'x-forwarded-for': '203.0.113.7',
      ...(version ? { 'MCP-Protocol-Version': version } : {}),
    },
    body: JSON.stringify({ jsonrpc: '2.0', ...(id === null ? {} : { id }), method, params }),
  });
}

// deno-lint-ignore no-explicit-any
async function json(response: Response): Promise<any> {
  return await response.json();
}

// --- Refused while OFF ------------------------------------------------------

Deno.test('OFF: every method of both protocol eras is refused and no tool runs', async () => {
  const backend = fakeBackend(false);
  const requests = [
    modern('server/discover'),
    modern('tools/list'),
    modern('tools/call', { name: 'search_catalog', arguments: {} }),
    modern('tools/call', { name: 'get_target_outline', arguments: { target_slug: 'x' } }),
    modern('tools/call', { name: 'get_target_sources', arguments: { target_slug: 'x' } }),
    legacy('initialize', { protocolVersion: '2025-11-25', capabilities: {} }),
    legacy('ping'),
    legacy('tools/list'),
    legacy('tools/call', { name: 'search_catalog', arguments: {} }),
  ];
  for (const request of requests) {
    const response = await handleRequest(request, deps(backend));
    assertEquals(response.status, 503);
    const text = await response.text();
    assertEquals(JSON.parse(text).error.message, 'This service is switched off.');
    for (const tool of TOOLS) assertFalse(text.includes(tool.name), 'no tool is advertised while OFF');
  }
  assertEquals(backend.calls.length, 0);
});

Deno.test('OFF: a notification is refused too', async () => {
  const response = await handleRequest(legacy('notifications/initialized', undefined, null), deps(fakeBackend(false)));
  assertEquals(response.status, 503);
  assertEquals(await response.text(), '');
});

Deno.test('OFF: a failing switch lookup counts as off', async () => {
  const backend: Backend = {
    featureEnabled: () => Promise.reject(new Error('down')),
    callTool: () => Promise.reject(new Error('must not run')),
  };
  assertEquals((await handleRequest(modern('tools/list'), deps(backend))).status, 503);
});

Deno.test('the database refusing (switch turned off a moment ago) is passed on as OFF', async () => {
  const backend = fakeBackend(true, { ok: false, code: 'feature_off' });
  const response = await handleRequest(
    modern('tools/call', { name: 'search_catalog', arguments: {} }),
    deps(backend),
  );
  assertEquals(response.status, 503);
  assertEquals((await json(response)).error.message, 'This service is switched off.');
});

// --- The database client: anonymous key only, zero-cost OFF --------------------

function recordingFetch(reply: (url: string) => unknown, status = 200) {
  const seen: { url: string; headers: Record<string, string>; body: unknown }[] = [];
  const impl = ((url: string, init?: RequestInit) => {
    seen.push({
      url,
      headers: init?.headers as Record<string, string>,
      body: JSON.parse(String(init?.body ?? 'null')),
    });
    return Promise.resolve(new Response(JSON.stringify(reply(url)), { status }));
  }) as unknown as typeof fetch;
  return { seen, impl };
}

Deno.test('backend: OFF in the snapshot means a tool call never reaches the database', async () => {
  const { seen, impl } = recordingFetch(() => ({ 'mcp.remote': { enabled: false }, 'tel.fast': { enabled: true } }));
  const backend = createBackend({ supabaseUrl: 'https://db.test/', anonKey: 'anon', fetchImpl: impl });
  assertEquals(await backend.featureEnabled(), false);
  assertEquals(await backend.callTool('c'.repeat(64), 'search_catalog', {}), { ok: false, code: 'feature_off' });
  assertEquals(await backend.featureEnabled(), false);
  assertEquals(seen.map((s) => s.url), ['https://db.test/rest/v1/rpc/get_site_feature_snapshot']);
});

Deno.test('backend: a missing key, a failed lookup or a non-true value is OFF', async () => {
  for (const reply of [{}, null, { 'mcp.remote': { enabled: 'true' } }, { 'mcp.remote': {} }]) {
    const backend = createBackend({
      supabaseUrl: 'https://db.test',
      anonKey: 'anon',
      fetchImpl: recordingFetch(() => reply).impl,
    });
    assertEquals(await backend.featureEnabled(), false);
  }
  const failing = createBackend({
    supabaseUrl: 'https://db.test',
    anonKey: 'anon',
    fetchImpl: recordingFetch(() => ({ message: 'boom' }), 500).impl,
  });
  assertEquals(await failing.featureEnabled(), false);
});

Deno.test('backend: uses the anonymous key and only the two reviewed functions', async () => {
  const { seen, impl } = recordingFetch((url) =>
    url.endsWith('get_site_feature_snapshot')
      ? { 'mcp.remote': { enabled: true } }
      : { ok: true, result: { targets: [] } }
  );
  const backend = createBackend({ supabaseUrl: 'https://db.test', anonKey: 'anon-key', fetchImpl: impl });
  assertEquals(await backend.featureEnabled(), true);
  assertEquals(await backend.callTool('c'.repeat(64), 'search_catalog', { query: 'x' }), {
    ok: true,
    result: { targets: [] },
  });
  assertEquals(seen.map((s) => s.url), [
    'https://db.test/rest/v1/rpc/get_site_feature_snapshot',
    'https://db.test/rest/v1/rpc/mcp_public_call',
  ]);
  for (const call of seen) {
    assertEquals(call.headers.apikey, 'anon-key');
    assertEquals(call.headers.Authorization, 'Bearer anon-key');
  }
  assertEquals(seen[1].body, { p_caller: 'c'.repeat(64), p_tool: 'search_catalog', p_arguments: { query: 'x' } });
});

Deno.test('backend: the database switching off is remembered at once; the switch is re-read after 30 s', async () => {
  let enabled = true;
  let clock = 0;
  const { seen, impl } = recordingFetch((url) =>
    url.endsWith('get_site_feature_snapshot')
      ? { 'mcp.remote': { enabled } }
      : enabled
      ? { ok: true, result: {} }
      : { ok: false, code: 'feature_off' }
  );
  const backend = createBackend({ supabaseUrl: 'https://db.test', anonKey: 'k', fetchImpl: impl, now: () => clock });
  assertEquals(await backend.featureEnabled(), true);
  enabled = false;
  assertEquals((await backend.callTool('c'.repeat(64), 'search_catalog', {})).ok, false);
  assertEquals(await backend.featureEnabled(), false, 'off without waiting for the cache');
  const before = seen.length;
  await backend.callTool('c'.repeat(64), 'search_catalog', {});
  assertEquals(seen.length, before, 'no database call while known off');
  enabled = true;
  clock = 30_001;
  assertEquals(await backend.featureEnabled(), true);
});

Deno.test('backend: a database error becomes a thrown status, never its body', async () => {
  const { impl } = recordingFetch((url) =>
    url.endsWith('get_site_feature_snapshot')
      ? { 'mcp.remote': { enabled: true } }
      : { message: 'ZQSECRET relation private.mcp_public_settings' }, 200);
  const ok = createBackend({ supabaseUrl: 'https://db.test', anonKey: 'k', fetchImpl: impl });
  assertEquals(await ok.callTool('c'.repeat(64), 'search_catalog', {}), { ok: false, code: 'internal_error' });

  const failing = createBackend({
    supabaseUrl: 'https://db.test',
    anonKey: 'k',
    fetchImpl: recordingFetch(() => ({ message: 'ZQSECRET' }), 500).impl,
  });
  let message = '';
  try {
    await failing.callTool('c'.repeat(64), 'search_catalog', {});
  } catch (error) {
    message = (error as Error).message;
  }
  assertEquals(message, 'rpc mcp_public_call status 500');
});

Deno.test('source: no privileged key, and only the reviewed environment variables', async () => {
  const dir = new URL('.', import.meta.url);
  const read = new Set<string>();
  for await (const entry of Deno.readDir(dir)) {
    if (!entry.name.endsWith('.ts') || entry.name.endsWith('_test.ts')) continue;
    const source = await Deno.readTextFile(new URL(entry.name, dir));
    assertFalse(/service[_-]?role/i.test(source), `${entry.name} must not mention the privileged key`);
    for (const match of source.matchAll(/Deno\.env\.get\('([^']+)'\)/g)) read.add(match[1]);
  }
  assertEquals([...read].sort(), ['MCP_ALLOWED_ORIGINS', 'SUPABASE_ANON_KEY', 'SUPABASE_URL']);
});

// --- Compatibility: MCP 2026-07-28 (stateless) ----------------------------------

Deno.test('2026-07-28: server/discover', async () => {
  const response = await handleRequest(modern('server/discover'), deps(fakeBackend(true)));
  assertEquals(response.status, 200);
  assertEquals(response.headers.get('content-type'), 'application/json');
  assertEquals(response.headers.get('mcp-session-id'), null);
  const body = await json(response);
  assertEquals(body.jsonrpc, '2.0');
  assertEquals(body.id, 1);
  assertEquals(body.result.resultType, 'complete');
  assertEquals(body.result.supportedVersions, SUPPORTED_VERSIONS);
  assertEquals(body.result.supportedVersions[0], '2026-07-28');
  assertEquals(body.result.capabilities, { tools: {} });
  assertEquals(body.result._meta['io.modelcontextprotocol/serverInfo'].name, 'learningapp-catalog');
  assertEquals(typeof body.result.ttlMs, 'number');
  assertEquals(body.result.cacheScope, 'public');
  assertEquals(typeof body.result.instructions, 'string');
});

Deno.test('2026-07-28: tools/list declares three read-only tools with closed schemas', async () => {
  const body = await json(await handleRequest(modern('tools/list'), deps(fakeBackend(true))));
  assertEquals(body.result.resultType, 'complete');
  assertEquals(
    body.result.tools.map((t: { name: string }) => t.name),
    ['search_catalog', 'get_target_outline', 'get_target_sources'],
  );
  for (const tool of body.result.tools) {
    assertEquals(tool.inputSchema.type, 'object');
    assertEquals(tool.inputSchema.additionalProperties, false);
    assertEquals(tool.annotations.readOnlyHint, true);
    assertEquals(tool.annotations.destructiveHint, false);
    assert(tool.description.length > 20 && tool.title.length > 0);
    // No argument names a person: identity can never be supplied by a model.
    assertFalse(/user|learner|account|email/i.test(JSON.stringify(tool.inputSchema)));
  }
});

Deno.test('2026-07-28: tools/call returns structured content and the same JSON as text', async () => {
  const backend = fakeBackend(true, {
    ok: true,
    result: {
      targets: [{ slug: 'clep-college-algebra', title: 'CLEP College Algebra', category: 'certification', version: '2026-R2' }],
      more_available: false,
    },
  });
  const response = await handleRequest(
    modern('tools/call', { name: 'search_catalog', arguments: { query: 'algebra', limit: 5 } }),
    deps(backend),
  );
  assertEquals(response.status, 200);
  const { result } = await json(response);
  assertEquals(result.resultType, 'complete');
  assertEquals(result.isError, false);
  assertEquals(result.content.length, 1);
  assertEquals(result.content[0].type, 'text');
  assertEquals(JSON.parse(result.content[0].text), result.structuredContent);
  assertEquals(result.structuredContent.targets[0].slug, 'clep-college-algebra');
  assertEquals(result.structuredContent.notice, NOTICE);
  assertEquals(backend.calls[0].tool, 'search_catalog');
  assertEquals(backend.calls[0].args, { query: 'algebra', limit: 5 });
});

Deno.test('2026-07-28: required headers and _meta are enforced with the specified codes', async () => {
  const d = deps(fakeBackend(true));
  const cases: [Request, number, number][] = [
    // Version header absent although the body is a 2026-07-28 request.
    [
      new Request(URL_, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Mcp-Method': 'tools/list' },
        body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list', params: { _meta: META } }),
      }),
      400,
      -32020,
    ],
    // Header and _meta disagree.
    [
      new Request(URL_, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'MCP-Protocol-Version': MODERN_VERSION, 'Mcp-Method': 'tools/list' },
        body: JSON.stringify({
          jsonrpc: '2.0',
          id: 1,
          method: 'tools/list',
          params: { _meta: { ...META, 'io.modelcontextprotocol/protocolVersion': '2025-11-25' } },
        }),
      }),
      400,
      -32020,
    ],
    // Required _meta missing.
    [
      new Request(URL_, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'MCP-Protocol-Version': MODERN_VERSION, 'Mcp-Method': 'tools/list' },
        body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list', params: {} }),
      }),
      400,
      -32602,
    ],
    [modern('tools/list', {}, { 'Mcp-Method': 'tools/call' }), 400, -32020],
    [modern('tools/call', { name: 'search_catalog', arguments: {} }, { 'Mcp-Name': 'get_target_outline' }), 400, -32020],
    [modern('resources/list'), 404, -32601],
    [modern('ping'), 404, -32601], // removed in 2026-07-28
  ];
  for (const [request, status, code] of cases) {
    const response = await handleRequest(request, d);
    assertEquals(response.status, status);
    assertEquals((await json(response)).error.code, code);
  }
});

Deno.test('2026-07-28: an unsupported version names the supported ones', async () => {
  const response = await handleRequest(
    modern('tools/list', {}, { 'MCP-Protocol-Version': '1900-01-01' }),
    deps(fakeBackend(true)),
  );
  assertEquals(response.status, 400);
  const { error } = await json(response);
  assertEquals(error.code, -32022);
  assertEquals(error.message, 'Unsupported protocol version');
  assertEquals(error.data, { supported: SUPPORTED_VERSIONS, requested: '1900-01-01' });
});

Deno.test('2026-07-28: a base64-encoded Mcp-Name header is accepted', async () => {
  const response = await handleRequest(
    modern('tools/call', { name: 'search_catalog', arguments: {} }, { 'Mcp-Name': `=?base64?${btoa('search_catalog')}?=` }),
    deps(fakeBackend(true)),
  );
  assertEquals((await json(response)).result.isError, false);
});

Deno.test('transport: POST only, one JSON object, bounded body, 202 for notifications', async () => {
  const d = deps(fakeBackend(true));
  for (const method of ['GET', 'DELETE', 'PUT']) {
    const response = await handleRequest(new Request(URL_, { method }), d);
    assertEquals(response.status, 405);
    assertEquals(response.headers.get('allow'), 'POST');
  }
  const post = (body: string) =>
    handleRequest(new Request(URL_, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body }), d);

  let response = await post('{not json');
  assertEquals([response.status, (await json(response)).error.code], [400, -32700]);
  // Batching was removed from the protocol.
  response = await post(JSON.stringify([{ jsonrpc: '2.0', id: 1, method: 'tools/list' }]));
  assertEquals([response.status, (await json(response)).error.code], [400, -32600]);
  response = await post(JSON.stringify({ jsonrpc: '1.0', id: 1, method: 'tools/list' }));
  assertEquals(response.status, 400);
  response = await post(JSON.stringify({ jsonrpc: '2.0', id: { a: 1 }, method: 'tools/list' }));
  assertEquals(response.status, 400);

  response = await post(JSON.stringify({ jsonrpc: '2.0', method: 'notifications/initialized' }));
  assertEquals(response.status, 202);
  assertEquals(await response.text(), '');

  response = await post(JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list', pad: 'x'.repeat(MAX_BODY_BYTES) }));
  assertEquals(response.status, 413);
  // A wrong Content-Length does not get a large body through.
  response = await handleRequest(
    new Request(URL_, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'Content-Length': '10' },
      body: new ReadableStream({
        start(controller) {
          controller.enqueue(new TextEncoder().encode('x'.repeat(MAX_BODY_BYTES + 1)));
          controller.close();
        },
      }),
    }),
    d,
  );
  assertEquals(response.status, 413);
});

Deno.test('transport: a browser origin is refused unless it is listed', async () => {
  const refused = await handleRequest(modern('tools/list', {}, { Origin: 'https://evil.example' }), deps(fakeBackend(true)));
  assertEquals(refused.status, 403);
  assertEquals(refused.headers.get('access-control-allow-origin'), null);

  const allowed = deps(fakeBackend(true), ['https://inspector.example']);
  const ok = await handleRequest(modern('tools/list', {}, { Origin: 'https://inspector.example' }), allowed);
  assertEquals(ok.status, 200);
  assertEquals(ok.headers.get('access-control-allow-origin'), 'https://inspector.example');
  const preflight = await handleRequest(
    new Request(URL_, { method: 'OPTIONS', headers: { Origin: 'https://inspector.example' } }),
    allowed,
  );
  assertEquals(preflight.status, 204);
  // Hosts that are not browsers send no Origin and get no CORS headers.
  const plain = await handleRequest(modern('tools/list'), deps(fakeBackend(true)));
  assertEquals(plain.headers.get('access-control-allow-origin'), null);
});

// --- Compatibility: legacy handshake revisions -----------------------------------

Deno.test('legacy: initialize, initialized, ping, tools/list, tools/call', async () => {
  const backend = fakeBackend(true);
  const d = deps(backend);
  for (const version of LEGACY_VERSIONS) {
    const init = await handleRequest(
      legacy('initialize', {
        protocolVersion: version,
        capabilities: {},
        clientInfo: { name: 'claude-code', version: '2.0.0' },
      }),
      d,
    );
    assertEquals(init.status, 200);
    assertEquals(init.headers.get('mcp-session-id'), null, 'no session is issued');
    const { result } = await json(init);
    assertEquals(result.protocolVersion, version);
    assertEquals(result.capabilities, { tools: {} });
    assertEquals(result.serverInfo.name, 'learningapp-catalog');
    assertEquals(typeof result.serverInfo.version, 'string');
    assertEquals(result.resultType, undefined);

    const initialized = await handleRequest(legacy('notifications/initialized', undefined, null, version), d);
    assertEquals(initialized.status, 202);

    assertEquals((await json(await handleRequest(legacy('ping', undefined, 2, version), d))).result, {});

    const list = await json(await handleRequest(legacy('tools/list', {}, 3, version), d));
    assertEquals(list.result.tools.length, 3);

    const call = await json(await handleRequest(
      legacy('tools/call', { name: 'get_target_sources', arguments: { target_slug: 'clep-college-algebra' } }, 4, version),
      d,
    ));
    assertEquals(call.id, 4);
    assertEquals(call.result.isError, false);
    assertEquals(JSON.parse(call.result.content[0].text), call.result.structuredContent);
  }
});

Deno.test('legacy: an unknown requested version is answered with the newest legacy one', async () => {
  const { result } = await json(await handleRequest(
    legacy('initialize', { protocolVersion: '2030-01-01', capabilities: {} }),
    deps(fakeBackend(true)),
  ));
  assertEquals(result.protocolVersion, '2025-11-25');
});

Deno.test('unknown tools and methods are protocol errors and are not echoed unsafely', async () => {
  const backend = fakeBackend(true);
  for (const name of ['explain_item', 'get_learner_state', 'submit_review', 'compute_item_analytics']) {
    const { error } = await json(await handleRequest(legacy('tools/call', { name, arguments: {} }), deps(backend)));
    assertEquals(error, { code: -32602, message: `Unknown tool: ${name}` });
  }
  const odd = await json(await handleRequest(
    legacy('tools/call', { name: '<script>alert(1)</script>', arguments: {} }),
    deps(backend),
  ));
  assertEquals(odd.error, { code: -32602, message: 'Unknown tool' });
  const method = await json(await handleRequest(legacy('resources/read', { uri: 'learningapp://readiness/x/y' }), deps(backend)));
  assertEquals(method.error.code, -32601);
  assertEquals(backend.calls.length, 0);
});

// --- No private or protected field is reachable -----------------------------------

const SECRET = 'ZQSECRET';
const POISON = {
  id: `${SECRET}-uuid`,
  user_id: `${SECRET}-user`,
  created_by: `${SECRET}-owner`,
  metadata: { passing_score: SECRET, bank: SECRET },
  description: `${SECRET} draft description`,
  notes: `${SECRET} notes`,
  correct_answer: SECRET,
  scoring_spec: { correct_index: 1, why: SECRET },
  explanation: SECRET,
  readiness: 0.93,
  email: `${SECRET}@example.invalid`,
};

Deno.test('fields the allowlist does not name never leave, at any depth, for any tool', async () => {
  const raw: Record<string, unknown> = {
    search_catalog: {
      ...POISON,
      targets: [{ ...POISON, slug: 'a', title: 'A', category: 'career', summary: 'S', version: 'v1' }],
      more_available: true,
    },
    get_target_outline: {
      ...POISON,
      target: { ...POISON, slug: 'a', title: 'A' },
      outline: [{ ...POISON, n: 1, depth: 1, type: 'domain', code: 'D1', title: 'T', weight: 0.25, citation: 'C' }],
      total_entries: 1,
      truncated: false,
    },
    get_target_sources: {
      ...POISON,
      target: { ...POISON, slug: 'a', title: 'A' },
      version_source: { ...POISON, title: 'B', url: 'https://example.invalid/b', retrieved_on: '2026-11-30' },
      sources: [
        { ...POISON, publisher: 'P', title: 'G', version: '1', url: 'https://example.invalid/g', relationship: 'official_blueprint', applies_to: 'target' },
        { publisher: 'Not a web source', url: 'file:///etc/passwd' },
        { publisher: 'Script', url: 'javascript:alert(1)' },
      ],
    },
  };
  for (const tool of TOOLS) {
    const args = tool.name === 'search_catalog' ? {} : { target_slug: 'a' };
    const response = await handleRequest(
      modern('tools/call', { name: tool.name, arguments: args }),
      deps(fakeBackend(true, { ok: true, result: raw[tool.name] })),
    );
    const whole = await response.text();
    assertFalse(whole.includes(SECRET), `${tool.name} leaked a field outside the allowlist`);
    const text = JSON.stringify(JSON.parse(whole).result);
    for (const key of Object.keys(POISON)) {
      assertFalse(text.includes(`"${key}"`) || text.includes(`\\"${key}\\"`), `${tool.name} returned ${key}`);
    }
    assertFalse(text.includes('passwd') || text.includes('javascript:'), 'only web links are returned');
    assertEquals(JSON.parse(text).isError, false);
  }
});

Deno.test('a result of the wrong shape becomes an empty, well-formed answer', () => {
  for (const bad of [null, 'text', 42, [], { targets: 'x', outline: { a: 1 }, sources: [1, 'a', null] }]) {
    assertEquals(projectResult('search_catalog', bad).targets, []);
    assertEquals(projectResult('get_target_outline', bad).outline, []);
    assertEquals(projectResult('get_target_sources', bad).sources, []);
  }
});

Deno.test('arguments are checked before the database is asked', async () => {
  const backend = fakeBackend(true);
  const bad: [string, Record<string, unknown>][] = [
    ['search_catalog', { user_id: 'a0000000-0000-4000-8000-000000000001' }],
    ['search_catalog', { query: 'x'.repeat(101) }],
    ['search_catalog', { limit: 21 }],
    ['search_catalog', { limit: 1.5 }],
    ['search_catalog', { category: 'everything' }],
    ['get_target_outline', {}],
    ['get_target_outline', { target_slug: "x'; drop table lessons; --" }],
    ['get_target_outline', { target_slug: 'ok', version: 'draft' }],
    ['get_target_sources', { target_slug: 7 }],
  ];
  for (const [name, args] of bad) {
    const { result } = await json(await handleRequest(modern('tools/call', { name, arguments: args }), deps(backend)));
    assertEquals(result.isError, true, `${name} ${JSON.stringify(args)}`);
    assertEquals(result.structuredContent, undefined);
  }
  const notObject = await json(await handleRequest(
    modern('tools/call', { name: 'search_catalog', arguments: ['a'] }),
    deps(backend),
  ));
  assertEquals(notObject.result.isError, true);
  assertEquals(backend.calls.length, 0);
});

// --- Rate limits -------------------------------------------------------------------

Deno.test('a rate-limited call is a tool error that says when to retry', async () => {
  const limited = await json(await handleRequest(
    modern('tools/call', { name: 'search_catalog', arguments: {} }),
    deps(fakeBackend(true, { ok: false, code: 'rate_limited', retry_after_seconds: 37 })),
  ));
  assertEquals(limited.result.isError, true);
  assertEquals(limited.result.content[0].text, 'Too many requests. Try again in 37 seconds.');
  assertEquals(limited.result.structuredContent, undefined);

  const budget = await json(await handleRequest(
    legacy('tools/call', { name: 'search_catalog', arguments: {} }),
    deps(fakeBackend(true, { ok: false, code: 'over_budget', retry_after_seconds: 40_000 })),
  ));
  assertEquals(budget.result.isError, true);
  assertStringIncludes(budget.result.content[0].text, 'daily limit');
});

Deno.test('each caller is limited separately, by a hash of the network address', async () => {
  const backend = fakeBackend(true);
  const call = (headers: Record<string, string>) =>
    handleRequest(modern('tools/call', { name: 'search_catalog', arguments: {} }, headers), deps(backend));
  await call({ 'x-forwarded-for': '203.0.113.7' });
  await call({ 'x-forwarded-for': '203.0.113.7, 10.0.0.1' });
  await call({ 'x-forwarded-for': '198.51.100.9' });
  await call({ 'x-forwarded-for': '203.0.113.7', 'cf-connecting-ip': '192.0.2.44' });
  const [a, sameA, b, c] = backend.calls.map((entry) => entry.caller);
  assertEquals(a, sameA);
  assert(a !== b && a !== c && b !== c);
  for (const key of [a, b, c]) {
    assert(/^[0-9a-f]{64}$/.test(key));
    assertFalse(key.includes('203') && key.includes('.'));
  }
});

Deno.test('addresses: an IPv6 /64 is one caller; junk is one shared caller', async () => {
  assertEquals(normalizeAddress('2001:db8:1:2:aaaa:bbbb:cccc:dddd'), '2001:db8:1:2::/64');
  assertEquals(normalizeAddress('2001:0db8:0001:0002::1'), '2001:db8:1:2::/64');
  assertEquals(normalizeAddress('2001:db8::1'), '2001:db8:0:0::/64');
  assertEquals(normalizeAddress('[2001:db8:1:2::9]'), '2001:db8:1:2::/64');
  assertEquals(normalizeAddress('::ffff:203.0.113.7'), '203.0.113.7');
  assertEquals(normalizeAddress(' 203.0.113.7 '), '203.0.113.7');
  for (const junk of [null, undefined, '', 'unknown', "1'; drop", 'x'.repeat(200)]) {
    assertEquals(normalizeAddress(junk), 'unknown');
  }
  const key = (address: string) => callerKey(new Request(URL_, { headers: { 'x-forwarded-for': address } }));
  assertEquals(await key('2001:db8:1:2::1'), await key('2001:db8:1:2:ffff::2'));
  assert((await key('2001:db8:1:2::1')) !== (await key('2001:db8:1:3::1')));
  assertEquals(await callerKey(new Request(URL_)), await key('not an address'));
});

// --- Output bounds ----------------------------------------------------------------

Deno.test('the largest result the allowlist permits is under the size ceiling', () => {
  const wide = 'w'.repeat(5_000);
  const target = { slug: wide, title: wide, category: wide, issuer: wide, jurisdiction: wide, version: wide, valid_from: '2026-01-01', valid_until: '2027-01-01' };
  const results = [
    projectResult('search_catalog', { targets: Array(500).fill({ ...target, summary: wide }), more_available: true }),
    projectResult('get_target_outline', {
      target,
      outline: Array(500).fill({ n: 100, parent: 99, depth: 8, type: wide, code: wide, title: wide, importance: wide, weight: 0.12345, citation: wide }),
      total_entries: 500,
      truncated: true,
    }),
    projectResult('get_target_sources', {
      target,
      version_source: { title: wide, url: `https://example.invalid/${'u'.repeat(470)}`, retrieved_on: '2026-11-30' },
      sources: Array(500).fill({ publisher: wide, title: wide, version: wide, url: `https://example.invalid/${'u'.repeat(470)}`, license: wide, retrieved_on: '2026-11-30', relationship: wide, applies_to: 'outline' }),
    }),
  ];
  assertEquals((results[0].targets as unknown[]).length, 20);
  assertEquals((results[1].outline as unknown[]).length, 100);
  assertEquals((results[2].sources as unknown[]).length, 20);
  for (const result of results) {
    const bytes = new TextEncoder().encode(JSON.stringify(result)).byteLength;
    assert(bytes < MAX_RESULT_BYTES, `${bytes} bytes`);
  }
});

Deno.test('a link longer than 500 characters is dropped, not cut', () => {
  const long = `https://example.invalid/${'u'.repeat(600)}`;
  const result = projectResult('get_target_sources', { sources: [{ publisher: 'P', url: long }], version_source: { url: long } });
  assertEquals(result.sources, []);
  assertEquals(result.version_source, undefined);
});

// --- Errors leak nothing ------------------------------------------------------------

Deno.test('a failing database gives a fixed message: no reason, stack or connection detail', async () => {
  const throwing: Backend = {
    featureEnabled: () => Promise.resolve(true),
    callTool: () => Promise.reject(new Error(`${SECRET} postgres://user:pw@db.internal:5432 at backend.ts:42`)),
  };
  const answers = [
    await handleRequest(modern('tools/call', { name: 'search_catalog', arguments: {} }), deps(throwing)),
    await handleRequest(
      modern('tools/call', { name: 'search_catalog', arguments: {} }),
      deps(fakeBackend(true, { ok: false, code: 'internal_error' })),
    ),
    await handleRequest(
      modern('tools/call', { name: 'search_catalog', arguments: {} }),
      deps(fakeBackend(true, { ok: false, code: `${SECRET}_surprising_code` })),
    ),
  ];
  for (const response of answers) {
    const text = await response.text();
    assertFalse(/ZQSECRET|postgres|backend\.ts|stack|Error:/.test(text));
    const { result } = JSON.parse(text);
    assertEquals(result.isError, true);
    assertEquals(result.content[0].text, 'The catalog is temporarily unavailable. Try again later.');
  }
});

Deno.test('a target that is not served reads the same as one that does not exist', async () => {
  const { result } = await json(await handleRequest(
    modern('tools/call', { name: 'get_target_outline', arguments: { target_slug: 'private-draft' } }),
    deps(fakeBackend(true, { ok: false, code: 'not_found' })),
  ));
  assertEquals(result.isError, true);
  assertStringIncludes(result.content[0].text, 'No published, source-backed target has that slug');
});

Deno.test('logs carry counts only', async () => {
  const entries: Record<string, unknown>[] = [];
  await handleRequest(
    modern('tools/call', { name: 'search_catalog', arguments: { query: 'private words' } }),
    { backend: fakeBackend(true), allowedOrigins: [], log: (entry) => entries.push(entry) },
  );
  assertEquals(entries, [{ tool: 'search_catalog', outcome: 'ok' }]);
});
