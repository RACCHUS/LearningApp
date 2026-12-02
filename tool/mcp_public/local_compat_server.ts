// Local stand-in for the `mcp-public` Edge Function, for connecting a real AI
// host on this machine (docs/implementation/MKT_105_PUBLIC_MCP_PILOT.md).
// It serves the same request handler as the deployed function.
//
//   deno run --allow-net=127.0.0.1 --allow-env tool/mcp_public/local_compat_server.ts
//
// Default: built-in synthetic fixtures, no database. With MCP_LOCAL_SUPABASE_URL
// and MCP_LOCAL_ANON_KEY set it calls a LOCAL Supabase stack instead (the
// migration must be applied there and `mcp.remote` switched on there).
// It refuses any address that is not this machine, so it cannot be pointed at
// production, and it listens on 127.0.0.1 only.
import { createBackend } from '../../supabase/functions/mcp-public/backend.ts';
import {
  type Backend,
  type BackendResult,
  handleRequest,
} from '../../supabase/functions/mcp-public/protocol.ts';

const PORT = Number(Deno.env.get('MCP_LOCAL_PORT') ?? '8787');

/** Synthetic data only. Not a copy of the catalog. */
function fixtureBackend(): Backend {
  const target = {
    slug: 'example-certificate',
    title: 'Example Certificate (synthetic fixture)',
    category: 'certification',
    issuer: 'Example Board',
    version: '2026-R1',
  };
  const answer = (tool: string, args: Record<string, unknown>): BackendResult => {
    if (tool === 'search_catalog') {
      return { ok: true, result: { targets: [{ ...target, summary: 'Synthetic fixture.' }], more_available: false } };
    }
    if (args.target_slug !== target.slug) return { ok: false, code: 'not_found' };
    if (tool === 'get_target_outline') {
      return {
        ok: true,
        result: {
          target,
          outline: [
            { n: 1, depth: 1, type: 'domain', code: 'D1', title: 'Example domain', weight: 0.5, citation: 'Example guide, section 1' },
            { n: 2, parent: 1, depth: 2, type: 'objective', code: 'O1', title: 'Example objective' },
          ],
          total_entries: 2,
          truncated: false,
        },
      };
    }
    return {
      ok: true,
      result: {
        target,
        sources: [{
          publisher: 'Example Board',
          title: 'Example guide',
          version: '2026',
          url: 'https://example.invalid/guide',
          retrieved_on: '2026-12-01',
          relationship: 'official_blueprint',
          applies_to: 'target',
        }],
      },
    };
  };
  return {
    featureEnabled: () => Promise.resolve(Deno.env.get('MCP_LOCAL_SWITCH') !== 'off'),
    callTool: (_caller, tool, args) => Promise.resolve(answer(tool, args)),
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
const backend = url && anonKey ? localBackend(url, anonKey) : fixtureBackend();
console.log(`mcp-public (local, ${url ? 'local database' : 'synthetic fixtures'}) on http://127.0.0.1:${PORT}/`);

Deno.serve({ hostname: '127.0.0.1', port: PORT }, async (req) => {
  let method = '-';
  try {
    method = String((await req.clone().json())?.method ?? '-');
  } catch { /* not JSON */ }
  const response = await handleRequest(req, { backend, allowedOrigins: [] });
  // What the host sent, for the compatibility record. No bodies.
  console.log(JSON.stringify({
    http: req.method,
    method,
    version: req.headers.get('mcp-protocol-version') ?? 'none',
    agent: (req.headers.get('user-agent') ?? '').slice(0, 60),
    status: response.status,
  }));
  return response;
});
