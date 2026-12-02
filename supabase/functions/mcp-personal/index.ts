// mcp-personal: the signed-in read-only MCP pilot (marketing plan MKT-205).
//
// Lets an outside AI assistant that a learner has approved read three small
// summaries of that learner's own study. No model inference, no questions or
// answers, no other person's data, no writes. Switches `ai.external_mcp`,
// `mcp.remote` and `mcp.personal_read` (all OFF by default): while any one is
// OFF every request is refused, here and again in the database.
//
// Sign-in is Supabase Auth's OAuth 2.1 server. This function is only the
// resource server: it tells a host where to sign in (401 plus the
// protected-resource document), verifies the access token against the
// project's published signing keys, and calls the database as that person.
//
// Uses only SUPABASE_URL and SUPABASE_ANON_KEY, both provided by the
// platform. It never reads the privileged key and needs no secret.
// Optional: MCP_PERSONAL_PUBLIC_URL, this endpoint's public address when it
// is not `<SUPABASE_URL>/functions/v1/mcp-personal`; MCP_ALLOWED_ORIGINS, a
// comma-separated list of browser origins allowed to call (default none; AI
// hosts do not send an Origin header).
//
// Deployed with verify_jwt = false (supabase/config.toml): the platform's own
// check would answer 401 without the challenge a host needs. The token is
// verified here instead, before anything else happens.
import { createVerifier } from './auth.ts';
import { createBackend } from './backend.ts';
import { handleRequest } from './protocol.ts';

const supabaseUrl = Deno.env.get('SUPABASE_URL')!.replace(/\/+$/, '');
const authorizationServer = `${supabaseUrl}/auth/v1`;
const resourceUrl = (Deno.env.get('MCP_PERSONAL_PUBLIC_URL') ?? `${supabaseUrl}/functions/v1/mcp-personal`)
  .replace(/\/+$/, '');

const backend = createBackend({ supabaseUrl, anonKey: Deno.env.get('SUPABASE_ANON_KEY')! });
const verifier = createVerifier({ issuer: authorizationServer });
const allowedOrigins = (Deno.env.get('MCP_ALLOWED_ORIGINS') ?? '')
  .split(',').map((origin) => origin.trim()).filter(Boolean);

Deno.serve(async (req) => {
  try {
    return await handleRequest(req, {
      backend,
      verifier,
      resourceUrl,
      authorizationServer,
      allowedOrigins,
      // Counts only: no token, person, arguments or results.
      log: (entry) => console.log('mcp-personal', entry),
    });
  } catch {
    return Response.json(
      { jsonrpc: '2.0', id: null, error: { code: -32603, message: 'Internal error' } },
      { status: 500 },
    );
  }
});
