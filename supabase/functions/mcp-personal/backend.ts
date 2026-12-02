// The database side of the signed-in endpoint. Two calls exist:
//   * the public feature snapshot, read with the anonymous key: are
//     `ai.external_mcp`, `mcp.remote` and `mcp.personal_read` all on?
//   * the gated front door public.mcp_personal_call, called with the
//     anonymous key as the API key and the person's own access token as the
//     bearer, so the database sees that person and nobody else. The front
//     door checks the switches, the session and the approval again.
// There is no privileged key here and no way to name another user.
import type { Backend, BackendResult } from './protocol.ts';

export const FEATURE_KEYS = ['ai.external_mcp', 'mcp.remote', 'mcp.personal_read'] as const;
const FEATURE_CACHE_MS = 30_000;
const TIMEOUT_MS = 8_000;

export interface BackendOptions {
  supabaseUrl: string;
  anonKey: string;
  fetchImpl?: typeof fetch;
  now?: () => number;
}

export function createBackend(options: BackendOptions): Backend {
  const fetchImpl = options.fetchImpl ?? fetch;
  const now = options.now ?? Date.now;
  const base = options.supabaseUrl.replace(/\/+$/, '');
  let cached: { enabled: boolean; at: number } | undefined;

  function rpc(name: string, bearer: string, body: unknown): Promise<Response> {
    return fetchImpl(`${base}/rest/v1/rpc/${name}`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        apikey: options.anonKey,
        Authorization: `Bearer ${bearer}`,
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
  }

  function fresh(): boolean {
    return cached !== undefined && now() - cached.at < FEATURE_CACHE_MS;
  }

  return {
    async featureEnabled(): Promise<boolean> {
      if (fresh()) return cached!.enabled;
      let enabled = false;
      try {
        const response = await rpc('get_site_feature_snapshot', options.anonKey, {});
        if (response.ok) {
          const snapshot = await response.json() as Record<string, { enabled?: unknown }> | null;
          enabled = FEATURE_KEYS.every((key) => snapshot?.[key]?.enabled === true);
        } else {
          await response.body?.cancel();
        }
      } catch {
        enabled = false; // Unknown means off.
      }
      cached = { enabled, at: now() };
      return enabled;
    },

    async callTool(accessToken, tool, args): Promise<BackendResult> {
      // Known to be off: refuse without touching the database.
      if (fresh() && !cached!.enabled) return { ok: false, code: 'feature_off' };
      const response = await rpc('mcp_personal_call', accessToken, { p_tool: tool, p_arguments: args });
      if (response.status === 401 || response.status === 403) {
        // The API refused the token itself (for example it expired a moment ago).
        await response.body?.cancel();
        return { ok: false, code: 'not_signed_in' };
      }
      if (!response.ok) {
        await response.body?.cancel();
        // The status is enough to diagnose; the body may describe the database.
        throw new Error(`rpc mcp_personal_call status ${response.status}`);
      }
      const answer = await response.json() as Record<string, unknown> | null;
      if (answer?.ok === true) return { ok: true, result: answer.result };
      const code = typeof answer?.code === 'string' ? answer.code : 'internal_error';
      // The database is the authority: off there is off here at once.
      if (code === 'feature_off') cached = { enabled: false, at: now() };
      const retry = answer?.retry_after_seconds;
      return typeof retry === 'number'
        ? { ok: false, code, retry_after_seconds: retry }
        : { ok: false, code };
    },
  };
}
