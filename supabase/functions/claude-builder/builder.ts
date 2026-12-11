// Logic of the claude-builder Edge Function, with the database and the
// Anthropic Message Batches API injected, so it is unit-tested without
// network or secrets. Prompts and results are never logged or stored here:
// the caller (the owner's build workflow) saves results into the repo.
//
// Plan: docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md §3 (phase P1a).
import { classifyClaudeError } from '../managed-ai-generate/claude.ts';

export const BUILDER_MODELS = new Set(['claude-sonnet-5-5', 'claude-haiku-5-5', 'claude-opus-5-5']);
export const MAX_REQUESTS = 1000;
export const MAX_OUTPUT_TOKENS = 32000;
export const MAX_PROMPT_TOKENS = 100000;
// Request fields a build may send. No tools (web search is billed per
// search and comes in a later phase), no streaming, no server-side fallback
// (not supported in batches), no speed or service tier changes.
const ALLOWED_PARAMS = new Set([
  'model',
  'max_tokens',
  'messages',
  'system',
  'thinking',
  'output_config',
  'stop_sequences',
  'cache_control',
  'metadata',
]);
const CUSTOM_ID = /^[A-Za-z0-9_-]{1,64}$/;
const LABEL = /^[A-Za-z0-9][A-Za-z0-9 ._:/-]{0,79}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export type RpcResult = {
  // deno-lint-ignore no-explicit-any
  data: any;
  error: { code?: string } | null;
  // The caller is not the service role.
  denied?: boolean;
};
export type Rpc = (fn: string, args?: Record<string, unknown>) => Promise<RpcResult>;

export type BatchRequest = { custom_id: string; params: Record<string, unknown> };
export type BatchInfo = {
  id: string;
  processing_status: string;
  request_counts?: Record<string, number>;
  ended_at?: string | null;
  expires_at?: string | null;
};
// deno-lint-ignore no-explicit-any
export type BatchResultLine = { custom_id: string; result: any };
export type BatchApi = {
  create(requests: BatchRequest[]): Promise<BatchInfo>;
  retrieve(id: string): Promise<BatchInfo>;
  cancel(id: string): Promise<BatchInfo>;
  results(id: string): AsyncIterable<BatchResultLine>;
};

export type Outcome = { status: number; body: Record<string, unknown> };

const out = (status: number, body: Record<string, unknown>): Outcome => ({ status, body });

/** Prompt tokens, over-estimated: one token per two characters of the request, plus framing. */
export function estimateInputTokens(params: Record<string, unknown>): number {
  return Math.ceil(JSON.stringify(params).length / 2) + 2000;
}

type PlanEntry = { model: string; requests: number; input_tokens: number; output_tokens: number };
type Submit =
  | { ok: true; label: string; requests: BatchRequest[]; plan: PlanEntry[] }
  | { ok: false; code: string; detail?: string };

export function validateSubmit(body: Record<string, unknown>): Submit {
  const label = body.label;
  if (typeof label !== 'string' || !LABEL.test(label)) return { ok: false, code: 'bad_label' };
  const requests = body.requests;
  if (!Array.isArray(requests) || requests.length < 1) return { ok: false, code: 'no_requests' };
  if (requests.length > MAX_REQUESTS) return { ok: false, code: 'too_many_requests' };
  const seen = new Set<string>();
  const plan = new Map<string, PlanEntry>();
  const clean: BatchRequest[] = [];
  for (const [i, raw] of requests.entries()) {
    const at = `request ${i}`;
    if (!raw || typeof raw !== 'object') return { ok: false, code: 'bad_request', detail: at };
    const { custom_id, params } = raw as Record<string, unknown>;
    if (typeof custom_id !== 'string' || !CUSTOM_ID.test(custom_id)) {
      return { ok: false, code: 'bad_custom_id', detail: at };
    }
    if (seen.has(custom_id)) return { ok: false, code: 'duplicate_custom_id', detail: custom_id };
    seen.add(custom_id);
    if (!params || typeof params !== 'object' || Array.isArray(params)) {
      return { ok: false, code: 'bad_request', detail: custom_id };
    }
    const p = params as Record<string, unknown>;
    for (const key of Object.keys(p)) {
      if (!ALLOWED_PARAMS.has(key)) return { ok: false, code: 'field_not_allowed', detail: `${custom_id}: ${key}` };
    }
    if (typeof p.model !== 'string' || !BUILDER_MODELS.has(p.model)) {
      return { ok: false, code: 'bad_model', detail: custom_id };
    }
    const maxTokens = p.max_tokens;
    if (
      typeof maxTokens !== 'number' || !Number.isInteger(maxTokens) || maxTokens < 1 ||
      maxTokens > MAX_OUTPUT_TOKENS
    ) {
      return { ok: false, code: 'bad_max_tokens', detail: custom_id };
    }
    if (!Array.isArray(p.messages) || p.messages.length < 1) {
      return { ok: false, code: 'bad_messages', detail: custom_id };
    }
    const input = estimateInputTokens(p);
    if (input > MAX_PROMPT_TOKENS) return { ok: false, code: 'request_too_large', detail: custom_id };
    const entry = plan.get(p.model) ?? { model: p.model, requests: 0, input_tokens: 0, output_tokens: 0 };
    entry.requests += 1;
    entry.input_tokens += input;
    entry.output_tokens += maxTokens;
    plan.set(p.model, entry);
    clean.push({ custom_id, params: p });
  }
  return { ok: true, label, requests: clean, plan: [...plan.values()] };
}

type UsageEntry = {
  model: string;
  input_tokens: number;
  output_tokens: number;
  cache_read_input_tokens: number;
  cache_creation_5m_input_tokens: number;
  cache_creation_1h_input_tokens: number;
};

const n = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) && v > 0 ? Math.floor(v) : 0);

/** Token totals per model over the requests that succeeded (the only ones billed). */
export function usageFromResults(lines: BatchResultLine[]): {
  usage: UsageEntry[];
  succeeded: number;
  notBilled: number;
} {
  const byModel = new Map<string, UsageEntry>();
  let succeeded = 0;
  let notBilled = 0;
  for (const line of lines) {
    if (line?.result?.type !== 'succeeded') {
      notBilled += 1;
      continue;
    }
    succeeded += 1;
    const message = line.result.message ?? {};
    const u = message.usage ?? {};
    let model = typeof message.model === 'string' && message.model ? message.model : 'unknown';
    if (!byModel.has(model) && byModel.size >= 7) model = 'unknown';
    const oneHour = n(u.cache_creation?.ephemeral_1h_input_tokens);
    const fiveMin = u.cache_creation
      ? n(u.cache_creation.ephemeral_5m_input_tokens)
      : Math.max(n(u.cache_creation_input_tokens) - oneHour, 0);
    const e = byModel.get(model) ?? {
      model,
      input_tokens: 0,
      output_tokens: 0,
      cache_read_input_tokens: 0,
      cache_creation_5m_input_tokens: 0,
      cache_creation_1h_input_tokens: 0,
    };
    e.input_tokens += n(u.input_tokens);
    e.output_tokens += n(u.output_tokens);
    e.cache_read_input_tokens += n(u.cache_read_input_tokens);
    e.cache_creation_5m_input_tokens += fiveMin;
    e.cache_creation_1h_input_tokens += oneHour;
    byModel.set(model, e);
  }
  return { usage: [...byModel.values()], succeeded, notBilled };
}

// HTTP status for each Claude failure when Anthropic refused or failed.
const FAILURE_STATUS: Record<string, number> = {
  credit_low: 429,
  rate_limited: 429,
  misconfigured: 400,
  provider_busy: 503,
  network: 502,
};

async function anthropicFailure(error: unknown, rpc: Rpc): Promise<Outcome> {
  const failure = classifyClaudeError(error);
  const code = failure.ok ? 'provider_busy' : failure.code;
  if (code === 'credit_low') {
    const { error: stopError } = await rpc('ai_claude_record_credit_stop');
    if (stopError) console.error('ai_claude_record_credit_stop failed', stopError.code);
  }
  return out(FAILURE_STATUS[code] ?? 503, { code });
}

export async function handleBuilder(
  body: unknown,
  deps: { rpc: Rpc; batches: BatchApi | null },
): Promise<Outcome> {
  const { rpc, batches } = deps;

  // Only the service role may call any builder database function, so this
  // first call is also the caller check.
  const state = await rpc('ai_claude_builder_state');
  if (state.error) {
    if (state.denied) return out(403, { code: 'forbidden' });
    console.error('ai_claude_builder_state failed', state.error.code);
    return out(503, { code: 'unavailable' });
  }

  if (!body || typeof body !== 'object') return out(400, { code: 'bad_body' });
  const b = body as Record<string, unknown>;
  const action = b.action;

  if (action === 'submit') {
    if (!state.data?.on) return out(503, { code: 'off' });
    if (!batches) return out(503, { code: 'no_key' });
    const v = validateSubmit(b);
    if (!v.ok) return out(400, { code: v.code, detail: v.detail ?? null });

    const reserve = await rpc('ai_claude_builder_reserve', { p_label: v.label, p_plan: v.plan });
    if (reserve.error) {
      console.error('ai_claude_builder_reserve failed', reserve.error.code);
      return out(503, { code: 'unavailable' });
    }
    if (!reserve.data?.ok) {
      const code = String(reserve.data?.code ?? 'unavailable');
      const status = code === 'off' ? 503 : code === 'budget' ? 429 : 400;
      return out(status, { ...reserve.data, code });
    }
    const batchId = String(reserve.data.batch);

    let created: BatchInfo;
    try {
      created = await batches.create(v.requests);
    } catch (error) {
      const failure = await anthropicFailure(error, rpc);
      if (failure.body.code === 'network') {
        // No answer: Anthropic may have created the batch. Keep the room
        // held until the owner checks the Console and releases it.
        return out(502, { code: 'unknown_submission', batch: batchId });
      }
      const { error: releaseError } = await rpc('ai_claude_builder_release', { p_batch: batchId });
      if (releaseError) console.error('ai_claude_builder_release failed', releaseError.code);
      return failure;
    }

    const marked = await rpc('ai_claude_builder_submitted', {
      p_batch: batchId,
      p_anthropic_id: created.id,
    });
    if (marked.error || marked.data !== true) {
      console.error('ai_claude_builder_submitted failed', marked.error?.code ?? 'not_reserved');
      return out(500, { code: 'not_recorded', batch: batchId, anthropic_batch_id: created.id });
    }
    return out(200, {
      batch: batchId,
      anthropic_batch_id: created.id,
      processing_status: created.processing_status,
      reserved_micros: reserve.data.reserved_micros,
      requests: v.requests.length,
    });
  }

  if (action === 'status' || action === 'results' || action === 'cancel' || action === 'release') {
    const batchId = b.batch;
    if (typeof batchId !== 'string' || !UUID.test(batchId)) return out(400, { code: 'bad_batch' });

    if (action === 'release') {
      const released = await rpc('ai_claude_builder_release', { p_batch: batchId });
      if (released.error) return out(503, { code: 'unavailable' });
      return out(200, { batch: batchId, released: released.data === true });
    }

    const found = await rpc('ai_claude_builder_batch', { p_batch: batchId });
    if (found.error) return out(503, { code: 'unavailable' });
    if (!found.data?.ok) return out(404, { code: 'unknown_batch' });
    const local = String(found.data.status);
    const remoteId = found.data.anthropic_batch_id as string | null;

    if (!remoteId) return out(200, { batch: batchId, status: local });
    if (!batches) return out(503, { code: 'no_key' });

    try {
      if (action === 'cancel') {
        if (local !== 'submitted') return out(409, { code: 'not_running', status: local });
        const info = await batches.cancel(remoteId);
        return out(200, { batch: batchId, status: local, processing_status: info.processing_status });
      }

      const info = await batches.retrieve(remoteId);
      if (action === 'status') {
        return out(200, {
          batch: batchId,
          status: local,
          processing_status: info.processing_status,
          request_counts: info.request_counts ?? null,
          ended_at: info.ended_at ?? null,
          expires_at: info.expires_at ?? null,
        });
      }

      // results
      if (info.processing_status !== 'ended') {
        return out(409, { code: 'not_ended', processing_status: info.processing_status });
      }
      const lines: BatchResultLine[] = [];
      for await (const line of batches.results(remoteId)) lines.push(line);
      const { usage, succeeded, notBilled } = usageFromResults(lines);
      const settled = await rpc('ai_claude_builder_settle', {
        p_batch: batchId,
        p_usage: usage,
        p_succeeded: succeeded,
        p_not_billed: notBilled,
      });
      if (settled.error || !settled.data?.ok) {
        console.error('ai_claude_builder_settle failed', settled.error?.code ?? settled.data?.code);
        return out(500, { code: 'not_settled', batch: batchId });
      }
      return out(200, {
        batch: batchId,
        cost_micros: settled.data.cost_micros,
        succeeded,
        not_billed: notBilled,
        results: lines,
      });
    } catch (error) {
      return await anthropicFailure(error, rpc);
    }
  }

  return out(400, { code: 'bad_action' });
}
