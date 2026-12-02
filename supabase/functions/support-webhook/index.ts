// support-webhook: records verified voluntary-support payments (marketing
// plan MKT-103). Feature switch `support.donations`, OFF by default.
//
// Stripe calls this after a payment, refund or dispute on the hosted payment
// page. The function checks Stripe's signature on the exact bytes received,
// keeps only the amount, currency, time and provider ids, and asks the
// database to record them. The database refuses while the switch is OFF and
// records a repeated event once.
//
// Required secret (supabase secrets set ...):
//   STRIPE_WEBHOOK_SECRET - the signing secret of this endpoint in Stripe
//                           ("whsec_..."). Without it every request is refused.
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by the platform.
// The service role is needed because only it may call
// public.support_record_event; the key never leaves this function.
//
// Deployed with verify_jwt = false (supabase/config.toml): Stripe cannot
// attach a Supabase key. The signature is the authentication.
//
// Not yet deployed, and never run against a real Stripe account.
import { createHandler, type RecordResult } from './handler.ts';
import type { LedgerEvent } from './stripe.ts';

const TIMEOUT_MS = 8_000;
const RESULTS: readonly RecordResult[] = ['recorded', 'duplicate', 'feature_off', 'invalid'];

async function record(event: LedgerEvent): Promise<RecordResult> {
  const base = Deno.env.get('SUPABASE_URL')!.replace(/\/+$/, '');
  const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const response = await fetch(`${base}/rest/v1/rpc/support_record_event`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      apikey: key,
      Authorization: `Bearer ${key}`,
    },
    body: JSON.stringify({
      p_provider: 'stripe',
      p_event_id: event.eventId,
      p_kind: event.kind,
      p_object_id: event.objectId,
      p_amount_minor: event.amountMinor,
      p_currency: event.currency,
      p_live: event.live,
      p_occurred_at: event.occurredAt,
    }),
    signal: AbortSignal.timeout(TIMEOUT_MS),
  });
  if (!response.ok) {
    await response.body?.cancel();
    throw new Error(`support_record_event status ${response.status}`);
  }
  const answer = await response.json();
  if (!RESULTS.includes(answer)) throw new Error('unexpected ledger answer');
  return answer as RecordResult;
}

const handle = createHandler({
  secret: Deno.env.get('STRIPE_WEBHOOK_SECRET') || undefined,
  record,
  nowSeconds: () => Math.floor(Date.now() / 1000),
  log: (entry) => console.log('support-webhook', entry),
});

Deno.serve(async (req) => {
  try {
    return await handle(req);
  } catch {
    return Response.json({ code: 'unavailable' }, { status: 500 });
  }
});
