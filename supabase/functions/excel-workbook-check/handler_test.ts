// deno test --allow-read supabase/functions/excel-workbook-check/
// The request handler with a fake Auth server and database: what is refused
// before the upload is read, what reaches the database, and what never leaves.
import { assert, assertEquals } from 'jsr:@std/assert@1';
import { cors, type Deps, type FinishArgs, handle, type Learner, readLimited, sessionIdFromToken, sha256Hex } from './handler.ts';
import { MAX_WORKBOOK_BYTES } from './xlsx_reader.ts';
import { EXPECTED, minimalWorkbook, sheetXml } from './test_zip.ts';

const ATTEMPT = '11111111-1111-4111-8111-111111111111';
const TICKET = '22222222-2222-4222-8222-222222222222';
const USER = '33333333-3333-4333-8333-333333333333';
const SESSION = '44444444-4444-4444-8444-444444444444';
const LEARNER: Learner = { userId: USER, sessionId: SESSION, anonymous: false };

interface World {
  deps: Deps;
  calls: string[];
  begun: { attemptId: string; learner: Learner }[];
  finished: FinishArgs[];
  notes: { event: string; fields: Record<string, unknown> }[];
}

function world(options: {
  learner?: Learner | null;
  begin?: unknown | (() => never);
  finish?: unknown | (() => never);
} = {}): World {
  const w: World = { calls: [], begun: [], finished: [], notes: [], deps: undefined as unknown as Deps };
  w.deps = {
    identify() {
      w.calls.push('identify');
      return Promise.resolve(options.learner === undefined ? LEARNER : options.learner);
    },
    begin(attemptId, learner) {
      w.calls.push('begin');
      w.begun.push({ attemptId, learner });
      if (typeof options.begin === 'function') options.begin();
      return Promise.resolve('begin' in options ? options.begin : {
        status: 'open',
        ticket: TICKET,
        exercise_id: 'excel-budget-total-v1',
        checker_version: 2,
        expected_inputs: EXPECTED,
        checks_used: 1,
        checks_allowed: 5,
      });
    },
    finish(args) {
      w.calls.push('finish');
      w.finished.push(args);
      if (typeof options.finish === 'function') options.finish();
      const conclusive = args.assessment.outcome === 'pass' || args.assessment.outcome === 'fail';
      return Promise.resolve('finish' in options ? options.finish : {
        status: 'recorded',
        attempt_id: ATTEMPT,
        outcome: args.assessment.outcome,
        code: args.assessment.code,
        criteria: args.assessment.criteria,
        evidence_recorded: conclusive,
        attempt_finished: conclusive,
        checks_used: 1,
        checks_allowed: 5,
      });
    },
    note(event, fields) {
      w.notes.push({ event, fields });
    },
  };
  return w;
}

function upload(bytes: Uint8Array, headers: Record<string, string> = {}): Request {
  return new Request('https://example.invalid/functions/v1/excel-workbook-check', {
    method: 'POST',
    headers: {
      authorization: 'Bearer token',
      'x-attempt-id': ATTEMPT,
      'content-length': String(bytes.length),
      ...headers,
    },
    body: bytes as BodyInit,
  });
}

/** A body that counts how much of it was asked for. */
function countingBody(chunk: Uint8Array, chunks: number): { stream: ReadableStream<Uint8Array>; pulled: () => number } {
  let pulled = 0;
  const stream = new ReadableStream<Uint8Array>({
    pull(controller) {
      if (pulled >= chunks) return controller.close();
      pulled++;
      controller.enqueue(chunk);
    },
  }, { highWaterMark: 0 });
  return { stream, pulled: () => pulled };
}

async function json(response: Response): Promise<Record<string, unknown>> {
  return await response.json();
}

Deno.test('preflight allows the attempt header and reads nothing', async () => {
  const w = world();
  const response = await handle(new Request('https://example.invalid/', { method: 'OPTIONS' }), w.deps);
  assertEquals(response.status, 204);
  assert(response.headers.get('access-control-allow-headers')!.includes('x-attempt-id'));
  assertEquals(w.calls, []);
});

Deno.test('only POST is accepted', async () => {
  const w = world();
  const response = await handle(new Request('https://example.invalid/', { method: 'GET' }), w.deps);
  assertEquals(response.status, 405);
  assertEquals(w.calls, []);
});

Deno.test('a missing or malformed attempt id is refused before anyone is asked', async () => {
  for (const value of ['', 'abc', `${ATTEMPT}0`, "' OR 1=1 --"]) {
    const w = world();
    const response = await handle(upload(minimalWorkbook(), { 'x-attempt-id': value }), w.deps);
    assertEquals(response.status, 400);
    assertEquals(await json(response), { code: 'bad_request' });
    assertEquals(w.calls, []);
  }
});

Deno.test('a declared size over the limit is refused before anyone is asked', async () => {
  const w = world();
  const { stream, pulled } = countingBody(new Uint8Array(1024), 4096);
  const response = await handle(
    new Request('https://example.invalid/', {
      method: 'POST',
      headers: { authorization: 'Bearer token', 'x-attempt-id': ATTEMPT, 'content-length': String(MAX_WORKBOOK_BYTES + 1) },
      body: stream,
    }),
    w.deps,
  );
  assertEquals(response.status, 413);
  assertEquals(await json(response), { code: 'too_large' });
  assertEquals(w.calls, []);
  assertEquals(pulled(), 0);
});

Deno.test('a declared size that is empty or not a number is refused', async () => {
  for (const [value, code] of [['0', 'empty'], ['-5', 'bad_request'], ['1e3', 'bad_request']]) {
    const w = world();
    const response = await handle(upload(minimalWorkbook(), { 'content-length': value }), w.deps);
    assertEquals(response.status, 400);
    assertEquals(await json(response), { code });
    assertEquals(w.calls, []);
  }
});

Deno.test('signed out: refused, no check is opened', async () => {
  const w = world({ learner: null });
  const response = await handle(upload(minimalWorkbook()), w.deps);
  assertEquals(response.status, 401);
  assertEquals(await json(response), { code: 'not_signed_in' });
  assertEquals(w.calls, ['identify']);
});

Deno.test("an outside assistant's token: refused before anyone is asked", async () => {
  const bearer = (claims: Record<string, unknown>) => `Bearer e30.${btoa(JSON.stringify(claims))}.signature`;
  const outside = world();
  const refused = await handle(
    upload(minimalWorkbook(), { authorization: bearer({ session_id: SESSION, client_id: 'assistant' }) }),
    outside.deps,
  );
  assertEquals(refused.status, 403);
  assertEquals(await refused.json(), { code: 'outside_client_not_allowed' });
  assertEquals(outside.calls, []);

  // The same token without the claim is an ordinary session.
  const ordinary = world();
  const response = await handle(
    upload(minimalWorkbook(), { authorization: bearer({ session_id: SESSION }) }),
    ordinary.deps,
  );
  await response.body?.cancel();
  assertEquals(ordinary.calls[0], 'identify');
});

Deno.test('a guest session: refused, no check is opened', async () => {
  const w = world({ learner: { ...LEARNER, anonymous: true } });
  const response = await handle(upload(minimalWorkbook()), w.deps);
  assertEquals(response.status, 403);
  assertEquals(await json(response), { code: 'account_required' });
  assertEquals(w.calls, ['identify']);
});

Deno.test('every database refusal is passed on, and the upload is not read', async () => {
  const expected: Record<string, number> = {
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
  for (const [reason, status] of Object.entries(expected)) {
    const w = world({ begin: { status: 'refused', reason } });
    const { stream, pulled } = countingBody(new Uint8Array(1024), 8);
    const response = await handle(
      new Request('https://example.invalid/', {
        method: 'POST',
        headers: { authorization: 'Bearer token', 'x-attempt-id': ATTEMPT },
        body: stream,
      }),
      w.deps,
    );
    assertEquals(response.status, status, reason);
    assertEquals(await json(response), { code: reason });
    assertEquals(w.calls, ['identify', 'begin']);
    assertEquals(pulled(), 0, `${reason}: the upload must not be read`);
  }
});

Deno.test('an unknown refusal, or no answer at all, is "unavailable"', async () => {
  for (const begin of [{ status: 'refused', reason: 'DROP TABLE' }, { status: 'refused' }, null, 'open', []]) {
    const w = world({ begin });
    const response = await handle(upload(minimalWorkbook()), w.deps);
    assertEquals(response.status, 503);
    assertEquals(await json(response), { code: 'unavailable' });
    assertEquals(w.calls.includes('finish'), false);
  }
});

Deno.test('the database being unreachable is "unavailable", and nothing is read or recorded', async () => {
  const w = world({
    begin: () => {
      throw new Error('connection refused to db.internal:5432');
    },
  });
  const response = await handle(upload(minimalWorkbook()), w.deps);
  assertEquals(response.status, 503);
  assertEquals(await json(response), { code: 'unavailable' });
  assertEquals(w.calls, ['identify', 'begin']);
});

Deno.test('an attempt issued for another exercise or checker is not checked', async () => {
  const open = { status: 'open', ticket: TICKET, exercise_id: 'excel-budget-total-v1', checker_version: 2, expected_inputs: EXPECTED };
  const wrong = [
    { ...open, exercise_id: 'excel-other-v1' },
    { ...open, checker_version: 1 },
    { ...open, ticket: 'not-a-ticket' },
    { ...open, expected_inputs: { ...EXPECTED, C9: '90' } },
    { ...open, expected_inputs: { C2: 20 } },
  ];
  for (const begin of wrong) {
    const w = world({ begin });
    const response = await handle(upload(minimalWorkbook()), w.deps);
    assertEquals(response.status, 503);
    assertEquals(await json(response), { code: 'unavailable' });
    assertEquals(w.calls, ['identify', 'begin']);
  }
});

Deno.test('a correct workbook: the database is told "pass", with the file fingerprint', async () => {
  const bytes = minimalWorkbook();
  const w = world();
  const response = await handle(upload(bytes), w.deps);
  assertEquals(response.status, 200);
  assertEquals(await json(response), {
    outcome: 'pass',
    code: 'ok',
    criteria: [
      { id: 'sheet', passed: true },
      { id: 'amounts', passed: true },
      { id: 'formula', passed: true },
      { id: 'range', passed: true },
    ],
    evidence_recorded: true,
    attempt_finished: true,
    checks_used: 1,
    checks_allowed: 5,
  });
  assertEquals(w.calls, ['identify', 'begin', 'finish']);
  assertEquals(w.begun, [{ attemptId: ATTEMPT, learner: LEARNER }]);
  assertEquals(w.finished.length, 1);
  assertEquals(w.finished[0].ticket, TICKET);
  assertEquals(w.finished[0].learner, LEARNER);
  assertEquals(w.finished[0].checkerVersion, 2);
  assertEquals(w.finished[0].sha256, await sha256Hex(bytes));
  assertEquals(w.finished[0].assessment.outcome, 'pass');
  assertEquals(response.headers.get('cache-control'), 'no-store');
  assertEquals(response.headers.get('access-control-allow-origin'), cors['Access-Control-Allow-Origin']);
});

Deno.test('a typed total: the database is told "fail"', async () => {
  const w = world();
  const response = await handle(upload(minimalWorkbook({ sheet: sheetXml('<c r="C10"><v>440</v></c>') })), w.deps);
  const body = await json(response);
  assertEquals([response.status, body.outcome, body.code, body.evidence_recorded], [200, 'fail', 'total_typed', true]);
  assertEquals(w.finished[0].assessment.code, 'total_typed');
});

Deno.test('amounts from another attempt: a hint, not evidence', async () => {
  const w = world({
    begin: {
      status: 'open',
      ticket: TICKET,
      exercise_id: 'excel-budget-total-v1',
      checker_version: 2,
      expected_inputs: { ...EXPECTED, C2: 21 },
    },
  });
  const response = await handle(upload(minimalWorkbook()), w.deps);
  const body = await json(response);
  assertEquals([response.status, body.outcome, body.code, body.evidence_recorded, body.attempt_finished], [
    200,
    'setup',
    'amounts_different',
    false,
    false,
  ]);
});

Deno.test('something that is not a workbook: reported as rejected, never thrown', async () => {
  const w = world();
  const junk = new TextEncoder().encode('<html><body>=SUM(C2:C9) not a workbook</body></html>');
  const response = await handle(upload(junk), w.deps);
  const body = await json(response);
  assertEquals([response.status, body.outcome, body.code, body.evidence_recorded], [200, 'rejected', 'not_xlsx', false]);
  assertEquals(w.finished[0].assessment.criteria.every((c) => c.passed === null), true);
});

Deno.test('a body larger than it claimed: reading stops at the limit and nothing is recorded', async () => {
  const w = world();
  const chunk = new Uint8Array(64 * 1024);
  const { stream, pulled } = countingBody(chunk, 4096);
  const response = await handle(
    new Request('https://example.invalid/', {
      method: 'POST',
      headers: { authorization: 'Bearer token', 'x-attempt-id': ATTEMPT },
      body: stream,
    }),
    w.deps,
  );
  assertEquals(response.status, 413);
  assertEquals(await json(response), { code: 'too_large' });
  assertEquals(w.calls, ['identify', 'begin']);
  // 16 chunks fill the megabyte; the 17th proves it is over.
  assert(pulled() <= MAX_WORKBOOK_BYTES / chunk.length + 2, `read ${pulled()} chunks`);
});

Deno.test('an upload that breaks off: nothing is recorded', async () => {
  const w = world();
  const stream = new ReadableStream<Uint8Array>({
    pull(controller) {
      controller.error(new Error('client went away'));
    },
  });
  const response = await handle(
    new Request('https://example.invalid/', {
      method: 'POST',
      headers: { authorization: 'Bearer token', 'x-attempt-id': ATTEMPT },
      body: stream,
    }),
    w.deps,
  );
  assertEquals(response.status, 400);
  assertEquals(await json(response), { code: 'upload_interrupted' });
  assertEquals(w.calls, ['identify', 'begin']);
});

Deno.test('the database refusing the result is passed on', async () => {
  for (const [reason, status] of [['expired', 410], ['feature_off', 503], ['finished', 409], ['invalid_result', 503]] as const) {
    const w = world({ finish: { status: 'refused', reason } });
    const response = await handle(upload(minimalWorkbook()), w.deps);
    assertEquals(response.status, status, reason);
    assertEquals(await json(response), { code: reason === 'invalid_result' ? 'unavailable' : reason });
  }
});

Deno.test('the database failing while recording is "unavailable", without its message', async () => {
  const w = world({
    finish: () => {
      throw new Error('duplicate key value violates unique constraint "learning_events_pkey"');
    },
  });
  const response = await handle(upload(minimalWorkbook()), w.deps);
  assertEquals(response.status, 503);
  assertEquals(await json(response), { code: 'unavailable' });
});

Deno.test('the response is built here: nothing extra from the database or the file is passed through', async () => {
  const w = world({
    finish: {
      status: 'recorded',
      attempt_id: ATTEMPT,
      outcome: 'fail',
      code: 'something_else',
      criteria: 'not what was assessed',
      evidence_recorded: true,
      attempt_finished: true,
      checks_used: 3,
      checks_allowed: 5,
      expected_inputs: EXPECTED,
      owner_id: USER,
    },
  });
  const response = await handle(upload(minimalWorkbook()), w.deps);
  const body = await json(response);
  assertEquals(Object.keys(body).sort(), [
    'attempt_finished',
    'checks_allowed',
    'checks_used',
    'code',
    'criteria',
    'evidence_recorded',
    'outcome',
  ]);
  assertEquals([body.outcome, body.code, body.checks_used], ['pass', 'ok', 3]);
});

Deno.test('logs carry codes and counts only', async () => {
  const marker = 'PRIVATE_NOTE_IN_WORKBOOK';
  const sheet = sheetXml('=SUM(C2:C9)').replace('<t>Amount</t>', `<t>${marker}</t>`);
  const bytes = minimalWorkbook({ sheet });
  const runs = [
    world(),
    world({ begin: { status: 'refused', reason: 'limit' } }),
    world({ finish: { status: 'refused', reason: 'expired' } }),
  ];
  for (const w of runs) {
    const response = await handle(upload(bytes), w.deps);
    const text = JSON.stringify(w.notes) + JSON.stringify(await json(response));
    for (const secret of [marker, USER, SESSION, ATTEMPT, TICKET, 'SUM(', await sha256Hex(bytes), 'token']) {
      assertEquals(text.includes(secret), false, `"${secret}" must not appear in ${text}`);
    }
    assert(w.notes.length >= 1);
  }
  assertEquals(runs[0].notes, [{ event: 'checked', fields: { outcome: 'pass', code: 'ok', bytes: bytes.length, evidence: true } }]);
});

Deno.test('readLimited returns the bytes up to the limit and null beyond it', async () => {
  const body = (n: number) => new Response(new Uint8Array(n)).body;
  assertEquals((await readLimited(body(10), 10))!.length, 10);
  assertEquals(await readLimited(body(11), 10), null);
  assertEquals((await readLimited(null, 10))!.length, 0);
});

Deno.test('sha256Hex matches a known value', async () => {
  assertEquals(
    await sha256Hex(new TextEncoder().encode('abc')),
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
  );
});

Deno.test('sessionIdFromToken reads the session claim and nothing else', () => {
  const token = (claims: unknown) =>
    `e30.${btoa(JSON.stringify(claims)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')}.sig`;
  assertEquals(sessionIdFromToken(token({ session_id: SESSION, sub: USER })), SESSION);
  assertEquals(sessionIdFromToken(token({ session_id: SESSION.toUpperCase() })), SESSION);
  assertEquals(sessionIdFromToken(token({ session_id: 'nope' })), null);
  assertEquals(sessionIdFromToken(token({ sub: USER })), null);
  assertEquals(sessionIdFromToken(token([SESSION])), null);
  assertEquals(sessionIdFromToken('only.two'), null);
  assertEquals(sessionIdFromToken('a.%%%.c'), null);
  assertEquals(sessionIdFromToken(''), null);
});
