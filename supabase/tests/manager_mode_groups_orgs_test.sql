-- Manager mode, Phase 3 (20261213210000): group tools and organisations, every
-- way round the server checks. Both switches off (and refusing), signed-out
-- callers and guests, suggesting to everyone, co-owners and helpers, a
-- parent's one-step approval, deleting a group, organisations and their staff,
-- and the workplace limits, which hold whatever the switches say. All records
-- are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(137);

-- Seeded off in 20261213210000, turned on by 20261213220000.
SELECT ok((SELECT bool_and(enabled AND release_ready) AND count(*) = 2
             FROM private.site_feature_controls
            WHERE feature_key IN ('people.group_tools', 'people.organisations')),
  'Both switches are on');
SELECT is((SELECT count(*) FROM private.site_feature_change_audit
            WHERE feature_key IN ('people.group_tools', 'people.organisations')
              AND next_enabled AND NOT prior_enabled
              AND reason LIKE '%(migration 20261213220000)'), 2::bigint,
  'Turning them on was recorded once each');

-- 1 Owen (org owner) · 2 Mia (org manager) · 3 Lia (adult learner) · 4 guest
-- 5 Xan (outsider) · 6 Pam (Tom's parent) · 7 Tom (15) · 8 Quin (Uma's parent)
-- 9 Uma (15) · 10 Cy (adult, co-owner) · 11 Ned (adult learner, deletes his account)
CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('ab3d0000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
INSERT INTO auth.users (id, email, is_anonymous)
SELECT pg_temp.person(n), CASE WHEN n <> 4 THEN 'mmg-' || n || '@example.invalid' END, n = 4
  FROM generate_series(1, 11) AS n;
INSERT INTO private.manager_age_statements (user_id, birth_year, birth_month)
SELECT pg_temp.person(n),
       CASE WHEN n IN (7, 9) THEN date_part('year', now())::integer - 15 ELSE 1980 END, 1
  FROM generate_series(1, 11) AS n WHERE n <> 4;
INSERT INTO private.manager_guardians (guardian_id, minor_id) VALUES
 (pg_temp.person(6), pg_temp.person(7)), (pg_temp.person(8), pg_temp.person(9));

CREATE FUNCTION pg_temp.act_as(n integer) RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true),
         set_config('request.jwt.claims',
           json_build_object('sub', pg_temp.person(n), 'role', 'authenticated')::text, true)
$$;
CREATE TEMP TABLE ids (k text PRIMARY KEY, v text);
GRANT ALL ON ids TO authenticated, anon;
CREATE FUNCTION pg_temp.id(k text) RETURNS uuid LANGUAGE sql AS $$ SELECT v::uuid FROM ids WHERE ids.k = $1 $$;
CREATE FUNCTION pg_temp.keep(k text, v text) RETURNS text LANGUAGE sql AS
$$ INSERT INTO ids VALUES ($1, $2) ON CONFLICT (k) DO UPDATE SET v = EXCLUDED.v RETURNING v $$;
GRANT EXECUTE ON FUNCTION pg_temp.act_as(integer), pg_temp.person(integer), pg_temp.id(text),
  pg_temp.keep(text, text) TO authenticated, anon;

-- Content: goal one (the team covers it), goal two (it does not), a draft.
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public, review_status, created_by) VALUES
 ('ab3d0000-0000-4000-8000-000000000101', 'career', 'mmg goal one', 'mmg-goal-one', 'published', true, 'approved', pg_temp.person(1)),
 ('ab3d0000-0000-4000-8000-000000000102', 'career', 'mmg goal two', 'mmg-goal-two', 'published', true, 'approved', pg_temp.person(1)),
 ('ab3d0000-0000-4000-8000-000000000103', 'career', 'mmg draft', 'mmg-draft', 'draft', false, 'unreviewed', pg_temp.person(1));
INSERT INTO public.target_versions (id, target_id, version_code, title, status) VALUES
 ('ab3d0000-0000-4000-8000-000000000111', 'ab3d0000-0000-4000-8000-000000000101', 'v1', 'mmg one v1', 'published'),
 ('ab3d0000-0000-4000-8000-000000000112', 'ab3d0000-0000-4000-8000-000000000102', 'v1', 'mmg two v1', 'published');
INSERT INTO public.curriculum_nodes (id, target_version_id, node_type, title) VALUES
 ('ab3d0000-0000-4000-8000-000000000121', 'ab3d0000-0000-4000-8000-000000000111', 'objective', 'mmg node one'),
 ('ab3d0000-0000-4000-8000-000000000122', 'ab3d0000-0000-4000-8000-000000000112', 'objective', 'mmg node two');
INSERT INTO public.knowledge_concepts (id, name, slug, created_by) VALUES
 ('ab3d0000-0000-4000-8000-000000000131', 'mmg formulas', 'mmg-formulas', pg_temp.person(1)),
 ('ab3d0000-0000-4000-8000-000000000132', 'mmg other', 'mmg-other', pg_temp.person(1));
INSERT INTO public.curriculum_node_concepts (curriculum_node_id, concept_id) VALUES
 ('ab3d0000-0000-4000-8000-000000000121', 'ab3d0000-0000-4000-8000-000000000131'),
 ('ab3d0000-0000-4000-8000-000000000122', 'ab3d0000-0000-4000-8000-000000000132');
INSERT INTO public.questions (id, question_text, options, correct_answer) VALUES
 ('ab3d0000-0000-4000-8000-000000000141', 'mmg what does SUM do?', '["a","b"]', 1);

-- A family group (Pam owns; Tom, Cy, Lia), a study group (Pam, Tom, Quin, Uma).
INSERT INTO private.manager_groups (id, name, style) VALUES
 ('ab3d0000-0000-4000-8000-000000000201', 'mmg family', 'together'),
 ('ab3d0000-0000-4000-8000-000000000202', 'mmg study', 'together');
INSERT INTO private.manager_group_members (group_id, user_id, display_name, is_owner, manages, learns) VALUES
 ('ab3d0000-0000-4000-8000-000000000201', pg_temp.person(6), 'Pam', true, true, true),
 ('ab3d0000-0000-4000-8000-000000000201', pg_temp.person(7), 'Tom', false, true, true),
 ('ab3d0000-0000-4000-8000-000000000201', pg_temp.person(10), 'Cy', false, false, true),
 ('ab3d0000-0000-4000-8000-000000000201', pg_temp.person(3), 'Lia', false, true, true),
 ('ab3d0000-0000-4000-8000-000000000201', pg_temp.person(11), 'Ned', false, false, true),
 ('ab3d0000-0000-4000-8000-000000000202', pg_temp.person(6), 'Pam', true, true, true),
 ('ab3d0000-0000-4000-8000-000000000202', pg_temp.person(7), 'Tom', false, true, true),
 ('ab3d0000-0000-4000-8000-000000000202', pg_temp.person(8), 'Quin', false, true, true),
 ('ab3d0000-0000-4000-8000-000000000202', pg_temp.person(9), 'Uma', false, true, true);
INSERT INTO private.manager_shares (group_id, learner_id, scope) VALUES
 ('ab3d0000-0000-4000-8000-000000000201', pg_temp.person(7), 'all'),
 ('ab3d0000-0000-4000-8000-000000000201', pg_temp.person(10), 'all'),
 ('ab3d0000-0000-4000-8000-000000000201', pg_temp.person(3), 'courses'),
 ('ab3d0000-0000-4000-8000-000000000202', pg_temp.person(7), 'all'),
 ('ab3d0000-0000-4000-8000-000000000202', pg_temp.person(9), 'all');
INSERT INTO private.manager_share_courses (group_id, learner_id, root_type, root_id) VALUES
 ('ab3d0000-0000-4000-8000-000000000201', pg_temp.person(3), 'target', 'ab3d0000-0000-4000-8000-000000000102');
SELECT pg_temp.keep('family', 'ab3d0000-0000-4000-8000-000000000201');
SELECT pg_temp.keep('study', 'ab3d0000-0000-4000-8000-000000000202');
SELECT pg_temp.keep('goal1', 'ab3d0000-0000-4000-8000-000000000101');
SELECT pg_temp.keep('goal2', 'ab3d0000-0000-4000-8000-000000000102');

-- Switches off --------------------------------------------------------------
UPDATE private.site_feature_controls SET enabled = false
 WHERE feature_key IN ('people.group_tools', 'people.organisations');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.suggest_to_manager_group(pg_temp.id('family'), 'target', pg_temp.id('goal1')) $$,
  '42501', 'feature_disabled', 'Group tools off: suggest to everyone refused');
SELECT throws_ok($$ SELECT public.get_manager_group_suggestions(pg_temp.id('family')) $$,
  '42501', 'feature_disabled', 'Group tools off: the group view refused');
SELECT throws_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(10), NULL, true) $$,
  '42501', 'feature_disabled', 'Group tools off: roles refused');
SELECT throws_ok($$ SELECT public.approve_manager_group_for_minor(pg_temp.id('study'), pg_temp.person(7), true) $$,
  '42501', 'feature_disabled', 'Group tools off: one-step approval refused');
SELECT throws_ok($$ SELECT public.withdraw_manager_group_suggestion(gen_random_uuid()) $$,
  '42501', 'feature_disabled', 'Group tools off: withdraw refused');
SELECT throws_ok($$ SELECT public.delete_manager_group(pg_temp.id('family')) $$,
  '42501', 'feature_disabled', 'Both off: delete refused');
SELECT throws_ok($$ SELECT public.get_my_group_details() $$,
  '42501', 'feature_disabled', 'Both off: group details refused');
SELECT throws_ok($$ SELECT public.create_organisation('Acme', 'workplace', 'Pam', true) $$,
  '42501', 'feature_disabled', 'Organisations off: create refused');
SELECT throws_ok($$ SELECT public.get_my_organisations() $$,
  '42501', 'feature_disabled', 'Organisations off: list refused');
SELECT throws_ok($$ SELECT public.accept_organisation_invite('abcdefghijklmnopqrstuvwx', 'Pam') $$,
  '42501', 'feature_disabled', 'Organisations off: join refused');
SELECT throws_ok($$ SELECT public.create_organisation_group(gen_random_uuid(), 'x', 'x', '[]') $$,
  '42501', 'feature_disabled', 'Organisations off: new team refused');
SELECT throws_ok($$ SELECT public.delete_organisation(gen_random_uuid(), 'x') $$,
  '42501', 'feature_disabled', 'Organisations off: delete refused');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.manager_group_suggestions), 0::bigint, 'Nothing was written');

-- Manager mode off refuses everything, including the join-screen limits.
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key IN ('people.group_tools', 'people.organisations');
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.manager_mode';
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.get_my_group_details() $$, '42501', 'feature_disabled',
  'Manager mode off: group details refused');
SELECT throws_ok($$ SELECT public.get_manager_invite_limits('abcdefghijklmnopqrstuvwx') $$, '42501', 'feature_disabled',
  'Manager mode off: invitation limits refused');
SELECT throws_ok($$ SELECT public.create_organisation('Acme', 'workplace', 'Pam', true) $$, '42501', 'feature_disabled',
  'Manager mode off: organisations refused');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'people.manager_mode';

-- Signed out, guests, privileges -----------------------------------------------
SET LOCAL ROLE anon;
SELECT throws_ok($$ SELECT public.get_my_organisations() $$, '42501', NULL, 'Signed out: refused');
SELECT throws_ok($$ SELECT public.suggest_to_manager_group(gen_random_uuid(), 'target', gen_random_uuid()) $$,
  '42501', NULL, 'Signed out: cannot suggest');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ SELECT public.create_organisation('Acme', 'workplace', 'G', true) $$, '42501', 'account_required',
  'A guest cannot start an organisation');
SELECT throws_ok($$ SELECT public.get_my_group_details() $$, '42501', 'account_required',
  'A guest reads nothing');
RESET ROLE;
SELECT is_empty($$
  SELECT p.oid::regprocedure::text FROM pg_proc AS p
   WHERE p.pronamespace = 'public'::regnamespace
     AND p.proname IN ('suggest_to_manager_group', 'withdraw_manager_group_suggestion',
       'get_manager_group_suggestions', 'set_manager_member_roles', 'approve_manager_group_for_minor',
       'delete_manager_group', 'get_my_group_details', 'get_manager_invite_limits', 'create_organisation',
       'get_my_organisations', 'create_organisation_invite', 'preview_organisation_invite',
       'accept_organisation_invite', 'revoke_organisation_invite', 'set_organisation_member_role',
       'hand_over_organisation', 'remove_organisation_member', 'leave_organisation', 'delete_organisation',
       'create_organisation_group', 'set_organisation_group_courses', 'add_organisation_member_to_group')
     AND (has_function_privilege('anon', p.oid, 'EXECUTE') OR NOT p.prosecdef
          OR NOT has_function_privilege('authenticated', p.oid, 'EXECUTE')) $$,
  'Every Phase 3 function checks on the server, signed-in only');
SELECT is_empty($$
  SELECT c.relname FROM pg_class AS c
   WHERE c.relnamespace = 'private'::regnamespace AND c.relkind = 'r'
     AND c.relname IN ('manager_organisation_members', 'manager_organisation_invites',
       'manager_organisation_events', 'manager_group_courses', 'manager_group_suggestions')
     AND (has_table_privilege('anon', c.oid, 'SELECT') OR has_table_privilege('authenticated', c.oid, 'SELECT')
          OR NOT c.relrowsecurity) $$,
  'No new table is readable from the browser');
SELECT is_empty($$
  SELECT p.oid::regprocedure::text FROM pg_proc AS p
   WHERE p.pronamespace = 'private'::regnamespace
     AND p.proname IN ('people_require_group_tools', 'people_require_organisations',
       'manager_organisation_allows_minors', 'manager_group_shows_questions', 'manager_write_group_courses',
       'manager_find_org_invite', 'manager_code_hash', 'manager_new_code')
     AND (has_function_privilege('authenticated', p.oid, 'EXECUTE') OR has_function_privilege('anon', p.oid, 'EXECUTE')) $$,
  'Helpers are not callable from the browser');

-- Suggest to everyone ---------------------------------------------------------
-- Pam sees Tom (her teen), Cy (shares all) and Lia (shares goal two only).
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.suggest_to_manager_group(pg_temp.id('family'), 'target', pg_temp.id('goal1')) $$,
  '42501', 'not_allowed', 'An outsider cannot suggest to the group');
SELECT throws_ok($$ SELECT public.get_manager_group_suggestions(pg_temp.id('family')) $$,
  '42501', 'not_allowed', 'An outsider cannot read the group view');
SELECT throws_ok($$ SELECT public.get_manager_group_suggestions(gen_random_uuid()) $$,
  '42501', 'not_allowed', 'A made-up group gives the same error');
SELECT pg_temp.act_as(10);
SELECT throws_ok($$ SELECT public.suggest_to_manager_group(pg_temp.id('family'), 'target', pg_temp.id('goal1')) $$,
  '42501', 'not_allowed', 'A member who does not help cannot suggest to everyone');
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.suggest_to_manager_group(pg_temp.id('family'), 'target',
    'ab3d0000-0000-4000-8000-000000000103') $$, '22023', 'item_not_available', 'A draft cannot be suggested');
SELECT throws_ok($$ SELECT public.suggest_to_manager_group(pg_temp.id('family'), 'target', pg_temp.id('goal1'),
    repeat('x', 281)) $$, '22023', 'invalid_assignment', 'A note over 280 characters is refused');
SELECT is((pg_temp.keep('sugg', (public.suggest_to_manager_group(pg_temp.id('family'), 'target', pg_temp.id('goal1'),
    'For Friday', NULL))->>'suggestion_id')) IS NOT NULL, true, 'Pam suggests goal one to everyone');
RESET ROLE;
SELECT results_eq($$ SELECT a.learner_id FROM private.manager_assignments AS a
                     WHERE a.group_suggestion_id = pg_temp.id('sugg') ORDER BY a.learner_id $$,
  $$ VALUES (pg_temp.person(3)), (pg_temp.person(7)), (pg_temp.person(10)) $$,
  'It reached exactly the people Pam can see (not Ned, who does not share, nor Pam)');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(7);
SELECT is((SELECT count(*)::int FROM jsonb_array_elements(public.get_my_assignments()) AS a
            WHERE a->>'item_id' = pg_temp.id('goal1')::text AND a->>'from_name' = 'Pam'
              AND (a->>'leads')::boolean), 1, 'Tom sees it as an ordinary suggestion from Pam, leading as his parent''s');
SELECT pg_temp.act_as(6);
SELECT is((SELECT jsonb_agg(p->>'display_name' || ':' || (p->>'status') ORDER BY p->>'display_name')
             FROM jsonb_array_elements(public.get_manager_group_suggestions(pg_temp.id('family'))) AS s,
                  jsonb_array_elements(s->'people') AS p),
  '["Cy:not_started", "Lia:not_shared", "Tom:not_started"]'::jsonb,
  'The group view: name order, and not_shared outside what Lia shares');
SELECT pg_temp.act_as(3);
SELECT is(jsonb_array_length(public.get_manager_group_suggestions(pg_temp.id('family'))->0->'people'), 1,
  'Lia, who also helps, sees only Cy there (not Tom without his parent''s approval, not Pam who does not share)');
SELECT throws_ok($$ SELECT public.withdraw_manager_group_suggestion(pg_temp.id('sugg')) $$,
  '42501', 'not_allowed', 'Only the person who made it can withdraw it');
RESET ROLE;
-- Blocked: Cy blocks Pam, so a second suggestion skips Cy.
INSERT INTO private.people_blocks (blocker_id, blocked_id) VALUES (pg_temp.person(10), pg_temp.person(6));
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(6);
SELECT is((public.suggest_to_manager_group(pg_temp.id('family'), 'target', pg_temp.id('goal2')))->>'sent_to', '2',
  'A second suggestion skips Cy, who blocked Pam');
SELECT lives_ok($$ SELECT public.withdraw_manager_group_suggestion(pg_temp.id('sugg')) $$, 'Pam withdraws the first');
RESET ROLE;
DELETE FROM private.people_blocks WHERE blocker_id = pg_temp.person(10);
SELECT is((SELECT count(*) FROM private.manager_assignments WHERE item_id = pg_temp.id('goal1')), 0::bigint,
  'Withdrawing it removed every copy');
-- Nobody reachable: Uma in the study group sees nobody yet (Tom needs his
-- parent's approval; the parents do not share).
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(9);
SELECT throws_ok($$ SELECT public.suggest_to_manager_group(pg_temp.id('study'), 'target', pg_temp.id('goal1')) $$,
  'P0001', 'nobody_to_suggest', 'Nobody to suggest to: refused');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.manager_group_suggestions WHERE group_id = pg_temp.id('study')), 0::bigint,
  'and nothing is kept');

-- Co-owners and helpers ------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(10);
SELECT throws_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(10), true, true) $$,
  '42501', 'not_allowed', 'A non-owner cannot change roles');
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(5), true, true) $$,
  '42501', 'not_allowed', 'A non-member cannot be given a role');
SELECT throws_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(7), NULL, true) $$,
  'P0001', 'adults_only', 'A teenager cannot be made a co-owner');
SELECT throws_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(6), false, NULL) $$,
  'P0001', 'guardian_link', 'A parent keeps helping while their teenager is in the group');
SELECT throws_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(6), NULL, false) $$,
  'P0001', 'last_owner', 'The last owner stays an owner');
SELECT is(public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(10), true, true),
  '{"helps": true, "co_owner": true}'::jsonb, 'Pam makes Cy a co-owner who helps');
SELECT pg_temp.act_as(10);
SELECT is((SELECT (m->>'i_see_them')::boolean FROM jsonb_array_elements(public.get_my_people()->'groups') AS g,
                  jsonb_array_elements(g->'members') AS m
            WHERE g->>'id' = pg_temp.id('family')::text AND m->>'display_name' = 'Lia'), true,
  'Cy now sees Lia''s progress, and Lia''s list of who sees her shows Cy');
SELECT is((public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(3), false, NULL))->>'helps', 'false',
  'The co-owner can change roles too');
SELECT pg_temp.act_as(6);
SELECT lives_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(6), NULL, false) $$,
  'With a co-owner, Pam can step down as owner');
SELECT pg_temp.act_as(10);
SELECT throws_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(10), NULL, false) $$,
  'P0001', 'last_owner', 'Cy is now the last owner');
SELECT lives_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('family'), pg_temp.person(6), NULL, true) $$,
  'Cy makes Pam an owner again');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.manager_events WHERE group_id = pg_temp.id('family') AND event = 'roles_changed'),
  4::bigint, 'Every role change is recorded (and the refused ones are not)');

-- A parent's one-step approval in the study group -------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(8);
SELECT throws_ok($$ SELECT public.approve_manager_group_for_minor(pg_temp.id('study'), pg_temp.person(7), true) $$,
  '42501', 'not_allowed', 'Only Tom''s parent can approve for Tom');
SELECT pg_temp.act_as(6);
SELECT is((public.approve_manager_group_for_minor(pg_temp.id('study'), pg_temp.person(7), true))->'names',
  '["Quin", "Uma"]'::jsonb, 'Pam lets everyone in the study group see Tom (not herself)');
SELECT pg_temp.act_as(9);
SELECT is((SELECT (m->>'i_see_them')::boolean FROM jsonb_array_elements(public.get_my_people()->'groups') AS g,
                  jsonb_array_elements(g->'members') AS m
            WHERE g->>'id' = pg_temp.id('study')::text AND m->>'display_name' = 'Tom'), true,
  'Uma now sees Tom');
SELECT pg_temp.act_as(8);
SELECT is((public.approve_manager_group_for_minor(pg_temp.id('study'), pg_temp.person(9), true))->'names',
  '["Pam", "Tom"]'::jsonb, 'Quin does the same for Uma');
SELECT pg_temp.act_as(7);
SELECT is((public.suggest_to_manager_group(pg_temp.id('study'), 'target', pg_temp.id('goal1')))->>'sent_to', '1',
  'Tom can now suggest to his study group (Uma)');
RESET ROLE;
-- A later joiner is not covered.
INSERT INTO private.manager_group_members (group_id, user_id, display_name, manages, learns)
VALUES (pg_temp.id('study'), pg_temp.person(3), 'Lia', true, true);
SELECT ok(NOT private.manager_can_see(pg_temp.person(3), pg_temp.person(7), pg_temp.id('study')),
  'Lia, who joined later, cannot see Tom');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(6);
SELECT is((public.approve_manager_group_for_minor(pg_temp.id('study'), pg_temp.person(7), false))->>'approved', 'false',
  'Pam withdraws all of them');
SELECT pg_temp.act_as(9);
SELECT is((SELECT count(*)::int FROM jsonb_array_elements(public.get_my_people()->'groups') AS g,
                  jsonb_array_elements(g->'members') AS m
            WHERE g->>'id' = pg_temp.id('study')::text AND m->>'display_name' = 'Tom'), 0,
  'Uma no longer even sees Tom''s name');

-- Delete a group ----------------------------------------------------------------
RESET ROLE;
INSERT INTO public.learning_events (user_id, event_type, item_type, item_id, score, metadata, occurred_at)
VALUES (pg_temp.person(9), 'concept_evidence', 'multipleChoice', 'ab3d0000-0000-4000-8000-000000000141', 0,
        '{"concept_id": "ab3d0000-0000-4000-8000-000000000131"}', now());
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(9);
SELECT throws_ok($$ SELECT public.delete_manager_group(pg_temp.id('study')) $$, '42501', 'not_allowed',
  'A member who is not an owner cannot delete the group');
SELECT pg_temp.act_as(6);
SELECT is((public.delete_manager_group(pg_temp.id('study')))->>'status', 'deleted', 'Pam deletes the study group');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.manager_group_members WHERE group_id = pg_temp.id('study'))
        + (SELECT count(*) FROM private.manager_shares WHERE group_id = pg_temp.id('study'))
        + (SELECT count(*) FROM private.manager_assignments WHERE group_id = pg_temp.id('study'))
        + (SELECT count(*) FROM private.manager_minor_approvals WHERE group_id = pg_temp.id('study')), 0::bigint,
  'Its memberships, sharing, suggestions and approvals are gone');
SELECT is((SELECT count(*) FROM public.learning_events WHERE user_id = pg_temp.person(9)), 1::bigint,
  'Uma''s own progress is untouched');

-- Organisations -----------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(7);
SELECT throws_ok($$ SELECT public.create_organisation('Teen co', 'workplace', 'Tom', true) $$, 'P0001', 'adults_only',
  'A teenager cannot start an organisation');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.create_organisation('Acme school', 'school', 'Owen', true) $$, 'P0001', 'schools_later',
  'Schools come later');
SELECT throws_ok($$ SELECT public.create_organisation('Acme', 'workplace', 'Owen', false) $$, 'P0001', 'agree_limits_needed',
  'The owner must agree to the limits');
SELECT throws_ok($$ SELECT public.create_organisation('', 'workplace', 'Owen', true) $$, '22023', 'invalid_organisation',
  'A name is needed');
SELECT is((pg_temp.keep('org', (public.create_organisation('Acme', 'workplace', 'Owen', true))->>'organisation_id')) IS NOT NULL,
  true, 'Owen starts Acme');
RESET ROLE;
SELECT ok((SELECT limits_agreed_at IS NOT NULL FROM private.manager_organisations WHERE id = pg_temp.id('org')),
  'His agreement to the limits is recorded');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.create_organisation_group(pg_temp.id('org'), 'Excel', 'Owen',
    '[{"root_type": "target", "root_id": "ab3d0000-0000-4000-8000-000000000103"}]') $$, '22023', 'invalid_course',
  'A team''s course must be published');
SELECT throws_ok($$ SELECT public.create_organisation_group(pg_temp.id('org'), 'Excel', 'Owen', '[]') $$,
  '22023', 'choose_one_to_twenty_courses', 'A team needs at least one course');
SELECT is((pg_temp.keep('team', (public.create_organisation_group(pg_temp.id('org'), 'Excel basics', 'Owen',
    '[{"root_type": "target", "root_id": "ab3d0000-0000-4000-8000-000000000101"}]'))->>'group_id')) IS NOT NULL,
  true, 'Owen makes a team covering goal one');
RESET ROLE;
CREATE FUNCTION pg_temp.txt(k text) RETURNS text LANGUAGE sql AS $$ SELECT v FROM ids WHERE ids.k = $1 $$;
GRANT EXECUTE ON FUNCTION pg_temp.txt(text) TO authenticated;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT pg_temp.keep('ocode', (public.create_organisation_invite(pg_temp.id('org')))->>'code');
SELECT is(public.preview_organisation_invite(pg_temp.txt('ocode'))->>'status', 'own_invite',
  'Owen cannot use his own staff invitation');
SELECT pg_temp.act_as(7);
SELECT is(public.preview_organisation_invite(pg_temp.txt('ocode'))->>'needs', 'adult',
  'A teenager is told staff must be adults');
SELECT throws_ok($$ SELECT public.accept_organisation_invite(pg_temp.txt('ocode'), 'Tom') $$, 'P0001', 'adults_only',
  'and cannot join the staff');
SELECT pg_temp.act_as(2);
SELECT is(public.preview_organisation_invite(pg_temp.txt('ocode'))->>'organisation_name', 'Acme',
  'Mia sees which organisation invites her');
SELECT throws_ok($$ SELECT public.create_organisation_invite(pg_temp.id('org')) $$, '42501', 'not_allowed',
  'Someone not on the staff cannot invite');
SELECT is(public.accept_organisation_invite(pg_temp.txt('ocode'), 'Mia')->>'status', 'joined', 'Mia joins the staff');
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.accept_organisation_invite(pg_temp.txt('ocode'), 'Xan') $$, 'P0001', 'invalid_invite',
  'A used staff code fails');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.create_organisation_invite(pg_temp.id('org')) $$, '42501', 'not_allowed',
  'A manager cannot invite staff; owners do');
SELECT pg_temp.act_as(1);
SELECT pg_temp.keep('ocode2', (public.create_organisation_invite(pg_temp.id('org')))->>'code');
SELECT lives_ok($$ SELECT public.revoke_organisation_invite(
    (SELECT (i->>'id')::uuid FROM jsonb_array_elements(public.get_my_organisations()->0->'open_invites') AS i LIMIT 1)) $$,
  'Owen withdraws an unused staff invitation');
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.accept_organisation_invite(pg_temp.txt('ocode2'), 'Xan') $$, 'P0001', 'invalid_invite',
  'A withdrawn staff code fails');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.manager_organisation_invites WHERE code_hash = pg_temp.txt('ocode')), 0::bigint,
  'Staff codes are stored hashed');

-- A learner joins the team, within its limits.
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT pg_temp.keep('lcode', (public.create_manager_invite(pg_temp.id('team'), false, true, false))->>'code');
SELECT pg_temp.keep('xcode', (public.create_manager_invite(pg_temp.id('team'), true, false, false))->>'code');
SELECT pg_temp.act_as(3);
SELECT is(public.get_manager_invite_limits(pg_temp.txt('lcode')) - 'courses',
  '{"status": "ok", "limited": true, "study_group": false, "organisation_name": "Acme", "organisation_kind": "workplace"}'::jsonb,
  'Before joining, Lia sees that the team belongs to Acme');
SELECT is(public.get_manager_invite_limits(pg_temp.txt('lcode'))->'courses'->0->>'title', 'mmg goal one',
  'and the one course it covers');
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.txt('lcode'), 'Lia', 'all') $$, 'P0001', 'courses_only',
  'She cannot share everything with a team');
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.txt('lcode'), 'Lia', 'courses',
    '[{"root_type": "target", "root_id": "ab3d0000-0000-4000-8000-000000000102"}]') $$, '22023', 'course_not_in_group',
  'nor a course the team does not cover');
SELECT is(public.accept_manager_invite(pg_temp.txt('lcode'), 'Lia', 'courses',
    '[{"root_type": "target", "root_id": "ab3d0000-0000-4000-8000-000000000101"}]')->>'status', 'joined',
  'Lia joins, sharing goal one');
SELECT throws_ok($$ SELECT public.set_my_manager_share(pg_temp.id('team'), 'all') $$, 'P0001', 'courses_only',
  'Later she still cannot switch to everything');
SELECT is((SELECT d->'organisation'->>'name' || ':' || jsonb_array_length(d->'courses') || ':' || (d->>'can_delete')
             FROM jsonb_array_elements(public.get_my_group_details()) AS d
            WHERE d->>'group_id' = pg_temp.id('team')::text), 'Acme:1:false',
  'Her group details name the organisation and its course, and she cannot delete it');
SELECT pg_temp.act_as(1);
SELECT is(public.add_organisation_member_to_group(pg_temp.id('team'), pg_temp.person(2))->>'status', 'added',
  'Owen adds Mia to the team as a helper');
SELECT throws_ok($$ SELECT public.add_organisation_member_to_group(pg_temp.id('team'), pg_temp.person(5)) $$,
  '42501', 'not_allowed', 'Someone not on the staff cannot be added');
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.txt('xcode'), 'Xan') $$, 'P0001', 'staff_only',
  'An outsider cannot help in a team through an invitation');
RESET ROLE;
SELECT throws_ok($$ INSERT INTO private.manager_group_members (group_id, user_id, display_name, manages, learns)
                    VALUES (pg_temp.id('team'), pg_temp.person(7), 'Tom', false, true) $$, 'P0001', 'adults_only',
  'A teenager can never be in an organisation''s group');

-- What a helper sees in a team.
INSERT INTO public.user_concept_state (user_id, concept_id, evidence_count, weighted_correct, weighted_total, last_evidence_at)
VALUES (pg_temp.person(3), 'ab3d0000-0000-4000-8000-000000000131', 3, 0, 3, now()),
       (pg_temp.person(10), 'ab3d0000-0000-4000-8000-000000000131', 3, 0, 3, now());
INSERT INTO public.learning_events (user_id, event_type, item_type, item_id, score, metadata, occurred_at) VALUES
 (pg_temp.person(3), 'concept_evidence', 'multipleChoice', 'ab3d0000-0000-4000-8000-000000000141', 0,
  '{"concept_id": "ab3d0000-0000-4000-8000-000000000131"}', now()),
 (pg_temp.person(10), 'concept_evidence', 'multipleChoice', 'ab3d0000-0000-4000-8000-000000000141', 0,
  '{"concept_id": "ab3d0000-0000-4000-8000-000000000131"}', now());
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT is(jsonb_array_length(public.get_manager_learner_summary(pg_temp.id('team'), pg_temp.person(3))->'missed_concepts'), 1,
  'Mia sees the concept Lia keeps missing in the team''s course');
SELECT is(public.get_manager_concept_questions(pg_temp.id('team'), pg_temp.person(3),
    'ab3d0000-0000-4000-8000-000000000131'), '[]'::jsonb, 'but not the questions behind it');
SELECT pg_temp.act_as(6);
SELECT is(jsonb_array_length(public.get_manager_concept_questions(pg_temp.id('family'), pg_temp.person(10),
    'ab3d0000-0000-4000-8000-000000000131')), 1, 'In a family group the questions are still on tap');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.create_manager_assignment(pg_temp.id('team'), pg_temp.person(3), 'target',
    pg_temp.id('goal2')) $$, '22023', 'course_not_in_group', 'A suggestion outside the team''s courses is refused');
SELECT throws_ok($$ SELECT public.suggest_to_manager_group(pg_temp.id('team'), 'target', pg_temp.id('goal2')) $$,
  '22023', 'course_not_in_group', 'also to everyone');
SELECT is(public.suggest_to_manager_group(pg_temp.id('team'), 'target', pg_temp.id('goal1'))->>'sent_to', '1',
  'One of its courses can be suggested to everyone');
SELECT throws_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('team'), pg_temp.person(3), true, NULL) $$,
  '42501', 'not_allowed', 'Mia, a helper but not the team''s owner, cannot change roles');
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.delete_manager_group(pg_temp.id('team')) $$, '42501', 'not_allowed',
  'A learner in a team cannot delete it');
SELECT throws_ok($$ SELECT public.set_organisation_group_courses(pg_temp.id('team'),
    '[{"root_type": "target", "root_id": "ab3d0000-0000-4000-8000-000000000102"}]') $$, '42501', 'not_allowed',
  'nor change its courses');
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.delete_manager_group(pg_temp.id('team')) $$, '42501', 'not_allowed',
  'An outsider cannot delete a team');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.set_manager_member_roles(pg_temp.id('team'), pg_temp.person(3), true, NULL) $$,
  'P0001', 'staff_only', 'A learner who is not staff cannot be made a helper there');
SELECT pg_temp.act_as(2);
SELECT is((pg_temp.keep('team2', (public.create_organisation_group(pg_temp.id('org'), 'Mia team', 'Mia',
    '[{"root_type": "target", "root_id": "ab3d0000-0000-4000-8000-000000000101"}]'))->>'group_id')) IS NOT NULL,
  true, 'A manager can make a team too');
SELECT throws_ok($$ SELECT public.set_organisation_group_courses(pg_temp.id('team'),
    '[{"root_type": "target", "root_id": "ab3d0000-0000-4000-8000-000000000102"}]') $$, '42501', 'not_allowed',
  'A manager cannot change the courses of a team she does not own');
SELECT pg_temp.act_as(1);
SELECT is((SELECT jsonb_agg(g->>'name' || ':' || (g->>'learner_count') || ':' || (g ? 'missed_concepts')::text
                            ORDER BY g->>'name')
             FROM jsonb_array_elements(public.get_my_organisations()->0->'groups') AS g),
  '["Excel basics:1:false", "Mia team:0:false"]'::jsonb, 'Owen''s list shows teams and head counts, no progress');
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('team2'), pg_temp.person(3)) $$,
  '42501', 'not_shared', 'An owner who is not in a team sees nobody''s progress there');

-- Removing a course takes it out of every share.
SELECT is(public.set_organisation_group_courses(pg_temp.id('team'),
    '[{"root_type": "target", "root_id": "ab3d0000-0000-4000-8000-000000000102"}]')->>'courses', '1',
  'Owen changes the team''s course to goal two');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.manager_share_courses WHERE group_id = pg_temp.id('team')), 0::bigint,
  'Goal one left Lia''s share at once; goal two is not shared until she chooses it');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(3);
SELECT lives_ok($$ SELECT public.set_my_manager_share(pg_temp.id('team'), 'courses',
    '[{"root_type": "target", "root_id": "ab3d0000-0000-4000-8000-000000000102"}]') $$, 'She chooses it');

-- Roles, hand-over, leaving.
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.set_organisation_member_role(pg_temp.id('org'), pg_temp.person(2), 'owner') $$,
  '42501', 'not_allowed', 'A manager cannot make herself an owner');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.set_organisation_member_role(pg_temp.id('org'), pg_temp.person(1), 'manager') $$,
  'P0001', 'last_owner', 'The last owner cannot step down');
SELECT throws_ok($$ SELECT public.leave_organisation(pg_temp.id('org')) $$, 'P0001', 'hand_over_first',
  'nor leave');
SELECT is(public.hand_over_organisation(pg_temp.id('org'), pg_temp.person(2))->>'status', 'handed_over',
  'Owen hands Acme to Mia');
SELECT throws_ok($$ SELECT public.create_organisation_invite(pg_temp.id('org')) $$, '42501', 'not_allowed',
  'Owen is now a manager');
SELECT is(public.leave_organisation(pg_temp.id('org'))->>'status', 'left', 'Owen leaves the staff');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.manager_group_members AS m JOIN private.manager_groups AS g ON g.id = m.group_id
            WHERE g.organisation_id = pg_temp.id('org') AND m.user_id = pg_temp.person(1)), 0::bigint,
  'Leaving the staff left every team');
SELECT is((SELECT user_id FROM private.manager_group_members WHERE group_id = pg_temp.id('team') AND is_owner),
  pg_temp.person(2), 'The team passed to Mia, a staff helper, not to Lia who joined first');
SELECT is((SELECT count(*) FROM private.manager_organisation_events WHERE organisation_id = pg_temp.id('org')
            AND event IN ('created', 'joined', 'handed_over', 'left', 'group_created', 'courses_changed', 'helper_added')),
  8::bigint, 'The organisation''s events are recorded');

-- With both Phase 3 switches off, the limits still hold and an adult can leave.
UPDATE private.site_feature_controls SET enabled = false
 WHERE feature_key IN ('people.group_tools', 'people.organisations');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.set_my_manager_share(pg_temp.id('team'), 'all') $$, 'P0001', 'courses_only',
  'Switches off: still no "everything" share in a team');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.create_manager_assignment(pg_temp.id('team'), pg_temp.person(3), 'target',
    pg_temp.id('goal1')) $$, '22023', 'course_not_in_group', 'Switches off: still only the team''s courses');
SELECT pg_temp.keep('xcode2', (public.create_manager_invite(pg_temp.id('team'), true, false, false))->>'code');
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.accept_manager_invite(pg_temp.txt('xcode2'), 'Xan') $$, 'P0001', 'staff_only',
  'Switches off: still no outside helpers');
SELECT pg_temp.act_as(3);
SELECT is(public.get_manager_invite_limits('no-such-code-1234567890')->>'status', 'invalid',
  'The join screen still learns about limits (a bad code says invalid)');
SELECT is(public.leave_manager_group(pg_temp.id('team'))->>'status', 'left',
  'Switches off: an adult can always leave a team');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'people.organisations';

-- Deleting a team and the organisation.
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT is(public.delete_manager_group(pg_temp.id('team2'))->>'status', 'deleted',
  'With group tools off, the organisation''s owner can still delete a team');
SELECT throws_ok($$ SELECT public.delete_organisation(pg_temp.id('org'), 'Acme Ltd') $$, '22023', 'name_mismatch',
  'Deleting needs the organisation''s name');
SELECT is(public.delete_organisation(pg_temp.id('org'), ' acme ')->>'status', 'deleted', 'Mia deletes Acme');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.manager_groups WHERE id IN (pg_temp.id('team'), pg_temp.id('team2')))
        + (SELECT count(*) FROM private.manager_organisations WHERE id = pg_temp.id('org')), 0::bigint,
  'Its teams went with it');
SELECT is((SELECT count(*) FROM public.learning_events WHERE user_id = pg_temp.person(3)), 1::bigint,
  'Lia''s own progress is untouched');

-- Account deletion.
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'people.group_tools';
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(10);
SELECT pg_temp.keep('org3', (public.create_organisation('Cy club', 'volunteer', 'Cy', true))->>'organisation_id');
SELECT pg_temp.keep('team3', (public.create_organisation_group(pg_temp.id('org3'), 'Rota', 'Cy',
    '[{"root_type": "target", "root_id": "ab3d0000-0000-4000-8000-000000000101"}]'))->>'group_id');
SELECT pg_temp.keep('c3', (public.create_organisation_invite(pg_temp.id('org3')))->>'code');
SELECT pg_temp.act_as(11);
SELECT is(public.accept_organisation_invite(pg_temp.txt('c3'), 'Ned')->>'status', 'joined', 'Ned joins Cy''s staff');
RESET ROLE;
DELETE FROM auth.users WHERE id = pg_temp.person(10);
SELECT is((SELECT role FROM private.manager_organisation_members
            WHERE organisation_id = pg_temp.id('org3') AND user_id = pg_temp.person(11)), 'owner',
  'When the owner''s account is deleted, the longest-standing staff member becomes owner');
DELETE FROM auth.users WHERE id = pg_temp.person(11);
SELECT is((SELECT count(*) FROM private.manager_organisations WHERE id = pg_temp.id('org3'))
        + (SELECT count(*) FROM private.manager_groups WHERE id = pg_temp.id('team3')), 0::bigint,
  'An organisation with no staff left is deleted with its teams');

SELECT * FROM finish();
ROLLBACK;
