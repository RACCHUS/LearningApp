// Stripe webhook helpers for voluntary support (marketing plan MKT-103).
// Pure functions: signature check and the mapping from a Stripe event to one
// ledger row. Written from Stripe's published webhook documentation
// (https://docs.stripe.com/webhooks#verify-manually). NOT yet run against a
// real Stripe account.
//
// Only the fields named here are read. Customer, billing, email, card and
// address fields are never read, logged or stored.

export const TOLERANCE_SECONDS = 300;
export const MAX_BODY_BYTES = 262_144;

export type LedgerKind =
  | 'payment'
  | 'refund'
  | 'dispute_withdrawn'
  | 'dispute_reinstated'
  | 'recurring_started'
  | 'recurring_cancelled';

export interface LedgerEvent {
  eventId: string;
  kind: LedgerKind;
  objectId: string;
  /** Smallest currency unit. For a refund: the running total on the charge. */
  amountMinor: number;
  currency: string;
  live: boolean;
  occurredAt: string;
}

export type SignatureResult = 'ok' | 'missing' | 'malformed' | 'stale' | 'mismatch';

export type Mapped =
  | { outcome: 'record'; event: LedgerEvent }
  | { outcome: 'ignore' }
  | { outcome: 'invalid' };

const ID_PATTERN = /^[A-Za-z0-9_]{1,255}$/;
const CURRENCY_PATTERN = /^[A-Za-z]{3}$/;
const HEX_SHA256 = /^[0-9a-f]{64}$/;

export function parseSignatureHeader(
  header: string,
): { timestamp: number; signatures: string[] } | null {
  let timestamp: number | undefined;
  const signatures: string[] = [];
  for (const part of header.split(',')) {
    const at = part.indexOf('=');
    if (at < 1) return null;
    const key = part.slice(0, at).trim();
    const value = part.slice(at + 1).trim();
    if (key === 't') {
      if (!/^[0-9]{1,12}$/.test(value)) return null;
      timestamp = Number(value);
    } else if (key === 'v1') {
      if (!HEX_SHA256.test(value)) return null;
      signatures.push(value);
    }
    // Other schemes (for example v0) are ignored, as Stripe advises.
  }
  if (timestamp === undefined || signatures.length === 0) return null;
  return { timestamp, signatures };
}

function toHex(bytes: Uint8Array): string {
  let out = '';
  for (const byte of bytes) out += byte.toString(16).padStart(2, '0');
  return out;
}

/** Compares two strings without stopping at the first difference. */
export function constantTimeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export async function expectedSignature(
  body: Uint8Array,
  timestamp: number,
  secret: string,
): Promise<string> {
  const encoder = new TextEncoder();
  const prefix = encoder.encode(`${timestamp}.`);
  const signed = new Uint8Array(prefix.length + body.length);
  signed.set(prefix, 0);
  signed.set(body, prefix.length);
  const key = await crypto.subtle.importKey(
    'raw',
    encoder.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  return toHex(new Uint8Array(await crypto.subtle.sign('HMAC', key, signed)));
}

/**
 * Checks the `Stripe-Signature` header against the exact bytes received.
 * A timestamp more than `tolerance` seconds from now is refused, which stops
 * an old captured request from being replayed.
 */
export async function verifySignature(
  body: Uint8Array,
  header: string | null,
  secret: string,
  nowSeconds: number,
  tolerance: number = TOLERANCE_SECONDS,
): Promise<SignatureResult> {
  if (!header) return 'missing';
  const parsed = parseSignatureHeader(header);
  if (!parsed) return 'malformed';
  if (Math.abs(nowSeconds - parsed.timestamp) > tolerance) return 'stale';
  const expected = await expectedSignature(body, parsed.timestamp, secret);
  let match = false;
  for (const candidate of parsed.signatures) {
    if (constantTimeEqual(candidate, expected)) match = true;
  }
  return match ? 'ok' : 'mismatch';
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function amount(value: unknown): number | null {
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= 0
    ? value
    : null;
}

/**
 * Turns one verified Stripe event into a ledger row, or says to ignore it.
 * `invalid` means a known event type arrived without the fields it needs;
 * the caller reports that as a failure so it shows up in Stripe's dashboard.
 */
export function mapStripeEvent(raw: unknown): Mapped {
  if (!isRecord(raw)) return { outcome: 'invalid' };
  const { id, type, created, livemode, data } = raw;
  if (typeof type !== 'string') return { outcome: 'invalid' };

  let kind: LedgerKind;
  switch (type) {
    case 'charge.succeeded':
      kind = 'payment';
      break;
    case 'charge.refunded':
      kind = 'refund';
      break;
    case 'charge.dispute.funds_withdrawn':
      kind = 'dispute_withdrawn';
      break;
    case 'charge.dispute.funds_reinstated':
      kind = 'dispute_reinstated';
      break;
    case 'customer.subscription.created':
      kind = 'recurring_started';
      break;
    case 'customer.subscription.deleted':
      kind = 'recurring_cancelled';
      break;
    default:
      return { outcome: 'ignore' };
  }

  if (typeof id !== 'string' || !ID_PATTERN.test(id)) return { outcome: 'invalid' };
  if (typeof livemode !== 'boolean') return { outcome: 'invalid' };
  if (typeof created !== 'number' || !Number.isSafeInteger(created) || created <= 0) {
    return { outcome: 'invalid' };
  }
  const object = isRecord(data) ? data.object : undefined;
  if (!isRecord(object)) return { outcome: 'invalid' };
  if (typeof object.id !== 'string' || !ID_PATTERN.test(object.id)) {
    return { outcome: 'invalid' };
  }
  if (typeof object.currency !== 'string' || !CURRENCY_PATTERN.test(object.currency)) {
    return { outcome: 'invalid' };
  }

  let amountMinor: number | null;
  if (kind === 'payment') {
    // An authorisation that was never captured moved no money.
    if (object.paid !== true || object.captured !== true) return { outcome: 'ignore' };
    amountMinor = amount(object.amount_captured) ?? amount(object.amount);
  } else if (kind === 'refund') {
    amountMinor = amount(object.amount_refunded);
  } else if (kind === 'dispute_withdrawn' || kind === 'dispute_reinstated') {
    amountMinor = amount(object.amount);
  } else {
    amountMinor = 0;
  }
  if (amountMinor === null) return { outcome: 'invalid' };

  return {
    outcome: 'record',
    event: {
      eventId: id,
      kind,
      objectId: object.id,
      amountMinor,
      currency: object.currency.toLowerCase(),
      live: livemode,
      occurredAt: new Date(created * 1000).toISOString(),
    },
  };
}
