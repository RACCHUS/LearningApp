// The database side of the endpoint, reached with the anonymous key only.
// Two calls exist: the public feature snapshot (is `mcp.remote` on?) and the
// gated front door public.mcp_public_call, which checks the switch again,
// applies the limits, meters the call and reads published rows.
import type { Backend, BackendResult } from './protocol.ts';

export const FEATURE_KEY = 'mcp.remote';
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

  async function rpc(name: string, body: unknown): Promise<unknown> {
    const response = await fetchImpl(`${base}/rest/v1/rpc/${name}`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        apikey: options.anonKey,
        Authorization: `Bearer ${options.anonKey}`,
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    if (!response.ok) {
      await response.body?.cancel();
      // The status is enough to diagnose; the body may describe the database.
      throw new Error(`rpc ${name} status ${response.status}`);
    }
    return await response.json();
  }

  function fresh(): boolean {
    return cached !== undefined && now() - cached.at < FEATURE_CACHE_MS;
  }

  return {
    async featureEnabled(): Promise<boolean> {
      if (fresh()) return cached!.enabled;
      let enabled = false;
      try {
        const snapshot = await rpc('get_site_feature_snapshot', {}) as
          | Record<string, { enabled?: unknown }>
          | null;
        enabled = snapshot?.[FEATURE_KEY]?.enabled === true;
      } catch {
        enabled = false; // Unknown means off.
      }
      cached = { enabled, at: now() };
      return enabled;
    },

    async callTool(caller, tool, args): Promise<BackendResult> {
      // Known to be off: refuse without touching the database.
      if (fresh() && !cached!.enabled) return { ok: false, code: 'feature_off' };
      const answer = await rpc('mcp_public_call', {
        p_caller: caller,
        p_tool: tool,
        p_arguments: args,
      }) as Record<string, unknown> | null;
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
