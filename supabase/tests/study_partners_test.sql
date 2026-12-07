-- Manager mode Phase 8, study partners (SP-1, SP-2): every way round the server
-- checks. The switches, signed-out callers and guests, adults only, first
-- names, matching (same course, longest waiting, never stale, never a teenager
-- or an unknown age), answers, what a partner sees, cheers, leaving, stopping,
-- the decline cap, lapsed suggestions, the fixed age and account deletion;
-- and (SP-2) reporting, blocking from here or anywhere else in Manager mode,
-- what a moderator sees, and the administrator's bar.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(132);

-- Turned on by 20261213190000; set back to the seeded state for the checks below.
SELECT is((SELECT count(*)::int FROM private.site_feature_controls
            WHERE feature_key IN ('people.study_partners') AND enabled AND release_ready), 1,
  'Turned on in production by migration 20261213190000');
SELECT is((SELECT count(*)::int FROM private.site_feature_change_audit
            WHERE feature_key IN ('people.study_partners') AND reason LIKE '%migration 20261213190000%'), 1,
  'Turning it on was recorded once');
UPDATE private.site_feature_controls SET enabled = false, release_ready = false
 WHERE feature_key IN ('people.study_partners');

SELECT ok((SELECT NOT enabled AND NOT release_ready FROM private.site_feature_controls
            WHERE feature_key = 'people.study_partners'),
  'The study partners switch is seeded off');

-- 1 Amy · 2 Bo · 3 Cy (another course) · 4 Teo (15) · 5 guest · 6 Kit (10)
-- 7 Dan (stale) · 8 Eve (restates as a child) · 9 Fay (no stated age)
-- 10 Gus (has used up his noes) · 11 Hal (deletes his account)
CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('5b0d0000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
INSERT INTO auth.users (id, email, is_anonymous)
SELECT pg_temp.person(n), CASE WHEN n <> 5 THEN 'sp-' || n || '@example.invalid' END, n = 5
  FROM generate_series(1, 11) AS n;

CREATE FUNCTION pg_temp.act_as(n integer) RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true),
         set_config('request.jwt.claims',
           json_build_object('sub', pg_temp.person(n), 'role', 'authenticated')::text, true)
$$;
CREATE FUNCTION pg_temp.year_ago(n integer) RETURNS integer LANGUAGE sql AS
$$ SELECT date_part('year', now() AT TIME ZONE 'UTC')::integer - n $$;
CREATE FUNCTION pg_temp.goal(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('5b0d0000-0000-4000-8000-000000000' || (100 + n)::text)::uuid $$;
CREATE FUNCTION pg_temp.request(n integer) RETURNS jsonb LANGUAGE sql AS
$$ SELECT r FROM jsonb_array_elements(public.get_my_study_partners()->'requests') AS r
    WHERE r->>'root_id' = pg_temp.goal(n)::text $$;
GRANT EXECUTE ON FUNCTION pg_temp.act_as(integer), pg_temp.person(integer), pg_temp.year_ago(integer),
  pg_temp.goal(integer), pg_temp.request(integer) TO authenticated, anon;

-- Six published goals and a draft. Goal 1 has a concept and a lesson node.
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public, review_status, created_by)
SELECT pg_temp.goal(n), 'career', 'sp goal ' || n, 'sp-goal-' || n,
       CASE WHEN n = 9 THEN 'draft' ELSE 'published' END, n <> 9,
       CASE WHEN n = 9 THEN 'unreviewed' ELSE 'approved' END, pg_temp.person(1)
  FROM unnest(ARRAY[1, 2, 3, 4, 5, 6, 9]) AS n;
INSERT INTO public.target_versions (id, target_id, version_code, title, status) VALUES
 ('5b0d0000-0000-4000-8000-000000000211', pg_temp.goal(1), 'v1', 'sp one v1', 'published'),
 ('5b0d0000-0000-4000-8000-000000000212', pg_temp.goal(2), 'v1', 'sp two v1', 'published');
INSERT INTO public.curriculum_nodes (id, target_version_id, node_type, title) VALUES
 ('5b0d0000-0000-4000-8000-000000000221', '5b0d0000-0000-4000-8000-000000000211', 'objective', 'sp node one'),
 ('5b0d0000-0000-4000-8000-000000000222', '5b0d0000-0000-4000-8000-000000000212', 'objective', 'sp node two');
INSERT INTO public.knowledge_concepts (id, name, slug, created_by) VALUES
 ('5b0d0000-0000-4000-8000-000000000231', 'sp fractions', 'sp-fractions', pg_temp.person(1)),
 ('5b0d0000-0000-4000-8000-000000000232', 'sp other topic', 'sp-other-topic', pg_temp.person(1));
INSERT INTO public.curriculum_node_concepts (curriculum_node_id, concept_id) VALUES
 ('5b0d0000-0000-4000-8000-000000000221', '5b0d0000-0000-4000-8000-000000000231'),
 ('5b0d0000-0000-4000-8000-000000000222', '5b0d0000-0000-4000-8000-000000000232');

CREATE TEMP TABLE ids (k text PRIMARY KEY, v text);
GRANT ALL ON ids TO authenticated, anon;
CREATE FUNCTION pg_temp.id(k text) RETURNS uuid LANGUAGE sql AS $$ SELECT v::uuid FROM ids WHERE ids.k = $1 $$;
GRANT EXECUTE ON FUNCTION pg_temp.id(text) TO authenticated, anon;

-- Switch off -------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT public.state_my_birth_month(pg_temp.year_ago(40), 3);
SELECT throws_ok($$ SELECT public.get_my_study_partners() $$, '42501', 'feature_disabled',
  'Switch off: nothing is read');
SELECT throws_ok($$ SELECT public.request_study_partner('target', pg_temp.goal(1), 'Amy') $$,
  '42501', 'feature_disabled', 'Switch off: nobody can ask');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'people.study_partners';
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.manager_mode';
SET LOCAL ROLE authenticated;
SELECT throws_ok($$ SELECT public.get_my_study_partners() $$, '42501', 'feature_disabled',
  'Manager mode off: study partners are off too');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'people.manager_mode';

-- Signed out, guests, privileges -----------------------------------------------
SET LOCAL ROLE anon;
SELECT throws_ok($$ SELECT public.get_my_study_partners() $$, '42501', NULL, 'Signed out: refused');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.get_my_study_partners() $$, '42501', 'account_required',
  'A guest is refused');
SELECT throws_ok($$ SELECT public.request_study_partner('target', pg_temp.goal(1), 'Gina') $$,
  '42501', 'account_required', 'A guest cannot ask');
RESET ROLE;
SELECT is_empty($$
  SELECT p.oid::regprocedure::text FROM pg_proc AS p
   WHERE p.pronamespace = 'public'::regnamespace
     AND p.proname IN ('get_my_study_partners', 'request_study_partner', 'find_study_partner',
       'answer_study_partner', 'leave_study_partner', 'stop_study_partner_request',
       'send_study_partner_cheer', 'mark_study_partner_cheers_seen')
     AND (has_function_privilege('anon', p.oid, 'EXECUTE') OR NOT p.prosecdef) $$,
  'No study-partner function is callable signed out, and every one checks on the server');
SELECT is((SELECT count(*)::int FROM pg_proc AS p
            WHERE p.pronamespace = 'public'::regnamespace
              AND p.proname IN ('get_my_study_partners', 'request_study_partner', 'find_study_partner',
                'answer_study_partner', 'leave_study_partner', 'stop_study_partner_request',
                'send_study_partner_cheer', 'mark_study_partner_cheers_seen')
              AND has_function_privilege('authenticated', p.oid, 'EXECUTE')), 8,
  'Signed-in accounts can call them (the server then checks who they are)');
SELECT is_empty($$
  SELECT c.relname FROM pg_class AS c
   WHERE c.relnamespace = 'private'::regnamespace AND c.relname LIKE 'partner\_%' AND c.relkind = 'r'
     AND (NOT c.relrowsecurity
          OR has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
          OR has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) $$,
  'No study-partner table is reachable from the browser');
SELECT is_empty($$
  SELECT p.oid::regprocedure::text FROM pg_proc AS p
   WHERE p.pronamespace = 'private'::regnamespace AND p.proname LIKE 'partner\_%'
     AND (has_function_privilege('authenticated', p.oid, 'EXECUTE')
          OR has_function_privilege('anon', p.oid, 'EXECUTE')) $$,
  'No study-partner helper is callable directly');

-- Ages ------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);  SELECT public.state_my_birth_month(pg_temp.year_ago(30), 1);
SELECT pg_temp.act_as(3);  SELECT public.state_my_birth_month(pg_temp.year_ago(55), 7);
SELECT pg_temp.act_as(4);  SELECT public.state_my_birth_month(pg_temp.year_ago(15), 1);
SELECT pg_temp.act_as(7);  SELECT public.state_my_birth_month(pg_temp.year_ago(35), 2);
SELECT pg_temp.act_as(8);  SELECT public.state_my_birth_month(pg_temp.year_ago(25), 2);
SELECT pg_temp.act_as(10); SELECT public.state_my_birth_month(pg_temp.year_ago(45), 2);
SELECT pg_temp.act_as(11); SELECT public.state_my_birth_month(pg_temp.year_ago(28), 2);
SELECT pg_temp.act_as(6);
SELECT is(public.state_my_birth_month(pg_temp.year_ago(10), 1)->>'status', 'too_young',
  'A child states their age and nothing is stored');
SELECT is(public.get_my_study_partners(), '{"available": false}'::jsonb,
  'A child sees that study partners are not available, and nothing else');
SELECT pg_temp.act_as(4);
SELECT is(public.get_my_study_partners(), '{"available": false}'::jsonb,
  'A teenager sees that study partners are not available, and nothing else');
SELECT throws_ok($$ SELECT public.request_study_partner('target', pg_temp.goal(1), 'Teo') $$,
  '42501', 'adults_only', 'A teenager cannot ask');
SELECT pg_temp.act_as(9);
SELECT is(public.get_my_study_partners(), '{"available": false}'::jsonb,
  'Someone who has not stated an age sees nothing');
SELECT throws_ok($$ SELECT public.request_study_partner('target', pg_temp.goal(1), 'Fay') $$,
  '42501', 'adults_only', '... and cannot ask');
RESET ROLE;

-- First names -------------------------------------------------------------------
SELECT ok(bool_and(private.partner_name_ok(n)), 'Ordinary first names are accepted, in any script')
  FROM unnest(ARRAY['Amy', 'José', 'Zoë', 'Анна', 'O''Neil', 'Mary-Ann', 'Mary Ann', '美咲', 'Nguyễn']) AS n;
SELECT is(array_agg(n ORDER BY n), NULL::text[], 'Names that could carry contact details are refused')
  FROM unnest(ARRAY['Amy2', 'a@b', 'amy.smith', 'Mary  Ann', 'Mary Ann Lee', ' Amy', 'Amy-', '',
    'Ａmy', 'Amy𝟏', 'Amy①', 'Amy٣', 'call/me', 'Amy_', 'Amy#', 'Abcdefghijklmnopqrstu',
    'Amy😀', 'Amy:', 'Amy²']) AS n
 WHERE private.partner_name_ok(n);
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.request_study_partner('target', pg_temp.goal(1), 'Amy 555 1234') $$,
  '22023', 'invalid_first_name', 'The server refuses a name with a phone number');
SELECT throws_ok($$ SELECT public.request_study_partner('target', pg_temp.goal(9), 'Amy') $$,
  '22023', 'invalid_course', 'Only published, public goals and courses');
SELECT throws_ok($$ SELECT public.request_study_partner('lesson', pg_temp.goal(1), 'Amy') $$,
  '22023', 'invalid_course', 'Only goals and courses, not single lessons');
SELECT is(public.get_my_study_partners()->'requests', '[]'::jsonb, 'Nothing exists before asking');
RESET ROLE;

-- Matching ------------------------------------------------------------------------
-- Three people asked for goal 1 a month ago who must never be suggested: a
-- teenager, someone with no stated age, and someone who has not been back.
INSERT INTO private.partner_profiles (user_id, first_name, last_seen_at)
VALUES (pg_temp.person(4), 'Teo', now()), (pg_temp.person(9), 'Fay', now()),
       (pg_temp.person(7), 'Dan', now() - interval '20 days');
INSERT INTO private.partner_requests (user_id, root_type, root_id, requested_at)
SELECT pg_temp.person(n), 'target', pg_temp.goal(1), now() - interval '30 days' FROM unnest(ARRAY[4, 9, 7]) AS n;

SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT is(public.request_study_partner('target', pg_temp.goal(1), 'Amy')->>'suggested', 'false',
  'Amy asks for goal 1: nobody suitable is looking');
SELECT is(pg_temp.request(1)->>'state', 'looking', '... so she is looking');
SELECT pg_temp.act_as(3);
SELECT is(public.request_study_partner('target', pg_temp.goal(2), 'Cy')->>'suggested', 'false',
  'Cy asks for another goal and is not suggested to Amy');
SELECT pg_temp.act_as(2);
SELECT is(public.request_study_partner('target', pg_temp.goal(1), 'Bo')->>'suggested', 'true',
  'Bo asks for goal 1 and is suggested a partner');
RESET ROLE;
SELECT is((SELECT array_agg(u ORDER BY u) FROM private.partner_pairings AS p,
             LATERAL unnest(ARRAY[p.user_a, p.user_b]) AS u
            WHERE p.root_id = pg_temp.goal(1)),
  ARRAY[pg_temp.person(1), pg_temp.person(2)],
  'The partner is Amy: never the teenager, the unknown age or the stale request, though they waited longer');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT is(public.find_study_partner('target', pg_temp.goal(1))->>'suggested', 'true',
  'Looking again keeps the same suggestion');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.partner_pairings WHERE root_id = pg_temp.goal(1)), 1,
  '... and makes no second one');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT is(pg_temp.request(1)->>'state', 'suggested', 'Amy sees a suggestion');
SELECT is(pg_temp.request(1)->'pairing'->>'partner_name', 'Bo', '... with Bo''s first name');
SELECT ok(pg_temp.request(1)->'pairing'->'days_last_7' = 'null'::jsonb,
  '... and nothing about Bo''s studying before both say yes');
SELECT ok(position(pg_temp.person(2)::text IN public.get_my_study_partners()::text) = 0,
  'Bo''s account id is never sent to Amy');
SELECT is(pg_temp.request(1)->>'title', 'sp goal 1', 'The course is named');
SELECT pg_temp.act_as(4);
SELECT is(public.get_my_study_partners(), '{"available": false}'::jsonb,
  'The teenager with a planted request still sees nothing');


-- Only the two people can touch their pairing -------------------------------------
SELECT pg_temp.act_as(2);
INSERT INTO ids SELECT 'p1', pg_temp.request(1)->'pairing'->>'id';
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.answer_study_partner(pg_temp.id('p1'), true) $$, '42501', 'not_found',
  'Someone else cannot say yes to it');
SELECT throws_ok($$ SELECT public.answer_study_partner(gen_random_uuid(), true) $$, '42501', 'not_found',
  '... with the same error as a made-up id');
SELECT throws_ok($$ SELECT public.send_study_partner_cheer(pg_temp.id('p1'), 'well_done') $$, '42501', 'not_found',
  '... cannot cheer');
SELECT throws_ok($$ SELECT public.leave_study_partner(pg_temp.id('p1')) $$, '42501', 'not_found',
  '... cannot end it');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.send_study_partner_cheer(pg_temp.id('p1'), 'well_done') $$, '42501', 'not_found',
  'Nobody can cheer before both said yes');

-- Both say yes ------------------------------------------------------------------------
SELECT pg_temp.act_as(1);
SELECT is(public.answer_study_partner(pg_temp.id('p1'), true)->>'state', 'suggested', 'Amy says yes');
SELECT pg_temp.act_as(2);
SELECT is(pg_temp.request(1)->'pairing'->>'they_said_yes', 'true', 'Bo sees that Amy said yes');
SELECT is(public.answer_study_partner(pg_temp.id('p1'), true)->>'state', 'partnered', 'Bo says yes: they are partners');
RESET ROLE;

-- What a partner sees: only days studied, only on that goal ------------------------
INSERT INTO public.learning_events (user_id, event_type, item_type, item_id, score, metadata, occurred_at) VALUES
 (pg_temp.person(2), 'concept_evidence', 'multipleChoice', gen_random_uuid(), 0,
  '{"concept_id": "5b0d0000-0000-4000-8000-000000000231"}', now()),
 (pg_temp.person(2), 'concept_evidence', 'multipleChoice', gen_random_uuid(), 1,
  '{"concept_id": "5b0d0000-0000-4000-8000-000000000232"}', now() - interval '1 day'),
 (pg_temp.person(2), 'concept_evidence', 'multipleChoice', gen_random_uuid(), 1,
  '{"concept_id": "5b0d0000-0000-4000-8000-000000000231"}', now() - interval '10 days');
INSERT INTO public.learner_activity_progress (user_id, content_kind, content_id, version_key, reporting_date_utc)
VALUES (pg_temp.person(2), 'curriculum_node_lesson', '5b0d0000-0000-4000-8000-000000000221', 'v1',
        (now() AT TIME ZONE 'UTC')::date - 2);
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT is((pg_temp.request(1)->'pairing'->>'days_last_7')::int, 2,
  'Amy sees how many of the last 7 days Bo studied goal 1, and nothing from other goals or older days');
SELECT is((SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(pg_temp.request(1)->'pairing') AS k),
  ARRAY['cheers', 'cheers_sent_today', 'days_last_7', 'i_said_yes', 'id', 'partner_name', 'proposed_at',
        'started_at', 'they_said_yes'],
  'A partnership shows nothing else about Bo');

-- Cheers --------------------------------------------------------------------------------
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.send_study_partner_cheer(pg_temp.id('p1'), 'call me') $$, '22023', 'invalid_cheer',
  'Only the four fixed cheers');
SELECT lives_ok($$ SELECT public.send_study_partner_cheer(pg_temp.id('p1'), 'well_done');
                   SELECT public.send_study_partner_cheer(pg_temp.id('p1'), 'keep_going');
                   SELECT public.send_study_partner_cheer(pg_temp.id('p1'), 'good_luck') $$,
  'Bo sends three cheers');
SELECT throws_ok($$ SELECT public.send_study_partner_cheer(pg_temp.id('p1'), 'studied_today') $$, 'P0001',
  'too_many_cheers', '... and no more than three a day');
SELECT pg_temp.act_as(1);
SELECT is(jsonb_array_length(pg_temp.request(1)->'pairing'->'cheers'), 3, 'Amy sees Bo''s cheers');
RESET ROLE;
INSERT INTO ids SELECT 'c1', min(id::text) FROM private.partner_cheers;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(3);
SELECT public.mark_study_partner_cheers_seen(ARRAY[pg_temp.id('c1')]);
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.partner_cheers WHERE seen_at IS NOT NULL), 0,
  'Someone else cannot mark them seen');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT public.mark_study_partner_cheers_seen(ARRAY(
  SELECT (c->>'id')::uuid FROM jsonb_array_elements(pg_temp.request(1)->'pairing'->'cheers') AS c));
SELECT is((SELECT bool_and((c->>'seen')::boolean) FROM jsonb_array_elements(pg_temp.request(1)->'pairing'->'cheers') AS c),
  true, 'Amy marks them seen');

-- The stated age is fixed ---------------------------------------------------------------
SELECT throws_ok($$ SELECT public.state_my_birth_month(pg_temp.year_ago(16), 3) $$, 'P0001',
  'age_fixed_with_partners', 'Amy cannot change her stated age while she has study partners');
SELECT is(public.state_my_birth_month(pg_temp.year_ago(40), 3)->>'status', 'adult',
  '... restating the same age is fine');

-- Up to three goals; declining -----------------------------------------------------------
SELECT is(public.request_study_partner('target', pg_temp.goal(2), 'Amy')->>'suggested', 'true',
  'Amy also asks for goal 2 and is suggested Cy');
SELECT public.request_study_partner('target', pg_temp.goal(3), 'Amy');
SELECT throws_ok($$ SELECT public.request_study_partner('target', pg_temp.goal(4), 'Amy') $$, 'P0001',
  'too_many_requests', 'No more than three goals at a time');
SELECT pg_temp.act_as(3);
INSERT INTO ids SELECT 'p2', pg_temp.request(2)->'pairing'->>'id';
SELECT is(public.answer_study_partner(pg_temp.id('p2'), false)->>'state', 'looking', 'Cy says no thanks');
SELECT pg_temp.act_as(1);
SELECT is(pg_temp.request(2)->>'state', 'looking', 'Amy is looking again on goal 2');
SELECT is(public.find_study_partner('target', pg_temp.goal(2))->>'suggested', 'false',
  '... and Cy is never suggested to her again');
SELECT throws_ok($$ SELECT public.find_study_partner('target', pg_temp.goal(4)) $$, 'P0001', 'no_request',
  'Looking again needs a request');
RESET ROLE;
SELECT is((SELECT reason FROM private.partner_not_again
            WHERE user_a = least(pg_temp.person(1), pg_temp.person(3))
              AND user_b = greatest(pg_temp.person(1), pg_temp.person(3))), 'declined',
  'Only ids and the reason are kept');

-- The decline cap -------------------------------------------------------------------------
INSERT INTO private.partner_not_again (user_a, user_b, ended_by, reason)
SELECT least(pg_temp.person(10), pg_temp.person(n)), greatest(pg_temp.person(10), pg_temp.person(n)),
       pg_temp.person(10), 'declined'
  FROM unnest(ARRAY[2, 4, 6, 7, 9]) AS n;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(10);
SELECT is(public.request_study_partner('target', pg_temp.goal(3), 'Gus')->>'suggested', 'true',
  'Gus asks for goal 3 and is suggested Amy');
INSERT INTO ids SELECT 'p3', pg_temp.request(3)->'pairing'->>'id';
SELECT throws_ok($$ SELECT public.answer_study_partner(pg_temp.id('p3'), false) $$, 'P0001',
  'too_many_declines', 'After five noes in 30 days, no more, so nobody can page through the people looking');

-- Stopping --------------------------------------------------------------------------------
SELECT pg_temp.act_as(1);
SELECT public.stop_study_partner_request('target', pg_temp.goal(3));
SELECT ok(pg_temp.request(3) IS NULL, 'Amy stops looking on goal 3');
SELECT pg_temp.act_as(10);
SELECT is(pg_temp.request(3)->>'state', 'looking', 'Gus is looking again; the suggestion is gone');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.partner_pairings WHERE id = pg_temp.id('p3')), 0,
  'The suggestion row is deleted');

-- Leaving ----------------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT public.leave_study_partner(pg_temp.id('p1'));
SELECT is(pg_temp.request(1)->>'state', 'looking', 'Amy leaves Bo');
SELECT pg_temp.act_as(2);
SELECT is(pg_temp.request(1)->>'state', 'looking', 'Bo no longer has a partner on goal 1');
SELECT ok(pg_temp.request(1)->'pairing' = 'null'::jsonb, '... and sees nothing of Amy');
SELECT throws_ok($$ SELECT public.send_study_partner_cheer(pg_temp.id('p1'), 'well_done') $$, '42501', 'not_found',
  '... and cannot cheer her');
SELECT is(public.find_study_partner('target', pg_temp.goal(1))->>'suggested', 'false',
  'They are never suggested to each other again');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.partner_pairings WHERE id = pg_temp.id('p1'))
        + (SELECT count(*)::int FROM private.partner_cheers WHERE pairing_id = pg_temp.id('p1')), 0,
  'Leaving deletes the pairing and its cheers');

-- A new adult on goal 1 is suggested the person who waited longest ---------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(8);
SELECT is(public.request_study_partner('target', pg_temp.goal(1), 'Eve')->>'suggested', 'true',
  'Eve asks for goal 1 and is suggested someone');
RESET ROLE;
SELECT ok((SELECT pg_temp.person(1) IN (user_a, user_b) FROM private.partner_pairings
            WHERE root_id = pg_temp.goal(1) AND pg_temp.person(8) IN (user_a, user_b)),
  '... Amy, who asked before Bo');

-- Lapsed suggestions --------------------------------------------------------------------------
UPDATE private.partner_pairings SET proposed_at = now() - interval '8 days'
 WHERE root_id = pg_temp.goal(1) AND pg_temp.person(8) IN (user_a, user_b);
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT is(pg_temp.request(1)->>'state', 'looking', 'A suggestion nobody finished within 7 days lapses');
SELECT pg_temp.act_as(2);
SELECT public.find_study_partner('target', pg_temp.goal(1));
RESET ROLE;
SELECT is((SELECT reason FROM private.partner_not_again
            WHERE user_a = least(pg_temp.person(1), pg_temp.person(8))
              AND user_b = greatest(pg_temp.person(1), pg_temp.person(8))), 'lapsed',
  '... is cleared at the next look, and not suggested again');
SELECT ok((SELECT pg_temp.person(8) IN (user_a, user_b) FROM private.partner_pairings
            WHERE root_id = pg_temp.goal(1) AND pg_temp.person(2) IN (user_a, user_b)),
  'Bo, looking again, is suggested Eve');

-- Restating as a child removes everything ------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(8);
SELECT is(public.state_my_birth_month(pg_temp.year_ago(10), 1)->>'status', 'too_young',
  'Eve restates her age as 10');
SELECT is(public.get_my_study_partners(), '{"available": false}'::jsonb, '... and sees nothing');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.partner_profiles WHERE user_id = pg_temp.person(8))
        + (SELECT count(*)::int FROM private.partner_requests WHERE user_id = pg_temp.person(8))
        + (SELECT count(*)::int FROM private.partner_pairings WHERE pg_temp.person(8) IN (user_a, user_b))
        + (SELECT count(*)::int FROM private.partner_not_again WHERE pg_temp.person(8) IN (user_a, user_b)), 0,
  '... and every study-partner row about her is deleted');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT is(pg_temp.request(1)->>'state', 'looking', 'Bo is looking again');

-- Account deletion ------------------------------------------------------------------------------
SELECT pg_temp.act_as(1);
SELECT public.stop_study_partner_request('target', pg_temp.goal(1));
SELECT pg_temp.act_as(11);
SELECT public.request_study_partner('target', pg_temp.goal(1), 'Hal');
INSERT INTO ids SELECT 'p4', pg_temp.request(1)->'pairing'->>'id';
SELECT public.answer_study_partner(pg_temp.id('p4'), true);
SELECT pg_temp.act_as(2);
SELECT public.answer_study_partner(pg_temp.id('p4'), true);
SELECT public.send_study_partner_cheer(pg_temp.id('p4'), 'good_luck');
SELECT pg_temp.act_as(11);
SELECT public.send_study_partner_cheer(pg_temp.id('p4'), 'well_done');
RESET ROLE;
SELECT is((SELECT started_at IS NOT NULL FROM private.partner_pairings WHERE id = pg_temp.id('p4')), true,
  'Hal and Bo are partners');
DELETE FROM auth.users WHERE id = pg_temp.person(11);
SELECT is((SELECT count(*)::int FROM private.partner_profiles WHERE user_id = pg_temp.person(11))
        + (SELECT count(*)::int FROM private.partner_requests WHERE user_id = pg_temp.person(11))
        + (SELECT count(*)::int FROM private.partner_pairings WHERE pg_temp.person(11) IN (user_a, user_b))
        + (SELECT count(*)::int FROM private.partner_cheers WHERE pairing_id = pg_temp.id('p4'))
        + (SELECT count(*)::int FROM private.partner_not_again
            WHERE pg_temp.person(11) IN (user_a, user_b, ended_by)), 0,
  'Deleting an account removes everything study partners held about it, and the cheers it received');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT is(pg_temp.request(1)->>'state', 'looking', 'Bo is looking again');

-- Report, block and the administrator's bar (SP-2) ---------------------------------
-- 12 Ivy · 13 Jon · 14 Kay · 15 Lou (adults) · 16 Mo (administrator) · 17 Ned (moderator)
RESET ROLE;
INSERT INTO auth.users (id, email, is_anonymous)
SELECT pg_temp.person(n), 'sp-' || n || '@example.invalid', false FROM generate_series(12, 17) AS n;
INSERT INTO public.moderation_roles (user_id, role) VALUES
  (pg_temp.person(16), 'admin'), (pg_temp.person(17), 'moderator');
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key IN ('people.study_partners', 'people.manager_mode');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(12);
SELECT public.state_my_birth_month(pg_temp.year_ago(42), 5);
SELECT pg_temp.act_as(13);
SELECT public.state_my_birth_month(pg_temp.year_ago(43), 5);
SELECT pg_temp.act_as(14);
SELECT public.state_my_birth_month(pg_temp.year_ago(44), 5);
SELECT pg_temp.act_as(15);
SELECT public.state_my_birth_month(pg_temp.year_ago(45), 5);
SELECT pg_temp.act_as(16);
SELECT public.state_my_birth_month(pg_temp.year_ago(46), 5);
SELECT pg_temp.act_as(17);
SELECT public.state_my_birth_month(pg_temp.year_ago(47), 5);

SELECT pg_temp.act_as(12);
SELECT public.request_study_partner('target', pg_temp.goal(5), 'Ivy');
SELECT pg_temp.act_as(13);
SELECT public.request_study_partner('target', pg_temp.goal(5), 'Jon');
INSERT INTO ids SELECT 'p5', pg_temp.request(5)->'pairing'->>'id';
SELECT public.answer_study_partner(pg_temp.id('p5'), true);
SELECT pg_temp.act_as(12);
SELECT public.answer_study_partner(pg_temp.id('p5'), true);
SELECT public.send_study_partner_cheer(pg_temp.id('p5'), 'keep_going');

SELECT pg_temp.act_as(14);
SELECT throws_ok($$ SELECT public.report_study_partner(pg_temp.id('p5'), 'spam') $$, '42501', 'not_found',
  'Only the two people can report their pairing');
SELECT throws_ok($$ SELECT public.block_study_partner(pg_temp.id('p5')) $$, '42501', 'not_found',
  '... or block from it');
SELECT pg_temp.act_as(13);
SELECT throws_ok($$ SELECT public.report_study_partner(pg_temp.id('p5'), 'minor_safety') $$, '22023',
  'invalid_reason', 'Only the reasons the app offers adults');
SELECT throws_ok($$ SELECT public.report_study_partner(pg_temp.id('p5'), 'other', repeat('x', 501)) $$,
  '22023', 'invalid_details', 'Details are at most 500 characters');
SELECT is(public.report_study_partner(pg_temp.id('p5'), 'harassment', 'Rude cheers'),
  '{"reported": true, "blocked": false}'::jsonb, 'Jon reports Ivy');
SELECT is(pg_temp.request(5)->>'state', 'looking', 'The pairing ends at once for Jon');
SELECT throws_ok($$ SELECT public.report_study_partner(pg_temp.id('p5'), 'spam') $$, '42501', 'not_found',
  'An ended pairing cannot be reported again');
SELECT is(public.find_study_partner('target', pg_temp.goal(5))->>'suggested', 'false',
  'Looking again does not suggest Ivy to Jon');
SELECT pg_temp.act_as(12);
SELECT is(pg_temp.request(5)->>'state', 'looking', '... and Ivy is simply looking again');
SELECT throws_ok($$ SELECT public.get_reported_study_partner(
    (SELECT id FROM public.moderation_reports WHERE target_id = pg_temp.id('p5'))) $$,
  '42501', 'moderators_only', 'Only moderators read who was reported');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.partner_pairings WHERE id = pg_temp.id('p5'))
        + (SELECT count(*)::int FROM private.partner_cheers WHERE pairing_id = pg_temp.id('p5')), 0,
  'The pairing and its cheers are deleted');
SELECT ok(EXISTS (SELECT 1 FROM public.moderation_reports
                   WHERE target_type = 'study_partner' AND target_id = pg_temp.id('p5')
                     AND reporter_id = pg_temp.person(13) AND reason = 'harassment' AND status = 'pending'),
  'The report is in the moderation queue');
SELECT is((SELECT reason FROM private.partner_not_again
            WHERE user_a = least(pg_temp.person(12), pg_temp.person(13))
              AND user_b = greatest(pg_temp.person(12), pg_temp.person(13))), 'reported',
  'An ids-only not-again row says it was reported');
INSERT INTO ids SELECT 'r5', id::text FROM public.moderation_reports WHERE target_id = pg_temp.id('p5');

SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(17);
SELECT is(public.get_reported_study_partner(pg_temp.id('r5')) - 'proposed_at' - 'started_at',
  jsonb_build_object('available', true, 'reported_id', pg_temp.person(12), 'reported_name', 'Ivy',
    'course_title', 'sp goal 5', 'cheers_from_reported', 1, 'barred', false),
  'The moderator sees who was reported, on which course, and nothing about the reporter');
SELECT throws_ok($$ SELECT public.admin_bar_from_study_partners(pg_temp.person(12), true) $$, '42501',
  'Administrator authorization required', 'A moderator cannot bar');
SELECT pg_temp.act_as(12);
SELECT throws_ok($$ SELECT public.admin_bar_from_study_partners(pg_temp.person(13), true) $$, '42501',
  'Administrator authorization required', 'Nor can a learner');
SELECT pg_temp.act_as(16);
SELECT is(public.admin_bar_from_study_partners(pg_temp.person(12), true), '{"barred": true}'::jsonb,
  'The administrator bars Ivy');
SELECT is(public.get_reported_study_partner(pg_temp.id('r5'))->'barred', 'true'::jsonb,
  'The report shows she is barred');
SELECT pg_temp.act_as(12);
SELECT is(public.get_my_study_partners(), '{"available": false}'::jsonb, 'Barred, Ivy sees nothing');
SELECT throws_ok($$ SELECT public.request_study_partner('target', pg_temp.goal(6), 'Ivy') $$, '42501',
  'not_available', '... and cannot ask, without being told she is under 18');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.partner_profiles WHERE user_id = pg_temp.person(12))
        + (SELECT count(*)::int FROM private.partner_requests WHERE user_id = pg_temp.person(12)), 0,
  'Barring deletes her name and requests');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(17);
SELECT lives_ok($$ SELECT public.apply_moderation_action(pg_temp.id('r5'), 'dismiss', 'Checked', NULL) $$,
  'The moderator resolves the report');
SELECT is(public.get_reported_study_partner(pg_temp.id('r5')), '{"available": false}'::jsonb,
  'A resolved report keeps no copy of who was reported');
SELECT pg_temp.act_as(16);
SELECT is(public.admin_bar_from_study_partners(pg_temp.person(12), false), '{"barred": false}'::jsonb,
  'The administrator lifts the bar');
SELECT pg_temp.act_as(12);
SELECT is(public.get_my_study_partners()->'available', 'true'::jsonb, 'Ivy can take part again');

-- Block from a suggestion: Kay and Lou on goal 6.
SELECT pg_temp.act_as(14);
SELECT public.request_study_partner('target', pg_temp.goal(6), 'Kay');
SELECT pg_temp.act_as(15);
SELECT public.request_study_partner('target', pg_temp.goal(6), 'Lou');
INSERT INTO ids SELECT 'p6', pg_temp.request(6)->'pairing'->>'id';
SELECT is(public.block_study_partner(pg_temp.id('p6')), '{"blocked": true}'::jsonb, 'Lou blocks Kay');
SELECT is(pg_temp.request(6)->>'state', 'looking', 'The suggestion ends at once');
RESET ROLE;
SELECT ok(private.people_blocked_between(pg_temp.person(14), pg_temp.person(15)),
  'It is a Manager mode block (Phase 4)');
SELECT is((SELECT reason FROM private.partner_not_again
            WHERE user_a = least(pg_temp.person(14), pg_temp.person(15))
              AND user_b = greatest(pg_temp.person(14), pg_temp.person(15))), 'blocked',
  'An ids-only not-again row says it was blocked');
-- Without that row (say it went with a restated age), the block alone keeps them apart.
DELETE FROM private.partner_not_again
 WHERE user_a = least(pg_temp.person(14), pg_temp.person(15))
   AND user_b = greatest(pg_temp.person(14), pg_temp.person(15));
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(14);
SELECT is(public.find_study_partner('target', pg_temp.goal(6))->>'suggested', 'false',
  'Blocked people are never suggested to each other');

-- Report and block together: Ivy asks on goal 6 and is suggested Kay.
SELECT pg_temp.act_as(12);
SELECT public.request_study_partner('target', pg_temp.goal(6), 'Ivy');
INSERT INTO ids SELECT 'p7', pg_temp.request(6)->'pairing'->>'id';
SELECT ok(pg_temp.id('p7') IS NOT NULL, 'Ivy is suggested Kay');
SELECT is(public.report_study_partner(pg_temp.id('p7'), 'spam', NULL, true),
  '{"reported": true, "blocked": true}'::jsonb, 'Ivy reports and blocks Kay');
RESET ROLE;
SELECT ok(private.people_blocked_between(pg_temp.person(12), pg_temp.person(14)), 'Both are recorded');

-- A block made anywhere else in Manager mode ends a partnership too.
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(15);
SELECT public.request_study_partner('target', pg_temp.goal(5), 'Lou');
INSERT INTO ids SELECT 'p8', pg_temp.request(5)->'pairing'->>'id';
SELECT ok(pg_temp.id('p8') IS NOT NULL, 'Lou is suggested Jon on goal 5');
RESET ROLE;
SELECT private.people_block(pg_temp.person(13), pg_temp.person(15));
SELECT is((SELECT count(*)::int FROM private.partner_pairings WHERE id = pg_temp.id('p8')), 0,
  'A block between them from a group ends the suggestion');
SELECT is((SELECT reason FROM private.partner_not_again
            WHERE user_a = least(pg_temp.person(13), pg_temp.person(15))
              AND user_b = greatest(pg_temp.person(13), pg_temp.person(15))), 'blocked',
  '... and they are not suggested again');
SELECT is((SELECT count(*)::int FROM private.partner_not_again
            WHERE pg_temp.person(16) IN (user_a, user_b)), 0,
  'A block between people who never used study partners leaves no study-partner row');
SELECT private.people_block(pg_temp.person(16), pg_temp.person(17));
SELECT is((SELECT count(*)::int FROM private.partner_not_again
            WHERE pg_temp.person(16) IN (user_a, user_b)), 0, '... checked');

-- Privileges.
SELECT ok(NOT has_function_privilege('anon', 'public.report_study_partner(uuid, text, text, boolean)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.block_study_partner(uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.get_reported_study_partner(uuid)', 'EXECUTE')
      AND NOT has_function_privilege('anon', 'public.admin_bar_from_study_partners(uuid, boolean)', 'EXECUTE'),
  'Signed-out callers can call none of the report, block or bar functions');
SELECT ok(NOT has_table_privilege('authenticated', 'private.partner_barred', 'SELECT')
      AND NOT has_table_privilege('authenticated', 'private.partner_reports', 'SELECT'),
  'Nobody reads the bar list or the copies directly');
SELECT has_trigger('private', 'partner_profiles', 'partner_refuse_child_profile',
  'A child''s account can never take a study partner name (Phase 5)');

-- Deleting the reported account removes the copy; the report stays.
INSERT INTO ids VALUES ('r7', (SELECT id::text FROM public.moderation_reports WHERE target_id = pg_temp.id('p7')));
DELETE FROM auth.users WHERE id = pg_temp.person(14);
SELECT is((SELECT count(*)::int FROM private.partner_reports WHERE report_id = pg_temp.id('r7')), 0,
  'Deleting the reported account removes the moderator''s copy');
SELECT ok(EXISTS (SELECT 1 FROM public.moderation_reports WHERE id = pg_temp.id('r7')), '... the report stays');

-- Switch off again --------------------------------------------------------------------------------
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.study_partners';
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.get_my_study_partners() $$, '42501', 'feature_disabled',
  'Turning the switch off stops every read');
SELECT throws_ok($$ SELECT public.stop_study_partner_request('target', pg_temp.goal(1)) $$, '42501',
  'feature_disabled', '... and every write');
RESET ROLE;
SELECT ok((SELECT count(*) FROM private.partner_requests) > 0, 'Turning it off deletes nothing');

SELECT * FROM finish();
ROLLBACK;
