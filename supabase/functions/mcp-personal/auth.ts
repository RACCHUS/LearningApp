// Verifies an access token issued by this project's Supabase Auth, using the
// project's published signing keys (JWKS). Nothing here calls the database.
//
// A token is accepted only when all of these hold:
//   * signed with ES256 or RS256 by a key the project currently publishes
//     (never "none", never the shared-secret HS256);
//   * issued by this project (`iss`) for its API (`aud` "authenticated");
//   * not expired;
//   * for a signed-in person (`sub`, role "authenticated");
//   * issued to an OAuth client the person approved (`client_id`), with a
//     session (`session_id`). An ordinary app session has no `client_id`.
// The database front door checks the rest on every call: that the session
// still exists, that the approval has not been revoked, and that the account
// is not a guest.

export interface VerifiedToken {
  subject: string;
  clientId: string;
  sessionId: string;
  expiresAt: number;
}

export type VerifyResult =
  | { ok: true; token: VerifiedToken }
  /** `keys_unavailable` is this server's problem; everything else is the token's. */
  | { ok: false; reason: string };

export interface Verifier {
  verify(token: string): Promise<VerifyResult>;
}

export interface VerifierOptions {
  /** `https://<project-ref>.supabase.co/auth/v1` */
  issuer: string;
  /** Defaults to `<issuer>/.well-known/jwks.json`. */
  jwksUrl?: string;
  fetchImpl?: typeof fetch;
  /** Milliseconds since the epoch. */
  now?: () => number;
}

export const AUDIENCE = 'authenticated';
export const MAX_TOKEN_CHARS = 4096;
const KEYS_FRESH_MS = 10 * 60_000;
const REFETCH_GAP_MS = 60_000;
const KEYS_TIMEOUT_MS = 5_000;
const CLOCK_SKEW_SECONDS = 60;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

type Json = Record<string, unknown>;

interface Algorithm_ {
  kty: string;
  import: EcKeyImportParams | RsaHashedImportParams;
  verify: EcdsaParams | Algorithm;
}

const ALGORITHMS: Record<string, Algorithm_> = {
  ES256: {
    kty: 'EC',
    import: { name: 'ECDSA', namedCurve: 'P-256' },
    verify: { name: 'ECDSA', hash: 'SHA-256' },
  },
  RS256: {
    kty: 'RSA',
    import: { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    verify: { name: 'RSASSA-PKCS1-v1_5' },
  },
};

function isObject(value: unknown): value is Json {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function fromBase64Url(part: string): Uint8Array | null {
  if (!/^[A-Za-z0-9_-]+$/.test(part)) return null;
  try {
    const padded = part.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - (part.length % 4)) % 4);
    return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0));
  } catch {
    return null;
  }
}

function parseJson(bytes: Uint8Array | null): Json | null {
  if (bytes === null) return null;
  try {
    const value: unknown = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(bytes));
    return isObject(value) ? value : null;
  } catch {
    return null;
  }
}

export function createVerifier(options: VerifierOptions): Verifier {
  const fetchImpl = options.fetchImpl ?? fetch;
  const now = options.now ?? Date.now;
  const issuer = options.issuer.replace(/\/+$/, '');
  const jwksUrl = options.jwksUrl ?? `${issuer}/.well-known/jwks.json`;
  let keys = new Map<string, CryptoKey>();
  let fetchedAt: number | undefined;
  let attemptedAt: number | undefined;

  /** Loads the published keys. Returns false when they cannot be read. */
  async function loadKeys(): Promise<boolean> {
    try {
      const response = await fetchImpl(jwksUrl, {
        headers: { Accept: 'application/json' },
        signal: AbortSignal.timeout(KEYS_TIMEOUT_MS),
      });
      if (!response.ok) {
        await response.body?.cancel();
        return false;
      }
      const body: unknown = await response.json();
      const listed = isObject(body) && Array.isArray(body.keys) ? body.keys : null;
      if (listed === null) return false;
      const loaded = new Map<string, CryptoKey>();
      for (const jwk of listed.slice(0, 20)) {
        if (!isObject(jwk) || typeof jwk.kid !== 'string' || typeof jwk.alg !== 'string') continue;
        const algorithm = ALGORITHMS[jwk.alg];
        if (!algorithm || jwk.kty !== algorithm.kty || (jwk.use !== undefined && jwk.use !== 'sig')) continue;
        // Public members only, whatever else the document carries.
        const publicJwk = jwk.kty === 'EC'
          ? { kty: 'EC', crv: jwk.crv, x: jwk.x, y: jwk.y }
          : { kty: 'RSA', n: jwk.n, e: jwk.e };
        try {
          loaded.set(
            `${jwk.alg}:${jwk.kid}`,
            await crypto.subtle.importKey('jwk', publicJwk as JsonWebKey, algorithm.import, false, ['verify']),
          );
        } catch {
          // An unusable key is skipped; a token signed with it will not verify.
        }
      }
      keys = loaded;
      fetchedAt = now();
      return true;
    } catch {
      return false;
    }
  }

  function fresh(): boolean {
    return fetchedAt !== undefined && now() - fetchedAt < KEYS_FRESH_MS;
  }

  async function keyFor(alg: string, kid: string): Promise<CryptoKey | null | 'unavailable'> {
    const id = `${alg}:${kid}`;
    if (fresh() && keys.has(id)) return keys.get(id)!;
    // Unknown key id, or the list is old: read it again, but not more than
    // once a minute, so made-up key ids cannot make this server hammer Auth.
    if (attemptedAt === undefined || now() - attemptedAt >= REFETCH_GAP_MS) {
      attemptedAt = now();
      await loadKeys();
    }
    // Keys that could not be refreshed are not trusted.
    if (!fresh()) return 'unavailable';
    return keys.get(id) ?? null;
  }

  return {
    async verify(token: string): Promise<VerifyResult> {
      const refuse = (reason: string): VerifyResult => ({ ok: false, reason });
      if (token.length === 0 || token.length > MAX_TOKEN_CHARS) return refuse('malformed');
      const parts = token.split('.');
      if (parts.length !== 3) return refuse('malformed');
      const header = parseJson(fromBase64Url(parts[0]));
      const claims = parseJson(fromBase64Url(parts[1]));
      const signature = fromBase64Url(parts[2]);
      if (header === null || claims === null || signature === null) return refuse('malformed');

      const alg = header.alg;
      if (typeof alg !== 'string' || !Object.hasOwn(ALGORITHMS, alg)) return refuse('algorithm');
      if (typeof header.kid !== 'string' || header.kid.length > 200) return refuse('key');

      const key = await keyFor(alg, header.kid);
      if (key === 'unavailable') return refuse('keys_unavailable');
      if (key === null) return refuse('key');
      let valid = false;
      try {
        valid = await crypto.subtle.verify(
          ALGORITHMS[alg].verify,
          key,
          signature as BufferSource,
          new TextEncoder().encode(`${parts[0]}.${parts[1]}`) as BufferSource,
        );
      } catch {
        valid = false;
      }
      if (!valid) return refuse('signature');

      const seconds = Math.floor(now() / 1000);
      if (claims.iss !== issuer) return refuse('issuer');
      const audience = Array.isArray(claims.aud) ? claims.aud : [claims.aud];
      if (!audience.includes(AUDIENCE)) return refuse('audience');
      if (typeof claims.exp !== 'number' || claims.exp <= seconds) return refuse('expired');
      if (typeof claims.nbf === 'number' && claims.nbf > seconds + CLOCK_SKEW_SECONDS) return refuse('not_yet_valid');
      if (typeof claims.iat === 'number' && claims.iat > seconds + CLOCK_SKEW_SECONDS) return refuse('not_yet_valid');
      if (claims.role !== 'authenticated') return refuse('role');
      if (typeof claims.sub !== 'string' || !UUID.test(claims.sub)) return refuse('subject');
      if (typeof claims.session_id !== 'string' || !UUID.test(claims.session_id)) return refuse('session');
      const clientId = claims.client_id;
      if (typeof clientId !== 'string' || clientId.length === 0 || clientId.length > 200) {
        return refuse('not_oauth_client');
      }
      return {
        ok: true,
        token: { subject: claims.sub, clientId, sessionId: claims.session_id, expiresAt: claims.exp },
      };
    },
  };
}
