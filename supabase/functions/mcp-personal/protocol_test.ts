// Unit tests for the signed-in read-only MCP endpoint. No network, no secrets:
// signing keys are generated here and the database is a recording fake.
// The compatibility sections replay the request shapes of the MCP
// specification revisions the endpoint serves (2026-07-28 and the legacy
// handshake revisions) and the authorization rules of both.
import { assert, assertEquals, assertFalse, assertStringIncludes } from 'jsr:@std/assert@1';
import { createVerifier, MAX_TOKEN_CHARS, type Verifier } from './auth.ts';
import { createBackend, FEATURE_KEYS } from './backend.ts';
import {
  type Backend,
  type BackendResult,
  type Deps,
  handleRequest,
  LEGACY_VERSIONS,
  MAX_BODY_BYTES,
  METADATA_SUFFIX,
  MODERN_VERSION,
  SUPPORTED_VERSIONS,
} from './protocol.ts';
import { MAX_RESULT_BYTES, NOTICE, projectResult, TOOLS, validateArguments } from './tools.ts';

const RESOURCE = 'https://example.test/functions/v1/mcp-personal';
const ISSUER = 'https://example.test/auth/v1';
const SUBJECT = '11111111-1111-4111-8111-111111111111';
const OTHER = '22222222-2222-4222-8222-222222222222';
const SESSION = '33333333-3333-4333-8333-333333333333';
const CLIENT = '44444444-4444-4444-8444-444444444444';
const NOW = 1_800_000_000_000;
const META = {
  'io.modelcontextprotocol/protocolVersion': MODERN_VERSION,
  'io.modelcontextprotocol/clientInfo': { name: 'ExampleClient', version: '1.0.0' },
  'io.modelcontextprotocol/clientCapabilities': {},
};

// --- Signing keys and tokens --------------------------------------------------

function base64Url(bytes: Uint8Array | string): string {
  const data = typeof bytes === 'string' ? new TextEncoder().encode(bytes) : bytes;
  return btoa(String.fromCharCode(...data)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

interface Signer {
  kid: string;
  alg: 'ES256' | 'RS256';
  privateKey: CryptoKey;
  jwk: Record<string, unknown>;
}

async function makeSigner(kid: string, alg: 'ES256' | 'RS256' = 'ES256'): Promise<Signer> {
  const pair = alg === 'ES256'
    ? await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify'])
    : await crypto.subtle.generateKey(
      { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' },
      true,
      ['sign', 'verify'],
    );
  const jwk = await crypto.subtle.exportKey('jwk', pair.publicKey) as Record<string, unknown>;
  return { kid, alg, privateKey: pair.privateKey, jwk: { ...jwk, kid, alg, use: 'sig', key_ops: ['verify'] } };
}

function claims(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    iss: ISSUER,
    aud: 'authenticated',
    sub: SUBJECT,
    role: 'authenticated',
    session_id: SESSION,
    client_id: CLIENT,
    email: 'learner@example.invalid',
    is_anonymous: false,
    iat: NOW / 1000 - 60,
    exp: NOW / 1000 + 3000,
    ...overrides,
  };
}

async function sign(signer: Signer, payload: Record<string, unknown>, header: Record<string, unknown> = {}) {
  const head = base64Url(JSON.stringify({ alg: signer.alg, typ: 'JWT', kid: signer.kid, ...header }));
  const body = base64Url(JSON.stringify(payload));
  const algorithm = signer.alg === 'ES256' ? { name: 'ECDSA', hash: 'SHA-256' } : { name: 'RSASSA-PKCS1-v1_5' };
  const signature = await crypto.subtle.sign(algorithm, signer.privateKey, new TextEncoder().encode(`${head}.${body}`));
  return `${head}.${body}.${base64Url(new Uint8Array(signature))}`;
}

const signer = await makeSigner('key-1');
const stranger = await makeSigner('key-1'); // Same key id, different key.
const TOKEN = await sign(signer, claims());

function jwksFetch(keys: () => unknown[], fail: () => boolean = () => false) {
  const state = { fetches: 0 };
  const impl = ((_url: string) => {
    state.fetches++;
    return Promise.resolve(
      fail() ? new Response('down', { status: 500 }) : new Response(JSON.stringify({ keys: keys() })),
    );
  }) as unknown as typeof fetch;
  return { state, impl };
}

function verifierFor(keys: unknown[] = [signer.jwk], now = () => NOW) {
  const jwks = jwksFetch(() => keys);
  return { jwks, verifier: createVerifier({ issuer: ISSUER, fetchImpl: jwks.impl, now }) };
}

// --- Fakes and request builders -------------------------------------------------

interface Fake extends Backend {
  calls: { token: string; tool: string; args: Record<string, unknown> }[];
  switchReads: number;
}

function fakeBackend(enabled: boolean, answer?: BackendResult | (() => BackendResult)): Fake {
  const fake: Fake = {
    calls: [],
    switchReads: 0,
    featureEnabled: () => {
      fake.switchReads++;
      return Promise.resolve(enabled);
    },
    callTool: (token, tool, args) => {
      fake.calls.push({ token, tool, args });
      const value = typeof answer === 'function' ? answer() : answer;
      return Promise.resolve(value ?? { ok: true, result: { goals: [], more_available: false } });
    },
  };
  return fake;
}

function deps(backend: Backend, verifier: Verifier = verifierFor().verifier, extra: Partial<Deps> = {}): Deps {
  return { backend, verifier, resourceUrl: RESOURCE, authorizationServer: ISSUER, allowedOrigins: [], ...extra };
}

function auth(token: string | null): Record<string, string> {
  return token === null ? {} : { Authorization: `Bearer ${token}` };
}

/** A request as a 2026-07-28 client sends it. */
function modern(
  method: string,
  params: Record<string, unknown> = {},
  token: string | null = TOKEN,
  headers: Record<string, string> = {},
) {
  const name: Record<string, string> = typeof params.name === 'string' ? { 'Mcp-Name': params.name } : {};
  return new Request(RESOURCE, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Accept: 'application/json, text/event-stream',
      'MCP-Protocol-Version': MODERN_VERSION,
      'Mcp-Method': method,
      ...name,
      ...auth(token),
      ...headers,
    },
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params: { ...params, _meta: META } }),
  });
}

/** A request as a 2025-era client sends it. */
function legacy(
  method: string,
  params?: Record<string, unknown>,
  id: number | null = 1,
  token: string | null = TOKEN,
  version?: string,
) {
  return new Request(RESOURCE, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Accept: 'application/json, text/event-stream',
      ...(version ? { 'MCP-Protocol-Version': version } : {}),
      ...auth(token),
    },
    body: JSON.stringify({ jsonrpc: '2.0', ...(id === null ? {} : { id }), method, params }),
  });
}

// deno-lint-ignore no-explicit-any
async function json(response: Response): Promise<any> {
  return await response.json();
}

const CHALLENGE = `Bearer resource_metadata="${RESOURCE}${METADATA_SUFFIX}"`;

// --- No token, bad token: 401 before any database call ---------------------------

Deno.test('no token: 401 with the challenge, and nothing is called', async () => {
  const backend = fakeBackend(true);
  const { verifier, jwks } = verifierFor();
  for (
    const request of [
      modern('server/discover', {}, null),
      modern('tools/list', {}, null),
      modern('tools/call', { name: 'list_my_goals', arguments: {} }, null),
      legacy('initialize', { protocolVersion: '2025-06-18', capabilities: {} }, 1, null),
      legacy('notifications/initialized', undefined, null, null),
      // A body that is not even JSON: the token is checked first.
      new Request(RESOURCE, { method: 'POST', body: '{not json' }),
    ]
  ) {
    const response = await handleRequest(request, deps(backend, verifier));
    assertEquals(response.status, 401);
    assertEquals(response.headers.get('www-authenticate'), CHALLENGE);
    assertEquals(await response.text(), '');
  }
  assertEquals(backend.calls.length, 0, 'no tool call');
  assertEquals(backend.switchReads, 0, 'not even the switch is read');
  assertEquals(jwks.state.fetches, 0, 'and the signing keys are not fetched');
});

Deno.test('a token anywhere but the Authorization header is ignored', async () => {
  const backend = fakeBackend(true);
  const inQuery = new Request(`${RESOURCE}?access_token=${TOKEN}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', apikey: TOKEN, Cookie: `sb-access-token=${TOKEN}` },
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list' }),
  });
  const response = await handleRequest(inQuery, deps(backend));
  assertEquals(response.status, 401);
  assertEquals(backend.switchReads + backend.calls.length, 0);
});

Deno.test('a malformed Authorization header is 401 invalid_token', async () => {
  const backend = fakeBackend(true);
  for (const value of ['Basic abc', 'Bearer', 'Bearer a b', `Token ${TOKEN}`, 'Bearer "quoted"', '']) {
    const request = legacy('tools/list', undefined, 1, null);
    request.headers.set('Authorization', value);
    const response = await handleRequest(request, deps(backend));
    assertEquals(response.status, 401, value);
    assertEquals(response.headers.get('www-authenticate'), `${CHALLENGE}, error="invalid_token"`);
  }
  assertEquals(backend.switchReads + backend.calls.length, 0);
});

Deno.test('tokens that must be refused: 401 invalid_token, no database call', async () => {
  const hs256 = `${base64Url(JSON.stringify({ alg: 'HS256', typ: 'JWT', kid: 'key-1' }))}.${
    base64Url(JSON.stringify(claims()))
  }.${base64Url('not-a-real-signature-not-a-real-sig')}`;
  const unsigned = `${base64Url(JSON.stringify({ alg: 'none', kid: 'key-1' }))}.${base64Url(JSON.stringify(claims()))}.`;
  const [head, body, signature] = TOKEN.split('.');
  const swappedPayload = `${head}.${base64Url(JSON.stringify(claims({ sub: OTHER })))}.${signature}`;
  const refused: Record<string, string> = {
    expired: await sign(signer, claims({ exp: NOW / 1000 - 1 })),
    'expires this second': await sign(signer, claims({ exp: NOW / 1000 })),
    'no expiry': await sign(signer, claims({ exp: undefined })),
    'another issuer': await sign(signer, claims({ iss: 'https://evil.example/auth/v1' })),
    'another audience': await sign(signer, claims({ aud: 'https://other.example' })),
    'issued in the future': await sign(signer, claims({ iat: NOW / 1000 + 600 })),
    'not valid yet': await sign(signer, claims({ nbf: NOW / 1000 + 600 })),
    'anonymous-key role': await sign(signer, claims({ role: 'anon' })),
    'privileged role': await sign(signer, claims({ role: 'service_role' })),
    'no user': await sign(signer, claims({ sub: undefined })),
    'user is not an id': await sign(signer, claims({ sub: 'admin' })),
    'no session': await sign(signer, claims({ session_id: undefined })),
    'an ordinary app session (no OAuth client)': await sign(signer, claims({ client_id: undefined })),
    'empty client': await sign(signer, claims({ client_id: '' })),
    'signed by an unknown key id': await sign(signer, claims(), { kid: 'key-9' }),
    'signed by someone else under our key id': await sign(stranger, claims()),
    'payload swapped after signing': swappedPayload,
    'signature removed': `${head}.${body}.`,
    'shared-secret algorithm': hs256,
    'algorithm none': unsigned,
    'not a token': 'abc.def',
    'too long': `${head}.${'a'.repeat(MAX_TOKEN_CHARS)}.${signature}`,
  };
  const backend = fakeBackend(true);
  const { verifier } = verifierFor();
  for (const [label, token] of Object.entries(refused)) {
    const response = await handleRequest(
      modern('tools/call', { name: 'list_my_goals', arguments: {} }, token),
      deps(backend, verifier),
    );
    assertEquals(response.status, 401, label);
    assertEquals(response.headers.get('www-authenticate'), `${CHALLENGE}, error="invalid_token"`, label);
    assertEquals(await response.text(), '', label);
  }
  assertEquals(backend.calls.length, 0, 'no tool call');
  assertEquals(backend.switchReads, 0, 'and the switch is not read for an unverified caller');
});

Deno.test('verifier: ES256 and RS256 keys are accepted; the result is the token\'s own user', async () => {
  const rsa = await makeSigner('rsa-1', 'RS256');
  const { verifier } = verifierFor([signer.jwk, rsa.jwk]);
  for (const key of [signer, rsa]) {
    const result = await verifier.verify(await sign(key, claims({ aud: ['authenticated', 'other'] })));
    assert(result.ok);
    assertEquals(result.token, { subject: SUBJECT, clientId: CLIENT, sessionId: SESSION, expiresAt: NOW / 1000 + 3000 });
  }
});

Deno.test('verifier: keys are fetched once and reused; an unknown key id cannot cause a fetch storm', async () => {
  let now = NOW;
  const jwks = jwksFetch(() => [signer.jwk]);
  const verifier = createVerifier({ issuer: ISSUER, fetchImpl: jwks.impl, now: () => now });
  for (let i = 0; i < 5; i++) assert((await verifier.verify(TOKEN)).ok);
  assertEquals(jwks.state.fetches, 1);
  const unknown = await sign(signer, claims(), { kid: 'made-up' });
  for (let i = 0; i < 20; i++) assertFalse((await verifier.verify(unknown)).ok);
  assertEquals(jwks.state.fetches, 1, 'no refetch within a minute of the last one');
  now += 61_000;
  for (let i = 0; i < 20; i++) assertFalse((await verifier.verify(unknown)).ok);
  assertEquals(jwks.state.fetches, 2, 'one refetch per minute at most');
});

Deno.test('verifier: a key removed from the published set stops working after the refresh', async () => {
  let now = NOW;
  let published: unknown[] = [signer.jwk];
  const jwks = jwksFetch(() => published);
  const verifier = createVerifier({ issuer: ISSUER, fetchImpl: jwks.impl, now: () => now });
  assert((await verifier.verify(TOKEN)).ok);
  published = [];
  now += 11 * 60_000;
  const later = await sign(signer, claims({ exp: now / 1000 + 100 }));
  assertEquals(await verifier.verify(later), { ok: false, reason: 'key' });
});

Deno.test('signing keys unavailable: 503, never accepted, no database call', async () => {
  let down = true;
  let now = NOW;
  const jwks = jwksFetch(() => [signer.jwk], () => down);
  const verifier = createVerifier({ issuer: ISSUER, fetchImpl: jwks.impl, now: () => now });
  const backend = fakeBackend(true);
  const response = await handleRequest(modern('tools/list'), deps(backend, verifier));
  assertEquals(response.status, 503);
  assertEquals(response.headers.get('www-authenticate'), null);
  assertEquals(backend.switchReads + backend.calls.length, 0);
  // Keys that were read once are not trusted for ever when they cannot be refreshed.
  down = false;
  now += 61_000;
  assertEquals((await handleRequest(modern('tools/list'), deps(backend, verifier))).status, 200);
  down = true;
  now += 11 * 60_000;
  const later = await sign(signer, claims({ exp: now / 1000 + 100 }));
  assertEquals((await handleRequest(modern('tools/list', {}, later), deps(backend, verifier))).status, 503);
});

// --- Discovery a host needs --------------------------------------------------------

Deno.test('protected-resource document: public, static, names this project\'s Auth as the authorization server', async () => {
  const backend = fakeBackend(false);
  const { verifier, jwks } = verifierFor();
  const response = await handleRequest(
    new Request(`${RESOURCE}${METADATA_SUFFIX}`, { method: 'GET' }),
    deps(backend, verifier),
  );
  assertEquals(response.status, 200);
  assertStringIncludes(response.headers.get('content-type') ?? '', 'application/json');
  assertEquals(await json(response), {
    resource: RESOURCE,
    authorization_servers: [ISSUER],
    bearer_methods_supported: ['header'],
    resource_name: 'LearningApp: my study (read-only pilot)',
  });
  assertEquals(backend.switchReads + backend.calls.length + jwks.state.fetches, 0, 'no lookups at all');
  const post = await handleRequest(
    new Request(`${RESOURCE}${METADATA_SUFFIX}`, { method: 'POST', body: '{}' }),
    deps(backend, verifier),
  );
  assertEquals(post.status, 405);
});

Deno.test('the challenge points at the document this endpoint serves', async () => {
  const response = await handleRequest(modern('tools/list', {}, null), deps(fakeBackend(true)));
  const url = response.headers.get('www-authenticate')!.match(/resource_metadata="([^"]+)"/)![1];
  const document = await handleRequest(new Request(url), deps(fakeBackend(true)));
  assertEquals((await json(document)).resource, RESOURCE);
});

// --- Refused while OFF ------------------------------------------------------------

Deno.test('OFF: with a valid token every method of both eras is refused and no tool runs', async () => {
  const backend = fakeBackend(false);
  const requests = [
    modern('server/discover'),
    modern('tools/list'),
    modern('tools/call', { name: 'list_my_goals', arguments: {} }),
    modern('tools/call', { name: 'get_my_progress_summary', arguments: {} }),
    modern('tools/call', { name: 'list_my_due_reviews', arguments: {} }),
    legacy('initialize', { protocolVersion: '2025-11-25', capabilities: {} }),
    legacy('ping'),
    legacy('tools/list'),
    legacy('tools/call', { name: 'list_my_goals', arguments: {} }),
  ];
  for (const request of requests) {
    const response = await handleRequest(request, deps(backend));
    assertEquals(response.status, 503);
    const text = await response.text();
    assertEquals(JSON.parse(text).error.message, 'This service is switched off.');
    for (const tool of TOOLS) assertFalse(text.includes(tool.name), 'no tool is advertised while OFF');
  }
  assertEquals(backend.calls.length, 0);
  const note = await handleRequest(legacy('notifications/initialized', undefined, null), deps(backend));
  assertEquals(note.status, 503);
  assertEquals(await note.text(), '');
});

Deno.test('OFF: a failing switch lookup counts as off', async () => {
  const backend: Backend = {
    featureEnabled: () => Promise.reject(new Error('down')),
    callTool: () => Promise.reject(new Error('must not run')),
  };
  assertEquals((await handleRequest(modern('tools/list'), deps(backend))).status, 503);
});

Deno.test('the database refusing (a switch turned off a moment ago) is passed on as OFF', async () => {
  const backend = fakeBackend(true, { ok: false, code: 'feature_off' });
  const response = await handleRequest(modern('tools/call', { name: 'list_my_goals', arguments: {} }), deps(backend));
  assertEquals(response.status, 503);
  assertEquals((await json(response)).error.message, 'This service is switched off.');
});

// --- The database client: three switches, the person's own token, zero-cost OFF ------

function recordingFetch(reply: (url: string) => unknown, status: (url: string) => number = () => 200) {
  const seen: { url: string; headers: Record<string, string>; body: unknown }[] = [];
  const impl = ((url: string, init?: RequestInit) => {
    seen.push({
      url,
      headers: init?.headers as Record<string, string>,
      body: JSON.parse(String(init?.body ?? 'null')),
    });
    return Promise.resolve(new Response(JSON.stringify(reply(url)), { status: status(url) }));
  }) as unknown as typeof fetch;
  return { seen, impl };
}

function snapshot(off: string[] = []) {
  return Object.fromEntries(FEATURE_KEYS.map((key) => [key, { enabled: !off.includes(key) }]));
}

Deno.test('backend: each switch alone keeps the endpoint off, and a tool call never reaches the database', async () => {
  for (const off of [...FEATURE_KEYS.map((key) => [key]), [...FEATURE_KEYS], ['missing-entirely']]) {
    const reply = off[0] === 'missing-entirely' ? {} : snapshot(off);
    const { seen, impl } = recordingFetch(() => reply);
    const backend = createBackend({ supabaseUrl: 'https://example.test/', anonKey: 'anon-key', fetchImpl: impl });
    assertFalse(await backend.featureEnabled(), off.join(','));
    assertEquals(await backend.callTool(TOKEN, 'list_my_goals', {}), { ok: false, code: 'feature_off' });
    assertEquals(seen.map((s) => s.url), ['https://example.test/rest/v1/rpc/get_site_feature_snapshot']);
  }
});

Deno.test('backend: the snapshot is read with the anonymous key, the tool with the person\'s own token', async () => {
  const { seen, impl } = recordingFetch((url) =>
    url.endsWith('get_site_feature_snapshot') ? snapshot() : { ok: true, result: { goals: [] } }
  );
  const backend = createBackend({ supabaseUrl: 'https://example.test', anonKey: 'anon-key', fetchImpl: impl });
  assert(await backend.featureEnabled());
  assertEquals(await backend.callTool(TOKEN, 'list_my_goals', { limit: 3 }), { ok: true, result: { goals: [] } });
  assertEquals(seen[0].headers.Authorization, 'Bearer anon-key');
  assertEquals(seen[1].url, 'https://example.test/rest/v1/rpc/mcp_personal_call');
  assertEquals(seen[1].headers.apikey, 'anon-key');
  assertEquals(seen[1].headers.Authorization, `Bearer ${TOKEN}`);
  // The request names a tool and its arguments. There is no user in it.
  assertEquals(seen[1].body, { p_tool: 'list_my_goals', p_arguments: { limit: 3 } });
});

Deno.test('backend: the switch is cached briefly; the database saying OFF takes effect at once', async () => {
  let clock = 0;
  let off = false;
  const { seen, impl } = recordingFetch((url) =>
    url.endsWith('get_site_feature_snapshot') ? snapshot() : off ? { ok: false, code: 'feature_off' } : { ok: true, result: {} }
  );
  const backend = createBackend({ supabaseUrl: 'https://example.test', anonKey: 'k', fetchImpl: impl, now: () => clock });
  assert(await backend.featureEnabled());
  assert(await backend.featureEnabled());
  assertEquals(seen.length, 1);
  off = true;
  assertEquals(await backend.callTool(TOKEN, 'list_my_goals', {}), { ok: false, code: 'feature_off' });
  assertFalse(await backend.featureEnabled());
  const before = seen.length;
  assertEquals(await backend.callTool(TOKEN, 'list_my_goals', {}), { ok: false, code: 'feature_off' });
  assertEquals(seen.length, before, 'known OFF: no further database call');
  clock = 31_000;
  assert(await backend.featureEnabled(), 'read again after 30 seconds');
});

Deno.test('backend: the API refusing the token is "not signed in"; other failures say nothing', async () => {
  for (const status of [401, 403]) {
    const { impl } = recordingFetch(
      (url) => url.endsWith('get_site_feature_snapshot') ? snapshot() : { message: 'JWT expired', hint: 'ZQSECRET' },
      (url) => url.endsWith('get_site_feature_snapshot') ? 200 : status,
    );
    const backend = createBackend({ supabaseUrl: 'https://example.test', anonKey: 'k', fetchImpl: impl });
    assert(await backend.featureEnabled());
    assertEquals(await backend.callTool(TOKEN, 'list_my_goals', {}), { ok: false, code: 'not_signed_in' });
  }
  const { impl } = recordingFetch(
    (url) => url.endsWith('get_site_feature_snapshot') ? snapshot() : { message: 'relation "private.x" ZQSECRET' },
    (url) => url.endsWith('get_site_feature_snapshot') ? 200 : 500,
  );
  const backend = createBackend({ supabaseUrl: 'https://example.test', anonKey: 'k', fetchImpl: impl });
  assert(await backend.featureEnabled());
  try {
    await backend.callTool(TOKEN, 'list_my_goals', {});
    throw new Error('expected a failure');
  } catch (error) {
    assertFalse(String(error).includes('ZQSECRET'));
    assertFalse(String(error).includes(TOKEN));
  }
});

Deno.test('the function source never mentions a privileged key and reads only its allowed settings', async () => {
  const allowed = new Set(['SUPABASE_URL', 'SUPABASE_ANON_KEY', 'MCP_ALLOWED_ORIGINS', 'MCP_PERSONAL_PUBLIC_URL']);
  for (const file of ['index.ts', 'auth.ts', 'backend.ts', 'protocol.ts', 'tools.ts']) {
    const source = await Deno.readTextFile(new URL(`./${file}`, import.meta.url));
    assertFalse(/service[_-]?role/i.test(source), `${file} mentions the privileged key`);
    for (const match of source.matchAll(/Deno\.env\.get\('([^']+)'\)/g)) {
      assert(allowed.has(match[1]), `${file} reads ${match[1]}`);
    }
    assertFalse(/Deno\.env\.(toObject|get\([^'])/.test(source), `${file} reads the environment indirectly`);
  }
});

// --- MCP 2026-07-28 compatibility ----------------------------------------------------

Deno.test('2026-07-28: server/discover and tools/list, private to the signed-in caller', async () => {
  const backend = fakeBackend(true);
  const discover = await json(await handleRequest(modern('server/discover'), deps(backend)));
  assertEquals(discover.result.resultType, 'complete');
  assertEquals(discover.result.supportedVersions, SUPPORTED_VERSIONS);
  assertEquals(discover.result.capabilities, { tools: {} });
  assertEquals(discover.result.cacheScope, 'private');
  assert(discover.result.ttlMs >= 0);
  assertEquals(discover.result._meta['io.modelcontextprotocol/serverInfo'].name, 'learningapp-my-study');

  const list = await json(await handleRequest(modern('tools/list'), deps(backend)));
  assertEquals(list.result.resultType, 'complete');
  assertEquals(list.result.cacheScope, 'private');
  assertEquals(list.result.tools.map((t: { name: string }) => t.name), [
    'list_my_goals',
    'get_my_progress_summary',
    'list_my_due_reviews',
  ]);
  for (const tool of list.result.tools) {
    assertEquals(tool.inputSchema.type, 'object');
    assertEquals(tool.inputSchema.additionalProperties, false);
    assertEquals(tool.annotations.readOnlyHint, true);
    assertEquals(tool.annotations.destructiveHint, false);
  }
  assertEquals(backend.calls.length, 0);
});

Deno.test('2026-07-28: tools/call returns text and structured content; the token is forwarded, never echoed', async () => {
  const backend = fakeBackend(true, {
    ok: true,
    result: { goals: [{ name: 'Algebra', kind: 'target', archived: false, started_on: '2026-11-01' }], more_available: false },
  });
  const response = await handleRequest(
    modern('tools/call', { name: 'list_my_goals', arguments: { limit: 5 } }),
    deps(backend),
  );
  assertEquals(response.status, 200);
  assertEquals(response.headers.get('cache-control'), 'no-store');
  const text = await response.text();
  assertFalse(text.includes(TOKEN) || text.includes(SUBJECT) || text.includes(SESSION) || text.includes(CLIENT));
  const body = JSON.parse(text);
  assertEquals(body.result.resultType, 'complete');
  assertEquals(body.result.isError, false);
  assertEquals(body.result.structuredContent.goals, [
    { name: 'Algebra', kind: 'target', archived: false, started_on: '2026-11-01' },
  ]);
  assertEquals(JSON.parse(body.result.content[0].text), body.result.structuredContent);
  assertEquals(backend.calls, [{ token: TOKEN, tool: 'list_my_goals', args: { limit: 5 } }]);
});

Deno.test('2026-07-28: header and _meta rules', async () => {
  const backend = fakeBackend(true);
  const call = { name: 'list_my_goals', arguments: {} };
  const cases: [Request, number, number][] = [
    [modern('tools/list', {}, TOKEN, { 'Mcp-Method': 'tools/call' }), 400, -32020],
    [modern('tools/call', call, TOKEN, { 'Mcp-Name': 'get_my_progress_summary' }), 400, -32020],
    [modern('tools/list', {}, TOKEN, { 'MCP-Protocol-Version': '2099-01-01' }), 400, -32022],
    [modern('resources/list'), 404, -32601],
    [modern('tools/call', { name: 'submit_review', arguments: {} }), 200, -32602],
  ];
  for (const [request, status, code] of cases) {
    const response = await handleRequest(request, deps(backend));
    assertEquals(response.status, status);
    assertEquals((await json(response)).error.code, code);
  }
  const noMeta = new Request(RESOURCE, {
    method: 'POST',
    headers: { 'MCP-Protocol-Version': MODERN_VERSION, 'Mcp-Method': 'tools/list', ...auth(TOKEN) },
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list', params: {} }),
  });
  assertEquals((await json(await handleRequest(noMeta, deps(backend)))).error.code, -32602);
  assertEquals(backend.calls.length, 0);
});

Deno.test('transport rules: POST only, one bounded JSON-RPC message, no batches', async () => {
  const backend = fakeBackend(true);
  for (const method of ['GET', 'DELETE', 'PUT']) {
    const response = await handleRequest(new Request(RESOURCE, { method, headers: auth(TOKEN) }), deps(backend));
    assertEquals(response.status, 405);
    assertEquals(response.headers.get('allow'), 'POST');
  }
  const post = (body: string) =>
    handleRequest(new Request(RESOURCE, { method: 'POST', headers: auth(TOKEN), body }), deps(backend));
  assertEquals((await post('{not json')).status, 400);
  assertEquals((await json(await post('[{"jsonrpc":"2.0","id":1,"method":"tools/list"}]'))).error.code, -32600);
  assertEquals((await post(JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'tools/list', pad: 'x'.repeat(MAX_BODY_BYTES) }))).status, 413);
  assertEquals((await handleRequest(legacy('notifications/initialized', undefined, null), deps(backend))).status, 202);
});

Deno.test('browser origins: refused unless listed; a listed one may send the Authorization header', async () => {
  const backend = fakeBackend(true);
  const refused = await handleRequest(modern('tools/list', {}, TOKEN, { Origin: 'https://evil.example' }), deps(backend));
  assertEquals(refused.status, 403);
  const allowed = deps(backend, verifierFor().verifier, { allowedOrigins: ['https://app.example'] });
  const preflight = await handleRequest(
    new Request(RESOURCE, { method: 'OPTIONS', headers: { Origin: 'https://app.example' } }),
    allowed,
  );
  assertEquals(preflight.status, 204);
  assertStringIncludes(preflight.headers.get('access-control-allow-headers') ?? '', 'authorization');
  const ok = await handleRequest(modern('tools/list', {}, TOKEN, { Origin: 'https://app.example' }), allowed);
  assertEquals(ok.status, 200);
  assertEquals(ok.headers.get('access-control-allow-origin'), 'https://app.example');
});

// --- Legacy handshake (what Claude Code 2.0.x sends) ----------------------------------

Deno.test('legacy: initialize, tools/list and tools/call for every 2025 revision', async () => {
  for (const version of LEGACY_VERSIONS) {
    const backend = fakeBackend(true);
    const init = await json(await handleRequest(
      legacy('initialize', { protocolVersion: version, capabilities: {}, clientInfo: { name: 'c', version: '1' } }),
      deps(backend),
    ));
    assertEquals(init.result.protocolVersion, version);
    assertEquals(init.result.serverInfo.name, 'learningapp-my-study');
    assertEquals(init.result.capabilities, { tools: {} });
    const list = await json(await handleRequest(legacy('tools/list', undefined, 2, TOKEN, version), deps(backend)));
    assertEquals(list.result.tools.length, 3);
    assertEquals(list.result.resultType, undefined);
    const call = await json(await handleRequest(
      legacy('tools/call', { name: 'get_my_progress_summary', arguments: {} }, 3, TOKEN, version),
      deps(backend),
    ));
    assertEquals(call.result.isError, false);
    assertEquals(backend.calls.length, 1);
  }
  const unknown = await json(await handleRequest(legacy('resources/list'), deps(fakeBackend(true))));
  assertEquals(unknown.error.code, -32601);
});

// --- Identity: nothing a caller sends can name a person ------------------------------

Deno.test('no tool accepts an argument that could name a person or a row', () => {
  for (const tool of TOOLS) {
    for (const name of Object.keys(tool.inputSchema.properties)) {
      assertFalse(/user|account|email|owner|learner|subject|person|(^|_)id$/i.test(name), `${tool.name}.${name}`);
    }
  }
});

Deno.test('arguments naming someone else are refused before the database is called', async () => {
  const backend = fakeBackend(true);
  const attempts: [string, Record<string, unknown>][] = [
    ['list_my_goals', { user_id: OTHER }],
    ['list_my_goals', { limit: 5, account: OTHER }],
    ['get_my_progress_summary', { user_id: OTHER }],
    ['get_my_progress_summary', { email: 'other@example.invalid' }],
    ['list_my_due_reviews', { sub: OTHER }],
    ['list_my_due_reviews', { goal_id: OTHER }],
    ['list_my_goals', { limit: 0 }],
    ['list_my_goals', { limit: 21 }],
    ['list_my_goals', { limit: '5' }],
    ['list_my_goals', { include_archived: 'yes' }],
    ['list_my_due_reviews', { within_days: 31 }],
    ['list_my_due_reviews', { within_days: 1.5 }],
  ];
  for (const [name, args] of attempts) {
    const body = await json(await handleRequest(modern('tools/call', { name, arguments: args }), deps(backend)));
    assertEquals(body.result.isError, true, JSON.stringify(args));
    assertFalse(JSON.stringify(body).includes(OTHER));
  }
  const notObject = await json(await handleRequest(
    modern('tools/call', { name: 'list_my_goals', arguments: [OTHER] }),
    deps(backend),
  ));
  assertEquals(notObject.result.isError, true);
  assertEquals(backend.calls.length, 0);
  assertEquals(validateArguments('get_my_progress_summary', {}), null);
});

Deno.test('a body that claims another user changes nothing: only the token reaches the database', async () => {
  const backend = fakeBackend(true);
  const request = new Request(RESOURCE, {
    method: 'POST',
    headers: { ...auth(TOKEN), 'X-User-Id': OTHER },
    body: JSON.stringify({
      jsonrpc: '2.0',
      id: 1,
      method: 'tools/call',
      params: { name: 'get_my_progress_summary', arguments: {}, user_id: OTHER, _meta: { user_id: OTHER } },
      user_id: OTHER,
    }),
  });
  assertEquals((await handleRequest(request, deps(backend))).status, 200);
  assertEquals(backend.calls, [{ token: TOKEN, tool: 'get_my_progress_summary', args: {} }]);
});

// --- Nothing private or protected leaves --------------------------------------------

Deno.test('allowlist: fields the database might add never reach the caller', async () => {
  const poison = {
    id: OTHER,
    user_id: OTHER,
    email: 'learner@example.invalid',
    title: 'ZQSECRET card front',
    subtitle: 'ZQSECRET card back',
    answer: 'ZQSECRET',
    metadata: { key: 'ZQSECRET' },
    root_id: OTHER,
    score: 97,
    readiness: 0.9,
  };
  const results: Record<string, unknown> = {
    list_my_goals: {
      ...poison,
      goals: [{ ...poison, name: 'Goal', kind: 'target', archived: false, catalog_slug: 'clep-college-algebra' }, 'ZQSECRET', {
        name: 'x',
        kind: 'ZQSECRET-kind',
        catalog_slug: 'ZQSECRET Slug',
        started_on: 'ZQSECRET',
      }],
      more_available: 'ZQSECRET',
    },
    get_my_progress_summary: {
      ...poison,
      active_goals: 2,
      activity: { ...poison, active_days_last_7: 3, last_active_on: '2026-12-01', active_minutes_last_7: 'ZQSECRET' },
      concepts: { ...poison, tracked: 4, well_retained: -1 },
      reviews: { ...poison, scheduled: 9, due_now: 2.5 },
    },
    list_my_due_reviews: {
      ...poison,
      due_now: 2,
      upcoming: 1,
      within_days: 7,
      by_kind: [{ ...poison, kind: 'flashcard', due_now: 2, upcoming: 1 }, { kind: 'ZQSECRET', due_now: 1 }],
      items: [{ title: 'ZQSECRET' }],
      oldest_due_on: '2026-12-01T00:00:00Z',
    },
  };
  const allowedKeys = new Set([
    'goals', 'returned', 'more_available', 'notice', 'name', 'kind', 'archived', 'started_on', 'last_active_on',
    'catalog_slug', 'catalog_title', 'catalog_version', 'active_goals', 'activity', 'concepts', 'reviews',
    'active_days_last_7', 'active_days_last_30', 'active_minutes_last_7', 'active_minutes_last_30',
    'lessons_completed', 'tracked', 'needs_reinforcement', 'developing', 'well_retained', 'well_established',
    'unassessed', 'scheduled', 'due_now', 'completed_reviews', 'upcoming', 'within_days', 'by_kind',
    'oldest_due_on', 'next_due_on',
  ]);
  const walk = (value: unknown): string[] =>
    Array.isArray(value)
      ? value.flatMap(walk)
      : typeof value === 'object' && value !== null
      ? Object.entries(value).flatMap(([key, inner]) => [key, ...walk(inner)])
      : [];
  for (const [name, result] of Object.entries(results)) {
    const backend = fakeBackend(true, { ok: true, result });
    const body = await json(await handleRequest(modern('tools/call', { name, arguments: {} }), deps(backend)));
    const text = JSON.stringify(body.result);
    assertFalse(/ZQSECRET/i.test(text), `${name} leaked a poisoned value`);
    assertFalse(text.includes(OTHER), `${name} leaked an id`);
    assertFalse(text.includes('example.invalid'), `${name} leaked an email address`);
    for (const key of walk(body.result.structuredContent)) assert(allowedKeys.has(key), `${name}: unexpected field ${key}`);
    assertEquals(body.result.structuredContent.notice, NOTICE);
  }
  assertEquals(projectResult('list_my_goals', results.list_my_goals).goals, [
    { name: 'Goal', kind: 'target', archived: false, catalog_slug: 'clep-college-algebra' },
    { name: 'x', archived: false },
  ]);
  assertEquals(projectResult('get_my_progress_summary', results.get_my_progress_summary), {
    active_goals: 2,
    activity: { active_days_last_7: 3, last_active_on: '2026-12-01' },
    concepts: { tracked: 4 },
    reviews: { scheduled: 9 },
    notice: NOTICE,
  });
  assertEquals(projectResult('list_my_due_reviews', results.list_my_due_reviews).by_kind, [
    { kind: 'flashcard', due_now: 2, upcoming: 1 },
  ]);
});

Deno.test('output bound: the largest possible result stays under the ceiling', () => {
  const wide = 'W'.repeat(1000);
  const goals = Array.from({ length: 200 }, () => ({
    name: wide,
    kind: 'studySet',
    archived: true,
    started_on: '2026-01-01',
    last_active_on: '2026-01-01',
    catalog_slug: 'a'.repeat(120),
    catalog_title: wide,
    catalog_version: wide,
  }));
  const projected = projectResult('list_my_goals', { goals, more_available: true });
  assertEquals((projected.goals as unknown[]).length, 20);
  const bytes = new TextEncoder().encode(JSON.stringify(projected)).byteLength;
  assert(bytes < MAX_RESULT_BYTES, `${bytes} bytes`);
});

// --- Refusals from the database --------------------------------------------------------

Deno.test('a session that ended or an approval that was revoked is 401, so the host signs in again', async () => {
  for (const code of ['session_ended', 'access_revoked', 'oauth_client_required', 'not_signed_in']) {
    const backend = fakeBackend(true, { ok: false, code });
    const response = await handleRequest(modern('tools/call', { name: 'list_my_goals', arguments: {} }), deps(backend));
    assertEquals(response.status, 401, code);
    assertEquals(response.headers.get('www-authenticate'), `${CHALLENGE}, error="invalid_token"`);
    assertEquals(await response.text(), '');
  }
});

Deno.test('guests, limits and failures are tool errors with fixed text', async () => {
  const expected: [BackendResult | (() => BackendResult), RegExp][] = [
    [{ ok: false, code: 'guest_not_supported' }, /Guest sessions are not supported/],
    [{ ok: false, code: 'rate_limited', retry_after_seconds: 12 }, /Try again in 12 seconds/],
    [{ ok: false, code: 'over_budget', retry_after_seconds: 50_000 }, /daily limit/],
    [{ ok: false, code: 'invalid_arguments' }, /not accepted/],
    [{ ok: false, code: 'internal_error' }, /temporarily unavailable/],
    [{ ok: false, code: 'relation "private.mcp_personal_settings" ZQSECRET' }, /temporarily unavailable/],
    [() => {
      throw new Error('connect ECONNREFUSED 10.0.0.5:5432 ZQSECRET');
    }, /temporarily unavailable/],
  ];
  for (const [answer, pattern] of expected) {
    const backend = fakeBackend(true, answer);
    const response = await handleRequest(legacy('tools/call', { name: 'list_my_goals', arguments: {} }), deps(backend));
    assertEquals(response.status, 200);
    const text = await response.text();
    assert(pattern.test(text), text);
    assertEquals(JSON.parse(text).result.isError, true);
    assertFalse(/ZQSECRET|private\.|ECONNREFUSED|10\.0\.0\.5/.test(text));
  }
});

Deno.test('logs hold counts only: no token, person, client, argument or result', async () => {
  const entries: Record<string, string | number | boolean>[] = [];
  const log = (entry: Record<string, string | number | boolean>) => entries.push(entry);
  const backend = fakeBackend(true, { ok: true, result: { goals: [{ name: 'My private goal name' }] } });
  const d = deps(backend, verifierFor().verifier, { log });
  await handleRequest(modern('tools/call', { name: 'list_my_goals', arguments: { limit: 7 } }), d);
  await handleRequest(modern('tools/call', { name: 'list_my_goals', arguments: { user_id: OTHER } }), d);
  await handleRequest(modern('tools/list', {}, null), d);
  await handleRequest(modern('tools/list', {}, await sign(signer, claims({ exp: 1 }))), d);
  const text = JSON.stringify(entries);
  assertEquals(entries.length, 4);
  for (const secret of [TOKEN, SUBJECT, SESSION, CLIENT, OTHER, 'My private goal name', 'learner@example.invalid']) {
    assertFalse(text.includes(secret), secret);
  }
  assertEquals(entries.map((e) => e.outcome), ['ok', 'invalid_arguments', 'no_token', 'invalid_token']);
});
