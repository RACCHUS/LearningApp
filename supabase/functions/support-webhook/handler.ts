// Request handling for the support webhook, kept apart from Deno.serve so it
// can be tested without a network or a database.
import {
  type LedgerEvent,
  mapStripeEvent,
  MAX_BODY_BYTES,
  verifySignature,
} from './stripe.ts';

/** What the database answered: see public.support_record_event. */
export type RecordResult = 'recorded' | 'duplicate' | 'feature_off' | 'invalid';

export interface HandlerDeps {
  /** The endpoint's signing secret. Absent means the function is not set up. */
  secret: string | undefined;
  record: (event: LedgerEvent) => Promise<RecordResult>;
  nowSeconds: () => number;
  /** Event type and outcome only: no ids, amounts or payload. */
  log?: (entry: { type: string; outcome: string }) => void;
}

const OFF_CACHE_SECONDS = 30;

function reply(status: number, body: Record<string, unknown>): Response {
  return Response.json(body, { status, headers: { 'Cache-Control': 'no-store' } });
}

async function readLimited(req: Request): Promise<Uint8Array | null> {
  const declared = Number(req.headers.get('content-length') ?? '0');
  if (Number.isFinite(declared) && declared > MAX_BODY_BYTES) return null;
  const bytes = new Uint8Array(await req.arrayBuffer());
  return bytes.length > MAX_BODY_BYTES ? null : bytes;
}

export function createHandler(deps: HandlerDeps): (req: Request) => Promise<Response> {
  // After the database says the switch is off, refuse for a short while
  // without asking it again.
  let offUntil = 0;

  return async (req: Request): Promise<Response> => {
    if (req.method !== 'POST') return reply(405, { code: 'method_not_allowed' });
    if (!deps.secret) return reply(503, { code: 'not_configured' });

    const body = await readLimited(req);
    if (body === null) return reply(413, { code: 'too_large' });

    // Nothing is parsed, recorded or trusted before the signature holds.
    const signature = await verifySignature(
      body,
      req.headers.get('stripe-signature'),
      deps.secret,
      deps.nowSeconds(),
    );
    if (signature !== 'ok') return reply(400, { code: 'bad_signature' });

    let parsed: unknown;
    try {
      parsed = JSON.parse(new TextDecoder().decode(body));
    } catch {
      return reply(400, { code: 'bad_json' });
    }
    const type = typeof (parsed as { type?: unknown })?.type === 'string'
      ? (parsed as { type: string }).type.slice(0, 80)
      : 'unknown';

    const mapped = mapStripeEvent(parsed);
    if (mapped.outcome === 'ignore') {
      deps.log?.({ type, outcome: 'ignored' });
      return reply(200, { received: true, recorded: false });
    }
    if (mapped.outcome === 'invalid') {
      deps.log?.({ type, outcome: 'invalid' });
      return reply(422, { code: 'unexpected_event_shape' });
    }

    if (deps.nowSeconds() < offUntil) {
      deps.log?.({ type, outcome: 'off' });
      return reply(503, { code: 'off' });
    }

    let result: RecordResult;
    try {
      result = await deps.record(mapped.event);
    } catch {
      deps.log?.({ type, outcome: 'error' });
      // The provider retries a 5xx, so nothing is lost.
      return reply(500, { code: 'unavailable' });
    }
    deps.log?.({ type, outcome: result });
    if (result === 'feature_off') {
      offUntil = deps.nowSeconds() + OFF_CACHE_SECONDS;
      return reply(503, { code: 'off' });
    }
    if (result === 'invalid') return reply(422, { code: 'refused_by_ledger' });
    return reply(200, { received: true, recorded: result === 'recorded' });
  };
}
