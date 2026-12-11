// Claude (Anthropic) call and error classification for managed-ai-generate.
// The SDK client takes an injected fetch, so this is unit-tested without
// network or secrets. Prompts and replies are never logged.
import Anthropic from 'npm:@anthropic-ai/sdk@1.18.0';

export const DEFAULT_CLAUDE_MODEL = 'claude-sonnet-5-5';
// Sonnet and Opus can retry a refused request on Anthropic's recommended
// fallback model inside the same call. Haiku has no server-side fallback.
const FALLBACK_MODELS = new Set(['claude-sonnet-5-5', 'claude-opus-5-5']);
const SYSTEM_PROMPT =
  'You write study material for LearningApp, a learning app for adults. ' +
  "Follow the instructions and output format in the user's message exactly. " +
  'Reply with only the requested output, with no preface or closing remarks.';

/** One billed attempt, as public.ai_claude_settle expects it. */
export type ClaudeUsageEntry = {
  model: string | null;
  input_tokens: number;
  output_tokens: number;
  cache_read_input_tokens: number;
  cache_creation_input_tokens: number;
};

export type ClaudeFailureCode =
  | 'blocked'
  | 'empty_reply'
  | 'credit_low'
  | 'rate_limited'
  | 'provider_busy'
  | 'misconfigured'
  | 'network';

export type ClaudeResult =
  | { ok: true; text: string; model: string; usage: ClaudeUsageEntry[] }
  | {
    ok: false;
    code: ClaudeFailureCode;
    // Present when Anthropic answered and the call was billed.
    usage?: ClaudeUsageEntry[];
    retryAfterSeconds?: number;
  };

export type ClaudeOptions = {
  apiKey: string;
  model?: string;
  effort?: 'low' | 'medium' | 'high';
  maxOutputTokens?: number;
  baseURL?: string;
  fetchImpl?: typeof fetch;
};

export async function generateWithClaude(
  prompt: string,
  options: ClaudeOptions,
): Promise<ClaudeResult> {
  const model = options.model || DEFAULT_CLAUDE_MODEL;
  const client = new Anthropic({
    apiKey: options.apiKey,
    baseURL: options.baseURL,
    fetch: options.fetchImpl,
    // One attempt: on failure the caller refunds or tries Gemini, and the
    // Edge Function has a wall-clock limit.
    maxRetries: 0,
    timeout: 140_000,
  });

  let message: Anthropic.Beta.BetaMessage;
  try {
    const withFallback = FALLBACK_MODELS.has(model);
    message = await client.beta.messages.create({
      model,
      max_tokens: options.maxOutputTokens ?? 8192,
      system: SYSTEM_PROMPT,
      messages: [{ role: 'user', content: prompt }],
      thinking: { type: 'adaptive' },
      output_config: { effort: options.effort ?? 'low' },
      ...(withFallback
        ? { betas: ['server-side-fallback-2026-07-01'], fallbacks: 'default' as const }
        : {}),
    });
  } catch (error) {
    return classifyClaudeError(error);
  }

  const usage = usageEntries(message, model);
  if (message.stop_reason === 'refusal') return { ok: false, code: 'blocked', usage };
  const text = message.content
    .filter((block): block is Anthropic.Beta.BetaTextBlock => block.type === 'text')
    .map((block) => block.text)
    .join('');
  if (!text.trim()) return { ok: false, code: 'empty_reply', usage };
  // A reply cut off at max_tokens is still returned: the app keeps the
  // finished items and asks only for the rest.
  return { ok: true, text, model: message.model, usage };
}

/** Every billed attempt (a refusal fallback adds one), for pricing. */
export function usageEntries(
  message: Anthropic.Beta.BetaMessage,
  requestedModel: string,
): ClaudeUsageEntry[] {
  const iterations = (message.usage.iterations ?? []) as unknown as Array<Record<string, unknown>>;
  const n = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) && v > 0 ? v : 0);
  const entries = iterations
    .filter((it) => it.type === 'message' || it.type === 'fallback_message')
    .map((it) => ({
      model: typeof it.model === 'string'
        ? it.model
        : it.type === 'fallback_message'
        ? String(message.model)
        : requestedModel,
      input_tokens: n(it.input_tokens),
      output_tokens: n(it.output_tokens),
      cache_read_input_tokens: n(it.cache_read_input_tokens),
      cache_creation_input_tokens: n(it.cache_creation_input_tokens),
    }));
  if (entries.length > 0) return entries;
  const u = message.usage;
  return [{
    model: String(message.model ?? requestedModel),
    input_tokens: n(u.input_tokens),
    output_tokens: n(u.output_tokens),
    cache_read_input_tokens: n(u.cache_read_input_tokens),
    cache_creation_input_tokens: n(u.cache_creation_input_tokens),
  }];
}

export function classifyClaudeError(error: unknown): ClaudeResult {
  if (error instanceof Anthropic.APIConnectionError) return { ok: false, code: 'network' };
  if (!(error instanceof Anthropic.APIError)) return { ok: false, code: 'network' };

  const status = error.status ?? 0;
  const body = (error.error as Record<string, unknown> | undefined)?.error as
    | Record<string, unknown>
    | undefined;
  const detail = String(body?.message ?? error.message ?? '').toLowerCase();
  const errorCode = String(
    (body?.details as Record<string, unknown> | undefined)?.error_code ?? '',
  );
  // Money has run out, and asking again soon will not help. Not billed.
  // - "credit balance is too low": the Max credit (or prepaid balance) is
  //   used up.
  // - 402 billing_error: a billing or payment problem.
  // - error_code enforced_spend_limit_reached: a spend cap. The tier's
  //   monthly cap comes back as 429 without retry-after.
  // - A spend limit the owner set on the organization or the LearningApp
  //   workspace comes back as 400.
  if (
    detail.includes('credit balance') ||
    status === 402 ||
    errorCode === 'enforced_spend_limit_reached' ||
    (status === 400 && detail.includes('spend limit'))
  ) {
    return { ok: false, code: 'credit_low' };
  }
  if (status === 429) {
    const raw = error.headers?.get?.('retry-after') ?? null;
    const seconds = raw === null ? NaN : parseFloat(raw);
    return {
      ok: false,
      code: 'rate_limited',
      retryAfterSeconds: Number.isNaN(seconds) ? undefined : Math.ceil(seconds),
    };
  }
  if (status === 400 || status === 401 || status === 403 || status === 404) {
    // Bad or revoked key, unknown model or bad request: the owner has to fix
    // the configuration.
    return { ok: false, code: 'misconfigured' };
  }
  return { ok: false, code: 'provider_busy' };
}
