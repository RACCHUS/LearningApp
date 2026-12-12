// Provider order for managed-ai-generate: Claude and Gemini behind one
// learner-facing "free AI". Pure apart from the injected RPC and provider
// calls, so the routing, refunds and spend records are unit-tested without
// network, database or secrets.
import type { ClaudeResult, ClaudeUsageEntry } from './claude.ts';
import type { GeminiResult } from './gemini.ts';

type RpcResult = { data: unknown; error: { code?: string } | null };
export type Rpc = (fn: string, args?: Record<string, unknown>) => Promise<RpcResult>;

export type ProviderDeps = {
  rpc: Rpc;
  userId: string;
  prompt: string;
  claudeKey?: string;
  geminiKey?: string;
  geminiModel: string;
  callClaude: (
    prompt: string,
    options: { model: string; effort: 'low' | 'medium' | 'high'; maxOutputTokens: number },
  ) => Promise<ClaudeResult>;
  callGemini: (prompt: string) => Promise<GeminiResult>;
};

export type ProviderSuccess = {
  ok: true;
  text: string;
  provider: 'claude' | 'gemini';
  // The exact model the reply came from.
  model: string;
};

export type ProviderFailure = {
  ok: false;
  status: number;
  code: string;
  resumesAt?: string | null;
  retryAfter?: number | null;
  // Give the learner's free-AI request back (public.ai_managed_refund).
  refund: boolean;
  // Stop here: do not ask the other provider (a refusal, or a global pause).
  final?: boolean;
};

export type ProviderOutcome = ProviderSuccess | ProviderFailure;

function fail(
  status: number,
  code: string,
  extra: Partial<Omit<ProviderFailure, 'ok' | 'status' | 'code'>> = {},
): ProviderFailure {
  return { ok: false, status, code, refund: true, ...extra };
}

function record(value: unknown): Record<string, unknown> {
  return value && typeof value === 'object' ? value as Record<string, unknown> : {};
}

export async function runProviders(d: ProviderDeps): Promise<ProviderOutcome> {
  const route = await d.rpc('ai_managed_route');
  const r = route.error ? {} : record(route.data);
  // Claude is tried only with its switch on AND a key; with the switch OFF
  // nothing below builds an Anthropic request.
  const claudeOn = r.claude_on === true && Boolean(d.claudeKey);
  const order: Array<'claude' | 'gemini'> = r.order === 'gemini_first'
    ? ['gemini', 'claude']
    : ['claude', 'gemini'];
  const providers = order.filter((p) => (p === 'claude' ? claudeOn : Boolean(d.geminiKey)));
  if (providers.length === 0) return fail(503, 'not_configured');

  let last: ProviderFailure = fail(503, 'unavailable');
  for (const provider of providers) {
    const outcome = provider === 'claude' ? await tryClaude(d) : await tryGemini(d, claudeOn);
    if (outcome.ok || outcome.final) return outcome;
    last = outcome;
  }
  return last;
}

async function tryClaude(d: ProviderDeps): Promise<ProviderOutcome> {
  const reserved = await d.rpc('ai_claude_reserve', {
    p_user: d.userId,
    p_prompt_chars: d.prompt.length,
  });
  if (reserved.error) {
    console.error('ai_claude_reserve failed', reserved.error.code);
    return fail(503, 'unavailable');
  }
  const admit = record(reserved.data);
  if (admit.ok !== true) {
    const code = String(admit.code ?? 'unavailable');
    const resumesAt = typeof admit.resumes_at === 'string' ? admit.resumes_at : null;
    if (code === 'budget' || code === 'user_limit') return fail(429, code, { resumesAt });
    if (code === 'busy') return fail(502, 'provider_busy');
    return fail(503, 'unavailable');
  }

  const reservation = String(admit.reservation);
  const effort = admit.effort === 'medium' || admit.effort === 'high' ? admit.effort : 'low';
  const result = await d.callClaude(d.prompt, {
    model: String(admit.model),
    effort,
    maxOutputTokens: typeof admit.max_output_tokens === 'number' ? admit.max_output_tokens : 8192,
  });

  if (result.usage && result.usage.length > 0) {
    await settle(d, reservation, result.usage);
  } else {
    // Not billed: give back the reserved room and the learner's Claude request.
    const released = await d.rpc('ai_claude_release', {
      p_reservation: reservation,
      p_refund: true,
    });
    if (released.error) console.error('ai_claude_release failed', released.error.code);
  }

  if (result.ok) {
    return { ok: true, text: result.text, provider: 'claude', model: result.model };
  }
  switch (result.code) {
    case 'credit_low': {
      const stop = await d.rpc('ai_claude_record_credit_stop');
      const until = typeof stop.data === 'string' ? stop.data : null;
      return fail(429, 'budget', { resumesAt: until });
    }
    case 'blocked':
      return fail(502, 'blocked', { final: true });
    case 'rate_limited':
      return fail(429, 'rate_limited', { retryAfter: result.retryAfterSeconds ?? null });
    case 'misconfigured':
      return fail(503, 'misconfigured');
    default:
      return fail(502, result.code);
  }
}

async function settle(d: ProviderDeps, reservation: string, usage: ClaudeUsageEntry[]) {
  const settled = await d.rpc('ai_claude_settle', {
    p_reservation: reservation,
    p_usage: usage,
  });
  if (settled.error) console.error('ai_claude_settle failed', settled.error.code);
}

async function tryGemini(d: ProviderDeps, claudeOn: boolean): Promise<ProviderOutcome> {
  const result = await d.callGemini(d.prompt);
  if (result.ok) {
    return { ok: true, text: result.text, provider: 'gemini', model: result.model ?? d.geminiModel };
  }
  switch (result.code) {
    case 'daily_quota': {
      if (claudeOn) {
        // Claude may still answer, so free AI is not paused for everyone.
        return fail(429, 'paused', { resumesAt: null });
      }
      const stop = await d.rpc('ai_managed_record_quota_stop');
      const until = typeof stop.data === 'string' ? stop.data : null;
      return fail(429, 'paused', { resumesAt: until, refund: false, final: true });
    }
    case 'blocked':
      return fail(502, 'blocked', { final: true });
    case 'rate_limited':
      return fail(429, 'rate_limited', { retryAfter: result.retryAfterSeconds ?? null });
    case 'misconfigured':
      return fail(503, 'misconfigured');
    default:
      return fail(502, result.code);
  }
}

// Server-side prompt pack version for free AI. None yet: the app builds the
// prompt, and server-side packs arrive in P6 (content builder plan §8).
export const FREE_AI_PROMPT_VERSION: string | null = null;

/**
 * Records who wrote a reply (public.ai_managed_record_generation) and
 * returns the receipt id the app passes back when it saves the lesson, so
 * the lesson's provider, model and date come from here, never from the app.
 * A failed record returns null: the reply still goes back, and the saved
 * lesson then shows that its details were not recorded.
 */
export async function recordGeneration(
  rpc: Rpc,
  userId: string,
  success: ProviderSuccess,
  promptVersion: string | null = FREE_AI_PROMPT_VERSION,
): Promise<string | null> {
  const recorded = await rpc('ai_managed_record_generation', {
    p_user: userId,
    p_provider: success.provider === 'claude' ? 'anthropic' : 'gemini',
    p_model: success.model,
    p_prompt_version: promptVersion,
  });
  if (recorded.error) {
    console.error('ai_managed_record_generation failed', recorded.error.code);
    return null;
  }
  return typeof recorded.data === 'string' ? recorded.data : null;
}
