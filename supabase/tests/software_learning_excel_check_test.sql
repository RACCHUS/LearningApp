-- Excel workbook check: gate, attempts, checks and verified evidence
-- (migration 20261204010000). Transactional pgTAP; nothing is kept.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT no_plan();

-- ------------------------------------------------------------ fixtures ---
INSERT INTO auth.users(id, email, is_anonymous) VALUES
 ('ec510000-0000-4000-8000-00000000000a', 'xl-a@example.invalid', false),
 ('ec510000-0000-4000-8000-00000000000b', 'xl-b@example.invalid', false),
 ('ec510000-0000-4000-8000-00000000000c', 'xl-c@example.invalid', false),
 ('ec510000-0000-4000-8000-00000000000d', 'xl-d@example.invalid', false),
 ('ec510000-0000-4000-8000-00000000000e', 'xl-e@example.invalid', false),
 ('ec510000-0000-4000-8000-00000000000f', NULL, true)
ON CONFLICT (id) DO NOTHING;
INSERT INTO auth.sessions(id, user_id) VALUES
 ('ec520000-0000-4000-8000-00000000000a', 'ec510000-0000-4000-8000-00000000000a'),
 ('ec520000-0000-4000-8000-0000000000a2', 'ec510000-0000-4000-8000-00000000000a'),
 ('ec520000-0000-4000-8000-00000000000b', 'ec510000-0000-4000-8000-00000000000b'),
 ('ec520000-0000-4000-8000-00000000000c', 'ec510000-0000-4000-8000-00000000000c'),
 ('ec520000-0000-4000-8000-00000000000d', 'ec510000-0000-4000-8000-00000000000d'),
 ('ec520000-0000-4000-8000-00000000000e', 'ec510000-0000-4000-8000-00000000000e'),
 ('ec520000-0000-4000-8000-00000000000f', 'ec510000-0000-4000-8000-00000000000f')
ON CONFLICT (id) DO NOTHING;
INSERT INTO auth.sessions(id, user_id, not_after) VALUES
 ('ec520000-0000-4000-8000-0000000000e0', 'ec510000-0000-4000-8000-00000000000e',
  now() - interval '1 minute')
ON CONFLICT (id) DO NOTHING;

-- The concept comes from the curriculum, not from a migration.
INSERT INTO public.knowledge_concepts (name, slug, status)
SELECT 'Spreadsheet range summation', 'spreadsheet-range-summation', 'active'
 WHERE NOT EXISTS (SELECT 1 FROM public.knowledge_concepts
                    WHERE slug = 'spreadsheet-range-summation');
UPDATE public.knowledge_concepts SET status = 'active'
 WHERE slug = 'spreadsheet-range-summation';

CREATE TEMP TABLE t_res (label text PRIMARY KEY, response jsonb);
GRANT ALL ON t_res TO authenticated, service_role;

CREATE FUNCTION pg_temp.act_as(p_user uuid, p_session uuid, p_anonymous boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql AS $f$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', p_user::text, true);
  PERFORM set_config('request.jwt.claims', jsonb_build_object(
    'sub', p_user, 'role', 'authenticated', 'is_anonymous', p_anonymous,
    'session_id', p_session)::text, true);
END $f$;
CREATE FUNCTION pg_temp.crit(p_sheet boolean, p_amounts boolean, p_formula boolean, p_range boolean)
RETURNS jsonb LANGUAGE sql AS $f$
  SELECT jsonb_build_array(
    jsonb_build_object('id', 'sheet', 'passed', p_sheet),
    jsonb_build_object('id', 'amounts', 'passed', p_amounts),
    jsonb_build_object('id', 'formula', 'passed', p_formula),
    jsonb_build_object('id', 'range', 'passed', p_range));
$f$;
CREATE FUNCTION pg_temp.attempt(p_label text) RETURNS uuid LANGUAGE sql AS $f$
  SELECT (response ->> 'attempt_id')::uuid FROM t_res WHERE label = p_label;
$f$;
CREATE FUNCTION pg_temp.ticket(p_label text) RETURNS uuid LANGUAGE sql AS $f$
  SELECT (response ->> 'ticket')::uuid FROM t_res WHERE label = p_label;
$f$;
CREATE FUNCTION pg_temp.reason(p_response jsonb) RETURNS text LANGUAGE sql AS $f$
  SELECT (p_response ->> 'status') || ':' || coalesce(p_response ->> 'reason', '');
$f$;
-- Time does not move inside one transaction, so the three-second gap between
-- checks is stepped over by hand.
CREATE FUNCTION pg_temp.wait_out_gap(p_attempt uuid) RETURNS void LANGUAGE sql AS $f$
  UPDATE public.software_learning_attempts
     SET last_check_at = last_check_at - interval '10 seconds' WHERE id = p_attempt;
$f$;

-- ------------------------------------------------- shape and privileges ---
SELECT has_function('public', 'sl_current_excel_budget_attempt', ARRAY[]::text[],
  'Resume function exists');
SELECT has_function('public', 'sl_excel_check_begin', ARRAY['uuid', 'uuid', 'uuid'],
  'Check-begin function exists');
SELECT has_function('public', 'sl_excel_check_finish',
  ARRAY['uuid', 'uuid', 'uuid', 'integer', 'text', 'text', 'text', 'jsonb'],
  'Check-finish function exists');
SELECT has_trigger('public', 'learning_events', 'trg_guard_verified_learning_events',
  'The ledger has the verified-evidence guard');

-- The switch is activated by a later migration, so start from OFF here rather
-- than assuming the seeded state.
UPDATE private.site_feature_controls SET enabled = false, release_ready = false
 WHERE feature_key = 'learning.excel_workbook_check';
SELECT is((SELECT maturity FROM private.site_feature_controls
            WHERE feature_key = 'learning.excel_workbook_check'),
  'experimental', 'The feature is still labelled experimental');

SELECT ok(NOT has_function_privilege('anon', 'public.sl_issue_excel_budget_attempt()', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.sl_current_excel_budget_attempt()', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.sl_excel_check_begin(uuid,uuid,uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon',
        'public.sl_excel_check_finish(uuid,uuid,uuid,integer,text,text,text,jsonb)', 'EXECUTE'),
  'A signed-out caller can run none of it');
SELECT ok(has_function_privilege('authenticated', 'public.sl_issue_excel_budget_attempt()', 'EXECUTE')
      AND has_function_privilege('authenticated', 'public.sl_current_excel_budget_attempt()', 'EXECUTE'),
  'A signed-in caller can start and resume an attempt');
SELECT ok(NOT has_function_privilege('authenticated', 'public.sl_excel_check_begin(uuid,uuid,uuid)', 'EXECUTE')
      AND NOT has_function_privilege('authenticated',
        'public.sl_excel_check_finish(uuid,uuid,uuid,integer,text,text,text,jsonb)', 'EXECUTE'),
  'A signed-in caller cannot open a check or report a result');
SELECT ok(has_function_privilege('service_role', 'public.sl_excel_check_begin(uuid,uuid,uuid)', 'EXECUTE')
      AND has_function_privilege('service_role',
        'public.sl_excel_check_finish(uuid,uuid,uuid,integer,text,text,text,jsonb)', 'EXECUTE'),
  'The checking function can open a check and report a result');
SELECT ok(NOT has_function_privilege(r,
        'software_learning_private.record_verified_activity_evidence(uuid,text,text,integer,uuid,text,boolean,text,text,text,integer)',
        'EXECUTE')
      AND NOT has_function_privilege(r, 'software_learning_private.excel_attempt_view(uuid)', 'EXECUTE')
      AND NOT has_function_privilege(r, 'software_learning_private.require_permanent_session()', 'EXECUTE'),
  r || ' cannot run the evidence writer or the private helpers')
  FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) AS r;
SELECT ok(NOT has_schema_privilege(r, 'software_learning_private', 'USAGE'),
  r || ' cannot enter the private schema at all')
  FROM unnest(ARRAY['anon', 'authenticated']) AS r;

-- ------------------------------------------------------------- gate off ---
DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000a',
  'ec520000-0000-4000-8000-00000000000a'); END $$;
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$ SELECT public.sl_issue_excel_budget_attempt() $q$,
  '42501', 'feature_off', 'Off: no attempt can be started');
SELECT is(public.sl_current_excel_budget_attempt(), NULL, 'Off: nothing to resume');
SELECT throws_ok($q$ SELECT public.sl_excel_check_begin(gen_random_uuid(), gen_random_uuid(), gen_random_uuid()) $q$,
  '42501', NULL, 'A signed-in caller is refused the check-begin function itself');
SELECT throws_ok($q$ SELECT public.sl_excel_check_finish(gen_random_uuid(), gen_random_uuid(),
    gen_random_uuid(), 2, repeat('a', 64), 'pass', 'ok', '[]'::jsonb) $q$,
  '42501', NULL, 'A signed-in caller is refused the check-finish function itself');
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT is(pg_temp.reason(public.sl_excel_check_begin(gen_random_uuid(),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a')),
  'refused:feature_off', 'Off: no check opens');
SELECT is(pg_temp.reason(public.sl_excel_check_finish(gen_random_uuid(),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a',
    2, repeat('a', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:feature_off', 'Off: no result is recorded');
RESET ROLE;
SELECT is((SELECT count(*)::integer FROM public.software_learning_attempts
            WHERE owner_id::text LIKE 'ec510000-%'), 0, 'Off: no attempt rows');
SELECT is((SELECT count(*)::integer FROM software_learning_private.excel_issuance_log
            WHERE owner_id::text LIKE 'ec510000-%'), 0, 'Off: no quota rows');

-- -------------------------------------------------------------- gate on ---
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'learning.excel_workbook_check';

DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000f',
  'ec520000-0000-4000-8000-00000000000f', true); END $$;
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$ SELECT public.sl_issue_excel_budget_attempt() $q$,
  '42501', 'sign_in_required', 'A guest cannot start an attempt');
SELECT is(public.sl_current_excel_budget_attempt(), NULL, 'A guest has nothing to resume');
RESET ROLE;

DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000a',
  'ec520000-0000-4000-8000-0000000000ff'); END $$;
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$ SELECT public.sl_issue_excel_budget_attempt() $q$,
  '42501', 'session_ended', 'A session that does not exist cannot start an attempt');
RESET ROLE;

DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000a',
  'ec520000-0000-4000-8000-00000000000a'); END $$;
SET LOCAL ROLE authenticated;
INSERT INTO t_res VALUES ('a1', public.sl_issue_excel_budget_attempt());
INSERT INTO t_res VALUES ('a1-current', public.sl_current_excel_budget_attempt());
RESET ROLE;

SELECT is((SELECT array_agg(k ORDER BY k) FROM t_res, jsonb_object_keys(response) AS k WHERE label = 'a1'),
  ARRAY['attempt_id', 'checker_version', 'checks_allowed', 'checks_used', 'evidence_recorded',
        'exercise_id', 'expires_at', 'inputs', 'issued_at', 'last_code', 'last_criteria',
        'last_outcome', 'max_bytes', 'status', 'target_cell', 'worksheet'],
  'An attempt tells the learner exactly these things');
SELECT is((SELECT response - 'attempt_id' - 'inputs' - 'issued_at' - 'expires_at' FROM t_res WHERE label = 'a1'),
  '{"exercise_id":"excel-budget-total-v1","checker_version":2,"worksheet":"Budget","target_cell":"C10","status":"issued","checks_used":0,"checks_allowed":5,"max_bytes":1048576,"last_outcome":null,"last_code":null,"last_criteria":null,"evidence_recorded":false}'::jsonb,
  'A new attempt is open, unchecked and without evidence');
SELECT is((SELECT array_agg(key ORDER BY key) FROM t_res, jsonb_each(response -> 'inputs') WHERE label = 'a1'),
  ARRAY['C2', 'C3', 'C4', 'C5', 'C6', 'C7', 'C8', 'C9'], 'It issues the eight amount cells');
SELECT ok((SELECT bool_and(jsonb_typeof(value) = 'number' AND value::text ~ '^[1-9][0-9]$')
             FROM t_res, jsonb_each(response -> 'inputs') WHERE label = 'a1'),
  'Each amount is a whole number from 10 to 99');
SELECT is((SELECT response FROM t_res WHERE label = 'a1-current'),
  (SELECT response FROM t_res WHERE label = 'a1'), 'The same session resumes the same attempt');

DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000a',
  'ec520000-0000-4000-8000-0000000000a2'); END $$;
SET LOCAL ROLE authenticated;
SELECT is(public.sl_current_excel_budget_attempt(), NULL, 'Another session of the same account does not resume it');
RESET ROLE;
DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000b',
  'ec520000-0000-4000-8000-00000000000b'); END $$;
SET LOCAL ROLE authenticated;
SELECT is(public.sl_current_excel_budget_attempt(), NULL, 'Another learner does not see it');
INSERT INTO t_res VALUES ('b1', public.sl_issue_excel_budget_attempt());
RESET ROLE;

-- ------------------------------------------------- a check cannot open ---
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('a1'),
    'ec510000-0000-4000-8000-00000000000b', 'ec520000-0000-4000-8000-00000000000b')),
  'refused:not_found', 'Another learner cannot check this attempt');
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('a1'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-0000000000a2')),
  'refused:not_found', 'Another session of the same account cannot check it');
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('a1'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000b')),
  'refused:session', 'A session that belongs to someone else is refused');
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('a1'),
    'ec510000-0000-4000-8000-00000000000e', 'ec520000-0000-4000-8000-0000000000e0')),
  'refused:session', 'A session that has ended is refused');
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('a1'),
    'ec510000-0000-4000-8000-00000000000f', 'ec520000-0000-4000-8000-00000000000f')),
  'refused:session', 'A guest account is refused');
SELECT is(pg_temp.reason(public.sl_excel_check_begin(gen_random_uuid(),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a')),
  'refused:not_found', 'A made-up attempt looks the same as someone else''s');
SELECT is(pg_temp.reason(public.sl_excel_check_begin(NULL,
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a')),
  'refused:not_found', 'A missing attempt id is refused');

UPDATE public.knowledge_concepts SET status = 'deprecated' WHERE slug = 'spreadsheet-range-summation';
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('a1'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a')),
  'refused:not_configured', 'Without its concept no check opens, so no upload is read');
UPDATE public.knowledge_concepts SET status = 'active' WHERE slug = 'spreadsheet-range-summation';

SELECT is((SELECT check_count::integer FROM public.software_learning_attempts WHERE id = pg_temp.attempt('a1')),
  0, 'A refused check uses none of the five');

-- ------------------------------------------------------- a check opens ---
SET LOCAL ROLE service_role;
INSERT INTO t_res VALUES ('a1-c1', public.sl_excel_check_begin(pg_temp.attempt('a1'),
  'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a'));
RESET ROLE;
SELECT is((SELECT response - 'ticket' - 'expected_inputs' FROM t_res WHERE label = 'a1-c1'),
  '{"status":"open","exercise_id":"excel-budget-total-v1","checker_version":2,"checks_used":1,"checks_allowed":5}'::jsonb,
  'The first check opens');
SELECT is((SELECT response -> 'expected_inputs' FROM t_res WHERE label = 'a1-c1'),
  (SELECT response -> 'inputs' FROM t_res WHERE label = 'a1'),
  'The check is given the amounts issued for this attempt');
SELECT isnt(pg_temp.ticket('a1-c1'), NULL, 'The check holds a ticket');
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('a1'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a')),
  'refused:too_soon', 'A second check within three seconds is refused');
SELECT is((SELECT check_count::integer FROM public.software_learning_attempts WHERE id = pg_temp.attempt('a1')),
  1, 'Only the opened check is counted');

-- --------------------------------------------- results that make no sense ---
SELECT is(pg_temp.reason(public.sl_excel_check_finish(pg_temp.ticket('a1-c1'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a',
    2, repeat('a', 64), v.outcome, v.code, v.criteria)),
  'refused:invalid_result', 'Refused: ' || v.why)
FROM (VALUES
  ('an outcome that does not exist', 'verified', 'ok', pg_temp.crit(true, true, true, true)),
  ('a missing outcome', NULL, 'ok', pg_temp.crit(true, true, true, true)),
  ('a code that is not a code', 'fail', 'Total typed!', pg_temp.crit(true, true, false, NULL)),
  ('criteria that are not a list', 'fail', 'total_typed', '{"sheet":true}'::jsonb),
  ('missing criteria', 'fail', 'total_typed', NULL),
  ('three criteria', 'fail', 'total_typed', pg_temp.crit(true, true, false, NULL) - 3),
  ('criteria out of order', 'fail', 'total_typed',
     '[{"id":"amounts","passed":true},{"id":"sheet","passed":true},{"id":"formula","passed":false},{"id":"range","passed":null}]'::jsonb),
  ('a criterion with extra content', 'fail', 'total_typed',
     '[{"id":"sheet","passed":true,"cell":"=SUM(C2:C9)"},{"id":"amounts","passed":true},{"id":"formula","passed":false},{"id":"range","passed":null}]'::jsonb),
  ('a criterion that is not an object', 'fail', 'total_typed',
     '["sheet",{"id":"amounts","passed":true},{"id":"formula","passed":false},{"id":"range","passed":null}]'::jsonb),
  ('a criterion result that is text', 'fail', 'total_typed',
     '[{"id":"sheet","passed":"true"},{"id":"amounts","passed":true},{"id":"formula","passed":false},{"id":"range","passed":null}]'::jsonb),
  ('a pass with a criterion not met', 'pass', 'ok', pg_temp.crit(true, true, true, false)),
  ('a pass with a criterion not checked', 'pass', 'ok', pg_temp.crit(true, true, true, NULL)),
  ('a fail with every criterion met', 'fail', 'total_typed', pg_temp.crit(true, true, true, true))
) AS v(why, outcome, code, criteria);
SELECT is(pg_temp.reason(public.sl_excel_check_finish(pg_temp.ticket('a1-c1'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a',
    2, 'not-a-fingerprint', 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:invalid_result', 'Refused: a fingerprint that is not SHA-256');
SELECT is(pg_temp.reason(public.sl_excel_check_finish(pg_temp.ticket('a1-c1'),
    'ec510000-0000-4000-8000-00000000000b', 'ec520000-0000-4000-8000-00000000000b',
    2, repeat('a', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:not_found', 'A ticket presented for another learner is refused');
SELECT is(pg_temp.reason(public.sl_excel_check_finish(pg_temp.ticket('a1-c1'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-0000000000a2',
    2, repeat('a', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:not_found', 'A ticket presented from another session is refused');
SELECT is(pg_temp.reason(public.sl_excel_check_finish(gen_random_uuid(),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a',
    2, repeat('a', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:not_found', 'A made-up ticket is refused');
SELECT is(pg_temp.reason(public.sl_excel_check_finish(pg_temp.ticket('a1-c1'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a',
    1, repeat('a', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:stale_checker', 'A result from another checker version is refused');
SELECT is((SELECT count(*)::integer FROM public.learning_events
            WHERE user_id::text LIKE 'ec510000-%'), 0, 'None of the refusals recorded anything');
SELECT is((SELECT processing_lease_id FROM public.software_learning_attempts WHERE id = pg_temp.attempt('a1')),
  pg_temp.ticket('a1-c1'), 'None of the refusals spent the ticket');

-- ------------------------------------- "put this right first" is no evidence ---
SET LOCAL ROLE service_role;
INSERT INTO t_res VALUES ('a1-f1', public.sl_excel_check_finish(pg_temp.ticket('a1-c1'),
  'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a',
  2, repeat('a', 64), 'setup', 'amounts_different', pg_temp.crit(true, false, NULL, NULL)));
RESET ROLE;
SELECT is((SELECT response - 'attempt_id' - 'criteria' FROM t_res WHERE label = 'a1-f1'),
  '{"status":"recorded","outcome":"setup","code":"amounts_different","evidence_recorded":false,"attempt_finished":false,"checks_used":1,"checks_allowed":5}'::jsonb,
  'A setup hint is returned and finishes nothing');
SELECT is((SELECT status || '/' || check_outcome || '/' || check_code || '/' || (processing_lease_id IS NULL)::text
             || '/' || (evidence_event_id IS NULL)::text || '/' || artifact_sha256
             FROM public.software_learning_attempts WHERE id = pg_temp.attempt('a1')),
  'issued/setup/amounts_different/true/true/' || repeat('a', 64),
  'The attempt stays open, keeps the hint and the fingerprint, and the ticket is spent');
SELECT is((SELECT count(*)::integer FROM public.learning_events
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000a'), 0, 'A setup hint is not evidence');
SELECT is((SELECT count(*)::integer FROM public.user_concept_state
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000a'), 0, 'A setup hint does not touch the skill record');
SELECT is(pg_temp.reason(public.sl_excel_check_finish(pg_temp.ticket('a1-c1'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a',
    2, repeat('b', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:not_found', 'A spent ticket cannot be used again');

DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000a',
  'ec520000-0000-4000-8000-00000000000a'); END $$;
SET LOCAL ROLE authenticated;
SELECT is((SELECT (r ->> 'last_outcome') || '/' || (r ->> 'last_code') || '/' || (r ->> 'checks_used')
             FROM public.sl_current_excel_budget_attempt() AS r),
  'setup/amounts_different/1', 'The learner can read the hint back after reloading');
RESET ROLE;

-- ------------------------------------------- a pass is recorded exactly once ---
DO $$ BEGIN PERFORM pg_temp.wait_out_gap(pg_temp.attempt('a1')); END $$;
SET LOCAL ROLE service_role;
INSERT INTO t_res VALUES ('a1-c2', public.sl_excel_check_begin(pg_temp.attempt('a1'),
  'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a'));
INSERT INTO t_res VALUES ('a1-f2', public.sl_excel_check_finish(pg_temp.ticket('a1-c2'),
  'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a',
  2, repeat('c', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true)));
RESET ROLE;
SELECT is((SELECT response - 'attempt_id' - 'criteria' FROM t_res WHERE label = 'a1-f2'),
  '{"status":"recorded","outcome":"pass","code":"ok","evidence_recorded":true,"attempt_finished":true,"checks_used":2,"checks_allowed":5}'::jsonb,
  'A pass finishes the attempt and is recorded');
SELECT is((SELECT count(*)::integer FROM public.learning_events
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000a'), 1, 'It wrote one event');
SELECT is((SELECT jsonb_build_object('event_type', event_type, 'item_type', item_type, 'item_id', item_id,
              'item_version', item_version, 'score', score, 'hints_used', hints_used,
              'attempt_id', attempt_id, 'idempotency_key', idempotency_key, 'session_id', session_id,
              'client_seq', client_seq, 'response', response, 'digest_ok', payload_sha256 ~ '^[a-f0-9]{64}$')
             FROM public.learning_events WHERE user_id = 'ec510000-0000-4000-8000-00000000000a'),
  jsonb_build_object('event_type', 'verified_activity_evidence', 'item_type', 'file_assessment',
    'item_id', 'excel-budget-total-v1', 'item_version', '2', 'score', 1, 'hints_used', 1,
    'attempt_id', pg_temp.attempt('a1'),
    'idempotency_key', 'verified:file_assessment:' || pg_temp.attempt('a1'),
    'session_id', 'verified:' || pg_temp.attempt('a1'), 'client_seq', 1,
    'response', '{"result":"pass"}'::jsonb, 'digest_ok', true),
  'The event is a verified file-assessment pass for this attempt');
SELECT is((SELECT metadata - 'concept_id' FROM public.learning_events
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000a'),
  jsonb_build_object('schema_version', 1, 'source_kind', 'file_assessment',
    'activity_id', 'excel-budget-total-v1', 'activity_version', 2,
    'owner_id', 'ec510000-0000-4000-8000-00000000000a', 'attempt_id', pg_temp.attempt('a1'),
    'skill_slug', 'spreadsheet-range-summation', 'result', 'pass', 'assistance_mode', 'hinted',
    'artifact_digest', repeat('c', 64), 'trust', 'server_verified', 'can_award_skill', true,
    'software_context', 'microsoft-excel'),
  'Its envelope says what was checked, how, and that an earlier hint was used');
SELECT is((SELECT jsonb_build_object('n', s.evidence_count, 'correct', s.weighted_correct,
              'total', s.weighted_total, 'band', s.retrieval_band, 'confidence', s.confidence)
             FROM public.user_concept_state s JOIN public.knowledge_concepts c ON c.id = s.concept_id
            WHERE s.user_id = 'ec510000-0000-4000-8000-00000000000a'
              AND c.slug = 'spreadsheet-range-summation'),
  '{"n":1,"correct":1,"total":1,"band":"developing","confidence":"low"}'::jsonb,
  'One pass moves the skill to developing with low confidence: the scale every other activity uses');
SELECT is((SELECT status || '/' || check_outcome || '/' || check_count::text || '/' || (processing_lease_id IS NULL)::text
             FROM public.software_learning_attempts WHERE id = pg_temp.attempt('a1')),
  'processed/pass/2/true', 'The attempt is finished');
SELECT is((SELECT evidence_event_id FROM public.software_learning_attempts WHERE id = pg_temp.attempt('a1')),
  (SELECT id FROM public.learning_events WHERE user_id = 'ec510000-0000-4000-8000-00000000000a'),
  'The attempt points at its event');

DO $$ BEGIN PERFORM pg_temp.wait_out_gap(pg_temp.attempt('a1')); END $$;
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('a1'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a')),
  'refused:finished', 'A finished attempt cannot be checked again');
SELECT is(pg_temp.reason(public.sl_excel_check_finish(pg_temp.ticket('a1-c2'),
    'ec510000-0000-4000-8000-00000000000a', 'ec520000-0000-4000-8000-00000000000a',
    2, repeat('c', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:not_found', 'The same result cannot be reported twice');

-- The writer itself, called again for the same attempt, changes nothing.
SELECT is(software_learning_private.record_verified_activity_evidence(
    'ec510000-0000-4000-8000-00000000000a', 'file_assessment', 'excel-budget-total-v1', 2,
    pg_temp.attempt('a1'), 'spreadsheet-range-summation', false, 'independent', 'microsoft-excel',
    repeat('d', 64), 0),
  (SELECT id FROM public.learning_events WHERE user_id = 'ec510000-0000-4000-8000-00000000000a'),
  'A second write for the same attempt returns the first event');
SELECT is((SELECT count(*)::text || '/' || min(score)::text FROM public.learning_events
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000a'), '1/1',
  'It did not add or change an event');
SELECT is((SELECT evidence_count FROM public.user_concept_state
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000a'), 1,
  'It did not count twice');

DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000a',
  'ec520000-0000-4000-8000-00000000000a'); END $$;
SET LOCAL ROLE authenticated;
SELECT is((SELECT (r ->> 'status') || '/' || (r ->> 'last_outcome') || '/' || (r ->> 'evidence_recorded')
             FROM public.sl_current_excel_budget_attempt() AS r),
  'processed/pass/true', 'The learner can read the result back after reloading');
RESET ROLE;

-- ------------------------------------------------- a fail is evidence too ---
INSERT INTO t_res VALUES ('b1-c1', public.sl_excel_check_begin(pg_temp.attempt('b1'),
  'ec510000-0000-4000-8000-00000000000b', 'ec520000-0000-4000-8000-00000000000b'));
INSERT INTO t_res VALUES ('b1-f1', public.sl_excel_check_finish(pg_temp.ticket('b1-c1'),
  'ec510000-0000-4000-8000-00000000000b', 'ec520000-0000-4000-8000-00000000000b',
  2, repeat('e', 64), 'fail', 'total_typed', pg_temp.crit(true, true, false, NULL)));
SELECT is((SELECT (response ->> 'outcome') || '/' || (response ->> 'evidence_recorded') || '/' || (response ->> 'attempt_finished')
             FROM t_res WHERE label = 'b1-f1'), 'fail/true/true', 'A fail finishes the attempt and is recorded');
SELECT is((SELECT score::text || '/' || hints_used::text || '/' || (metadata ->> 'assistance_mode') || '/' || (metadata ->> 'result')
             FROM public.learning_events WHERE user_id = 'ec510000-0000-4000-8000-00000000000b'),
  '0/0/independent/fail', 'A first-check fail is an unassisted fail');
SELECT is((SELECT retrieval_band || '/' || evidence_count::text FROM public.user_concept_state
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000b'),
  'needs_reinforcement/1', 'One fail moves the skill to needs reinforcement');

-- --------------------------------------- the same writer serves simulations ---
SELECT isnt(software_learning_private.record_verified_activity_evidence(
    'ec510000-0000-4000-8000-00000000000a', 'simulation', 'excel-budget-total-v1', 1,
    'ec530000-0000-4000-8000-000000000001', 'spreadsheet-range-summation', true, 'guided', 'microsoft-excel',
    NULL, 3),
  NULL, 'A server-verified simulation result is written by the same function');
SELECT is((SELECT item_type || '/' || (metadata ->> 'source_kind') || '/' || (metadata ->> 'trust')
              || '/' || coalesce(metadata ->> 'artifact_digest', 'none') || '/' || hints_used::text
             FROM public.learning_events
            WHERE idempotency_key = 'verified:simulation:ec530000-0000-4000-8000-000000000001'),
  'simulation/simulation/server_verified/none/3', 'It has the same shape, with its own source kind');
SELECT is((SELECT evidence_count FROM public.user_concept_state
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000a'), 2, 'It counts on the same skill record');
SELECT throws_ok($q$ SELECT software_learning_private.record_verified_activity_evidence(
    'ec510000-0000-4000-8000-00000000000a', 'file_assessment', 'excel-budget-total-v1', 2,
    gen_random_uuid(), 'spreadsheet-range-summation', true, 'independent', 'microsoft-excel', NULL, 0) $q$,
  '22023', 'invalid_verified_evidence', 'A file assessment without a fingerprint is refused');
SELECT throws_ok($q$ SELECT software_learning_private.record_verified_activity_evidence(
    'ec510000-0000-4000-8000-00000000000a', 'self_report', 'excel-budget-total-v1', 2,
    gen_random_uuid(), 'spreadsheet-range-summation', true, 'independent', 'microsoft-excel', repeat('a', 64), 0) $q$,
  '22023', 'invalid_verified_evidence', 'A source that is not server-verified is refused');
SELECT throws_ok($q$ SELECT software_learning_private.record_verified_activity_evidence(
    'ec510000-0000-4000-8000-00000000000a', 'file_assessment', 'excel-budget-total-v1', 2,
    gen_random_uuid(), 'no-such-concept', true, 'independent', 'microsoft-excel', repeat('a', 64), 0) $q$,
  '55000', 'evidence_concept_missing', 'A concept that does not exist is refused');

-- ------------------------------------------------- nobody else can write it ---
DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000c',
  'ec520000-0000-4000-8000-00000000000c'); END $$;
SET LOCAL ROLE authenticated;
SELECT throws_ok($q$ SELECT public.record_events(ARRAY[jsonb_build_object(
    'idempotency_key', 'xl-forge-1', 'session_id', 'ec540000-0000-4000-8000-000000000001', 'client_seq', 1,
    'event_type', 'verified_activity_evidence', 'item_type', 'file_assessment',
    'item_id', 'excel-budget-total-v1', 'score', 1.0)]) $q$,
  '42501', 'verified_evidence_is_server_only', 'A client cannot record the verified event type');
SELECT throws_ok($q$ SELECT public.record_events(ARRAY[jsonb_build_object(
    'idempotency_key', 'xl-forge-2', 'session_id', 'ec540000-0000-4000-8000-000000000001', 'client_seq', 1,
    'event_type', 'practice_attempt', 'item_type', 'file_assessment',
    'item_id', 'excel-budget-total-v1', 'score', 1.0,
    'metadata', jsonb_build_object('trust', 'server_verified', 'can_award_skill', true))]) $q$,
  '42501', 'verified_evidence_is_server_only', 'A client cannot mark its own event as server-verified');
SELECT throws_ok($q$ SELECT public.record_events(ARRAY[jsonb_build_object(
    'idempotency_key', 'verified:file_assessment:ec530000-0000-4000-8000-000000000002',
    'session_id', 'ec540000-0000-4000-8000-000000000001', 'client_seq', 1,
    'event_type', 'practice_attempt', 'item_type', 'term', 'item_id', 'xl-card', 'score', 1.0)]) $q$,
  '42501', 'verified_evidence_is_server_only', 'A client cannot occupy the key an attempt''s evidence will use');
SELECT throws_ok($q$ SELECT public.record_events(ARRAY[jsonb_build_object(
    'idempotency_key', 'xl-forge-4', 'session_id', 'verified:ec530000-0000-4000-8000-000000000002',
    'client_seq', 1, 'event_type', 'practice_attempt', 'item_type', 'term', 'item_id', 'xl-card', 'score', 1.0)]) $q$,
  '42501', 'verified_evidence_is_server_only', 'A client cannot occupy the session an attempt''s evidence will use');
INSERT INTO t_res VALUES ('c-plain', public.record_events(ARRAY[jsonb_build_object(
    'idempotency_key', 'xl-plain-1', 'session_id', 'ec540000-0000-4000-8000-000000000001', 'client_seq', 1,
    'event_type', 'practice_attempt', 'item_type', 'term', 'item_id', 'xl-card', 'score', 1.0)]));
RESET ROLE;
SELECT is((SELECT response -> 'results' -> 0 ->> 'status' FROM t_res WHERE label = 'c-plain'),
  'accepted', 'An ordinary event is still accepted');
SELECT is((SELECT count(*)::integer FROM public.learning_events
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000c'), 1, 'Only the ordinary event was stored');

-- The guard does not depend on who is asking: even the database owner must go
-- through the writer.
SELECT throws_ok($q$ INSERT INTO public.learning_events (user_id, event_type, item_type, item_id)
    VALUES ('ec510000-0000-4000-8000-00000000000c', 'verified_activity_evidence', 'file_assessment', 'excel-budget-total-v1') $q$,
  '42501', 'verified_evidence_is_server_only', 'A direct insert of the verified type is refused');
SELECT throws_ok($q$ UPDATE public.learning_events SET score = 0
    WHERE user_id = 'ec510000-0000-4000-8000-00000000000a' AND event_type = 'verified_activity_evidence' $q$,
  '42501', 'verified_evidence_is_server_only', 'A verified event cannot be changed');
SELECT throws_ok($q$ UPDATE public.learning_events SET event_type = 'practice_attempt'
    WHERE user_id = 'ec510000-0000-4000-8000-00000000000b' AND event_type = 'verified_activity_evidence' $q$,
  '42501', 'verified_evidence_is_server_only', 'A verified event cannot be turned into another type');
SELECT throws_ok($q$ UPDATE public.learning_events SET event_type = 'verified_activity_evidence'
    WHERE user_id = 'ec510000-0000-4000-8000-00000000000c' $q$,
  '42501', 'verified_evidence_is_server_only', 'An ordinary event cannot be promoted');
SELECT throws_ok($q$ UPDATE public.learning_events SET metadata = '{"trust":"server_verified"}'::jsonb
    WHERE user_id = 'ec510000-0000-4000-8000-00000000000c' $q$,
  '42501', 'verified_evidence_is_server_only', 'An ordinary event cannot be given the trust mark');
SELECT is((SELECT count(*)::integer FROM software_learning_private.verified_event_grants), 0,
  'The writer leaves nothing behind in its grant table');
SELECT ok(NOT has_table_privilege(r, 'software_learning_private.verified_event_grants',
    'SELECT, INSERT, UPDATE, DELETE, TRUNCATE'),
  r || ' cannot touch the grant table')
  FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) AS r;
SELECT ok((SELECT relrowsecurity FROM pg_class
            WHERE oid = 'software_learning_private.verified_event_grants'::regclass),
  'The grant table has row security on as well');
INSERT INTO software_learning_private.verified_event_grants (event_id)
VALUES ('ec550000-0000-4000-8000-000000000001');
SELECT throws_ok($q$ INSERT INTO public.learning_events (id, user_id, event_type, item_type, item_id)
    VALUES ('ec550000-0000-4000-8000-000000000002', 'ec510000-0000-4000-8000-00000000000c',
            'verified_activity_evidence', 'file_assessment', 'excel-budget-total-v1') $q$,
  '42501', 'verified_evidence_is_server_only', 'A grant covers one row id only');
SELECT throws_ok($q$ INSERT INTO public.learning_events (id, user_id, event_type, item_type, item_id, metadata)
    VALUES ('ec550000-0000-4000-8000-000000000001', 'ec510000-0000-4000-8000-00000000000c',
            'practice_attempt', 'file_assessment', 'excel-budget-total-v1', '{"trust":"server_verified"}') $q$,
  '42501', 'verified_evidence_is_server_only', 'A grant covers the verified type only');
DELETE FROM software_learning_private.verified_event_grants;

-- ------------------------------------------------------- five checks, then stop ---
DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000c',
  'ec520000-0000-4000-8000-00000000000c'); END $$;
SET LOCAL ROLE authenticated;
INSERT INTO t_res VALUES ('c1', public.sl_issue_excel_budget_attempt());
RESET ROLE;
DO $five$
DECLARE
  v_open jsonb;
  v_done jsonb;
BEGIN
  FOR v_i IN 1..5 LOOP
    v_open := public.sl_excel_check_begin(pg_temp.attempt('c1'),
      'ec510000-0000-4000-8000-00000000000c', 'ec520000-0000-4000-8000-00000000000c');
    IF v_open ->> 'status' <> 'open' OR (v_open ->> 'checks_used')::integer <> v_i THEN
      RAISE EXCEPTION 'check % did not open: %', v_i, v_open;
    END IF;
    v_done := public.sl_excel_check_finish((v_open ->> 'ticket')::uuid,
      'ec510000-0000-4000-8000-00000000000c', 'ec520000-0000-4000-8000-00000000000c',
      2, repeat('f', 64),
      (ARRAY['setup', 'inconclusive', 'rejected', 'setup', 'inconclusive'])[v_i],
      (ARRAY['sheet_missing', 'formula_unsupported', 'macros', 'total_missing', 'formula_external'])[v_i],
      pg_temp.crit(NULL, NULL, NULL, NULL));
    IF v_done ->> 'status' <> 'recorded' OR (v_done ->> 'attempt_finished')::boolean THEN
      RAISE EXCEPTION 'check % was not a hint: %', v_i, v_done;
    END IF;
    PERFORM pg_temp.wait_out_gap(pg_temp.attempt('c1'));
  END LOOP;
END $five$;
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('c1'),
    'ec510000-0000-4000-8000-00000000000c', 'ec520000-0000-4000-8000-00000000000c')),
  'refused:limit', 'A sixth check is refused');
SELECT is((SELECT count(*)::integer FROM public.learning_events
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000c'
              AND event_type = 'verified_activity_evidence'), 0,
  'Five checks that could not be marked recorded no evidence');
SELECT is((SELECT status || '/' || check_count::text || '/' || check_outcome
             FROM public.software_learning_attempts WHERE id = pg_temp.attempt('c1')),
  'issued/5/inconclusive', 'The attempt is used up but not marked');

-- -------------------------------------------------------------- running out of time ---
DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000d',
  'ec520000-0000-4000-8000-00000000000d'); END $$;
SET LOCAL ROLE authenticated;
INSERT INTO t_res VALUES ('d1', public.sl_issue_excel_budget_attempt());
INSERT INTO t_res VALUES ('d2', public.sl_issue_excel_budget_attempt());
SELECT throws_ok($q$ SELECT public.sl_issue_excel_budget_attempt() $q$,
  '42501', 'attempt_open', 'A third open attempt is refused');
RESET ROLE;

-- The ticket lasts two minutes.
INSERT INTO t_res VALUES ('d1-c1', public.sl_excel_check_begin(pg_temp.attempt('d1'),
  'ec510000-0000-4000-8000-00000000000d', 'ec520000-0000-4000-8000-00000000000d'));
UPDATE public.software_learning_attempts SET processing_claimed_at = now() - interval '3 minutes'
 WHERE id = pg_temp.attempt('d1');
SELECT is(pg_temp.reason(public.sl_excel_check_finish(pg_temp.ticket('d1-c1'),
    'ec510000-0000-4000-8000-00000000000d', 'ec520000-0000-4000-8000-00000000000d',
    2, repeat('a', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:expired', 'A result that arrives after two minutes is refused');

-- The gate is checked again when the result arrives.
INSERT INTO t_res VALUES ('d2-c1', public.sl_excel_check_begin(pg_temp.attempt('d2'),
  'ec510000-0000-4000-8000-00000000000d', 'ec520000-0000-4000-8000-00000000000d'));
UPDATE private.site_feature_controls SET enabled = false
 WHERE feature_key = 'learning.excel_workbook_check';
SELECT is(pg_temp.reason(public.sl_excel_check_finish(pg_temp.ticket('d2-c1'),
    'ec510000-0000-4000-8000-00000000000d', 'ec520000-0000-4000-8000-00000000000d',
    2, repeat('a', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:feature_off', 'Turned off while a check is running: the result is not recorded');
UPDATE private.site_feature_controls SET enabled = true
 WHERE feature_key = 'learning.excel_workbook_check';

-- The attempt lasts 45 minutes.
UPDATE public.software_learning_attempts
   SET issued_at = now() - interval '2 hours', expires_at = now() - interval '90 minutes'
 WHERE id = pg_temp.attempt('d2');
SELECT is(pg_temp.reason(public.sl_excel_check_finish(pg_temp.ticket('d2-c1'),
    'ec510000-0000-4000-8000-00000000000d', 'ec520000-0000-4000-8000-00000000000d',
    2, repeat('a', 64), 'pass', 'ok', pg_temp.crit(true, true, true, true))),
  'refused:expired', 'A result for an attempt that has run out is refused');
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('d2'),
    'ec510000-0000-4000-8000-00000000000d', 'ec520000-0000-4000-8000-00000000000d')),
  'refused:expired', 'An attempt that has run out cannot be checked');
SELECT is((SELECT count(*)::integer FROM public.learning_events
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000d'), 0,
  'None of the late results recorded anything');

-- An attempt issued for the stored-file path (checker 1) is not checkable here.
UPDATE public.software_learning_attempts SET checker_version = 1, last_check_at = NULL
 WHERE id = pg_temp.attempt('d1');
SELECT is(pg_temp.reason(public.sl_excel_check_begin(pg_temp.attempt('d1'),
    'ec510000-0000-4000-8000-00000000000d', 'ec520000-0000-4000-8000-00000000000d')),
  'refused:stale_checker', 'An attempt issued for another checker is refused');

-- ----------------------------------------------------------------- housekeeping ---
INSERT INTO public.software_learning_attempts (id, owner_id, issued_session_id, issued_at, expires_at, checker_version)
VALUES
 ('ec560000-0000-4000-8000-000000000001', 'ec510000-0000-4000-8000-00000000000e',
  'ec520000-0000-4000-8000-00000000000e', now() - interval '3 days', now() - interval '3 days' + interval '45 minutes', 2),
 ('ec560000-0000-4000-8000-000000000002', 'ec510000-0000-4000-8000-00000000000e',
  'ec520000-0000-4000-8000-00000000000e', now() - interval '3 hours', now() - interval '3 hours' + interval '45 minutes', 2);
INSERT INTO software_learning_private.excel_attempt_inputs (attempt_id, expected_inputs)
SELECT a.id, (SELECT response -> 'inputs' FROM t_res WHERE label = 'a1')
  FROM public.software_learning_attempts a WHERE a.id::text LIKE 'ec560000-%';
INSERT INTO software_learning_private.excel_issuance_log (owner_id, issued_at) VALUES
 ('ec510000-0000-4000-8000-00000000000e', now() - interval '3 days'),
 ('ec510000-0000-4000-8000-00000000000e', now() - interval '3 hours');

DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000b',
  'ec520000-0000-4000-8000-00000000000b'); END $$;
SET LOCAL ROLE authenticated;
INSERT INTO t_res VALUES ('b2', public.sl_issue_excel_budget_attempt());
RESET ROLE;
SELECT is((SELECT array_agg(id::text ORDER BY id) FROM public.software_learning_attempts
            WHERE id::text LIKE 'ec560000-%'),
  ARRAY['ec560000-0000-4000-8000-000000000002'],
  'Starting an attempt clears attempt records more than a day past their time, and no newer ones');
SELECT is((SELECT count(*)::integer FROM software_learning_private.excel_attempt_inputs
            WHERE attempt_id = 'ec560000-0000-4000-8000-000000000001'), 0, 'Their amounts go with them');
SELECT is((SELECT count(*)::integer FROM software_learning_private.excel_issuance_log
            WHERE owner_id = 'ec510000-0000-4000-8000-00000000000e'), 1,
  'Quota entries older than two days are cleared, and no newer ones');

-- A finished attempt no longer counts as open, and its record outlives it.
SELECT is((SELECT (response ->> 'status') FROM t_res WHERE label = 'b2'), 'issued',
  'After a finished attempt the learner can start another');
DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000b',
  'ec520000-0000-4000-8000-00000000000b'); END $$;
SET LOCAL ROLE authenticated;
SELECT is(public.sl_delete_excel_budget_attempt(pg_temp.attempt('b1')), true,
  'The learner can remove a finished attempt');
RESET ROLE;
SELECT is((SELECT count(*)::integer FROM public.learning_events
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000b'
              AND event_type = 'verified_activity_evidence'), 1,
  'Removing the attempt does not remove what it proved');

-- The daily allowance.
UPDATE public.software_learning_attempts SET status = 'failed'
 WHERE owner_id = 'ec510000-0000-4000-8000-00000000000e';
DO $$ BEGIN PERFORM pg_temp.act_as('ec510000-0000-4000-8000-00000000000e',
  'ec520000-0000-4000-8000-00000000000e'); END $$;
SET LOCAL ROLE authenticated;
DO $quota$
DECLARE
  v_attempt jsonb;
BEGIN
  FOR v_i IN 1..11 LOOP
    v_attempt := public.sl_issue_excel_budget_attempt();
    IF NOT public.sl_delete_excel_budget_attempt((v_attempt ->> 'attempt_id')::uuid) THEN
      RAISE EXCEPTION 'could not remove attempt %', v_i;
    END IF;
  END LOOP;
END $quota$;
SELECT throws_ok($q$ SELECT public.sl_issue_excel_budget_attempt() $q$,
  '42501', 'daily_limit', 'The thirteenth start in a day is refused, counting one from three hours ago');
RESET ROLE;

-- ---------------------------------------------------- erased with the account ---
DELETE FROM auth.users WHERE id = 'ec510000-0000-4000-8000-00000000000a';
SELECT is((SELECT count(*)::integer FROM public.learning_events
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000a')
        + (SELECT count(*)::integer FROM public.user_concept_state
            WHERE user_id = 'ec510000-0000-4000-8000-00000000000a')
        + (SELECT count(*)::integer FROM public.software_learning_attempts
            WHERE owner_id = 'ec510000-0000-4000-8000-00000000000a'), 0,
  'Deleting the account removes its attempts, its evidence and its skill record');

SELECT * FROM finish();
ROLLBACK;
