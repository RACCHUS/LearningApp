-- Software learning plan, Phases 1 and 2: check an uploaded Excel workbook and
-- record the result as evidence (docs/product/EXCEL_WORKBOOK_CHECK.md).
--
-- The earlier Excel migrations (20261110230000 .. 20261111020000) prepared a
-- path in which the workbook is stored in a private bucket and processed later
-- by a separate host. That host was never built, and nothing was ever stored.
-- This migration adds the path that is released instead: the workbook is
-- checked in memory by the `excel-workbook-check` Edge Function and is never
-- written anywhere. Only the result and a SHA-256 fingerprint are kept.
--
-- * New gate `learning.excel_workbook_check`, default OFF, not release-ready.
--   While it is off nothing here issues an attempt, opens a check or records
--   anything, and the function is refused before it reads the upload.
-- * One attempt has one set of server-issued amounts and at most five checks.
--   The first check that is conclusive (pass or fail) finishes the attempt and
--   is recorded exactly once. "Put this right first", "could not check" and
--   "could not open the file" record nothing and leave the attempt open.
-- * The record is one row in the existing ledger (public.learning_events) and
--   one update of the existing projection (public.user_concept_state), with
--   the same arithmetic public.record_events uses. No second ledger, no new
--   scale. The row is written only by software_learning_private
--   .record_verified_activity_evidence; a trigger refuses the reserved event
--   type, the `server_verified` trust mark and the reserved key prefix from
--   every other writer, including a client calling public.record_events.
-- * The storage-based functions and the empty private bucket are left as they
--   are: unused, service-only, and unable to run without a host.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('learning.excel_workbook_check', 'Excel workbook check', 'Learning', 'release', false, 'experimental', false,
  'A signed-in learner may upload the Budget practice workbook from the Excel lesson to have its total formula checked; the file is checked in memory and not stored, and a pass or fail is recorded as verified evidence. Off: the lesson keeps its self-check and nothing can be uploaded')
ON CONFLICT (feature_key) DO NOTHING;

-- ---------------------------------------------------------------- state ---

ALTER TABLE public.software_learning_attempts
  DROP CONSTRAINT software_learning_attempts_checker_version_check;
ALTER TABLE public.software_learning_attempts
  ADD CONSTRAINT software_learning_attempts_checker_version_check
    CHECK (checker_version IN (1, 2)),
  ALTER COLUMN checker_version SET DEFAULT 2,
  ADD COLUMN check_count smallint NOT NULL DEFAULT 0,
  ADD COLUMN last_check_at timestamptz,
  ADD COLUMN check_outcome text,
  ADD COLUMN check_code text,
  ADD COLUMN check_criteria jsonb,
  ADD COLUMN evidence_event_id uuid,
  ADD COLUMN evidence_recorded_at timestamptz,
  ADD CONSTRAINT sl_excel_check_count_check
    CHECK (check_count BETWEEN 0 AND 5),
  ADD CONSTRAINT sl_excel_check_outcome_check
    CHECK (check_outcome IS NULL OR check_outcome IN
      ('pass', 'fail', 'setup', 'inconclusive', 'rejected')),
  ADD CONSTRAINT sl_excel_check_code_check
    CHECK (check_code IS NULL OR check_code ~ '^[a-z][a-z0-9_]{0,47}$'),
  ADD CONSTRAINT sl_excel_check_criteria_check
    CHECK (check_criteria IS NULL OR
      (jsonb_typeof(check_criteria) = 'array' AND pg_column_size(check_criteria) <= 1024)),
  ADD CONSTRAINT sl_excel_evidence_complete_check
    CHECK ((evidence_event_id IS NULL) = (evidence_recorded_at IS NULL)),
  -- Evidence exists for a finished attempt with a conclusive result, only.
  ADD CONSTRAINT sl_excel_evidence_requires_conclusive_check
    CHECK (evidence_event_id IS NULL OR
      (status = 'processed' AND check_outcome IN ('pass', 'fail')));

COMMENT ON COLUMN public.software_learning_attempts.check_count IS
  'Checks opened for this attempt (at most 5). Counted when a check opens, so an abandoned upload still uses one';
COMMENT ON COLUMN public.software_learning_attempts.check_outcome IS
  'Result of the latest check. Only pass and fail are evidence';
COMMENT ON COLUMN public.software_learning_attempts.check_code IS
  'Stable hint code for the latest check; never workbook content';
COMMENT ON COLUMN public.software_learning_attempts.evidence_event_id IS
  'The single public.learning_events row this attempt produced, if it reached a conclusive result';

-- ------------------------------------------------------------- evidence ---

-- Refuses a verified-evidence row from anyone but the one trusted writer.
-- Ordinary events for the same concept are untouched: the client-scored
-- ledger keeps working as before, and only this type carries the trust mark.
--
-- The writer names the exact row id it is about to insert in a private table
-- and removes the name again in the same transaction, so the table is empty
-- at rest. No API role can read or write it, and public.record_events never
-- does. A verified row can be inserted once and never changed.
CREATE TABLE software_learning_private.verified_event_grants (
  event_id uuid PRIMARY KEY,
  granted_at timestamptz NOT NULL DEFAULT pg_catalog.now()
);
ALTER TABLE software_learning_private.verified_event_grants ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE software_learning_private.verified_event_grants
  FROM PUBLIC, anon, authenticated, service_role;
COMMENT ON TABLE software_learning_private.verified_event_grants IS
  'Transient: the id of the one verified learning event its writer is inserting right now. Empty outside that transaction';

CREATE FUNCTION private.guard_verified_learning_events()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  -- The key and session prefixes are reserved too, so a client cannot occupy
  -- the slot an attempt's evidence will be written to. The key is read by
  -- name from the row as JSON because supabase/tests rebuilds this table from
  -- its first shape, which has no such column.
  IF NEW.event_type = 'verified_activity_evidence'
     OR NEW.metadata ->> 'trust' = 'server_verified'
     OR (pg_catalog.to_jsonb(NEW) ->> 'idempotency_key') LIKE 'verified:%'
     OR NEW.session_id LIKE 'verified:%'
     OR (TG_OP = 'UPDATE' AND OLD.event_type = 'verified_activity_evidence')
  THEN
    IF TG_OP <> 'INSERT'
       OR NEW.event_type <> 'verified_activity_evidence'
       OR NOT EXISTS (
         SELECT 1 FROM software_learning_private.verified_event_grants g
          WHERE g.event_id = NEW.id)
    THEN
      RAISE EXCEPTION 'verified_evidence_is_server_only' USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION private.guard_verified_learning_events() FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER trg_guard_verified_learning_events
  BEFORE INSERT OR UPDATE ON public.learning_events
  FOR EACH ROW EXECUTE FUNCTION private.guard_verified_learning_events();

-- The one writer of verified activity evidence. A file check uses it today; a
-- server-verified simulation would call the same function with source kind
-- 'simulation' and get the same row shape. Returns the event id; a second
-- call for the same attempt returns the first id and changes nothing.
--
-- The envelope keys in metadata are those of
-- tool/software_learning/shared_evidence.py, with trust and can_award_skill
-- set by this function and never taken from a caller.
CREATE FUNCTION software_learning_private.record_verified_activity_evidence(
  p_user_id uuid,
  p_source_kind text,
  p_activity_id text,
  p_activity_version integer,
  p_attempt_id uuid,
  p_concept_slug text,
  p_passed boolean,
  p_assistance_mode text,
  p_software_context text,
  p_artifact_sha256 text,
  p_hints_used integer
)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_now timestamptz := pg_catalog.now();
  v_key text;
  v_session text;
  v_event_id uuid;
  v_concept_id uuid;
  v_score real;
  v_response jsonb;
  v_metadata jsonb;
  v_digest text;
BEGIN
  IF p_user_id IS NULL OR p_attempt_id IS NULL OR p_passed IS NULL
     OR p_source_kind IS NULL OR p_source_kind NOT IN ('file_assessment', 'simulation')
     OR p_activity_id IS NULL OR p_activity_id !~ '^[a-z][a-z0-9]*(-[a-z0-9]+)*$'
     OR pg_catalog.char_length(p_activity_id) > 96
     OR p_activity_version IS NULL OR p_activity_version NOT BETWEEN 1 AND 99
     OR p_assistance_mode IS NULL OR p_assistance_mode NOT IN ('independent', 'hinted', 'guided')
     OR (p_software_context IS NOT NULL AND p_software_context !~ '^[a-z][a-z0-9-]{0,47}$')
     OR (p_artifact_sha256 IS NOT NULL AND p_artifact_sha256 !~ '^[a-f0-9]{64}$')
     OR (p_source_kind = 'file_assessment' AND p_artifact_sha256 IS NULL)
     OR p_hints_used IS NULL OR p_hints_used NOT BETWEEN 0 AND 99
  THEN
    RAISE EXCEPTION 'invalid_verified_evidence' USING ERRCODE = '22023';
  END IF;

  SELECT c.id INTO v_concept_id
    FROM public.knowledge_concepts c
   WHERE c.slug = p_concept_slug AND c.status = 'active';
  IF v_concept_id IS NULL THEN
    RAISE EXCEPTION 'evidence_concept_missing' USING ERRCODE = '55000';
  END IF;

  v_key := 'verified:' || p_source_kind || ':' || p_attempt_id::text;
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_user_id::text || '|' || v_key, 61733));

  SELECT e.id INTO v_event_id
    FROM public.learning_events e
   WHERE e.user_id = p_user_id AND e.idempotency_key = v_key;
  IF v_event_id IS NOT NULL THEN
    RETURN v_event_id;
  END IF;

  v_event_id := pg_catalog.gen_random_uuid();
  v_session := 'verified:' || p_attempt_id::text;
  v_score := CASE WHEN p_passed THEN 1.0 ELSE 0.0 END;
  v_response := pg_catalog.jsonb_build_object(
    'result', CASE WHEN p_passed THEN 'pass' ELSE 'fail' END);
  v_metadata := pg_catalog.jsonb_build_object(
    'schema_version', 1,
    'source_kind', p_source_kind,
    'activity_id', p_activity_id,
    'activity_version', p_activity_version,
    'owner_id', p_user_id,
    'attempt_id', p_attempt_id,
    'skill_slug', p_concept_slug,
    'result', CASE WHEN p_passed THEN 'pass' ELSE 'fail' END,
    'assistance_mode', p_assistance_mode,
    'artifact_digest', p_artifact_sha256,
    'trust', 'server_verified',
    'can_award_skill', true,
    'software_context', p_software_context,
    'concept_id', v_concept_id
  );
  -- Same 13 fields, in the same form, as public.record_events hashes.
  v_digest := pg_catalog.encode(extensions.digest(pg_catalog.convert_to(
    pg_catalog.jsonb_build_object(
      'session_id', v_session,
      'client_seq', 1,
      'attempt_id', p_attempt_id,
      'event_type', 'verified_activity_evidence',
      'content_id', p_activity_id,
      'item_id', p_activity_id,
      'presented_option_ids', '[]'::jsonb,
      'learner_response', v_response,
      'fsrs_rating', NULL,
      'assistance_provided', '[]'::jsonb,
      'learner_confidence', NULL,
      'client_latency_ms', NULL,
      'client_occurred_at_utc_iso',
        pg_catalog.to_char(v_now AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"')
    )::text, 'UTF8'), 'sha256'), 'hex');

  INSERT INTO software_learning_private.verified_event_grants (event_id) VALUES (v_event_id);
  INSERT INTO public.learning_events (
    id, user_id, received_at, client_occurred_at, effective_occurred_at, occurred_at,
    event_type, item_type, item_id, item_version, session_id, client_seq,
    idempotency_key, payload_sha256, attempt_id, score, response, hints_used, metadata
  ) VALUES (
    v_event_id, p_user_id, v_now, v_now, v_now, v_now,
    'verified_activity_evidence', p_source_kind, p_activity_id, p_activity_version::text,
    v_session, 1, v_key, v_digest, p_attempt_id, v_score, v_response,
    p_hints_used::smallint, v_metadata
  );
  DELETE FROM software_learning_private.verified_event_grants g WHERE g.event_id = v_event_id;

  -- The projection public.record_events applies to concept evidence.
  INSERT INTO public.user_concept_state (
    user_id, concept_id, evidence_count, weighted_correct, weighted_total, last_evidence_at, updated_at
  ) VALUES (
    p_user_id, v_concept_id, 1, v_score, 1.0, v_now, v_now
  )
  ON CONFLICT (user_id, concept_id) DO UPDATE SET
    evidence_count = public.user_concept_state.evidence_count + 1,
    weighted_correct = public.user_concept_state.weighted_correct + EXCLUDED.weighted_correct,
    weighted_total = public.user_concept_state.weighted_total + 1.0,
    last_evidence_at = EXCLUDED.last_evidence_at,
    updated_at = v_now;

  RETURN v_event_id;
END;
$function$;
REVOKE ALL ON FUNCTION software_learning_private.record_verified_activity_evidence(
  uuid, text, text, integer, uuid, text, boolean, text, text, text, integer)
  FROM PUBLIC, anon, authenticated, service_role;

COMMENT ON FUNCTION software_learning_private.record_verified_activity_evidence(
  uuid, text, text, integer, uuid, text, boolean, text, text, text, integer) IS
  'The only writer of verified activity evidence: one learning_events row and one user_concept_state update per attempt. Not callable by any API role';

-- ------------------------------------------------------------- attempts ---

-- A permanent account in a session that still exists. Returns the account id.
CREATE FUNCTION software_learning_private.require_permanent_session()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_session text := auth.jwt() ->> 'session_id';
BEGIN
  IF v_actor IS NULL
     OR (auth.jwt() ->> 'role') IS DISTINCT FROM 'authenticated'
     OR (auth.jwt() ->> 'is_anonymous') IS DISTINCT FROM 'false'
     OR coalesce(v_session, '') !~
       '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  THEN
    RAISE EXCEPTION 'sign_in_required' USING ERRCODE = '42501';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.sessions s
     WHERE s.id = v_session::uuid AND s.user_id = v_actor
       AND (s.not_after IS NULL OR s.not_after > pg_catalog.now())
  ) THEN
    RAISE EXCEPTION 'session_ended' USING ERRCODE = '42501';
  END IF;
  RETURN v_actor;
END;
$function$;
REVOKE ALL ON FUNCTION software_learning_private.require_permanent_session()
  FROM PUBLIC, anon, authenticated, service_role;

-- What the learner's own client may know about an attempt. The amounts are
-- theirs to type into Excel; nothing here is an answer.
CREATE FUNCTION software_learning_private.excel_attempt_view(p_attempt_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT pg_catalog.jsonb_build_object(
    'attempt_id', a.id,
    'exercise_id', a.exercise_id,
    'checker_version', a.checker_version,
    'worksheet', 'Budget',
    'target_cell', 'C10',
    'inputs', i.expected_inputs,
    'issued_at', a.issued_at,
    'expires_at', a.expires_at,
    'status', a.status,
    'checks_used', a.check_count,
    'checks_allowed', 5,
    'max_bytes', 1048576,
    'last_outcome', a.check_outcome,
    'last_code', a.check_code,
    'last_criteria', a.check_criteria,
    'evidence_recorded', a.evidence_event_id IS NOT NULL
  )
  FROM public.software_learning_attempts a
  JOIN software_learning_private.excel_attempt_inputs i ON i.attempt_id = a.id
  WHERE a.id = p_attempt_id;
$function$;
REVOKE ALL ON FUNCTION software_learning_private.excel_attempt_view(uuid)
  FROM PUBLIC, anon, authenticated, service_role;

-- Replaces the issuer of 20261110230000. Same account and quota rules; adds
-- the gate, the housekeeping that used to need a scheduler, and the return
-- shape of the released path. Messages are stable codes.
CREATE OR REPLACE FUNCTION public.sl_issue_excel_budget_attempt()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_actor uuid;
  v_session uuid;
  v_now timestamptz := pg_catalog.now();
  v_id uuid;
  v_inputs jsonb := '{}'::jsonb;
  v_count integer;
BEGIN
  IF NOT private.site_feature_enabled('learning.excel_workbook_check') THEN
    RAISE EXCEPTION 'feature_off' USING ERRCODE = '42501';
  END IF;
  v_actor := software_learning_private.require_permanent_session();
  v_session := (auth.jwt() ->> 'session_id')::uuid;

  -- Housekeeping, bounded, done whenever anyone starts an attempt: attempt
  -- records go a day after they expire and quota entries after two days. No
  -- workbook is ever stored, so there is nothing else to remove.
  DELETE FROM public.software_learning_attempts a
   WHERE a.id IN (
     SELECT x.id FROM public.software_learning_attempts x
      WHERE x.expires_at < v_now - interval '24 hours'
      ORDER BY x.expires_at
      LIMIT 200
      FOR UPDATE SKIP LOCKED);
  DELETE FROM software_learning_private.excel_issuance_log l
   WHERE l.id IN (
     SELECT x.id FROM software_learning_private.excel_issuance_log x
      WHERE x.issued_at < v_now - interval '48 hours'
      ORDER BY x.issued_at
      LIMIT 500
      FOR UPDATE SKIP LOCKED);

  -- Serialize issuance by account so parallel requests cannot bypass quotas.
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_actor::text, 61732));
  SELECT pg_catalog.count(*)::integer INTO v_count
    FROM software_learning_private.excel_issuance_log l
   WHERE l.owner_id = v_actor AND l.issued_at > v_now - interval '24 hours';
  IF v_count >= 12 THEN
    RAISE EXCEPTION 'daily_limit' USING ERRCODE = '42501';
  END IF;
  SELECT pg_catalog.count(*)::integer INTO v_count
    FROM public.software_learning_attempts a
   WHERE a.owner_id = v_actor AND a.expires_at > v_now AND a.status = 'issued';
  IF v_count >= 2 THEN
    RAISE EXCEPTION 'attempt_open' USING ERRCODE = '42501';
  END IF;

  -- Fresh synthetic amounts for each attempt. They are practice data, not
  -- secrets: the learner types them into Excel.
  FOR v_i IN 2..9 LOOP
    v_inputs := v_inputs || pg_catalog.jsonb_build_object(
      'C' || v_i, (10 + pg_catalog.floor(pg_catalog.random() * 90)::integer));
  END LOOP;

  INSERT INTO public.software_learning_attempts
    (owner_id, issued_session_id, issued_at, expires_at, checker_version)
  VALUES (v_actor, v_session, v_now, v_now + interval '45 minutes', 2)
  RETURNING id INTO v_id;
  INSERT INTO software_learning_private.excel_attempt_inputs (attempt_id, expected_inputs)
  VALUES (v_id, v_inputs);
  INSERT INTO software_learning_private.excel_issuance_log (owner_id, issued_at)
  VALUES (v_actor, v_now);

  RETURN software_learning_private.excel_attempt_view(v_id);
END;
$function$;
REVOKE ALL ON FUNCTION public.sl_issue_excel_budget_attempt() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.sl_issue_excel_budget_attempt() TO authenticated;

COMMENT ON FUNCTION public.sl_issue_excel_budget_attempt() IS
  'Starts an Excel Budget attempt with fresh amounts for a permanent, signed-in account. Gated by learning.excel_workbook_check; 12 a day, 2 open at once';

-- The caller's newest open attempt from this session, so the exercise can be
-- resumed after leaving the app. NULL when there is none, when the gate is
-- off, and for a guest or signed-out caller.
CREATE FUNCTION public.sl_current_excel_budget_attempt()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_actor uuid := auth.uid();
  v_session text := auth.jwt() ->> 'session_id';
  v_id uuid;
BEGIN
  IF v_actor IS NULL
     OR NOT private.site_feature_enabled('learning.excel_workbook_check')
     OR (auth.jwt() ->> 'is_anonymous') IS DISTINCT FROM 'false'
     OR coalesce(v_session, '') !~
       '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  THEN
    RETURN NULL;
  END IF;
  SELECT a.id INTO v_id
    FROM public.software_learning_attempts a
   WHERE a.owner_id = v_actor
     AND a.issued_session_id = v_session::uuid
     AND a.checker_version = 2
     AND a.expires_at > pg_catalog.now()
   ORDER BY a.issued_at DESC
   LIMIT 1;
  IF v_id IS NULL THEN
    RETURN NULL;
  END IF;
  RETURN software_learning_private.excel_attempt_view(v_id);
END;
$function$;
REVOKE ALL ON FUNCTION public.sl_current_excel_budget_attempt() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.sl_current_excel_budget_attempt() TO authenticated;

COMMENT ON FUNCTION public.sl_current_excel_budget_attempt() IS
  'The caller''s newest unexpired Excel Budget attempt from this session, or NULL. Read-only';

-- --------------------------------------------------------------- checks ---
-- Called only by the excel-workbook-check Edge Function, with the privileged
-- key, after it has confirmed the learner's token with the Auth server. Both
-- functions check the gate and the session again and never trust an outcome
-- for an attempt that is not open, owned and bound to that session.

-- Opens one check. Returns the amounts the workbook must contain and a
-- single-use ticket that sl_excel_check_finish must present.
CREATE FUNCTION public.sl_excel_check_begin(
  p_attempt_id uuid, p_owner_id uuid, p_session_id uuid
)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_now timestamptz := pg_catalog.now();
  v_attempt public.software_learning_attempts%ROWTYPE;
  v_inputs jsonb;
  v_ticket uuid := pg_catalog.gen_random_uuid();
BEGIN
  IF NOT private.site_feature_enabled('learning.excel_workbook_check') THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'feature_off');
  END IF;
  IF p_attempt_id IS NULL OR p_owner_id IS NULL OR p_session_id IS NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'not_found');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.sessions s
      JOIN auth.users u ON u.id = s.user_id
     WHERE s.id = p_session_id AND s.user_id = p_owner_id
       AND (s.not_after IS NULL OR s.not_after > v_now)
       AND coalesce(u.is_anonymous, false) = false
  ) THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'session');
  END IF;
  -- The record could not be written without its concept, so say so before the
  -- upload is read rather than after.
  IF NOT EXISTS (
    SELECT 1 FROM public.knowledge_concepts c
     WHERE c.slug = 'spreadsheet-range-summation' AND c.status = 'active'
  ) THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'not_configured');
  END IF;

  SELECT a.* INTO v_attempt
    FROM public.software_learning_attempts a
   WHERE a.id = p_attempt_id AND a.owner_id = p_owner_id
     AND a.issued_session_id = p_session_id
   FOR UPDATE;
  -- Someone else's attempt and a made-up id look the same.
  IF NOT FOUND THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'not_found');
  END IF;
  IF v_attempt.checker_version <> 2 THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'stale_checker');
  END IF;
  IF v_attempt.status <> 'issued' THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'finished');
  END IF;
  IF v_attempt.expires_at <= v_now THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'expired');
  END IF;
  IF v_attempt.check_count >= 5 THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'limit');
  END IF;
  IF v_attempt.last_check_at IS NOT NULL
     AND v_attempt.last_check_at > v_now - interval '3 seconds' THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'too_soon');
  END IF;

  SELECT i.expected_inputs INTO v_inputs
    FROM software_learning_private.excel_attempt_inputs i
   WHERE i.attempt_id = v_attempt.id;
  IF v_inputs IS NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'not_configured');
  END IF;

  UPDATE public.software_learning_attempts a
     SET check_count = a.check_count + 1,
         last_check_at = v_now,
         processing_lease_id = v_ticket,
         processing_claimed_at = v_now
   WHERE a.id = v_attempt.id;

  RETURN pg_catalog.jsonb_build_object(
    'status', 'open',
    'ticket', v_ticket,
    'exercise_id', v_attempt.exercise_id,
    'checker_version', v_attempt.checker_version,
    'expected_inputs', v_inputs,
    'checks_used', v_attempt.check_count + 1,
    'checks_allowed', 5
  );
END;
$function$;
REVOKE ALL ON FUNCTION public.sl_excel_check_begin(uuid, uuid, uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.sl_excel_check_begin(uuid, uuid, uuid) TO service_role;

COMMENT ON FUNCTION public.sl_excel_check_begin(uuid, uuid, uuid) IS
  'Server-only: opens one of an attempt''s five checks and returns its amounts and a single-use ticket. Refuses while learning.excel_workbook_check is off';

-- Records the result of the check that holds the ticket. A pass or fail
-- finishes the attempt and writes its one piece of evidence in the same
-- transaction; the other outcomes record the hint and leave the attempt open.
CREATE FUNCTION public.sl_excel_check_finish(
  p_ticket uuid,
  p_owner_id uuid,
  p_session_id uuid,
  p_checker_version integer,
  p_sha256 text,
  p_outcome text,
  p_code text,
  p_criteria jsonb
)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_now timestamptz := pg_catalog.now();
  v_attempt public.software_learning_attempts%ROWTYPE;
  v_event_id uuid;
  v_conclusive boolean;
  v_item jsonb;
  v_all_passed boolean := true;
BEGIN
  IF NOT private.site_feature_enabled('learning.excel_workbook_check') THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'feature_off');
  END IF;
  -- Checked one step at a time: each step is only safe once the one before
  -- it has held (an array before its length, an object before its keys).
  IF p_ticket IS NULL OR p_owner_id IS NULL OR p_session_id IS NULL
     OR p_outcome IS NULL OR p_outcome NOT IN ('pass', 'fail', 'setup', 'inconclusive', 'rejected')
     OR p_code IS NULL OR p_code !~ '^[a-z][a-z0-9_]{0,47}$'
     OR p_sha256 IS NULL OR p_sha256 !~ '^[a-f0-9]{64}$'
     OR p_criteria IS NULL OR pg_catalog.jsonb_typeof(p_criteria) IS DISTINCT FROM 'array'
  THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'invalid_result');
  END IF;
  IF pg_catalog.jsonb_array_length(p_criteria) <> 4 THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'invalid_result');
  END IF;
  FOR v_index IN 0..3 LOOP
    v_item := p_criteria -> v_index;
    IF pg_catalog.jsonb_typeof(v_item) IS DISTINCT FROM 'object'
       OR (v_item ->> 'id') IS DISTINCT FROM (ARRAY['sheet', 'amounts', 'formula', 'range'])[v_index + 1]
       OR NOT (v_item ? 'passed')
       OR pg_catalog.jsonb_typeof(v_item -> 'passed') NOT IN ('boolean', 'null')
       OR v_item - 'id' - 'passed' <> '{}'::jsonb
    THEN
      RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'invalid_result');
    END IF;
    IF (v_item ->> 'passed') IS DISTINCT FROM 'true' THEN
      v_all_passed := false;
    END IF;
  END LOOP;
  -- A pass is all four criteria; anything else contradicts itself.
  IF (p_outcome = 'pass') <> v_all_passed THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'invalid_result');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM auth.sessions s
      JOIN auth.users u ON u.id = s.user_id
     WHERE s.id = p_session_id AND s.user_id = p_owner_id
       AND (s.not_after IS NULL OR s.not_after > v_now)
       AND coalesce(u.is_anonymous, false) = false
  ) THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'session');
  END IF;

  SELECT a.* INTO v_attempt
    FROM public.software_learning_attempts a
   WHERE a.processing_lease_id = p_ticket
     AND a.owner_id = p_owner_id
     AND a.issued_session_id = p_session_id
   FOR UPDATE;
  IF NOT FOUND THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'not_found');
  END IF;
  -- A result from a checker other than the one the attempt was issued for is
  -- not a result for this attempt.
  IF p_checker_version IS DISTINCT FROM v_attempt.checker_version OR v_attempt.checker_version <> 2 THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'stale_checker');
  END IF;
  IF v_attempt.status <> 'issued' THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'finished');
  END IF;
  IF v_attempt.expires_at <= v_now
     OR v_attempt.processing_claimed_at IS NULL
     OR v_attempt.processing_claimed_at < v_now - interval '2 minutes' THEN
    RETURN pg_catalog.jsonb_build_object('status', 'refused', 'reason', 'expired');
  END IF;

  v_conclusive := p_outcome IN ('pass', 'fail');
  IF v_conclusive THEN
    v_event_id := software_learning_private.record_verified_activity_evidence(
      p_user_id          => v_attempt.owner_id,
      p_source_kind      => 'file_assessment',
      p_activity_id      => v_attempt.exercise_id,
      p_activity_version => v_attempt.checker_version,
      p_attempt_id       => v_attempt.id,
      p_concept_slug     => 'spreadsheet-range-summation',
      p_passed           => p_outcome = 'pass',
      -- Hints from earlier checks of this attempt count as help received.
      p_assistance_mode  => CASE WHEN v_attempt.check_count > 1 THEN 'hinted' ELSE 'independent' END,
      p_software_context => 'microsoft-excel',
      p_artifact_sha256  => p_sha256,
      p_hints_used       => v_attempt.check_count - 1
    );
  END IF;

  -- The ticket is spent either way: it is cleared, so it cannot be replayed.
  UPDATE public.software_learning_attempts a
     SET processing_lease_id = NULL,
         artifact_sha256 = p_sha256,
         check_outcome = p_outcome,
         check_code = p_code,
         check_criteria = p_criteria,
         status = CASE WHEN v_conclusive THEN 'processed' ELSE a.status END,
         evidence_event_id = v_event_id,
         evidence_recorded_at = CASE WHEN v_conclusive THEN v_now END
   WHERE a.id = v_attempt.id;

  RETURN pg_catalog.jsonb_build_object(
    'status', 'recorded',
    'attempt_id', v_attempt.id,
    'outcome', p_outcome,
    'code', p_code,
    'criteria', p_criteria,
    'evidence_recorded', v_conclusive,
    'attempt_finished', v_conclusive,
    'checks_used', v_attempt.check_count,
    'checks_allowed', 5
  );
END;
$function$;
REVOKE ALL ON FUNCTION public.sl_excel_check_finish(uuid, uuid, uuid, integer, text, text, text, jsonb)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.sl_excel_check_finish(uuid, uuid, uuid, integer, text, text, text, jsonb)
  TO service_role;

COMMENT ON FUNCTION public.sl_excel_check_finish(uuid, uuid, uuid, integer, text, text, text, jsonb) IS
  'Server-only: records the result of an open check by its single-use ticket. A pass or fail finishes the attempt and writes its one verified evidence event';

COMMENT ON TABLE public.software_learning_attempts IS
  'Excel Budget attempts: server-issued amounts, up to five in-memory workbook checks, and at most one verified evidence event. No workbook is stored';
