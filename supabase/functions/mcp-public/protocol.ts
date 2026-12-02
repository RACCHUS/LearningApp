// MCP over HTTP for the public read-only pilot. No network or environment
// access here: the backend is passed in, so every path is unit-testable.
//
// One endpoint serves two protocol eras, told apart by the request itself:
//   * 2026-07-28 (current): stateless. Every request carries its version in
//     the MCP-Protocol-Version header and in params._meta; there is no
//     handshake and no session. Methods: server/discover, tools/list,
//     tools/call.
//   * 2025-03-26 to 2025-11-25 (legacy): `initialize` handshake, then
//     tools/list and tools/call. No session id is issued.
// A request is always a single JSON object; batches are refused.
import {
  INSTRUCTIONS,
  isToolName,
  MAX_RESULT_BYTES,
  projectResult,
  SERVER_NAME,
  SERVER_TITLE,
  SERVER_VERSION,
  TOOLS,
  validateArguments,
} from './tools.ts';

export const MODERN_VERSION = '2026-07-28';
export const LEGACY_VERSIONS = ['2025-11-25', '2025-06-18', '2025-03-26'];
export const SUPPORTED_VERSIONS = [MODERN_VERSION, ...LEGACY_VERSIONS];
export const MAX_BODY_BYTES = 16_384;

const META_VERSION = 'io.modelcontextprotocol/protocolVersion';
const META_CLIENT_CAPABILITIES = 'io.modelcontextprotocol/clientCapabilities';
const META_SERVER_INFO = 'io.modelcontextprotocol/serverInfo';

// JSON-RPC and MCP error codes.
const PARSE_ERROR = -32700;
const INVALID_REQUEST = -32600;
const METHOD_NOT_FOUND = -32601;
const INVALID_PARAMS = -32602;
const INTERNAL_ERROR = -32603;
const HEADER_MISMATCH = -32020;
const UNSUPPORTED_VERSION = -32022;

/** What the database front door answers (public.mcp_public_call). */
export type BackendResult =
  | { ok: true; result: unknown }
  | { ok: false; code: string; retry_after_seconds?: number };

export interface Backend {
  /** Whether the `mcp.remote` switch is on. Cheap; may be briefly cached. */
  featureEnabled(): Promise<boolean>;
  /** Gated, rate-limited, metered call. Must not throw secrets; may throw. */
  callTool(caller: string, tool: string, args: Record<string, unknown>): Promise<BackendResult>;
}

export interface Deps {
  backend: Backend;
  /** Browser origins allowed to call. Requests without an Origin are not browsers. */
  allowedOrigins: readonly string[];
  /** Counts only: never the caller, the arguments or the result. */
  log?: (entry: Record<string, string | number | boolean>) => void;
}

type Json = Record<string, unknown>;
type Id = string | number | null;

function isObject(value: unknown): value is Json {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

const BASE_HEADERS: Record<string, string> = {
  'Content-Type': 'application/json',
  'Cache-Control': 'no-store',
  'X-Content-Type-Options': 'nosniff',
};

function respond(status: number, body: unknown, extra: Record<string, string>): Response {
  return new Response(body === null ? null : JSON.stringify(body), {
    status,
    headers: body === null ? extra : { ...BASE_HEADERS, ...extra },
  });
}

class Reply {
  constructor(private readonly id: Id, private readonly cors: Record<string, string>) {}
  result(result: Json, status = 200): Response {
    return respond(status, { jsonrpc: '2.0', id: this.id, result }, this.cors);
  }
  error(status: number, code: number, message: string, data?: Json): Response {
    const error = data ? { code, message, data } : { code, message };
    return respond(status, { jsonrpc: '2.0', id: this.id, error }, this.cors);
  }
  empty(status: number): Response {
    return respond(status, null, this.cors);
  }
}

/** Header values that are not plain ASCII arrive as `=?base64?...?=`. */
function headerValue(raw: string | null): string | null {
  if (raw === null) return null;
  const encoded = raw.match(/^=\?base64\?([A-Za-z0-9+/=]*)\?=$/);
  if (!encoded) return raw.trim();
  try {
    return new TextDecoder().decode(Uint8Array.from(atob(encoded[1]), (c) => c.charCodeAt(0)));
  } catch {
    return null;
  }
}

/**
 * The caller's network address, reduced so one device cannot rotate through a
 * range: an IPv6 address counts as its /64. Unknown addresses share one key.
 */
export function normalizeAddress(raw: string | null | undefined): string {
  const address = (raw ?? '').trim().toLowerCase().replace(/^\[|\]$/g, '');
  if (!/^[0-9a-f:.]{2,45}$/.test(address)) return 'unknown';
  if (!address.includes(':')) return address;
  const mapped = address.match(/^::ffff:(\d{1,3}(?:\.\d{1,3}){3})$/);
  if (mapped) return mapped[1];
  const [head, tail] = address.split('::');
  const first = head ? head.split(':') : [];
  const last = tail ? tail.split(':') : [];
  const groups = tail === undefined
    ? first
    : [...first, ...Array(Math.max(0, 8 - first.length - last.length)).fill('0'), ...last];
  return groups.slice(0, 4).map((g) => g.replace(/^0+(?=.)/, '')).join(':') + '::/64';
}

/** SHA-256 (hex) of the normalized address. The address itself goes nowhere. */
export async function callerKey(req: Request): Promise<string> {
  const forwarded = req.headers.get('x-forwarded-for')?.split(',')[0];
  const address = normalizeAddress(req.headers.get('cf-connecting-ip') ?? forwarded);
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(address));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('');
}

async function readBody(req: Request): Promise<string | null> {
  const declared = Number(req.headers.get('content-length') ?? '0');
  if (Number.isFinite(declared) && declared > MAX_BODY_BYTES) return null;
  const reader = req.body?.getReader();
  if (!reader) return '';
  const chunks: Uint8Array[] = [];
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.byteLength;
    if (size > MAX_BODY_BYTES) {
      await reader.cancel();
      return null;
    }
    chunks.push(value);
  }
  const bytes = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder().decode(bytes);
}

function toolResult(modern: boolean, text: string, structured?: Json, isError = false): Json {
  return {
    ...(modern ? { resultType: 'complete' } : {}),
    content: [{ type: 'text', text }],
    ...(structured ? { structuredContent: structured } : {}),
    isError,
  };
}

function retryText(seconds: number | undefined): string {
  const wait = typeof seconds === 'number' && seconds > 0 ? Math.ceil(seconds) : 60;
  return wait > 3600
    ? 'The daily limit for this pilot has been reached. Try again tomorrow (UTC).'
    : `Too many requests. Try again in ${wait} seconds.`;
}

const OFF_MESSAGE = 'This service is switched off.';

async function callTool(params: Json, modern: boolean, req: Request, deps: Deps, reply: Reply) {
  const name = params.name;
  if (!isToolName(name)) {
    const shown = typeof name === 'string' && /^[a-z0-9_]{1,64}$/.test(name) ? `: ${name}` : '';
    return reply.error(200, INVALID_PARAMS, `Unknown tool${shown}`);
  }
  const args = params.arguments ?? {};
  if (!isObject(args)) {
    return reply.result(toolResult(modern, 'Arguments must be an object.', undefined, true));
  }
  const problem = validateArguments(name, args);
  if (problem) {
    deps.log?.({ tool: name, outcome: 'invalid_arguments' });
    return reply.result(toolResult(modern, problem, undefined, true));
  }

  let answer: BackendResult;
  try {
    answer = await deps.backend.callTool(await callerKey(req), name, args);
  } catch {
    answer = { ok: false, code: 'internal_error' };
  }
  deps.log?.({ tool: name, outcome: answer.ok ? 'ok' : answer.code });

  if (answer.ok) {
    const structured = projectResult(name, answer.result);
    const text = JSON.stringify(structured);
    if (new TextEncoder().encode(text).byteLength > MAX_RESULT_BYTES) {
      return reply.result(toolResult(modern, 'The result is too large to return.', undefined, true));
    }
    return reply.result(toolResult(modern, text, structured));
  }
  switch (answer.code) {
    case 'feature_off':
      return reply.error(503, INTERNAL_ERROR, OFF_MESSAGE);
    case 'rate_limited':
    case 'over_budget':
      return reply.result(toolResult(modern, retryText(answer.retry_after_seconds), undefined, true));
    case 'not_found':
      return reply.result(toolResult(
        modern,
        'No published, source-backed target has that slug. Use search_catalog to find one.',
        undefined,
        true,
      ));
    case 'invalid_arguments':
      return reply.result(toolResult(modern, 'The arguments were not accepted.', undefined, true));
    default:
      // Never the reason: it could describe the database.
      return reply.result(toolResult(
        modern,
        'The catalog is temporarily unavailable. Try again later.',
        undefined,
        true,
      ));
  }
}

export async function handleRequest(req: Request, deps: Deps): Promise<Response> {
  // Browsers: only listed origins. Anything else has no Origin header.
  const origin = req.headers.get('origin');
  const cors: Record<string, string> = {};
  if (origin !== null) {
    if (!deps.allowedOrigins.includes(origin)) {
      return new Reply(null, {}).error(403, INVALID_REQUEST, 'Origin not allowed');
    }
    cors['Access-Control-Allow-Origin'] = origin;
    cors['Vary'] = 'Origin';
    if (req.method === 'OPTIONS') {
      return respond(204, null, {
        ...cors,
        'Access-Control-Allow-Methods': 'POST',
        'Access-Control-Allow-Headers':
          'content-type, accept, mcp-protocol-version, mcp-method, mcp-name',
        'Access-Control-Max-Age': '600',
      });
    }
  }
  if (req.method !== 'POST') {
    // No server-to-client stream and no sessions: GET and DELETE have no use.
    return respond(405, null, { ...cors, Allow: 'POST' });
  }

  const raw = await readBody(req);
  if (raw === null) return new Reply(null, cors).error(413, INVALID_REQUEST, 'Request too large');
  let message: unknown;
  try {
    message = JSON.parse(raw);
  } catch {
    return new Reply(null, cors).error(400, PARSE_ERROR, 'Parse error');
  }
  if (
    !isObject(message) || message.jsonrpc !== '2.0' || typeof message.method !== 'string' ||
    !['string', 'number', 'undefined'].includes(typeof message.id)
  ) {
    return new Reply(null, cors).error(400, INVALID_REQUEST, 'Expected one JSON-RPC request');
  }
  const method = message.method;
  const isNotification = message.id === undefined;
  const reply = new Reply((message.id as Id | undefined) ?? null, cors);
  const params = isObject(message.params) ? message.params : {};

  // The switch decides before anything about the service is revealed.
  let enabled = false;
  try {
    enabled = await deps.backend.featureEnabled();
  } catch {
    enabled = false;
  }
  if (!enabled) {
    deps.log?.({ outcome: 'feature_off' });
    return isNotification ? reply.empty(503) : reply.error(503, INTERNAL_ERROR, OFF_MESSAGE);
  }

  const headerVersion = headerValue(req.headers.get('mcp-protocol-version'));
  if (headerVersion !== null && !SUPPORTED_VERSIONS.includes(headerVersion)) {
    return reply.error(400, UNSUPPORTED_VERSION, 'Unsupported protocol version', {
      supported: SUPPORTED_VERSIONS,
      requested: headerVersion.slice(0, 32),
    });
  }
  const meta = isObject(params._meta) ? params._meta : undefined;
  const metaVersion = meta?.[META_VERSION];
  const modern = method !== 'initialize' &&
    (headerVersion === MODERN_VERSION || (metaVersion !== undefined && headerVersion === null));

  if (isNotification) return reply.empty(202);

  if (modern) {
    if (headerVersion === null) {
      return reply.error(400, HEADER_MISMATCH, 'Header mismatch: MCP-Protocol-Version header is required');
    }
    if (metaVersion === undefined || !isObject(meta?.[META_CLIENT_CAPABILITIES])) {
      return reply.error(400, INVALID_PARAMS, 'Missing required _meta fields');
    }
    if (metaVersion !== headerVersion) {
      return reply.error(400, HEADER_MISMATCH, 'Header mismatch: MCP-Protocol-Version does not match _meta');
    }
    if (headerValue(req.headers.get('mcp-method')) !== method) {
      return reply.error(400, HEADER_MISMATCH, 'Header mismatch: Mcp-Method does not match the request method');
    }
    switch (method) {
      case 'server/discover':
        return reply.result({
          resultType: 'complete',
          supportedVersions: SUPPORTED_VERSIONS,
          capabilities: { tools: {} },
          _meta: {
            [META_SERVER_INFO]: { name: SERVER_NAME, title: SERVER_TITLE, version: SERVER_VERSION },
          },
          instructions: INSTRUCTIONS,
          ttlMs: 300_000,
          cacheScope: 'public',
        });
      case 'tools/list':
        return reply.result({ resultType: 'complete', tools: TOOLS, ttlMs: 300_000, cacheScope: 'public' });
      case 'tools/call':
        if (headerValue(req.headers.get('mcp-name')) !== params.name) {
          return reply.error(400, HEADER_MISMATCH, 'Header mismatch: Mcp-Name does not match the tool name');
        }
        return await callTool(params, true, req, deps, reply);
      default:
        return reply.error(404, METHOD_NOT_FOUND, 'Method not found');
    }
  }

  switch (method) {
    case 'initialize': {
      const requested = params.protocolVersion;
      const version = typeof requested === 'string' && LEGACY_VERSIONS.includes(requested)
        ? requested
        : LEGACY_VERSIONS[0];
      return reply.result({
        protocolVersion: version,
        capabilities: { tools: {} },
        serverInfo: { name: SERVER_NAME, title: SERVER_TITLE, version: SERVER_VERSION },
        instructions: INSTRUCTIONS,
      });
    }
    case 'ping':
      return reply.result({});
    case 'tools/list':
      return reply.result({ tools: TOOLS });
    case 'tools/call':
      return await callTool(params, false, req, deps, reply);
    default:
      return reply.error(200, METHOD_NOT_FOUND, 'Method not found');
  }
}
