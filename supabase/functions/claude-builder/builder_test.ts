import { assert, assertEquals } from 'jsr:@std/assert@1';
import Anthropic from 'npm:@anthropic-ai/sdk@1.18.0';
import {
  type BatchApi,
  type BatchInfo,
  type BatchRequest,
  type BatchResultLine,
  handleBuilder,
  type Rpc,
  type RpcResult,
  usageFromResults,
  validateSubmit,
} from './builder.ts';

const BATCH = '11111111-2222-4333-8444-555555555555';

type Call = { fn: string; args?: Record<string, unknown> };

function fakeRpc(answers: Record<string, RpcResult> = {}) {
  const calls: Call[] = [];
  const defaults: Record<string, RpcResult> = {
    ai_claude_builder_state: { data: { on: true, paused_until: null }, error: null },
    ai_claude_builder_reserve: { data: { ok: true, batch: BATCH, reserved_micros: 240000 }, error: null },
    ai_claude_builder_submitted: { data: true, error: null },
    ai_claude_builder_release: { data: true, error: null },
    ai_claude_builder_batch: {
      data: { ok: true, status: 'submitted', anthropic_batch_id: 'msgbatch_01' },
      error: null,
    },
    ai_claude_builder_settle: { data: { ok: true, cost_micros: 1234 }, error: null },
    ai_claude_record_credit_stop: { data: '2026-12-12T00:00:00Z', error: null },
  };
  const rpc: Rpc = (fn, args) => {
    calls.push({ fn, args });
    return Promise.resolve(answers[fn] ?? defaults[fn] ?? { data: null, error: { code: 'P0001' } });
  };
  return { rpc, calls, names: () => calls.map((c) => c.fn) };
}

function fakeBatches(options: {
  createError?: unknown;
  status?: string;
  lines?: BatchResultLine[];
} = {}) {
  const seen = { create: [] as BatchRequest[][], retrieve: 0, cancel: 0, results: 0 };
  const info = (): BatchInfo => ({
    id: 'msgbatch_01',
    processing_status: options.status ?? 'ended',
    request_counts: { succeeded: 2 },
  });
  const api: BatchApi = {
    create: (requests) => {
      seen.create.push(requests);
      if (options.createError) return Promise.reject(options.createError);
      return Promise.resolve({ ...info(), processing_status: 'in_progress' });
    },
    retrieve: () => {
      seen.retrieve += 1;
      return Promise.resolve(info());
    },
    cancel: () => {
      seen.cancel += 1;
      return Promise.resolve({ ...info(), processing_status: 'canceling' });
    },
    results: async function* () {
      seen.results += 1;
      for (const line of options.lines ?? []) yield line;
    },
  };
  return { api, seen };
}

function request(id: string, extra: Record<string, unknown> = {}) {
  return {
    custom_id: id,
    params: {
      model: 'claude-sonnet-5-5',
      max_tokens: 4000,
      messages: [{ role: 'user', content: 'Write one practice item.' }],
      ...extra,
    },
  };
}

const submit = (requests: unknown[], label = 'clep-college-math stage3') => ({
  action: 'submit',
  label,
  requests,
});

Deno.test('a caller that is not the service role is refused before anything else', async () => {
  const db = fakeRpc({ ai_claude_builder_state: { data: null, error: { code: '42501' }, denied: true } });
  const { api, seen } = fakeBatches();
  const result = await handleBuilder(submit([request('a')]), { rpc: db.rpc, batches: api });
  assertEquals(result.status, 403);
  assertEquals(db.names(), ['ai_claude_builder_state']);
  assertEquals(seen.create.length, 0);
});

Deno.test('switches OFF: nothing is reserved or sent', async () => {
  const db = fakeRpc({ ai_claude_builder_state: { data: { on: false }, error: null } });
  const { api, seen } = fakeBatches();
  const result = await handleBuilder(submit([request('a')]), { rpc: db.rpc, batches: api });
  assertEquals(result.status, 503);
  assertEquals(result.body.code, 'off');
  assertEquals(db.names(), ['ai_claude_builder_state']);
  assertEquals(seen.create.length, 0);
});

Deno.test('no Anthropic key: nothing is reserved', async () => {
  const db = fakeRpc();
  const result = await handleBuilder(submit([request('a')]), { rpc: db.rpc, batches: null });
  assertEquals(result.body.code, 'no_key');
  assertEquals(db.names(), ['ai_claude_builder_state']);
});

Deno.test('requests are checked before anything is reserved', () => {
  const cases: Array<[unknown[], string]> = [
    [[request('a', { tools: [{ type: 'web_search_20260209', name: 'web_search' }] })], 'field_not_allowed'],
    [[request('a', { stream: true })], 'field_not_allowed'],
    [[request('a', { fallbacks: 'default' })], 'field_not_allowed'],
    [[request('a', { model: 'claude-fable-5-2' })], 'bad_model'],
    [[request('a', { max_tokens: 32001 })], 'bad_max_tokens'],
    [[request('a', { messages: [] })], 'bad_messages'],
    [[request('a'), request('a')], 'duplicate_custom_id'],
    [[request('has space')], 'bad_custom_id'],
    [[request('a', { system: 'x'.repeat(200000) })], 'request_too_large'],
    [[], 'no_requests'],
  ];
  for (const [requests, code] of cases) {
    const v = validateSubmit(submit(requests));
    assertEquals(!v.ok && v.code, code, code);
  }
  assertEquals(!validateSubmit(submit([request('a')], 'bad label!')).ok, true);
  const tooMany = Array.from({ length: 1001 }, (_, i) => request(`r${i}`));
  const v = validateSubmit(submit(tooMany));
  assertEquals(!v.ok && v.code, 'too_many_requests');
});

Deno.test('a bad request is refused without reserving', async () => {
  const db = fakeRpc();
  const { api, seen } = fakeBatches();
  const result = await handleBuilder(submit([request('a', { tools: [] })]), { rpc: db.rpc, batches: api });
  assertEquals(result.status, 400);
  assertEquals(db.names(), ['ai_claude_builder_state']);
  assertEquals(seen.create.length, 0);
});

Deno.test('submit reserves the worst case per model, sends once and records the batch id', async () => {
  const db = fakeRpc();
  const { api, seen } = fakeBatches();
  const result = await handleBuilder(
    submit([request('a'), request('b'), request('c', { model: 'claude-haiku-5-5', max_tokens: 1000 })]),
    { rpc: db.rpc, batches: api },
  );
  assertEquals(result.status, 200);
  assertEquals(result.body.anthropic_batch_id, 'msgbatch_01');
  assertEquals(db.names(), [
    'ai_claude_builder_state',
    'ai_claude_builder_reserve',
    'ai_claude_builder_submitted',
  ]);
  const plan = db.calls[1].args!.p_plan as Array<Record<string, number | string>>;
  assertEquals(plan.map((p) => [p.model, p.requests, p.output_tokens]), [
    ['claude-sonnet-5-5', 2, 8000],
    ['claude-haiku-5-5', 1, 1000],
  ]);
  assert((plan[0].input_tokens as number) > 4000, 'prompt tokens are over-estimated');
  assertEquals(seen.create.length, 1);
  assertEquals(seen.create[0].map((r) => r.custom_id), ['a', 'b', 'c']);
  assertEquals(db.calls[2].args, { p_batch: BATCH, p_anthropic_id: 'msgbatch_01' });
});

Deno.test('a batch that does not fit the budget is not sent', async () => {
  const db = fakeRpc({
    ai_claude_builder_reserve: {
      data: { ok: false, code: 'budget', needed_micros: 5, room_micros: 1 },
      error: null,
    },
  });
  const { api, seen } = fakeBatches();
  const result = await handleBuilder(submit([request('a')]), { rpc: db.rpc, batches: api });
  assertEquals(result.status, 429);
  assertEquals(result.body.room_micros, 1);
  assertEquals(seen.create.length, 0);
});

Deno.test('a used-up credit pauses Claude and gives the room back', async () => {
  const db = fakeRpc();
  const error = Anthropic.APIError.generate(
    400,
    { type: 'error', error: { type: 'invalid_request_error', message: 'Your credit balance is too low.' } },
    undefined,
    new Headers(),
  );
  const { api } = fakeBatches({ createError: error });
  const result = await handleBuilder(submit([request('a')]), { rpc: db.rpc, batches: api });
  assertEquals(result.status, 429);
  assertEquals(result.body.code, 'credit_low');
  assert(db.names().includes('ai_claude_record_credit_stop'));
  assert(db.names().includes('ai_claude_builder_release'));
  assert(!db.names().includes('ai_claude_builder_submitted'));
});

Deno.test('no answer from Anthropic keeps the room held (the batch may exist)', async () => {
  const db = fakeRpc();
  const { api } = fakeBatches({ createError: new Anthropic.APIConnectionError({ message: 'reset' }) });
  const result = await handleBuilder(submit([request('a')]), { rpc: db.rpc, batches: api });
  assertEquals(result.status, 502);
  assertEquals(result.body.code, 'unknown_submission');
  assertEquals(result.body.batch, BATCH);
  assert(!db.names().includes('ai_claude_builder_release'));
});

Deno.test('results wait until the batch has ended', async () => {
  const db = fakeRpc();
  const { api, seen } = fakeBatches({ status: 'in_progress' });
  const result = await handleBuilder({ action: 'results', batch: BATCH }, { rpc: db.rpc, batches: api });
  assertEquals(result.status, 409);
  assertEquals(seen.results, 0);
  assert(!db.names().includes('ai_claude_builder_settle'));
});

const succeeded = (model: string, usage: Record<string, unknown>) => ({
  type: 'succeeded',
  message: { model, usage, content: [{ type: 'text', text: '{}' }] },
});

Deno.test('results settle real usage per model and are returned', async () => {
  const lines: BatchResultLine[] = [
    {
      custom_id: 'a',
      result: succeeded('claude-sonnet-5-5', {
        input_tokens: 100,
        output_tokens: 50,
        cache_read_input_tokens: 10,
        cache_creation_input_tokens: 30,
        cache_creation: { ephemeral_5m_input_tokens: 10, ephemeral_1h_input_tokens: 20 },
      }),
    },
    {
      custom_id: 'b',
      result: succeeded('claude-sonnet-5-5', {
        input_tokens: 1,
        output_tokens: 2,
        cache_read_input_tokens: 0,
        cache_creation_input_tokens: 7,
      }),
    },
    { custom_id: 'c', result: { type: 'errored', error: { type: 'error' } } },
    { custom_id: 'd', result: { type: 'expired' } },
  ];
  const db = fakeRpc();
  const { api } = fakeBatches({ lines });
  const result = await handleBuilder({ action: 'results', batch: BATCH }, { rpc: db.rpc, batches: api });
  assertEquals(result.status, 200);
  assertEquals(result.body.cost_micros, 1234);
  assertEquals((result.body.results as unknown[]).length, 4);
  const settle = db.calls.find((c) => c.fn === 'ai_claude_builder_settle')!.args!;
  assertEquals(settle.p_succeeded, 2);
  assertEquals(settle.p_not_billed, 2);
  assertEquals(settle.p_usage, [{
    model: 'claude-sonnet-5-5',
    input_tokens: 101,
    output_tokens: 52,
    cache_read_input_tokens: 10,
    cache_creation_5m_input_tokens: 17,
    cache_creation_1h_input_tokens: 20,
  }]);
});

Deno.test('usage with no successes is empty and nothing is billed', () => {
  const r = usageFromResults([{ custom_id: 'x', result: { type: 'canceled' } }]);
  assertEquals(r, { usage: [], succeeded: 0, notBilled: 1 });
});

Deno.test('status, cancel and release', async () => {
  const notSent = fakeRpc({
    ai_claude_builder_batch: { data: { ok: true, status: 'reserved', anthropic_batch_id: null }, error: null },
  });
  const { api, seen } = fakeBatches();
  const status = await handleBuilder({ action: 'status', batch: BATCH }, { rpc: notSent.rpc, batches: api });
  assertEquals(status.body.status, 'reserved');
  assertEquals(seen.retrieve, 0, 'a batch never sent is not looked up at Anthropic');

  const settled = fakeRpc({
    ai_claude_builder_batch: { data: { ok: true, status: 'settled', anthropic_batch_id: 'msgbatch_01' }, error: null },
  });
  const cancel = await handleBuilder({ action: 'cancel', batch: BATCH }, { rpc: settled.rpc, batches: api });
  assertEquals(cancel.status, 409);
  assertEquals(seen.cancel, 0);

  const running = fakeRpc();
  const cancelled = await handleBuilder({ action: 'cancel', batch: BATCH }, { rpc: running.rpc, batches: api });
  assertEquals(cancelled.body.processing_status, 'canceling');

  const release = await handleBuilder({ action: 'release', batch: BATCH }, { rpc: running.rpc, batches: null });
  assertEquals(release.body.released, true);
});

Deno.test('results, status and cancel work with the switches OFF', async () => {
  const db = fakeRpc({ ai_claude_builder_state: { data: { on: false }, error: null } });
  const { api } = fakeBatches({ lines: [] });
  const result = await handleBuilder({ action: 'results', batch: BATCH }, { rpc: db.rpc, batches: api });
  assertEquals(result.status, 200);
});

Deno.test('unknown actions and batch ids are refused', async () => {
  const db = fakeRpc();
  assertEquals((await handleBuilder({ action: 'delete' }, { rpc: db.rpc, batches: null })).status, 400);
  assertEquals(
    (await handleBuilder({ action: 'status', batch: 'not-a-uuid' }, { rpc: db.rpc, batches: null })).status,
    400,
  );
  assertEquals((await handleBuilder(null, { rpc: db.rpc, batches: null })).status, 400);
});
