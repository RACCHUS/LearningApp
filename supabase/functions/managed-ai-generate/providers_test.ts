import { assertEquals } from 'jsr:@std/assert@1';
import type { ClaudeResult } from './claude.ts';
import type { GeminiResult } from './gemini.ts';
import { type ProviderDeps, recordGeneration, type Rpc, runProviders } from './providers.ts';

type Call = { fn: string; args?: Record<string, unknown> };

const usage = [{
  model: 'claude-sonnet-5-5',
  input_tokens: 1000,
  output_tokens: 2000,
  cache_read_input_tokens: 0,
  cache_creation_input_tokens: 0,
}];

function setup(opts: {
  route?: unknown;
  reserve?: unknown;
  claude?: ClaudeResult;
  gemini?: GeminiResult;
  claudeKey?: string;
  geminiKey?: string;
}) {
  const calls: Call[] = [];
  const asked: string[] = [];
  const deps: ProviderDeps = {
    rpc: (fn, args) => {
      calls.push({ fn, args });
      const data = fn === 'ai_managed_route'
        ? (opts.route ?? { claude_on: true, order: 'claude_first' })
        : fn === 'ai_claude_reserve'
        ? (opts.reserve ??
          { ok: true, reservation: 'r1', model: 'claude-sonnet-5-5', effort: 'low', max_output_tokens: 8192 })
        : fn === 'ai_claude_record_credit_stop' || fn === 'ai_managed_record_quota_stop'
        ? '2026-12-10T00:00:00Z'
        : { ok: true };
      return Promise.resolve({ data, error: null });
    },
    userId: 'u1',
    prompt: 'write a lesson',
    claudeKey: 'claudeKey' in opts ? opts.claudeKey : 'ck',
    geminiKey: 'geminiKey' in opts ? opts.geminiKey : 'gk',
    geminiModel: 'gemini-flash-latest',
    callClaude: (_p, o) => {
      asked.push(`claude:${o.model}:${o.effort}:${o.maxOutputTokens}`);
      return Promise.resolve(opts.claude ?? { ok: true, text: 'C', model: 'claude-sonnet-5-5', usage });
    },
    callGemini: () => {
      asked.push('gemini');
      return Promise.resolve(opts.gemini ?? { ok: true, text: 'G' });
    },
  };
  return { deps, calls, asked };
}

const fns = (calls: Call[]) => calls.map((c) => c.fn);

Deno.test('Claude first: answers, and the real usage is settled', async () => {
  const { deps, calls, asked } = setup({});
  const out = await runProviders(deps);
  assertEquals(out, { ok: true, text: 'C', provider: 'claude', model: 'claude-sonnet-5-5' });
  assertEquals(asked, ['claude:claude-sonnet-5-5:low:8192']);
  assertEquals(fns(calls), ['ai_managed_route', 'ai_claude_reserve', 'ai_claude_settle']);
  assertEquals(calls[1].args, { p_user: 'u1', p_prompt_chars: 'write a lesson'.length });
  assertEquals(calls[2].args, { p_reservation: 'r1', p_usage: usage });
});

Deno.test('switch OFF: Anthropic is never called', async () => {
  const { deps, calls, asked } = setup({ route: { claude_on: false, order: 'claude_first' } });
  const out = await runProviders(deps);
  assertEquals(out.ok && out.provider, 'gemini');
  assertEquals(asked, ['gemini']);
  assertEquals(fns(calls), ['ai_managed_route']);
});

Deno.test('switch OFF and no Gemini key: not configured, nothing called', async () => {
  const { deps, calls, asked } = setup({
    route: { claude_on: false, order: 'claude_first' },
    geminiKey: undefined,
  });
  const out = await runProviders(deps);
  assertEquals(!out.ok && [out.status, out.code, out.refund], [503, 'not_configured', true]);
  assertEquals(asked, []);
  assertEquals(fns(calls), ['ai_managed_route']);
});

Deno.test('route lookup failing counts as OFF for Claude', async () => {
  const { deps, asked } = setup({});
  deps.rpc = (fn) =>
    Promise.resolve(fn === 'ai_managed_route' ? { data: null, error: { code: 'x' } } : { data: null, error: null });
  const out = await runProviders(deps);
  assertEquals(out.ok && out.provider, 'gemini');
  assertEquals(asked, ['gemini']);
});

Deno.test('switch ON but no Anthropic key: Claude is skipped', async () => {
  const { deps, calls, asked } = setup({ claudeKey: undefined });
  const out = await runProviders(deps);
  assertEquals(out.ok && out.provider, 'gemini');
  assertEquals(asked, ['gemini']);
  assertEquals(fns(calls), ['ai_managed_route']);
});

Deno.test('ceiling reached: Gemini answers instead; without Gemini, learners see when it returns', async () => {
  const budget = { ok: false, code: 'budget', resumes_at: '2027-01-25T00:00:00Z' };
  const withGemini = setup({ reserve: budget });
  const a = await runProviders(withGemini.deps);
  assertEquals(a.ok && a.provider, 'gemini');
  assertEquals(withGemini.asked, ['gemini']);

  const alone = setup({ reserve: budget, geminiKey: undefined });
  const b = await runProviders(alone.deps);
  assertEquals(!b.ok && [b.status, b.code, b.resumesAt, b.refund], [
    429,
    'budget',
    '2027-01-25T00:00:00Z',
    true,
  ]);
  assertEquals(alone.asked, []);
});

Deno.test('learner Claude cap and in-flight room map to their codes', async () => {
  const cap = setup({ reserve: { ok: false, code: 'user_limit', resumes_at: 't' }, geminiKey: undefined });
  const a = await runProviders(cap.deps);
  assertEquals(!a.ok && [a.code, a.resumesAt], ['user_limit', 't']);
  const busy = setup({ reserve: { ok: false, code: 'busy' }, geminiKey: undefined });
  const b = await runProviders(busy.deps);
  assertEquals(!b.ok && b.code, 'provider_busy');
});

Deno.test('credit used up at Anthropic: released, Claude paused, then Gemini', async () => {
  const { deps, calls, asked } = setup({ claude: { ok: false, code: 'credit_low' } });
  const out = await runProviders(deps);
  assertEquals(out.ok && out.provider, 'gemini');
  assertEquals(asked, ['claude:claude-sonnet-5-5:low:8192', 'gemini']);
  assertEquals(fns(calls), [
    'ai_managed_route',
    'ai_claude_reserve',
    'ai_claude_release',
    'ai_claude_record_credit_stop',
  ]);
  assertEquals(calls[2].args, { p_reservation: 'r1', p_refund: true });

  const alone = setup({ claude: { ok: false, code: 'credit_low' }, geminiKey: undefined });
  const b = await runProviders(alone.deps);
  assertEquals(!b.ok && [b.code, b.resumesAt], ['budget', '2026-12-10T00:00:00Z']);
});

Deno.test('a refusal is settled (billed) and Gemini is not asked to write it instead', async () => {
  const { deps, calls, asked } = setup({ claude: { ok: false, code: 'blocked', usage } });
  const out = await runProviders(deps);
  assertEquals(!out.ok && [out.status, out.code, out.refund], [502, 'blocked', true]);
  assertEquals(asked, ['claude:claude-sonnet-5-5:low:8192']);
  assertEquals(fns(calls).includes('ai_claude_settle'), true);
});

Deno.test('rate limit and outages: released and refunded, then Gemini', async () => {
  for (const code of ['rate_limited', 'provider_busy', 'network', 'misconfigured'] as const) {
    const { deps, calls, asked } = setup({ claude: { ok: false, code, retryAfterSeconds: 5 } });
    const out = await runProviders(deps);
    assertEquals(out.ok && out.provider, 'gemini', code);
    assertEquals(asked.length, 2, code);
    assertEquals(fns(calls).includes('ai_claude_release'), true, code);
  }
  const alone = setup({ claude: { ok: false, code: 'rate_limited', retryAfterSeconds: 5 }, geminiKey: undefined });
  const out = await runProviders(alone.deps);
  assertEquals(!out.ok && [out.status, out.code, out.retryAfter], [429, 'rate_limited', 5]);
});

Deno.test('Gemini first: Claude only after Gemini has run out, without pausing free AI', async () => {
  const { deps, calls, asked } = setup({
    route: { claude_on: true, order: 'gemini_first' },
    gemini: { ok: false, code: 'daily_quota' },
  });
  const out = await runProviders(deps);
  assertEquals(out.ok && out.provider, 'claude');
  assertEquals(asked, ['gemini', 'claude:claude-sonnet-5-5:low:8192']);
  assertEquals(fns(calls).includes('ai_managed_record_quota_stop'), false);
});

Deno.test('Claude OFF: Gemini quota pauses free AI for everyone, as before', async () => {
  const { deps, calls } = setup({
    route: { claude_on: false, order: 'claude_first' },
    gemini: { ok: false, code: 'daily_quota' },
  });
  const out = await runProviders(deps);
  assertEquals(!out.ok && [out.status, out.code, out.refund, out.resumesAt], [
    429,
    'paused',
    false,
    '2026-12-10T00:00:00Z',
  ]);
  assertEquals(fns(calls), ['ai_managed_route', 'ai_managed_record_quota_stop']);
});

Deno.test('the reservation settings reach the Claude call', async () => {
  const { deps, asked } = setup({
    reserve: { ok: true, reservation: 'r9', model: 'claude-haiku-5-5', effort: 'medium', max_output_tokens: 4096 },
  });
  await runProviders(deps);
  assertEquals(asked, ['claude:claude-haiku-5-5:medium:4096']);
});

Deno.test('Gemini: the saved model is the one that answered, else the configured one', async () => {
  const exact = setup({
    route: { claude_on: false },
    gemini: { ok: true, text: 'G', model: 'gemini-2.5-flash' },
  });
  assertEquals(await runProviders(exact.deps), {
    ok: true,
    text: 'G',
    provider: 'gemini',
    model: 'gemini-2.5-flash',
  });
  const alias = setup({ route: { claude_on: false } });
  assertEquals(await runProviders(alias.deps), {
    ok: true,
    text: 'G',
    provider: 'gemini',
    model: 'gemini-flash-latest',
  });
});

Deno.test('a receipt records the provider, exact model and pack on the server', async () => {
  const calls: Call[] = [];
  const rpc: Rpc = (fn, args) => {
    calls.push({ fn, args });
    return Promise.resolve({ data: 'receipt-1', error: null });
  };
  const id = await recordGeneration(rpc, 'u1', {
    ok: true,
    text: 'C',
    provider: 'claude',
    model: 'claude-haiku-5-5',
  });
  assertEquals(id, 'receipt-1');
  assertEquals(calls, [{
    fn: 'ai_managed_record_generation',
    args: {
      p_user: 'u1',
      p_provider: 'anthropic',
      p_model: 'claude-haiku-5-5',
      p_prompt_version: null,
    },
  }]);

  await recordGeneration(rpc, 'u2', {
    ok: true,
    text: 'G',
    provider: 'gemini',
    model: 'gemini-2.5-flash',
  }, 'free-ai-v1');
  assertEquals(calls[1].args, {
    p_user: 'u2',
    p_provider: 'gemini',
    p_model: 'gemini-2.5-flash',
    p_prompt_version: 'free-ai-v1',
  });
});

Deno.test('a receipt that cannot be recorded gives no id, and the reply still goes back', async () => {
  const failing: Rpc = () => Promise.resolve({ data: null, error: { code: '42501' } });
  assertEquals(
    await recordGeneration(failing, 'u1', { ok: true, text: 'G', provider: 'gemini', model: 'g' }),
    null,
  );
  const odd: Rpc = () => Promise.resolve({ data: { id: 1 }, error: null });
  assertEquals(
    await recordGeneration(odd, 'u1', { ok: true, text: 'G', provider: 'gemini', model: 'g' }),
    null,
  );
});
