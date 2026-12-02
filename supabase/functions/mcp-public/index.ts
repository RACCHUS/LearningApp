// mcp-public: the public read-only MCP pilot (marketing plan MKT-105).
//
// Serves published, source-backed catalog metadata to an external AI
// assistant. No model inference, no learner data, no questions or answers,
// no writes. Feature switch `mcp.remote` (OFF by default): while it is OFF
// every request is refused, here and again in the database.
//
// Uses only SUPABASE_URL and SUPABASE_ANON_KEY, both provided by the
// platform. It never reads the privileged key and needs no secret.
// Optional: MCP_ALLOWED_ORIGINS, a comma-separated list of browser origins
// allowed to call (default none; AI hosts do not send an Origin header).
//
// Deployed with verify_jwt = false (supabase/config.toml): AI hosts cannot
// attach a Supabase key, and nothing here depends on who is calling.
import { createBackend } from './backend.ts';
import { handleRequest } from './protocol.ts';

const backend = createBackend({
  supabaseUrl: Deno.env.get('SUPABASE_URL')!,
  anonKey: Deno.env.get('SUPABASE_ANON_KEY')!,
});
const allowedOrigins = (Deno.env.get('MCP_ALLOWED_ORIGINS') ?? '')
  .split(',').map((origin) => origin.trim()).filter(Boolean);

Deno.serve(async (req) => {
  try {
    return await handleRequest(req, {
      backend,
      allowedOrigins,
      // Counts only: no address, arguments or results.
      log: (entry) => console.log('mcp-public', entry),
    });
  } catch {
    return Response.json(
      { jsonrpc: '2.0', id: null, error: { code: -32603, message: 'Internal error' } },
      { status: 500 },
    );
  }
});
