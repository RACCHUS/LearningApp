// excel-workbook-check: checks the Budget practice workbook a signed-in
// learner uploads from the Excel lesson (feature switch
// learning.excel_workbook_check, OFF by default).
//
// The workbook is read in memory, checked, and dropped. It is never written
// to Storage, a table, a temporary file or a log, and it is never sent
// anywhere else. What is kept is the result, a hint code and the file's
// SHA-256 fingerprint; a pass or a fail is also recorded once as verified
// evidence. See docs/product/EXCEL_WORKBOOK_CHECK.md.
//
// Needs no secrets of its own: SUPABASE_URL, SUPABASE_ANON_KEY and
// SUPABASE_SERVICE_ROLE_KEY are provided by the platform. It calls no service
// other than this project's own Auth server and database, so it costs nothing
// beyond the free Edge Function allowance.
//
// Request:  POST, the .xlsx bytes as the body (at most 1 MiB),
//           header x-attempt-id = the attempt from sl_issue_excel_budget_attempt.
// Response: {outcome, code, criteria, evidence_recorded, attempt_finished,
//            checks_used, checks_allowed}, or {code} with a non-200 status.
import { createClient } from 'jsr:@supabase/supabase-js@2.49.4';
import { handle, type Learner, sessionIdFromToken } from './handler.ts';

const url = Deno.env.get('SUPABASE_URL')!;

async function identify(authorization: string): Promise<Learner | null> {
  const token = authorization.replace(/^Bearer\s+/i, '');
  if (!token || token === authorization) return null;
  const asUser = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false },
  });
  // The Auth server checks the token and that its session still exists.
  const { data } = await asUser.auth.getUser();
  const user = data?.user;
  if (!user?.id) return null;
  const sessionId = sessionIdFromToken(token);
  if (sessionId === null) return null;
  return { userId: user.id, sessionId, anonymous: user.is_anonymous === true };
}

function admin() {
  return createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
    auth: { persistSession: false },
  });
}

Deno.serve((req) =>
  handle(req, {
    identify,
    async begin(attemptId, learner) {
      const { data, error } = await admin().rpc('sl_excel_check_begin', {
        p_attempt_id: attemptId,
        p_owner_id: learner.userId,
        p_session_id: learner.sessionId,
      });
      if (error) throw new Error(error.code ?? 'rpc_failed');
      return data;
    },
    async finish({ ticket, learner, checkerVersion, sha256, assessment }) {
      const { data, error } = await admin().rpc('sl_excel_check_finish', {
        p_ticket: ticket,
        p_owner_id: learner.userId,
        p_session_id: learner.sessionId,
        p_checker_version: checkerVersion,
        p_sha256: sha256,
        p_outcome: assessment.outcome,
        p_code: assessment.code,
        p_criteria: assessment.criteria,
      });
      if (error) throw new Error(error.code ?? 'rpc_failed');
      return data;
    },
    note(event, fields) {
      console.log(JSON.stringify({ fn: 'excel-workbook-check', event, ...fields }));
    },
  })
);
