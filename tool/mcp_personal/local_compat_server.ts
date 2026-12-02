// Local stand-in for the `mcp-personal` Edge Function, for trying a real AI
// host on this machine (docs/implementation/MKT_205_SIGNED_IN_MCP_PILOT.md).
// It serves the same request handler as the deployed function.
//
//   deno run --allow-net=127.0.0.1 --allow-env tool/mcp_personal/local_compat_server.ts
//
// There is no sign-in page here: Supabase Auth's OAuth server is not part of
// this stand-in. It shows what a host does with the 401 challenge, and lets a
// host connect with a test token passed as a header.
//
// Default: a signing key made at start-up, one synthetic learner and built-in
// synthetic answers. The start-up output prints a test token for that key; it
// is worthless anywhere else.
//
// With MCP_LOCAL_SUPABASE_URL, MCP_LOCAL_ANON_KEY and MCP_LOCAL_JWKS (a JWKS
// document as text) it verifies tokens against those keys and calls a LOCAL
// database instead. It refuses any address that is not this machine, so it
// cannot be pointed at production, and it listens on 127.0.0.1 only.
import { createVerifier } from '../../supabase/functions/mcp-personal/auth.ts';
import { createBackend } from '../../supabase/functions/mcp-personal/backend.ts';
import {
  type Backend,
  type BackendResult,
  handleRequest,
} from '../../supabase/functions/mcp-personal/protocol.ts';

const PORT = Number(Deno.env.get('MCP_LOCAL_PORT') ?? '8788');
const RESOURCE = `http://127.0.0.1:${PORT}`;
// Not a real authorization server: nothing answers at this address.
const ISSUER = Deno.env.get('MCP_LOCAL_ISSUER') ?? `http://127.0.0.1:${PORT}/auth/v1`;

function base64Url(bytes: Uint8Array | string): string {
  const data = typeof bytes === 'string' ? new TextEncoder().encode(bytes) : bytes;
  return btoa(String.fromCharCode(...data)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

/** Synthetic data only. Not anyone's study. */
function fixtureBackend(): Backend {
  const answer = (tool: string): BackendResult => {
    if (tool === 'list_my_goals') {
      return {
        ok: true,
        result: {
          goals: [{
            name: 'Example goal (synthetic fixture)',
            kind: 'target',
            archived: false,
            started_on: '2026-11-01',
            last_active_on: '2026-12-01',
            catalog_slug: 'example-certificate',
            catalog_title: 'Example Certificate (synthetic fixture)',
            catalog_version: '2026-R1',
          }],
          more_available: false,
        },
      };
    }
    if (tool === 'get_my_progress_summary') {
      return {
        ok: true,
        result: {
          active_goals: 1,
          activity: { active_days_last_7: 3, active_days_last_30: 9, active_minutes_last_7: 42, active_minutes_last_30: 130, lessons_completed: 5, last_active_on: '2026-12-01' },
          concepts: { tracked: 12, needs_reinforcement: 2, developing: 5, well_retained: 3, well_established: 2, unassessed: 0 },
          reviews: { scheduled: 30, due_now: 4, completed_reviews: 77 },
        },
      };
    }
    return {
      ok: true,
      result: {
        due_now: 4,
        upcoming: 6,
        within_days: 7,
        by_kind: [{ kind: 'flashcard', due_now: 3, upcoming: 4 }, { kind: 'term', due_now: 1, upcoming: 2 }],
        oldest_due_on: '2026-11-29',
        next_due_on: '2026-12-03',
      },
    };
  };
  return {
    featureEnabled: () => Promise.resolve(Deno.env.get('MCP_LOCAL_SWITCH') !== 'off'),
    callTool: (_token, tool) => Promise.resolve(answer(tool)),
  };
}

function localBackend(url: string, anonKey: string): Backend {
  const host = new URL(url).hostname;
  if (!['127.0.0.1', 'localhost', '[::1]'].includes(host)) {
    throw new Error('MCP_LOCAL_SUPABASE_URL must be a local address.');
  }
  // A bare PostgREST (no API gateway in front) serves /rpc at the root.
  const direct = Deno.env.get('MCP_LOCAL_REST_DIRECT') === '1';
  const fetchImpl = ((input: string, init?: RequestInit) =>
    fetch(direct ? input.replace('/rest/v1/', '/') : input, init)) as unknown as typeof fetch;
  return createBackend({ supabaseUrl: url, anonKey, fetchImpl });
}

const url = Deno.env.get('MCP_LOCAL_SUPABASE_URL');
const anonKey = Deno.env.get('MCP_LOCAL_ANON_KEY');
const suppliedJwks = Deno.env.get('MCP_LOCAL_JWKS');
const useDatabase = Boolean(url && anonKey && suppliedJwks);

let jwks = suppliedJwks ?? '';
if (!useDatabase) {
  const pair = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
  const jwk = await crypto.subtle.exportKey('jwk', pair.publicKey);
  jwks = JSON.stringify({ keys: [{ ...jwk, kid: 'local-1', alg: 'ES256', use: 'sig' }] });
  const head = base64Url(JSON.stringify({ alg: 'ES256', typ: 'JWT', kid: 'local-1' }));
  const body = base64Url(JSON.stringify({
    iss: ISSUER,
    aud: 'authenticated',
    role: 'authenticated',
    sub: '00000000-0000-4000-8000-000000000001',
    session_id: '00000000-0000-4000-8000-000000000002',
    client_id: '00000000-0000-4000-8000-000000000003',
    exp: Math.floor(Date.now() / 1000) + 3600,
  }));
  const signature = await crypto.subtle.sign(
    { name: 'ECDSA', hash: 'SHA-256' },
    pair.privateKey,
    new TextEncoder().encode(`${head}.${body}`),
  );
  console.log(`Test token for this run only (synthetic learner, one hour):\n${head}.${body}.${base64Url(new Uint8Array(signature))}`);
}

const backend = useDatabase ? localBackend(url!, anonKey!) : fixtureBackend();
const verifier = createVerifier({
  issuer: ISSUER,
  // The keys are held here; nothing is fetched over the network.
  fetchImpl: (() => Promise.resolve(new Response(jwks))) as unknown as typeof fetch,
});
console.log(`mcp-personal (local, ${useDatabase ? 'local database' : 'synthetic fixtures'}) on ${RESOURCE}/`);

Deno.serve({ hostname: '127.0.0.1', port: PORT }, async (req) => {
  let method = '-';
  try {
    method = String((await req.clone().json())?.method ?? '-');
  } catch { /* not JSON */ }
  const response = await handleRequest(req, {
    backend,
    verifier,
    resourceUrl: RESOURCE,
    authorizationServer: ISSUER,
    allowedOrigins: [],
  });
  // What the host sent, for the compatibility record. No bodies, no tokens.
  console.log(JSON.stringify({
    http: req.method,
    path: new URL(req.url).pathname,
    method,
    version: req.headers.get('mcp-protocol-version') ?? 'none',
    token: req.headers.has('authorization'),
    agent: (req.headers.get('user-agent') ?? '').slice(0, 60),
    status: response.status,
  }));
  return response;
});
