// MKT-205: an access token Supabase Auth issued to an outside OAuth client
// carries a `client_id` claim. Such a token is confined to the signed-in MCP
// tools (docs/implementation/MKT_205_SIGNED_IN_MCP_PILOT.md). The database
// refuses it everywhere else, but a function that identifies a learner and then
// acts with the privileged key is out of the database's reach, so it has to
// refuse the token itself. outside_client_test.ts fails if one does not.
//
// The payload is read without checking the signature. That is enough to
// refuse: a token altered to drop the claim fails verification afterwards,
// and adding the claim only refuses the caller's own request.

function decodePayload(token: string): Record<string, unknown> | null {
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  try {
    const base64 = parts[1].replace(/-/g, '+').replace(/_/g, '/');
    const padded = base64 + '='.repeat((4 - (base64.length % 4)) % 4);
    const bytes = Uint8Array.from(atob(padded), (c) => c.charCodeAt(0));
    const payload = JSON.parse(new TextDecoder().decode(bytes));
    return payload !== null && typeof payload === 'object' && !Array.isArray(payload)
      ? payload as Record<string, unknown>
      : null;
  } catch {
    return null;
  }
}

/// True when the Authorization header carries a token issued to an outside
/// client. A missing, null or empty `client_id` is an ordinary session, the
/// same rule as api_guard.outside_client_token() in the database.
export function isOutsideClientToken(authorization: string | null | undefined): boolean {
  const match = /^Bearer\s+(\S+)\s*$/i.exec(authorization ?? '');
  if (!match) return false;
  const payload = decodePayload(match[1]);
  if (!payload || !('client_id' in payload)) return false;
  const clientId = payload.client_id;
  return clientId !== null && clientId !== '';
}
