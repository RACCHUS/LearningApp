-- Manager mode, Phase 2 (20261213070000): every way round the server checks.
-- The switch, signed-out callers and guests, stated ages, invitations, the
-- parent rule for teenagers, non-members, removed and departed members, a
-- manager reading a course that is not shared, assignments, notes, and what
-- leaving and account deletion remove. All records are synthetic; the whole
-- fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(91);

-- Both switches were turned on by 20261213100000 -------------------------------
SELECT ok((SELECT bool_and(enabled AND release_ready) AND count(*) = 2 FROM private.site_feature_controls
            WHERE feature_key IN ('people.manager_mode', 'people.assignments_in_learn')),
  'Both switches are on');
SELECT is((SELECT count(*) FROM private.site_feature_change_audit AS a
             JOIN private.site_feature_controls AS c USING (feature_key)
            WHERE a.feature_key IN ('people.manager_mode', 'people.assignments_in_learn')
              AND a.new_revision = c.revision
              AND a.reason LIKE '%migration 20261213100000%'), 2::bigint,
  'Turning them on was recorded once each');

-- 1 Ann (adult, Tia's parent) · 2 Ben (adult friend) · 3 Tia (15) · 4 guest
-- 5 Nia (adult outsider) · 6 Cal (adult, removed later) · 7 Kit (10)
-- 8 Dee (adult, deletes her account)
CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('ab0d0000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
INSERT INTO auth.users (id, email, is_anonymous)
SELECT pg_temp.person(n), CASE WHEN n <> 4 THEN 'mm-' || n || '@example.invalid' END, n = 4
  FROM generate_series(1, 8) AS n;

CREATE FUNCTION pg_temp.act_as(n integer) RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true),
         set_config('request.jwt.claims',
           json_build_object('sub', pg_temp.person(n), 'role', 'authenticated')::text, true)
$$;
CREATE FUNCTION pg_temp.year_ago(n integer) RETURNS integer LANGUAGE sql AS
$$ SELECT date_part('year', now() AT TIME ZONE 'UTC')::integer - n $$;
GRANT EXECUTE ON FUNCTION pg_temp.act_as(integer), pg_temp.person(integer), pg_temp.year_ago(integer)
  TO authenticated, anon;

-- Two published goals, each with one concept and one question.
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public, review_status, created_by) VALUES
 ('ab0d0000-0000-4000-8000-000000000101', 'career', 'mm goal one', 'mm-goal-one', 'published', true, 'approved', pg_temp.person(1)),
 ('ab0d0000-0000-4000-8000-000000000102', 'career', 'mm goal two', 'mm-goal-two', 'published', true, 'approved', pg_temp.person(1)),
 ('ab0d0000-0000-4000-8000-000000000103', 'career', 'mm draft goal', 'mm-draft-goal', 'draft', false, 'unreviewed', pg_temp.person(1));
INSERT INTO public.target_versions (id, target_id, version_code, title, status) VALUES
 ('ab0d0000-0000-4000-8000-000000000111', 'ab0d0000-0000-4000-8000-000000000101', 'v1', 'mm one v1', 'published'),
 ('ab0d0000-0000-4000-8000-000000000112', 'ab0d0000-0000-4000-8000-000000000102', 'v1', 'mm two v1', 'published');
INSERT INTO public.curriculum_nodes (id, target_version_id, node_type, title) VALUES
 ('ab0d0000-0000-4000-8000-000000000121', 'ab0d0000-0000-4000-8000-000000000111', 'objective', 'mm node one'),
 ('ab0d0000-0000-4000-8000-000000000122', 'ab0d0000-0000-4000-8000-000000000112', 'objective', 'mm node two');
INSERT INTO public.knowledge_concepts (id, name, slug, created_by) VALUES
 ('ab0d0000-0000-4000-8000-000000000131', 'mm fractions', 'mm-fractions', pg_temp.person(1)),
 ('ab0d0000-0000-4000-8000-000000000132', 'mm private topic', 'mm-private-topic', pg_temp.person(1));
INSERT INTO public.curriculum_node_concepts (curriculum_node_id, concept_id) VALUES
 ('ab0d0000-0000-4000-8000-000000000121', 'ab0d0000-0000-4000-8000-000000000131'),
 ('ab0d0000-0000-4000-8000-000000000122', 'ab0d0000-0000-4000-8000-000000000132');
INSERT INTO public.questions (id, question_text, options, correct_answer) VALUES
 ('ab0d0000-0000-4000-8000-000000000141', 'mm what is a half of four?', '["1","2"]', 1),
 ('ab0d0000-0000-4000-8000-000000000142', 'mm unshared question', '["a","b"]', 0);

CREATE TEMP TABLE ids (k text PRIMARY KEY, v text);
GRANT ALL ON ids TO authenticated, anon;
CREATE FUNCTION pg_temp.id(k text) RETURNS text LANGUAGE sql AS $$ SELECT v FROM ids WHERE ids.k = $1 $$;
GRANT EXECUTE ON FUNCTION pg_temp.id(text) TO authenticated, anon;

-- Switch off -----------------------------------------------------------------
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.manager_mode';
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.state_my_birth_month(1980, 5) $$, '42501', 'feature_disabled',
  'Switch off: refused');
SELECT throws_ok($$ SELECT public.get_my_people() $$, '42501', 'feature_disabled',
  'Switch off: nothing is read');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'people.manager_mode';

-- Signed out, guests, privileges ---------------------------------------------
SET LOCAL ROLE anon;
SELECT throws_ok($$ SELECT public.get_my_people() $$, '42501', NULL, 'Signed out: refused');
SELECT throws_ok($$ SELECT public.accept_manager_invite('x', 'x') $$, '42501', NULL,
  'Signed out: cannot join');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ SELECT public.state_my_birth_month(1980, 5) $$, '42501', 'account_required',
  'A guest is refused');
RESET ROLE;
SELECT is_empty($$
  SELECT p.oid::regprocedure::text FROM pg_proc AS p
   WHERE p.pronamespace = 'public'::regnamespace
     AND p.proname IN ('state_my_birth_month', 'create_manager_group', 'get_my_people',
       'leave_manager_group', 'remove_manager_group_member', 'create_manager_invite',
       'preview_manager_invite', 'accept_manager_invite', 'revoke_manager_invite',
       'set_my_manager_share', 'approve_manager_member_for_minor', 'get_manager_learner_summary',
       'get_manager_concept_questions', 'create_manager_assignment', 'withdraw_manager_assignment',
       'mark_my_assignment_done', 'get_my_assignments', 'add_manager_note', 'mark_my_manager_notes_seen')
     AND (has_function_privilege('anon', p.oid, 'EXECUTE') OR NOT p.prosecdef) $$,
  'No Manager mode function is callable signed out, and every one checks on the server');
SELECT is((SELECT count(*)::int FROM pg_proc AS p
            WHERE p.pronamespace = 'public'::regnamespace
              AND p.proname IN ('state_my_birth_month', 'get_my_people', 'get_manager_learner_summary',
                'create_manager_assignment', 'add_manager_note')
              AND has_function_privilege('authenticated', p.oid, 'EXECUTE')), 5,
  'Signed-in accounts can call them (the server then checks who they are)');
SELECT is_empty($$
  SELECT c.relname FROM pg_class AS c
   WHERE c.relnamespace = 'private'::regnamespace AND c.relname LIKE 'manager\_%' AND c.relkind = 'r'
     AND (NOT c.relrowsecurity
          OR has_table_privilege('authenticated', c.oid, 'SELECT, INSERT, UPDATE, DELETE')
          OR has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE')) $$,
  'No Manager mode table is reachable from the browser');
SELECT ok(NOT has_function_privilege('authenticated', 'private.manager_can_see(uuid, uuid, uuid)', 'EXECUTE'),
  'The central check is not callable directly');

-- Ages -------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(7);
SELECT is(public.state_my_birth_month(pg_temp.year_ago(10), 1)->>'status', 'too_young',
  'Under 13: refused');
SELECT throws_ok($$ SELECT public.state_my_birth_month(pg_temp.year_ago(-1), 1) $$, '22023', NULL,
  'A birth month in the future is refused');
SELECT throws_ok($$ SELECT public.create_manager_group('x', 'together', 'Kit') $$, 'P0001', 'age_needed',
  'Without a stated age nobody starts a group');
SELECT pg_temp.act_as(1);
SELECT is(public.state_my_birth_month(1980, 5)->>'status', 'adult', 'Ann is an adult');
SELECT pg_temp.act_as(3);
SELECT is(public.state_my_birth_month(pg_temp.year_ago(15), 1)->>'status', 'teen', 'Tia is a teenager');
SELECT throws_ok($$ SELECT public.create_manager_group('Mine', 'together', 'Tia') $$, 'P0001', 'adults_only',
  'A teenager cannot start a group');
SELECT pg_temp.act_as(2); SELECT public.state_my_birth_month(1985, 2);
SELECT pg_temp.act_as(5); SELECT public.state_my_birth_month(1990, 3);
SELECT pg_temp.act_as(6); SELECT public.state_my_birth_month(1975, 4);
SELECT pg_temp.act_as(8); SELECT public.state_my_birth_month(1970, 6);
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.manager_age_statements WHERE user_id = pg_temp.person(7)), 0,
  'Nothing is stored for someone under 13');
SELECT is((SELECT birth_year FROM private.manager_age_statements WHERE user_id = pg_temp.person(1)), 1980::smallint,
  'Only the year and month are kept');

-- A family group and invitations ------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
INSERT INTO ids SELECT 'g1', public.create_manager_group('Family', 'together', 'Mum')->>'group_id';
INSERT INTO ids SELECT 'inv_tia', public.create_manager_invite(pg_temp.id('g1')::uuid, true, true, true)->>'code';
INSERT INTO ids SELECT 'inv_ben', public.create_manager_invite(pg_temp.id('g1')::uuid, true, true, false)->>'code';
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.id('inv_tia'), 'Mum') $$, 'P0001', 'own_invite',
  'Nobody accepts their own invitation');

SELECT pg_temp.act_as(4);
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.id('inv_ben'), 'Guest', 'all') $$,
  '42501', 'account_required', 'A guest holding a valid code cannot join');

SELECT pg_temp.act_as(3);
SELECT is(public.preview_manager_invite(pg_temp.id('inv_tia')) - 'age' - 'style',
  '{"status": "ok", "group_name": "Family", "inviter_name": "Mum", "offers_manages": true,
    "offers_learns": true, "from_guardian": true, "needs": null}'::jsonb,
  'The invitee sees who invites them and what joining means');
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.id('inv_tia'), 'Tia', 'all') $$,
  'P0001', 'needs_parent', 'A teenager does not join without a parent in the group');
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.id('inv_tia'), 'Tia', 'none', NULL, true) $$,
  'P0001', 'share_with_parent', 'A teenager in a parent''s group shares with it');
SELECT is(public.accept_manager_invite(pg_temp.id('inv_tia'), 'Tia', 'all', NULL, true)->>'status', 'joined',
  'Tia joins her parent''s group, confirming Ann is her parent');
SELECT throws_ok($$ SELECT public.create_manager_invite(pg_temp.id('g1')::uuid, true, true, false) $$,
  'P0001', 'adults_only', 'A teenager cannot invite anyone');
SELECT throws_ok($$ SELECT public.state_my_birth_month(1980, 1) $$, 'P0001', 'age_fixed_in_group',
  'A teenager in a group cannot restate their age');

SELECT pg_temp.act_as(2);
SELECT is(public.accept_manager_invite(pg_temp.id('inv_ben'), 'Ben', 'courses',
  '[{"root_type": "target", "root_id": "ab0d0000-0000-4000-8000-000000000101"}]')->>'status', 'joined',
  'Ben joins and shares one goal');
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.id('inv_ben'), 'Nia', 'all') $$,
  'P0001', 'invalid_invite', 'A used code does not work again');
SELECT pg_temp.act_as(1);
INSERT INTO ids SELECT 'inv_old', public.create_manager_invite(pg_temp.id('g1')::uuid, true, true)->>'code';
INSERT INTO ids SELECT 'inv_revoked', public.create_manager_invite(pg_temp.id('g1')::uuid, true, true)->>'code';
RESET ROLE;
INSERT INTO ids SELECT 'inv_revoked_id', id FROM private.manager_invites
  WHERE code_hash = encode(extensions.digest(pg_temp.id('inv_revoked'), 'sha256'), 'hex');
SET LOCAL ROLE authenticated;
SELECT public.revoke_manager_invite(pg_temp.id('inv_revoked_id')::uuid);
RESET ROLE;
UPDATE private.manager_invites SET expires_at = now() - interval '1 minute'
 WHERE code_hash = encode(extensions.digest(pg_temp.id('inv_old'), 'sha256'), 'hex');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.id('inv_old'), 'Nia', 'all') $$,
  'P0001', 'invalid_invite', 'An expired code does not work');
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.id('inv_revoked'), 'Nia', 'all') $$,
  'P0001', 'invalid_invite', 'A withdrawn code does not work');
SELECT is(public.preview_manager_invite(pg_temp.id('inv_revoked'))->>'status', 'invalid',
  'A withdrawn code shows nothing about the group');
RESET ROLE;
SELECT is_empty($$ SELECT 1 FROM private.manager_invites AS i JOIN ids ON ids.k LIKE 'inv\_%' AND ids.k NOT LIKE '%\_id'
                    WHERE i.code_hash = ids.v $$, 'Codes are stored only as hashes');
SELECT ok(EXISTS (SELECT 1 FROM private.manager_guardians
                   WHERE guardian_id = pg_temp.person(1) AND minor_id = pg_temp.person(3)),
  'The parent link exists once both said so');

-- An adult reaching a teenager ----------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT lives_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(3)) $$,
  'A parent sees their teenager''s summary');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(3)) $$,
  '42501', 'not_shared', 'Another adult in the group sees nothing of the teenager');
SELECT ok(NOT (public.get_my_people()->'groups'->0->'members') @> jsonb_build_array(jsonb_build_object('user_id', pg_temp.person(3))),
  '... and is not even shown her name');
SELECT throws_ok($$ SELECT public.create_manager_assignment(pg_temp.id('g1')::uuid, pg_temp.person(3), 'target',
  'ab0d0000-0000-4000-8000-000000000101') $$, '42501', 'not_shared', '... cannot suggest anything to her');
SELECT throws_ok($$ SELECT public.add_manager_note(pg_temp.id('g1')::uuid, pg_temp.person(3), 'hi') $$,
  '42501', 'not_shared', '... and cannot leave her a note');
SELECT throws_ok($$ SELECT public.approve_manager_member_for_minor(pg_temp.id('g1')::uuid, pg_temp.person(3), pg_temp.person(2), true) $$,
  '42501', 'not_allowed', 'Only a parent approves someone for their teenager');

SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.set_my_manager_share(pg_temp.id('g1')::uuid, 'none') $$, 'P0001', 'ask_parent',
  'A teenager cannot stop sharing with their parent''s group');
SELECT throws_ok($$ SELECT public.set_my_manager_share(pg_temp.id('g1')::uuid, 'courses',
  '[{"root_type": "target", "root_id": "ab0d0000-0000-4000-8000-000000000102"}]') $$, 'P0001', 'ask_parent',
  '... nor narrow it');
SELECT throws_ok($$ SELECT public.leave_manager_group(pg_temp.id('g1')::uuid) $$, 'P0001', 'ask_parent',
  '... nor leave it');

SELECT pg_temp.act_as(1);
SELECT public.approve_manager_member_for_minor(pg_temp.id('g1')::uuid, pg_temp.person(3), pg_temp.person(2), true);
SELECT pg_temp.act_as(2);
SELECT lives_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(3)) $$,
  'Once the parent approves, the other adult sees the teenager');
SELECT ok((public.get_my_people()->'groups'->0->'members') @> jsonb_build_array(jsonb_build_object('user_id', pg_temp.person(3))),
  '... and her name');

-- The approval is per group.
SELECT pg_temp.act_as(1);
INSERT INTO ids SELECT 'g2', public.create_manager_group('Tutoring', 'helping', 'Ann')->>'group_id';
INSERT INTO ids SELECT 'inv_g2_ben', public.create_manager_invite(pg_temp.id('g2')::uuid, true, false)->>'code';
INSERT INTO ids SELECT 'inv_g2_tia', public.create_manager_invite(pg_temp.id('g2')::uuid, false, true)->>'code';
SELECT pg_temp.act_as(2); SELECT public.accept_manager_invite(pg_temp.id('inv_g2_ben'), 'Ben');
SELECT pg_temp.act_as(3);
SELECT is(public.accept_manager_invite(pg_temp.id('inv_g2_tia'), 'Tia', 'all')->>'status', 'joined',
  'A teenager joins another group that holds her parent');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g2')::uuid, pg_temp.person(3)) $$,
  '42501', 'not_shared', 'An approval in one group does not carry to another');
SELECT pg_temp.act_as(1);
SELECT public.approve_manager_member_for_minor(pg_temp.id('g1')::uuid, pg_temp.person(3), pg_temp.person(2), false);
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(3)) $$,
  '42501', 'not_shared', 'Withdrawing the approval ends it');
RESET ROLE;

-- Non-members ------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2)) $$,
  '42501', 'not_shared', 'A non-member reads nothing');
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(gen_random_uuid(), pg_temp.person(2)) $$,
  '42501', 'not_shared', '... with the same error as for a group that does not exist');
SELECT throws_ok($$ SELECT public.get_manager_concept_questions(pg_temp.id('g1')::uuid, pg_temp.person(2),
  'ab0d0000-0000-4000-8000-000000000131') $$, '42501', 'not_shared', '... sees no questions');
SELECT throws_ok($$ SELECT public.create_manager_assignment(pg_temp.id('g1')::uuid, pg_temp.person(2), 'target',
  'ab0d0000-0000-4000-8000-000000000101') $$, '42501', 'not_shared', '... suggests nothing');
SELECT throws_ok($$ SELECT public.leave_manager_group(pg_temp.id('g1')::uuid) $$, '42501', 'not_a_member',
  '... and cannot leave a group they are not in');
SELECT is(public.get_my_people()->'groups', '[]'::jsonb, '... and sees no group');
RESET ROLE;

-- A manager reading a course that is not shared ---------------------------------------
-- Ben shares goal one only. He keeps missing a concept in each goal.
INSERT INTO public.user_concept_state (user_id, concept_id, evidence_count, weighted_correct, weighted_total, last_evidence_at)
VALUES (pg_temp.person(2), 'ab0d0000-0000-4000-8000-000000000131', 3, 0, 3, now() - interval '2 days'),
       (pg_temp.person(2), 'ab0d0000-0000-4000-8000-000000000132', 3, 0, 3, now());
INSERT INTO public.learning_events (user_id, event_type, item_type, item_id, score, metadata, occurred_at, response) VALUES
 (pg_temp.person(2), 'concept_evidence', 'multipleChoice', 'ab0d0000-0000-4000-8000-000000000141', 0,
  '{"concept_id": "ab0d0000-0000-4000-8000-000000000131"}', now() - interval '2 days', '{"chosen": "ben-secret-answer"}'),
 (pg_temp.person(2), 'concept_evidence', 'multipleChoice', 'ab0d0000-0000-4000-8000-000000000142', 0,
  '{"concept_id": "ab0d0000-0000-4000-8000-000000000132"}', now(), NULL);
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT is((SELECT array_agg(c->>'name') FROM jsonb_array_elements(
            public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2))->'missed_concepts') AS c),
  ARRAY['mm fractions'], 'Only concepts from the shared goal are shown');
SELECT is((public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2))->'activity'->>'days_last_7')::int,
  1, 'Activity counts only the shared goal');
SELECT ok((public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2))->'activity'->>'last_studied_at')::timestamptz
            < now() - interval '1 day', '... so today''s study of the other goal is not shown');
SELECT is(public.get_manager_concept_questions(pg_temp.id('g1')::uuid, pg_temp.person(2),
            'ab0d0000-0000-4000-8000-000000000131')->0->>'prompt', 'mm what is a half of four?',
  'The question behind a missed concept is on tap');
SELECT ok(public.get_manager_concept_questions(pg_temp.id('g1')::uuid, pg_temp.person(2),
            'ab0d0000-0000-4000-8000-000000000131')::text NOT LIKE '%ben-secret-answer%',
  '... never the learner''s answer');
SELECT is(public.get_manager_concept_questions(pg_temp.id('g1')::uuid, pg_temp.person(2),
            'ab0d0000-0000-4000-8000-000000000132'), '[]'::jsonb,
  'Questions from a goal that is not shared are not shown');
SELECT pg_temp.act_as(2);
SELECT public.set_my_manager_share(pg_temp.id('g1')::uuid, 'all');
SELECT pg_temp.act_as(1);
SELECT is(jsonb_array_length(public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2))->'missed_concepts'),
  2, 'Sharing everything shows both');
SELECT pg_temp.act_as(2);
SELECT public.set_my_manager_share(pg_temp.id('g1')::uuid, 'none');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2)) $$,
  '42501', 'not_shared', 'An adult stops sharing whenever they like, and nothing is shown');
SELECT pg_temp.act_as(2);
SELECT public.set_my_manager_share(pg_temp.id('g1')::uuid, 'courses',
  '[{"root_type": "target", "root_id": "ab0d0000-0000-4000-8000-000000000101"}]');

-- Assignments and notes -----------------------------------------------------------
SELECT pg_temp.act_as(1);
INSERT INTO ids SELECT 'a_ben', public.create_manager_assignment(pg_temp.id('g1')::uuid, pg_temp.person(2), 'target',
  'ab0d0000-0000-4000-8000-000000000101', 'For your test on Friday', (now() + interval '3 days')::date)->>'assignment_id';
SELECT public.create_manager_assignment(pg_temp.id('g1')::uuid, pg_temp.person(2), 'target',
  'ab0d0000-0000-4000-8000-000000000102');
SELECT throws_ok($$ SELECT public.create_manager_assignment(pg_temp.id('g1')::uuid, pg_temp.person(2), 'target',
  'ab0d0000-0000-4000-8000-000000000103') $$, '22023', 'item_not_available',
  'Only published goals can be suggested');
SELECT is((SELECT array_agg(a->>'status' ORDER BY a->>'title') FROM jsonb_array_elements(
            public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2))->'assignments') AS a),
  ARRAY['not_started', 'not_shared'], 'Where a suggestion stands shows only inside what is shared');
INSERT INTO ids SELECT 'a_tia', public.create_manager_assignment(pg_temp.id('g1')::uuid, pg_temp.person(3), 'target',
  'ab0d0000-0000-4000-8000-000000000101', 'Fractions first')->>'assignment_id';
SELECT public.add_manager_note(pg_temp.id('g1')::uuid, pg_temp.person(3), 'Well done this week');
SELECT pg_temp.act_as(3);
SELECT is((public.get_my_assignments()->0->>'leads')::boolean, true, 'A parent''s suggestion leads for a teenager');
SELECT is(public.get_my_assignments()->0->>'from_name', 'Mum', '... and names the parent');
SELECT is(public.get_my_people()->'notes'->0->>'body', 'Well done this week', 'The teenager sees the note');
SELECT is(public.mark_my_manager_notes_seen(ARRAY[(public.get_my_people()->'notes'->0->>'id')::uuid])->>'seen', '1',
  '... and marks it seen');
SELECT public.mark_my_assignment_done(pg_temp.id('a_tia')::uuid, true);
SELECT pg_temp.act_as(2);
SELECT is((SELECT bool_or((a->>'leads')::boolean) FROM jsonb_array_elements(public.get_my_assignments()) AS a), false,
  'For an adult a suggestion never leads');
SELECT throws_ok($$ SELECT public.withdraw_manager_assignment(pg_temp.id('a_tia')::uuid) $$, '42501', 'not_allowed',
  'Only the person who suggested something withdraws it');
SELECT throws_ok($$ SELECT public.mark_my_assignment_done(pg_temp.id('a_tia')::uuid, true) $$, '42501', 'not_allowed',
  'Only the learner marks it done');
SELECT pg_temp.act_as(1);
SELECT is(public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(3))->'assignments'->0->>'status',
  'done', 'The parent sees it done');
RESET ROLE;
INSERT INTO public.learning_contexts (user_id, label, root_type, root_id)
VALUES (pg_temp.person(2), 'mm goal one', 'target', 'ab0d0000-0000-4000-8000-000000000101');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT is((SELECT a->>'status' FROM jsonb_array_elements(
            public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2))->'assignments') AS a
            WHERE a->>'id' = pg_temp.id('a_ben')), 'started', 'A goal the learner has opened shows as started');

-- A removed member, and a member who leaves ------------------------------------------
INSERT INTO ids SELECT 'inv_cal', public.create_manager_invite(pg_temp.id('g1')::uuid, true, true)->>'code';
SELECT pg_temp.act_as(6);
SELECT public.accept_manager_invite(pg_temp.id('inv_cal'), 'Cal', 'all');
SELECT lives_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2)) $$,
  'Cal, a member, sees Ben');
SELECT public.add_manager_note(pg_temp.id('g1')::uuid, pg_temp.person(2), 'from Cal');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.remove_manager_group_member(pg_temp.id('g1')::uuid, pg_temp.person(1)) $$,
  '42501', 'not_allowed', 'An owner does not remove themselves');
SELECT public.remove_manager_group_member(pg_temp.id('g1')::uuid, pg_temp.person(6));
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2)) $$,
  '42501', 'not_shared', 'A removed member loses every read at once');
SELECT is(public.get_my_people()->'groups', '[]'::jsonb, '... and the group is gone from their list');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.manager_notes WHERE author_id = pg_temp.person(6)), 0,
  'Their notes go with them');
SELECT is((SELECT count(*)::int FROM private.manager_shares WHERE learner_id = pg_temp.person(6)), 0,
  '... and so does their share');

SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT is(public.leave_manager_group(pg_temp.id('g1')::uuid)->>'status', 'left', 'An adult leaves when they like');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(2)) $$,
  '42501', 'not_shared', 'After leaving, nothing of theirs is shown');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.manager_assignments
            WHERE group_id = pg_temp.id('g1')::uuid AND (learner_id = pg_temp.person(2) OR assigned_by = pg_temp.person(2))), 0,
  'The manager keeps nothing: suggestions between them are gone');
SELECT is((SELECT count(*)::int FROM private.manager_minor_approvals WHERE viewer_id = pg_temp.person(2)
            AND group_id = pg_temp.id('g1')::uuid), 0, '... and so are approvals for them');

-- A teenager is not left in a group without a parent -----------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT public.leave_manager_group(pg_temp.id('g2')::uuid);
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.manager_group_members
            WHERE group_id = pg_temp.id('g2')::uuid AND user_id = pg_temp.person(3)), 0,
  'When the parent leaves, the teenager leaves too');
SELECT ok((SELECT is_owner FROM private.manager_group_members
            WHERE group_id = pg_temp.id('g2')::uuid AND user_id = pg_temp.person(2)),
  'Ownership passes to the adult who is left');

-- Deleting an account -------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(8);
INSERT INTO ids SELECT 'g3', public.create_manager_group('Friends', 'together', 'Dee')->>'group_id';
INSERT INTO ids SELECT 'inv_g3', public.create_manager_invite(pg_temp.id('g3')::uuid, true, true)->>'code';
SELECT pg_temp.act_as(5);
SELECT public.accept_manager_invite(pg_temp.id('inv_g3'), 'Nia', 'all');
SELECT pg_temp.act_as(8);
SELECT public.add_manager_note(pg_temp.id('g3')::uuid, pg_temp.person(5), 'see you Tuesday');
RESET ROLE;
DELETE FROM auth.users WHERE id = pg_temp.person(8);
SELECT is((SELECT count(*)::int FROM private.manager_notes WHERE author_id = pg_temp.person(8))
        + (SELECT count(*)::int FROM private.manager_group_members WHERE user_id = pg_temp.person(8))
        + (SELECT count(*)::int FROM private.manager_age_statements WHERE user_id = pg_temp.person(8))
        + (SELECT count(*)::int FROM private.manager_invites WHERE created_by = pg_temp.person(8))
        + (SELECT count(*)::int FROM private.manager_events
            WHERE actor_id = pg_temp.person(8) OR subject_id = pg_temp.person(8)), 0,
  'Deleting an account removes everything Manager mode held about it');
SELECT ok((SELECT is_owner FROM private.manager_group_members
            WHERE group_id = pg_temp.id('g3')::uuid AND user_id = pg_temp.person(5)),
  'Their group passes to the next adult');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(5);
SELECT public.leave_manager_group(pg_temp.id('g3')::uuid);
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.manager_groups WHERE id = pg_temp.id('g3')::uuid), 0,
  'A group with nobody left is deleted');

-- Switch off again ------------------------------------------------------------------------
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.manager_mode';
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('g1')::uuid, pg_temp.person(3)) $$,
  '42501', 'feature_disabled', 'Turning the switch off stops every read, even for a parent');
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.get_my_assignments() $$, '42501', 'feature_disabled',
  '... and the learner''s suggestions');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM private.manager_group_members WHERE group_id = pg_temp.id('g1')::uuid), 2,
  'Turning it off deletes nothing');

SELECT * FROM finish();
ROLLBACK;
