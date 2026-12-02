// Tests for the support webhook (MKT-103). The signing secret and every id
// here are made up. Nothing in this file talks to Stripe or a database.
import { assert, assertEquals, assertFalse } from 'jsr:@std/assert@1';
import { createHandler, type RecordResult } from './handler.ts';
import {
  constantTimeEqual,
  expectedSignature,
  type LedgerEvent,
  mapStripeEvent,
  MAX_BODY_BYTES,
  parseSignatureHeader,
  verifySignature,
} from './stripe.ts';

const SECRET = 'whsec_made_up_for_tests';
const NOW = 1_800_000_000;
const encoder = new TextEncoder();

async function sign(body: string, timestamp = NOW, secret = SECRET): Promise<string> {
  const v1 = await expectedSignature(encoder.encode(body), timestamp, secret);
  return `t=${timestamp},v1=${v1}`;
}

function charge(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: 'evt_1',
    type: 'charge.succeeded',
    created: NOW - 5,
    livemode: true,
    data: {
      object: {
        id: 'ch_1',
        amount: 500,
        amount_captured: 500,
        currency: 'usd',
        paid: true,
        captured: true,
        // Fields the function must never keep.
        customer: 'cus_secret',
        receipt_email: 'someone@example.invalid',
        billing_details: {
          name: 'A Person',
          email: 'someone@example.invalid',
          address: { line1: '1 Example Street', postal_code: '00000' },
        },
        payment_method_details: { card: { last4: '4242' } },
        ...overrides,
      },
    },
  };
}

interface Harness {
  handle: (req: Request) => Promise<Response>;
  recorded: LedgerEvent[];
  logs: { type: string; outcome: string }[];
  clock: { now: number };
}

function harness(
  options: { secret?: string | undefined; answer?: RecordResult | Error } = {},
): Harness {
  const recorded: LedgerEvent[] = [];
  const logs: { type: string; outcome: string }[] = [];
  const clock = { now: NOW };
  const secret = 'secret' in options ? options.secret : SECRET;
  const handle = createHandler({
    secret,
    record: (event) => {
      recorded.push(event);
      const answer = options.answer ?? 'recorded';
      return answer instanceof Error ? Promise.reject(answer) : Promise.resolve(answer);
    },
    nowSeconds: () => clock.now,
    log: (entry) => logs.push(entry),
  });
  return { handle, recorded, logs, clock };
}

async function post(body: string, signature?: string): Promise<Request> {
  return new Request('https://example.invalid/functions/v1/support-webhook', {
    method: 'POST',
    headers: { 'stripe-signature': signature ?? await sign(body) },
    body,
  });
}

// ---- Signature -----------------------------------------------------------

Deno.test('signature: matches Stripe’s documented scheme (HMAC-SHA256 of "t.body")', async () => {
  // Independent check of the construction with a second HMAC computation.
  const body = '{"id":"evt_x"}';
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(SECRET),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const mac = new Uint8Array(
    await crypto.subtle.sign('HMAC', key, encoder.encode(`${NOW}.${body}`)),
  );
  const hex = [...mac].map((b) => b.toString(16).padStart(2, '0')).join('');
  assertEquals(await expectedSignature(encoder.encode(body), NOW, SECRET), hex);
  assertEquals(
    await verifySignature(encoder.encode(body), `t=${NOW},v1=${hex}`, SECRET, NOW),
    'ok',
  );
});

Deno.test('signature: wrong secret, changed body and missing header are refused', async () => {
  const body = encoder.encode('{"a":1}');
  const good = await sign('{"a":1}');
  assertEquals(await verifySignature(body, good, 'whsec_other', NOW), 'mismatch');
  assertEquals(await verifySignature(encoder.encode('{"a":2}'), good, SECRET, NOW), 'mismatch');
  assertEquals(await verifySignature(body, null, SECRET, NOW), 'missing');
  assertEquals(await verifySignature(body, '', SECRET, NOW), 'missing');
});

Deno.test('signature: an old or future timestamp is refused (replay)', async () => {
  const body = encoder.encode('{"a":1}');
  const old = await sign('{"a":1}', NOW - 301);
  const future = await sign('{"a":1}', NOW + 301);
  const edge = await sign('{"a":1}', NOW - 300);
  assertEquals(await verifySignature(body, old, SECRET, NOW), 'stale');
  assertEquals(await verifySignature(body, future, SECRET, NOW), 'stale');
  assertEquals(await verifySignature(body, edge, SECRET, NOW), 'ok');
});

Deno.test('signature: malformed headers are refused; a second v1 may match', async () => {
  const body = encoder.encode('{"a":1}');
  const v1 = await expectedSignature(body, NOW, SECRET);
  for (const header of ['garbage', 't=abc,v1=' + v1, `t=${NOW}`, `v1=${v1}`, `t=${NOW},v1=xyz`]) {
    assertEquals(await verifySignature(body, header, SECRET, NOW), 'malformed', header);
  }
  // During a secret rotation Stripe sends one v1 per active secret.
  const rotated = `t=${NOW},v1=${'0'.repeat(64)},v1=${v1},v0=ignored`;
  assertEquals(await verifySignature(body, rotated, SECRET, NOW), 'ok');
  assertEquals(parseSignatureHeader(rotated)?.signatures.length, 2);
});

Deno.test('constantTimeEqual compares whole strings', () => {
  assert(constantTimeEqual('abc', 'abc'));
  assertFalse(constantTimeEqual('abc', 'abd'));
  assertFalse(constantTimeEqual('abc', 'abcd'));
});

// ---- Mapping -------------------------------------------------------------

Deno.test('mapping: a captured charge becomes a payment with no personal fields', () => {
  const mapped = mapStripeEvent(charge());
  assertEquals(mapped, {
    outcome: 'record',
    event: {
      eventId: 'evt_1',
      kind: 'payment',
      objectId: 'ch_1',
      amountMinor: 500,
      currency: 'usd',
      live: true,
      occurredAt: new Date((NOW - 5) * 1000).toISOString(),
    },
  });
  const text = JSON.stringify(mapped);
  for (const secret of ['cus_secret', 'example.invalid', 'A Person', 'Example Street', '4242']) {
    assertFalse(text.includes(secret), `${secret} must not be kept`);
  }
});

Deno.test('mapping: an uncaptured or unpaid charge is ignored', () => {
  assertEquals(mapStripeEvent(charge({ captured: false })), { outcome: 'ignore' });
  assertEquals(mapStripeEvent(charge({ paid: false })), { outcome: 'ignore' });
});

Deno.test('mapping: refunds, disputes and recurring events', () => {
  const refund = mapStripeEvent({
    ...charge({ amount_refunded: 200 }),
    id: 'evt_2',
    type: 'charge.refunded',
  });
  assert(refund.outcome === 'record');
  assertEquals([refund.event.kind, refund.event.amountMinor], ['refund', 200]);

  const dispute = (type: string) =>
    mapStripeEvent({
      id: 'evt_3',
      type,
      created: NOW,
      livemode: false,
      data: { object: { id: 'dp_1', amount: 500, currency: 'USD', charge: 'ch_1' } },
    });
  const withdrawn = dispute('charge.dispute.funds_withdrawn');
  assert(withdrawn.outcome === 'record');
  assertEquals(
    [withdrawn.event.kind, withdrawn.event.objectId, withdrawn.event.currency, withdrawn.event.live],
    ['dispute_withdrawn', 'dp_1', 'usd', false],
  );
  const reinstated = dispute('charge.dispute.funds_reinstated');
  assert(reinstated.outcome === 'record');
  assertEquals(reinstated.event.kind, 'dispute_reinstated');

  const subscription = (type: string) =>
    mapStripeEvent({
      id: 'evt_4',
      type,
      created: NOW,
      livemode: true,
      data: { object: { id: 'sub_1', currency: 'usd', customer: 'cus_secret' } },
    });
  const started = subscription('customer.subscription.created');
  assert(started.outcome === 'record');
  assertEquals([started.event.kind, started.event.amountMinor], ['recurring_started', 0]);
  const cancelled = subscription('customer.subscription.deleted');
  assert(cancelled.outcome === 'record');
  assertEquals(cancelled.event.kind, 'recurring_cancelled');
});

Deno.test('mapping: other event types are ignored, including ones that would double count', () => {
  for (
    const type of [
      'checkout.session.completed',
      'payment_intent.succeeded',
      'invoice.paid',
      'charge.dispute.created',
      'customer.created',
      'something.new',
    ]
  ) {
    assertEquals(mapStripeEvent({ ...charge(), type }), { outcome: 'ignore' }, type);
  }
});

Deno.test('mapping: a known type with missing or odd fields is invalid, not guessed', () => {
  const bad: unknown[] = [
    null,
    'text',
    [],
    {},
    { ...charge(), id: 'evt bad id' },
    { ...charge(), livemode: 'yes' },
    { ...charge(), created: 'today' },
    { ...charge(), data: {} },
    charge({ id: 42 }),
    charge({ currency: 'dollars' }),
    charge({ amount: -1, amount_captured: -1 }),
    charge({ amount: 1.5, amount_captured: 1.5 }),
    charge({ amount: '500', amount_captured: '500' }),
  ];
  for (const event of bad) {
    assertEquals(mapStripeEvent(event), { outcome: 'invalid' }, JSON.stringify(event));
  }
});

// ---- Handler -------------------------------------------------------------

Deno.test('handler: a signed payment is recorded once per call and answered 200', async () => {
  const h = harness();
  const response = await h.handle(await post(JSON.stringify(charge())));
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { received: true, recorded: true });
  assertEquals(h.recorded.length, 1);
  assertEquals(h.recorded[0].eventId, 'evt_1');
  assertEquals(h.logs, [{ type: 'charge.succeeded', outcome: 'recorded' }]);
});

Deno.test('handler: a duplicate is still answered 200 so the provider stops retrying', async () => {
  const h = harness({ answer: 'duplicate' });
  const response = await h.handle(await post(JSON.stringify(charge())));
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { received: true, recorded: false });
});

Deno.test('handler: without a signing secret nothing is read or recorded', async () => {
  for (const secret of [undefined, '']) {
    const h = harness({ secret });
    const response = await h.handle(await post(JSON.stringify(charge())));
    assertEquals(response.status, 503);
    assertEquals(await response.json(), { code: 'not_configured' });
    assertEquals(h.recorded.length, 0);
  }
});

Deno.test('handler: a bad, missing or stale signature never reaches the database', async () => {
  const body = JSON.stringify(charge());
  const cases = [
    await sign(body, NOW, 'whsec_other'),
    await sign(body + ' ', NOW),
    await sign(body, NOW - 3600),
    'garbage',
  ];
  for (const signature of cases) {
    const h = harness();
    const response = await h.handle(await post(body, signature));
    assertEquals(response.status, 400);
    assertEquals(await response.json(), { code: 'bad_signature' });
    assertEquals(h.recorded.length, 0);
    assertEquals(h.logs.length, 0);
  }
  const h = harness();
  const unsigned = new Request('https://example.invalid/', { method: 'POST', body });
  assertEquals((await h.handle(unsigned)).status, 400);
  assertEquals(h.recorded.length, 0);
});

Deno.test('handler: switch OFF answers 503 and then stops asking the database for a while', async () => {
  const h = harness({ answer: 'feature_off' });
  const first = await h.handle(await post(JSON.stringify(charge())));
  assertEquals(first.status, 503);
  assertEquals(await first.json(), { code: 'off' });
  assertEquals(h.recorded.length, 1);

  const second = await h.handle(await post(JSON.stringify(charge())));
  assertEquals(second.status, 503);
  assertEquals(h.recorded.length, 1, 'no second database call inside the window');

  h.clock.now = NOW + 31;
  const body = JSON.stringify(charge());
  await h.handle(await post(body, await sign(body, h.clock.now)));
  assertEquals(h.recorded.length, 2, 'asks again after the window');
});

Deno.test('handler: ignored events are acknowledged without a database call', async () => {
  const h = harness();
  const body = JSON.stringify({ ...charge(), type: 'checkout.session.completed' });
  const response = await h.handle(await post(body));
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { received: true, recorded: false });
  assertEquals(h.recorded.length, 0);
  assertEquals(h.logs, [{ type: 'checkout.session.completed', outcome: 'ignored' }]);
});

Deno.test('handler: an unexpected shape or a ledger refusal fails loudly (422)', async () => {
  const h = harness();
  const odd = JSON.stringify(charge({ currency: 'dollars' }));
  assertEquals((await h.handle(await post(odd))).status, 422);
  assertEquals(h.recorded.length, 0);

  const refused = harness({ answer: 'invalid' });
  assertEquals((await refused.handle(await post(JSON.stringify(charge())))).status, 422);
});

Deno.test('handler: a database failure is a 500, with no detail, so the provider retries', async () => {
  const h = harness({ answer: new Error('connection to 10.0.0.5 refused') });
  const response = await h.handle(await post(JSON.stringify(charge())));
  assertEquals(response.status, 500);
  assertEquals(await response.json(), { code: 'unavailable' });
});

Deno.test('handler: signed text that is not JSON is refused', async () => {
  const h = harness();
  const response = await h.handle(await post('not json'));
  assertEquals(response.status, 400);
  assertEquals(await response.json(), { code: 'bad_json' });
});

Deno.test('handler: only POST, and a body over the limit is refused before the signature', async () => {
  const h = harness();
  const get = new Request('https://example.invalid/', { method: 'GET' });
  assertEquals((await h.handle(get)).status, 405);

  const big = 'x'.repeat(MAX_BODY_BYTES + 1);
  const response = await h.handle(await post(big));
  assertEquals(response.status, 413);
  assertEquals(h.recorded.length, 0);
});

Deno.test('handler: logs carry the event type and outcome only', async () => {
  const h = harness();
  await h.handle(await post(JSON.stringify(charge())));
  const text = JSON.stringify(h.logs);
  for (const secret of ['evt_1', 'ch_1', '500', 'cus_secret', 'example.invalid']) {
    assertFalse(text.includes(secret), `${secret} must not be logged`);
  }
});
