// Request handling for excel-workbook-check, with its outside world passed in
// so it can be tested without a network, a database or secrets.
//
// Order matters here and the tests pin it:
//   1. cheap refusals (method, attempt id, declared size) before anything else;
//   2. a token issued to an outside assistant is refused (MKT-205), then the
//      learner's token is confirmed by the Auth server;
//   3. the database opens a check (gate on, attempt theirs, open, under its
//      limits) BEFORE one byte of the upload is read;
//   4. the upload is read into memory, never more than the limit, and never
//      written anywhere;
//   5. the result is reported to the database, which decides what is recorded.
// The response and the logs carry codes and counts only: no workbook content,
// no formula text, no account or attempt identifiers.

import { isOutsideClientToken } from '../_shared/outside_client.ts';
import { MAX_WORKBOOK_BYTES, readBudgetWorkbook } from './xlsx_reader.ts';
import {
  type Assessment,
  assessBudgetWorkbook,
  CHECKER_VERSION,
  CRITERIA,
  EXERCISE_ID,
  validExpectedInputs,
} from './assess.ts';

export const cors: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-attempt-id',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export interface Learner {
  userId: string;
  sessionId: string;
  /** A guest session. Guests keep the self-check; they cannot upload. */
  anonymous: boolean;
}

export interface FinishArgs {
  ticket: string;
  learner: Learner;
  checkerVersion: number;
  sha256: string;
  assessment: Assessment;
}

export interface Deps {
  /** Confirms the bearer token with the Auth server. null: not signed in. */
  identify(authorization: string): Promise<Learner | null>;
  /** public.sl_excel_check_begin. Throws when the database cannot be reached. */
  begin(attemptId: string, learner: Learner): Promise<unknown>;
  /** public.sl_excel_check_finish. Throws when the database cannot be reached. */
  finish(args: FinishArgs): Promise<unknown>;
  /** One log line. Codes and counts only. */
  note(event: string, fields: Record<string, string | number | boolean>): void;
}

function reply(status: number, body: Record<string, unknown>): Response {
  return Response.json(body, { status, headers: { ...cors, 'Cache-Control': 'no-store' } });
}

// What the database said, as an HTTP status the app can act on. The code in
// the body is the database's own reason.
const REFUSAL_STATUS: Record<string, number> = {
  feature_off: 503,
  not_configured: 503,
  session: 401,
  not_found: 404,
  stale_checker: 409,
  finished: 409,
  expired: 410,
  limit: 429,
  too_soon: 429,
};

function refusal(reason: unknown): Response {
  const code = typeof reason === 'string' && reason in REFUSAL_STATUS ? reason : 'unavailable';
  return reply(REFUSAL_STATUS[code] ?? 503, { code });
}

function asRecord(value: unknown): Record<string, unknown> | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

/** Reads at most `limit` bytes. null: the body is larger than that. */
export async function readLimited(body: ReadableStream<Uint8Array> | null, limit: number): Promise<Uint8Array | null> {
  if (body === null) return new Uint8Array(0);
  const reader = body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.length;
      if (total > limit) {
        await reader.cancel().catch(() => {});
        return null;
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }
  const out = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    out.set(chunk, offset);
    offset += chunk.length;
  }
  return out;
}

export async function sha256Hex(bytes: Uint8Array): Promise<string> {
  const digest = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes as BufferSource));
  return Array.from(digest, (b) => b.toString(16).padStart(2, '0')).join('');
}

/**
 * The session id inside an access token. Only meaningful for a token the Auth
 * server has just confirmed: this reads the claim, it does not verify anything.
 */
export function sessionIdFromToken(token: string): string | null {
  const parts = token.split('.');
  if (parts.length !== 3) return null;
  try {
    const padded = parts[1].replace(/-/g, '+').replace(/_/g, '/').padEnd(Math.ceil(parts[1].length / 4) * 4, '=');
    const claims = JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(padded), (c) => c.charCodeAt(0))));
    const session = asRecord(claims)?.session_id;
    return typeof session === 'string' && UUID.test(session) ? session.toLowerCase() : null;
  } catch {
    return null;
  }
}

function assess(bytes: Uint8Array, expected: Record<string, number>, deps: Deps): Assessment {
  try {
    return assessBudgetWorkbook(readBudgetWorkbook(bytes), expected);
  } catch {
    // The reader reports what it cannot open as a code and should never
    // throw. If it does, that is a fault here, not something the learner did:
    // say the file could not be read, which records no evidence.
    deps.note('reader_fault', { bytes: bytes.length });
    return {
      outcome: 'rejected',
      code: 'workbook_unsupported',
      criteria: CRITERIA.map((id) => ({ id, passed: null })),
    };
  }
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
  if (req.method !== 'POST') return reply(405, { code: 'method_not_allowed' });

  const attemptId = req.headers.get('x-attempt-id') ?? '';
  if (!UUID.test(attemptId)) return reply(400, { code: 'bad_request' });

  const declared = req.headers.get('content-length');
  if (declared !== null) {
    if (!/^[0-9]{1,12}$/.test(declared)) return reply(400, { code: 'bad_request' });
    if (Number(declared) > MAX_WORKBOOK_BYTES) return reply(413, { code: 'too_large' });
    if (Number(declared) === 0) return reply(400, { code: 'empty' });
  }

  const authorization = req.headers.get('authorization') ?? '';
  if (isOutsideClientToken(authorization)) return reply(403, { code: 'outside_client_not_allowed' });

  let learner: Learner | null;
  try {
    learner = await deps.identify(authorization);
  } catch {
    deps.note('identify_failed', {});
    return reply(503, { code: 'unavailable' });
  }
  if (learner === null) return reply(401, { code: 'not_signed_in' });
  if (learner.anonymous) return reply(403, { code: 'account_required' });

  let opened: Record<string, unknown> | null;
  try {
    opened = asRecord(await deps.begin(attemptId.toLowerCase(), learner));
  } catch {
    deps.note('begin_failed', {});
    return reply(503, { code: 'unavailable' });
  }
  if (opened?.status !== 'open') {
    const response = refusal(opened?.reason);
    deps.note('refused', { status: response.status, at: 'begin' });
    return response;
  }
  const ticket = opened.ticket;
  const expected = opened.expected_inputs;
  if (
    typeof ticket !== 'string' || !UUID.test(ticket) ||
    opened.exercise_id !== EXERCISE_ID || opened.checker_version !== CHECKER_VERSION ||
    !validExpectedInputs(expected)
  ) {
    // The attempt was issued for something this build does not check.
    deps.note('begin_mismatch', {});
    return reply(503, { code: 'unavailable' });
  }

  let bytes: Uint8Array | null;
  try {
    bytes = await readLimited(req.body, MAX_WORKBOOK_BYTES);
  } catch {
    // The upload was cut off. The check stays counted; nothing is recorded.
    deps.note('upload_interrupted', {});
    return reply(400, { code: 'upload_interrupted' });
  }
  if (bytes === null) {
    deps.note('too_large', {});
    return reply(413, { code: 'too_large' });
  }

  const sha256 = await sha256Hex(bytes);
  const assessment = assess(bytes, expected, deps);

  let finished: Record<string, unknown> | null;
  try {
    finished = asRecord(await deps.finish({
      ticket,
      learner,
      checkerVersion: CHECKER_VERSION,
      sha256,
      assessment,
    }));
  } catch {
    deps.note('finish_failed', {});
    return reply(503, { code: 'unavailable' });
  }
  if (finished?.status !== 'recorded') {
    const response = refusal(finished?.reason);
    deps.note('refused', { status: response.status, at: 'finish' });
    return response;
  }

  deps.note('checked', {
    outcome: assessment.outcome,
    code: assessment.code,
    bytes: bytes.length,
    evidence: finished.evidence_recorded === true,
  });
  // Built from this function's own assessment and the database's counters;
  // nothing is passed through from the upload.
  return reply(200, {
    outcome: assessment.outcome,
    code: assessment.code,
    criteria: assessment.criteria,
    evidence_recorded: finished.evidence_recorded === true,
    attempt_finished: finished.attempt_finished === true,
    checks_used: typeof finished.checks_used === 'number' ? finished.checks_used : null,
    checks_allowed: typeof finished.checks_allowed === 'number' ? finished.checks_allowed : null,
  });
}
