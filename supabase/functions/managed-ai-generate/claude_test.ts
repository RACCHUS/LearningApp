import { assertEquals } from 'jsr:@std/assert@1';
import { generateWithClaude } from './claude.ts';

type Seen = { url?: string; headers?: Headers; body?: Record<string, unknown>; calls: number };

function fakeFetch(
  status: number,
  body: unknown,
  seen: Seen = { calls: 0 },
  headers: Record<string, string> = {},
) {
  return (async (input: RequestInfo | URL, init?: RequestInit) => {
    seen.calls += 1;
    seen.url = String(input instanceof Request ? input.url : input);
    seen.headers = new Headers(init?.headers);
    seen.body = init?.body ? JSON.parse(String(init.body)) : undefined;
    return new Response(JSON.stringify(body), {
      status,
      headers: { 'content-type': 'application/json', ...headers },
    });
  }) as unknown as typeof fetch;
}

function message(extra: Record<string, unknown> = {}) {
  return {
    id: 'msg_1',
    type: 'message',
    role: 'assistant',
    model: 'claude-sonnet-5-5',
    content: [{ type: 'thinking', thinking: '', signature: 's' }, { type: 'text', text: 'A' }, {
      type: 'text',
      text: 'B',
    }],
    stop_reason: 'end_turn',
    stop_details: null,
    usage: {
      input_tokens: 1000,
      output_tokens: 2000,
      cache_read_input_tokens: 0,
      cache_creation_input_tokens: 0,
    },
    ...extra,
  };
}

const error = (type: string, msg: string, errorCode?: string) => ({
  type: 'error',
  error: { type, message: msg, ...(errorCode ? { details: { error_code: errorCode } } : {}) },
});

Deno.test('sends the key as a header to Anthropic with the chosen settings', async () => {
  const seen: Seen = { calls: 0 };
  const result = await generateWithClaude('write a lesson', {
    apiKey: 'test-key',
    fetchImpl: fakeFetch(200, message(), seen),
  });
  assertEquals(result.ok, true);
  if (result.ok) {
    assertEquals(result.text, 'AB');
    assertEquals(result.model, 'claude-sonnet-5-5');
  }
  assertEquals(seen.calls, 1);
  assertEquals(seen.url?.startsWith('https://api.anthropic.com/v1/messages'), true);
  assertEquals(seen.url?.includes('test-key'), false);
  assertEquals(seen.headers?.get('authorization'), 'Bearer test-key');
  assertEquals(seen.headers?.get('anthropic-beta')?.includes('server-side-fallback-2026-07-01'), true);
  assertEquals(seen.body?.model, 'claude-sonnet-5-5');
  assertEquals(seen.body?.max_tokens, 8192);
  assertEquals(seen.body?.thinking, { type: 'adaptive' });
  assertEquals(seen.body?.output_config, { effort: 'low' });
  assertEquals(seen.body?.fallbacks, 'default');
  assertEquals(seen.body?.messages, [{ role: 'user', content: 'write a lesson' }]);
});

Deno.test('Haiku is sent without the fallback option it does not support', async () => {
  const seen: Seen = { calls: 0 };
  await generateWithClaude('p', {
    apiKey: 'k',
    model: 'claude-haiku-5-5',
    effort: 'medium',
    maxOutputTokens: 4096,
    fetchImpl: fakeFetch(200, message({ model: 'claude-haiku-5-5' }), seen),
  });
  assertEquals(seen.body?.model, 'claude-haiku-5-5');
  assertEquals('fallbacks' in (seen.body ?? {}), false);
  assertEquals(seen.headers?.get('anthropic-beta') ?? '', '');
  assertEquals(seen.body?.output_config, { effort: 'medium' });
  assertEquals(seen.body?.max_tokens, 4096);
});

Deno.test('usage is reported for pricing, one entry per billed attempt', async () => {
  const plain = await generateWithClaude('p', { apiKey: 'k', fetchImpl: fakeFetch(200, message()) });
  assertEquals(plain.ok && plain.usage, [{
    model: 'claude-sonnet-5-5',
    input_tokens: 1000,
    output_tokens: 2000,
    cache_read_input_tokens: 0,
    cache_creation_input_tokens: 0,
  }]);

  const fellBack = await generateWithClaude('p', {
    apiKey: 'k',
    fetchImpl: fakeFetch(
      200,
      message({
        model: 'claude-sonnet-5',
        usage: {
          input_tokens: 900,
          output_tokens: 1500,
          cache_read_input_tokens: 0,
          cache_creation_input_tokens: 0,
          iterations: [
            {
              type: 'message',
              model: 'claude-sonnet-5-5',
              input_tokens: 900,
              output_tokens: 40,
              cache_read_input_tokens: 0,
              cache_creation_input_tokens: 0,
            },
            {
              type: 'fallback_message',
              model: 'claude-sonnet-5',
              input_tokens: 900,
              output_tokens: 1500,
              cache_read_input_tokens: 0,
              cache_creation_input_tokens: 0,
            },
          ],
        },
      }),
    ),
  });
  assertEquals(fellBack.ok && fellBack.usage.map((u) => [u.model, u.output_tokens]), [
    ['claude-sonnet-5-5', 40],
    ['claude-sonnet-5', 1500],
  ]);
});

Deno.test('a reply cut off at the token limit is still returned', async () => {
  const result = await generateWithClaude('p', {
    apiKey: 'k',
    fetchImpl: fakeFetch(
      200,
      message({ stop_reason: 'max_tokens', content: [{ type: 'text', text: '{"items":[' }] }),
    ),
  });
  assertEquals(result.ok && result.text, '{"items":[');
});

Deno.test('a refusal is blocked and still billed', async () => {
  const result = await generateWithClaude('p', {
    apiKey: 'k',
    fetchImpl: fakeFetch(
      200,
      message({ stop_reason: 'refusal', content: [], stop_details: { type: 'refusal' } }),
    ),
  });
  assertEquals(result.ok, false);
  if (!result.ok) {
    assertEquals(result.code, 'blocked');
    assertEquals(result.usage?.length, 1);
  }
});

Deno.test('an empty reply is reported as empty', async () => {
  const result = await generateWithClaude('p', {
    apiKey: 'k',
    fetchImpl: fakeFetch(200, message({ content: [{ type: 'text', text: '  ' }] })),
  });
  assertEquals(!result.ok && result.code, 'empty_reply');
});

Deno.test('errors are classified without retrying', async () => {
  const cases: Array<[number, unknown, string, Record<string, string>?]> = [
    [
      400,
      error(
        'invalid_request_error',
        'Your credit balance is too low to access the Anthropic API. Please go to Plans & Billing.',
      ),
      'credit_low',
    ],
    // Spend limits and billing problems stop Claude like a used-up credit.
    [400, error('invalid_request_error', 'You have reached your workspace spend limit.'), 'credit_low'],
    [402, error('billing_error', 'There is an issue with your billing.'), 'credit_low'],
    [
      429,
      error('rate_limit_error', 'Monthly spend cap reached.', 'enforced_spend_limit_reached'),
      'credit_low',
    ],
    [429, error('rate_limit_error', 'slow down'), 'rate_limited', { 'retry-after': '12' }],
    [401, error('authentication_error', 'invalid x-api-key'), 'misconfigured'],
    [403, error('permission_error', 'no access'), 'misconfigured'],
    [404, error('not_found_error', 'model'), 'misconfigured'],
    [400, error('invalid_request_error', 'bad field'), 'misconfigured'],
    [500, error('api_error', 'oops'), 'provider_busy'],
    [529, error('overloaded_error', 'overloaded'), 'provider_busy'],
  ];
  for (const [status, body, code, headers] of cases) {
    const seen: Seen = { calls: 0 };
    const result = await generateWithClaude('p', {
      apiKey: 'k',
      fetchImpl: fakeFetch(status, body, seen, headers),
    });
    assertEquals(!result.ok && (result.code as string), code, `status ${status}`);
    assertEquals(!result.ok && result.usage, undefined, `status ${status} is not billed`);
    assertEquals(seen.calls, 1, `status ${status} is tried once`);
    if (code === 'rate_limited') assertEquals(!result.ok && result.retryAfterSeconds, 12);
  }
});

Deno.test('no connection is a network failure', async () => {
  const result = await generateWithClaude('p', {
    apiKey: 'k',
    fetchImpl: (() => Promise.reject(new TypeError('offline'))) as unknown as typeof fetch,
  });
  assertEquals(!result.ok && result.code, 'network');
});
