// MCP over HTTP for the signed-in read-only pilot. No network or environment
// access here: the token verifier and the backend are passed in, so every
// path is unit-testable.
//
// Order of checks, each before anything later is touched:
//   1. Browser origin (allowlist).
//   2. The OAuth protected-resource document (public, static).
//   3. The access token. Missing, malformed, expired or not acceptable: 401
//      with a WWW-Authenticate challenge. No database call has happened.
//   4. The request body (bounded).
//   5. The three switches. Any OFF: 503 for every method.
//   6. The protocol, then the tool, through the database front door, which
//      checks the switches, the session and the approval again.
//
// Protocol eras are the same as the public pilot: 2026-07-28 (stateless) and
// the 2025 `initialize` handshake revisions, on one URL. A request is always
// a single JSON object; batches are refused. This file is deliberately
// separate from mcp-public/protocol.ts so a change to the public endpoint
// cannot alter what the signed-in one accepts.
import type { Verifier } from './auth.ts';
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
export const METADATA_SUFFIX = '/.well-known/oauth-protected-resource';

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

/** What the database front door answers (public.mcp_personal_call). */
export type BackendResult =
  | { ok: true; result: unknown }
  | { ok: false; code: string; retry_after_seconds?: number };

export interface Backend {
  /** Whether all three switches are on. Cheap; may be briefly cached. */
  featureEnabled(): Promise<boolean>;
  /**
   * Gated, rate-limited, metered call made as the person the token belongs
   * to. There is no user argument: the database reads the user from the token.
   */
  callTool(accessToken: string, tool: string, args: Record<string, unknown>): Promise<BackendResult>;
}

export interface Deps {
  backend: Backend;
  verifier: Verifier;
  /** This endpoint's public URL, without a trailing slash. */
  resourceUrl: string;
  /** The OAuth authorization server: `https://<project-ref>.supabase.co/auth/v1`. */
  authorizationServer: string;
  /** Browser origins allowed to call. Requests without an Origin are not browsers. */
  allowedOrigins: readonly string[];
  /** Counts only: never the token, the person, the arguments or the result. */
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

/** The document an AI host reads to learn where to send the person to sign in. */
export function protectedResourceMetadata(deps: Deps): Json {
  return {
    resource: deps.resourceUrl,
    authorization_servers: [deps.authorizationServer],
    bearer_methods_supported: ['header'],
    resource_name: SERVER_TITLE,
  };
}

/**
 * 401 with the challenge a host needs to start, or restart, sign-in. The body
 * is empty: the specification defines none, and the reason is not the
 * caller's business beyond "invalid_token".
 */
function unauthorized(deps: Deps, cors: Record<string, string>, invalid: boolean): Response {
  const challenge = `Bearer resource_metadata="${deps.resourceUrl}${METADATA_SUFFIX}"` +
    (invalid ? ', error="invalid_token"' : '');
  return respond(401, null, { ...cors, 'WWW-Authenticate': challenge, 'Cache-Control': 'no-store' });
}

/** `Authorization: Bearer <token>` only. A token anywhere else is ignored. */
function bearerToken(req: Request): string | null | 'malformed' {
  const header = req.headers.get('authorization');
  if (header === null) return null;
  const match = header.match(/^Bearer +([A-Za-z0-9._~+/-]+=*)$/i);
  return match ? match[1] : 'malformed';
}

async function callTool(params: Json, modern: boolean, token: string, deps: Deps, cors: Record<string, string>, reply: Reply) {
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
    answer = await deps.backend.callTool(token, name, args);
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
    // The token verified, but the database no longer accepts it: the session
    // ended, the approval was revoked, or it was never an OAuth client's
    // token. The host should send the person to sign in again.
    case 'not_signed_in':
    case 'oauth_client_required':
    case 'session_ended':
    case 'access_revoked':
      return unauthorized(deps, cors, true);
    case 'guest_not_supported':
      return reply.result(toolResult(
        modern,
        'This connection needs a LearningApp account with a sign-in. Guest sessions are not supported.',
        undefined,
        true,
      ));
    case 'rate_limited':
    case 'over_budget':
      return reply.result(toolResult(modern, retryText(answer.retry_after_seconds), undefined, true));
    case 'invalid_arguments':
      return reply.result(toolResult(modern, 'The arguments were not accepted.', undefined, true));
    default:
      // Never the reason: it could describe the database.
      return reply.result(toolResult(
        modern,
        'Your study data is temporarily unavailable. Try again later.',
        undefined,
        true,
      ));
  }
}

export async function handleRequest(req: Request, deps: Deps): Promise<Response> {
  // 1. Browsers: only listed origins. Anything else has no Origin header.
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
        'Access-Control-Allow-Methods': 'GET, POST',
        'Access-Control-Allow-Headers':
          'authorization, content-type, accept, mcp-protocol-version, mcp-method, mcp-name',
        'Access-Control-Expose-Headers': 'WWW-Authenticate',
        'Access-Control-Max-Age': '600',
      });
    }
  }

  // 2. Where to sign in. Public and the same for everyone; no token needed.
  let path = '';
  try {
    path = new URL(req.url).pathname;
  } catch {
    path = '';
  }
  if (path.endsWith(METADATA_SUFFIX)) {
    if (req.method !== 'GET') return respond(405, null, { ...cors, Allow: 'GET' });
    return respond(200, protectedResourceMetadata(deps), {
      ...cors,
      'Cache-Control': 'public, max-age=300',
    });
  }
  if (req.method !== 'POST') {
    // No server-to-client stream and no sessions: GET and DELETE have no use.
    return respond(405, null, { ...cors, Allow: 'POST' });
  }

  // 3. The token, before the body is read and before any database call.
  const presented = bearerToken(req);
  if (presented === null) {
    deps.log?.({ outcome: 'no_token' });
    return unauthorized(deps, cors, false);
  }
  if (presented === 'malformed') {
    deps.log?.({ outcome: 'invalid_token' });
    return unauthorized(deps, cors, true);
  }
  let verified;
  try {
    verified = await deps.verifier.verify(presented);
  } catch {
    verified = { ok: false as const, reason: 'keys_unavailable' };
  }
  if (!verified.ok) {
    if (verified.reason === 'keys_unavailable') {
      // This server could not read the signing keys: not the caller's fault.
      deps.log?.({ outcome: 'keys_unavailable' });
      return new Reply(null, cors).error(503, INTERNAL_ERROR, 'Sign-in cannot be checked right now. Try again later.');
    }
    deps.log?.({ outcome: 'invalid_token', reason: verified.reason });
    return unauthorized(deps, cors, true);
  }

  // 4. The body.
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

  // 5. The switches decide before anything about the service is revealed.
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

  // 6. The protocol.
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
          // Served only to a signed-in caller, so never shared between callers.
          cacheScope: 'private',
        });
      case 'tools/list':
        return reply.result({ resultType: 'complete', tools: TOOLS, ttlMs: 300_000, cacheScope: 'private' });
      case 'tools/call':
        if (headerValue(req.headers.get('mcp-name')) !== params.name) {
          return reply.error(400, HEADER_MISMATCH, 'Header mismatch: Mcp-Name does not match the tool name');
        }
        return await callTool(params, true, presented, deps, cors, reply);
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
      return await callTool(params, false, presented, deps, cors, reply);
    default:
      return reply.error(200, METHOD_NOT_FOUND, 'Method not found');
  }
}
