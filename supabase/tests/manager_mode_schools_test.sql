-- Schools, Manager mode Phase 7 (20261213230000): every way round the server
-- checks. The legal-review latch and the switch, each school's agreement, who
-- may join as a teacher or a student, Phase 2/3/4 paths that must not reach a
-- school, students never seeing each other, what a teacher sees, suggestions
-- and notes, the OFF path, hand-over when an owner leaves or deletes their
-- account, ending an agreement, retention, and privileges. All records are
-- synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(146);

-- 1 Owen (owner, school A) · 2 Tess (teacher, A) · 3 Sam (15, student) · 4 Ada (adult student)
-- 5 Pat (Sam's parent) · 6 Oli (outsider) · 7 guest · 8 Kid (10) · 9 Adm (administrator)
-- 10 Tom (teacher, school B) · 11 Reg (no age stated) · 12 Zed (owner, school B) · 13 Ivy (adult student, B)
CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('5c070000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
INSERT INTO auth.users (id, email, is_anonymous)
SELECT pg_temp.person(n), CASE WHEN n <> 7 THEN 'sc-' || n || '@example.invalid' END, n = 7
  FROM generate_series(1, 13) AS n;
INSERT INTO private.manager_age_statements (user_id, birth_year, birth_month)
SELECT pg_temp.person(n),
       CASE n WHEN 3 THEN date_part('year', now())::integer - 15
              WHEN 8 THEN date_part('year', now())::integer - 10 ELSE 1980 END, 1
  FROM unnest(ARRAY[1, 2, 3, 4, 5, 6, 8, 9, 10, 12, 13]) AS n;
INSERT INTO private.manager_guardians (guardian_id, minor_id) VALUES (pg_temp.person(5), pg_temp.person(3));
INSERT INTO public.users (id, email) VALUES (pg_temp.person(9), 'sc-9@example.invalid');
INSERT INTO public.moderation_roles (id, user_id, role) VALUES (gen_random_uuid(), pg_temp.person(9), 'admin');

CREATE FUNCTION pg_temp.act_as(n integer) RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true),
         set_config('request.jwt.claims',
           json_build_object('sub', pg_temp.person(n), 'role', 'authenticated',
                             'is_anonymous', n = 7)::text, true)
$$;
CREATE TEMP TABLE ids (k text PRIMARY KEY, v text);
CREATE FUNCTION pg_temp.id(k text) RETURNS text LANGUAGE sql AS $$ SELECT v FROM ids WHERE ids.k = $1 $$;
CREATE FUNCTION pg_temp.keep(k text, v text) RETURNS text LANGUAGE sql AS
$$ INSERT INTO ids VALUES (k, v) ON CONFLICT (k) DO UPDATE SET v = EXCLUDED.v RETURNING v $$;
GRANT ALL ON ids TO authenticated, anon;
GRANT EXECUTE ON FUNCTION pg_temp.act_as(integer), pg_temp.person(integer), pg_temp.id(text),
  pg_temp.keep(text, text) TO authenticated, anon;

-- Two published goals: the class covers goal one (concept "sc fractions"); goal
-- two is outside it (concept "sc outside topic").
INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public, review_status, created_by) VALUES
 ('5c070000-0000-4000-8000-000000000101', 'career', 'sc goal one', 'sc-goal-one', 'published', true, 'approved', pg_temp.person(1)),
 ('5c070000-0000-4000-8000-000000000102', 'career', 'sc goal two', 'sc-goal-two', 'published', true, 'approved', pg_temp.person(1)),
 ('5c070000-0000-4000-8000-000000000103', 'career', 'sc draft goal', 'sc-draft-goal', 'draft', false, 'unreviewed', pg_temp.person(1));
INSERT INTO public.target_versions (id, target_id, version_code, title, status) VALUES
 ('5c070000-0000-4000-8000-000000000111', '5c070000-0000-4000-8000-000000000101', 'v1', 'sc one v1', 'published'),
 ('5c070000-0000-4000-8000-000000000112', '5c070000-0000-4000-8000-000000000102', 'v1', 'sc two v1', 'published');
INSERT INTO public.curriculum_nodes (id, target_version_id, node_type, title) VALUES
 ('5c070000-0000-4000-8000-000000000121', '5c070000-0000-4000-8000-000000000111', 'objective', 'sc node one'),
 ('5c070000-0000-4000-8000-000000000122', '5c070000-0000-4000-8000-000000000112', 'objective', 'sc node two');
INSERT INTO public.knowledge_concepts (id, name, slug, created_by) VALUES
 ('5c070000-0000-4000-8000-000000000131', 'sc fractions', 'sc-fractions', pg_temp.person(1)),
 ('5c070000-0000-4000-8000-000000000132', 'sc outside topic', 'sc-outside-topic', pg_temp.person(1));
INSERT INTO public.curriculum_node_concepts (curriculum_node_id, concept_id) VALUES
 ('5c070000-0000-4000-8000-000000000121', '5c070000-0000-4000-8000-000000000131'),
 ('5c070000-0000-4000-8000-000000000122', '5c070000-0000-4000-8000-000000000132');
INSERT INTO public.questions (id, question_text, options, correct_answer) VALUES
 ('5c070000-0000-4000-8000-000000000141', 'sc what is a half of four?', '["1","2"]', 1),
 ('5c070000-0000-4000-8000-000000000142', 'sc outside question', '["a","b"]', 0);

-- Generic paths are tested with Phase 3's switches on.
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key IN ('people.group_tools', 'people.organisations');

-- The switch and the legal-review latch ----------------------------------------
SELECT ok((SELECT NOT enabled AND NOT release_ready FROM private.site_feature_controls
            WHERE feature_key = 'people.schools'),
  'The switch is seeded off and not release-ready');
SELECT is((SELECT count(*) FROM private.school_legal_reviews), 0::bigint,
  'No legal review is recorded by any migration');
SELECT throws_ok($$ UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'people.schools' $$,
  '42501', 'legal_review_required', 'Without a review the switch cannot be turned on, even directly');
SELECT throws_ok($$ UPDATE private.site_feature_controls SET release_ready = true WHERE feature_key = 'people.schools' $$,
  '42501', 'legal_review_required', 'Without a review it cannot be marked release-ready');

SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(9);
SELECT throws_ok($$ SELECT public.admin_set_site_feature('people.schools', true, 'experimental',
                     (SELECT 0::bigint), 'turning it on early') $$,
  NULL, NULL, 'An administrator cannot turn it on from the switch screen');
SELECT throws_ok($$ SELECT public.record_school_agreement(gen_random_uuid(), 'Dr Head', 'Principal', 'v1', 'Signed PDF 1') $$,
  '42501', 'legal_review_required', 'No school agreement can be recorded before the review');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.request_school('Hill School', 'Hill School District', 'Mr Owen', true) $$,
  '42501', 'feature_disabled', 'Switch off: nobody can ask to set up a school');
SELECT throws_ok($$ SELECT public.record_schools_legal_review('A clinic', 'Answers to every question in section two.', 'Letter 1') $$,
  '42501', 'administrator_required', 'A non-administrator cannot record the review');
SELECT pg_temp.act_as(7);
SELECT throws_ok($$ SELECT public.record_schools_legal_review('A clinic', 'Answers to every question in section two.', 'Letter 1') $$,
  '42501', 'administrator_required', 'A guest cannot record the review');
SELECT pg_temp.act_as(9);
SELECT throws_ok($$ SELECT public.record_schools_legal_review('A clinic', 'short', 'Letter 1') $$,
  '22023', 'review_details_required', 'A review needs a real summary');
SELECT is(public.record_schools_legal_review('Law school clinic', 'Answers to every question in section two.', 'Letter of 2027-02-01')->>'release_ready',
  'true', 'An administrator records the review');
RESET ROLE;
SELECT ok((SELECT release_ready AND NOT enabled FROM private.site_feature_controls WHERE feature_key = 'people.schools'),
  'Recording the review marks it release-ready and leaves it off');
SELECT is((SELECT count(*) FROM private.site_feature_change_audit
            WHERE feature_key = 'people.schools' AND reason LIKE 'Legal review recorded:%'),
  1::bigint, 'The change is in the switch audit');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.request_school('Hill School', 'Hill School District', 'Mr Owen', true) $$,
  '42501', 'feature_disabled', 'Reviewed but still off: refused');
RESET ROLE;
SELECT lives_ok($$ UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'people.schools' $$,
  'With a review recorded the switch can be turned on');

-- The gate checks the review on every call.
CREATE TEMP TABLE saved_reviews AS SELECT * FROM private.school_legal_reviews;
DELETE FROM private.school_legal_reviews;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.request_school('Hill School', 'Hill School District', 'Mr Owen', true) $$,
  '42501', 'feature_disabled', 'Switch on but no review: refused');
RESET ROLE;
INSERT INTO private.school_legal_reviews OVERRIDING SYSTEM VALUE SELECT * FROM saved_reviews;

-- Asking to set up a school ------------------------------------------------------
SET LOCAL ROLE anon;
SELECT throws_ok($$ SELECT public.request_school('Hill School', 'Hill School District', 'Mr Owen', true) $$,
  '42501', NULL, 'Signed out: refused');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(7);
SELECT throws_ok($$ SELECT public.request_school('Hill School', 'Hill School District', 'Mr Owen', true) $$,
  '42501', 'account_required', 'A guest cannot set up a school');
SELECT pg_temp.act_as(11);
SELECT throws_ok($$ SELECT public.request_school('Hill School', 'Hill School District', 'Reg', true) $$,
  'P0001', 'age_needed', 'Someone with no stated age is asked for it first');
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.request_school('Hill School', 'Hill School District', 'Sam', true) $$,
  'P0001', 'adults_only', 'A teenager cannot set up a school');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.request_school('Hill School', 'Hill School District', 'Mr Owen', false) $$,
  'P0001', 'authority_needed', 'Without stating authority, refused');
SELECT is(pg_temp.keep('schoolA', public.request_school('Hill School', 'Hill School District', 'Mr Owen', true)->>'organisation_id') IS NOT NULL,
  true, 'A registered adult asks to set up a school');
SELECT throws_ok($$ SELECT public.create_organisation('Other school', 'school', 'Mr Owen', true) $$,
  'P0001', 'schools_later', 'Phase 3 cannot make a school');
SELECT is(public.get_my_schools()#>>'{schools,0,status}', 'waiting', 'It waits for the signed agreement');
SELECT throws_ok($$ SELECT public.create_school_teacher_code(pg_temp.id('schoolA')::uuid) $$,
  'P0001', 'school_not_active', 'No teacher codes before the agreement');
SELECT throws_ok($$ SELECT public.create_school_class(pg_temp.id('schoolA')::uuid, 'Algebra 1',
                     '[{"root_type":"target","root_id":"5c070000-0000-4000-8000-000000000101"}]') $$,
  'P0001', 'school_not_active', 'No classes before the agreement');

-- The administrator records the agreement ----------------------------------------
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.get_school_requests() $$, '42501', 'administrator_required',
  'Only an administrator lists school requests');
SELECT throws_ok($$ SELECT public.record_school_agreement(
                     (SELECT (public.get_school_requests()#>>'{schools,0,id}')::uuid), 'Dr Head', 'Principal', 'v1', 'Signed PDF 1') $$,
  '42501', 'administrator_required', 'The school cannot record its own agreement');
SELECT pg_temp.act_as(9);
SELECT is(public.get_school_requests()#>>'{schools,0,status}', 'waiting', 'The administrator sees the request');
SELECT pg_temp.keep('agreementA', public.get_school_requests()#>>'{schools,0,id}');
SELECT throws_ok($$ SELECT public.record_school_agreement(pg_temp.id('agreementA')::uuid, 'D', 'Principal', 'v1', 'Signed PDF 1') $$,
  '22023', 'agreement_details_required', 'An agreement needs a signatory, title, version and reference');
SELECT throws_ok($$ SELECT public.record_school_agreement(pg_temp.id('agreementA')::uuid, 'Dr Head', 'Principal', 'v1', 'Signed PDF 1',
                     (now() AT TIME ZONE 'UTC')::date) $$,
  '22023', 'agreement_details_required', 'An end date must be in the future');
SELECT is(public.record_school_agreement(pg_temp.id('agreementA')::uuid, 'Dr Head', 'Principal', 'v1', 'Signed PDF 1')->>'status',
  'active', 'The administrator records the signed agreement');
SELECT throws_ok($$ SELECT public.record_school_agreement(pg_temp.id('agreementA')::uuid, 'Dr Head', 'Principal', 'v1', 'Signed PDF 1') $$,
  'P0001', 'not_waiting', 'An agreement is recorded once');

-- Teachers ---------------------------------------------------------------------------
SELECT pg_temp.act_as(1);
SELECT pg_temp.keep('teacherCode', public.create_school_teacher_code(pg_temp.id('schoolA')::uuid)->>'code');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.school_codes WHERE code_hash = pg_temp.id('teacherCode')), 0::bigint,
  'Codes are never stored as typed');
SELECT is((SELECT count(*) FROM private.school_codes
            WHERE code_hash = encode(extensions.digest(pg_temp.id('teacherCode'), 'sha256'), 'hex')), 1::bigint,
  'Codes are stored as SHA-256 hashes');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.create_school_teacher_code(pg_temp.id('schoolA')::uuid) $$,
  '42501', 'not_allowed', 'Only the owner makes teacher codes');
SELECT is(public.preview_school_code(pg_temp.id('teacherCode'))->>'kind', 'teacher', 'A teacher code says what it is');
SELECT is(public.preview_school_code('not-a-real-code-at-all')->>'status', 'invalid', 'A made-up code is invalid');
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.join_school(pg_temp.id('teacherCode'), 'Sam') $$,
  'P0001', 'adults_only', 'A teenager cannot join as a teacher');
SELECT pg_temp.act_as(2);
SELECT is(public.join_school(pg_temp.id('teacherCode'), 'Ms Tess')->>'kind', 'teacher', 'A teacher joins with the code');
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.join_school(pg_temp.id('teacherCode'), 'Oli') $$,
  'P0001', 'invalid_code', 'A teacher code works once');

-- Classes --------------------------------------------------------------------------
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.create_school_class(pg_temp.id('schoolA')::uuid, 'Algebra 1',
                     '[{"root_type":"target","root_id":"5c070000-0000-4000-8000-000000000101"}]') $$,
  '42501', 'not_allowed', 'An outsider cannot make a class');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.create_school_class(pg_temp.id('schoolA')::uuid, 'Algebra 1',
                     '[{"root_type":"target","root_id":"5c070000-0000-4000-8000-000000000103"}]') $$,
  '22023', 'invalid_course', 'A class covers published courses only');
SELECT is(pg_temp.keep('classA', public.create_school_class(pg_temp.id('schoolA')::uuid, 'Algebra 1',
           '[{"root_type":"target","root_id":"5c070000-0000-4000-8000-000000000101"}]')->>'class_id') IS NOT NULL,
  true, 'A teacher makes a class');
SELECT pg_temp.keep('classCode', public.create_school_class_code(pg_temp.id('classA')::uuid)->>'code');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.create_school_class_code(pg_temp.id('classA')::uuid) $$,
  '42501', 'not_allowed', 'Only a teacher of the class makes its code');

-- Students join -----------------------------------------------------------------------
SELECT pg_temp.act_as(7);
SELECT throws_ok($$ SELECT public.join_school(pg_temp.id('classCode'), 'Guest') $$,
  '42501', 'account_required', 'A guest (and so a child''s profile) cannot join a class');
SELECT pg_temp.act_as(11);
SELECT throws_ok($$ SELECT public.join_school(pg_temp.id('classCode'), 'Reg') $$,
  'P0001', 'age_needed', 'No stated age: asked first');
SELECT pg_temp.act_as(8);
SELECT throws_ok($$ SELECT public.join_school(pg_temp.id('classCode'), 'Kid') $$,
  'P0001', 'too_young', 'Under 13: refused');
SELECT pg_temp.act_as(3);
SELECT is(public.preview_school_code(pg_temp.id('classCode'))#>>'{teachers,0,display_name}', 'Ms Tess',
  'The join screen names the teachers');
SELECT is(public.join_school(pg_temp.id('classCode'), 'Sam')->>'status', 'joined',
  'A 15-year-old joins without a parent in the class');
SELECT throws_ok($$ SELECT public.join_school(pg_temp.id('classCode'), 'Sam') $$,
  'P0001', 'already_member', 'Once only');
SELECT pg_temp.act_as(4);
SELECT is(public.join_school(pg_temp.id('classCode'), 'Ada')->>'status', 'joined', 'An adult joins');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.join_school(pg_temp.id('classCode'), 'Ms Tess') $$,
  'P0001', 'staff_here', 'Staff cannot join as a student');
RESET ROLE;
SELECT ok(private.manager_organisation_allows_minors(pg_temp.id('schoolA')::uuid),
  'The Phase 3 hook lets teenagers into a school in use');
SELECT ok(NOT EXISTS (SELECT 1 FROM private.manager_shares WHERE group_id = pg_temp.id('classA')::uuid),
  'Students in a class have no Phase 2 share');

-- Phase 2, 3 and 4 paths cannot reach a school -----------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.create_organisation_group(pg_temp.id('schoolA')::uuid, 'Back door', 'Mr Owen',
                     '[{"root_type":"target","root_id":"5c070000-0000-4000-8000-000000000101"}]') $$,
  '42501', 'school_only', 'Phase 3 cannot make a class');
SELECT throws_ok($$ SELECT public.create_organisation_invite(pg_temp.id('schoolA')::uuid) $$,
  '42501', 'school_only', 'Phase 3 cannot invite staff to a school');
SELECT throws_ok($$ SELECT public.set_organisation_member_role(pg_temp.id('schoolA')::uuid, pg_temp.person(2), 'owner') $$,
  '42501', 'school_only', 'Phase 3 cannot change a school role');
SELECT throws_ok($$ SELECT public.hand_over_organisation(pg_temp.id('schoolA')::uuid, pg_temp.person(2)) $$,
  '42501', 'school_only', 'Phase 3 cannot hand a school over');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.set_organisation_group_courses(pg_temp.id('classA')::uuid,
                     '[{"root_type":"target","root_id":"5c070000-0000-4000-8000-000000000102"}]') $$,
  '42501', 'school_only', 'Phase 3 cannot change a class''s courses');
SELECT throws_ok($$ SELECT public.create_manager_invite(pg_temp.id('classA')::uuid, false, true, false) $$,
  '42501', NULL, 'Phase 2 invitations cannot reach a class');
SELECT throws_ok($$ SELECT public.create_manager_assignment(pg_temp.id('classA')::uuid, pg_temp.person(4),
                     'target', '5c070000-0000-4000-8000-000000000101', NULL, NULL) $$,
  '42501', NULL, 'Phase 2 suggestions cannot reach a student');
SELECT throws_ok($$ SELECT public.add_manager_note(pg_temp.id('classA')::uuid, pg_temp.person(4), 'hi', NULL) $$,
  '42501', NULL, 'Phase 2 notes cannot reach a student');
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(pg_temp.id('classA')::uuid, pg_temp.person(4)) $$,
  '42501', NULL, 'Phase 2 summaries return nothing for a student');
SELECT throws_ok($$ SELECT public.get_manager_concept_questions(pg_temp.id('classA')::uuid, pg_temp.person(4),
                     '5c070000-0000-4000-8000-000000000131') $$,
  '42501', NULL, 'Phase 2 questions return nothing for a student');
SELECT throws_ok($$ SELECT public.suggest_to_manager_group(pg_temp.id('classA')::uuid, 'target',
                     '5c070000-0000-4000-8000-000000000101', NULL, NULL) $$,
  '42501', 'school_only', 'Phase 3 group suggestions cannot reach a class');
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ SELECT public.set_my_manager_share(pg_temp.id('classA')::uuid, 'courses',
                     '[{"root_type":"target","root_id":"5c070000-0000-4000-8000-000000000101"}]') $$,
  '42501', NULL, 'A student cannot make a Phase 2 share in a class');
RESET ROLE;
SELECT throws_ok($$ INSERT INTO private.manager_group_members (group_id, user_id, display_name, manages, learns)
                    VALUES (pg_temp.id('classA')::uuid, pg_temp.person(6), 'Oli', false, true) $$,
  '42501', 'school_only', 'A direct insert into a class is refused');
SELECT throws_ok($$ INSERT INTO private.manager_shares (group_id, learner_id, scope)
                    VALUES (pg_temp.id('classA')::uuid, pg_temp.person(4), 'courses') $$,
  '42501', 'not_in_school_classes', 'A direct share in a class is refused');
SELECT throws_ok($$ INSERT INTO private.manager_minor_approvals (group_id, minor_id, viewer_id, approved_by)
                    VALUES (pg_temp.id('classA')::uuid, pg_temp.person(3), pg_temp.person(2), pg_temp.person(5)) $$,
  '42501', 'not_in_school_classes', 'No parent approvals in a class');

-- Students never see each other ------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(4);
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_my_people()->'groups') AS g,
                               jsonb_array_elements(g->'members') AS m
            WHERE g->>'id' = pg_temp.id('classA') AND m->>'user_id' = pg_temp.person(3)::text), 0::bigint,
  'An adult student does not see a teenage classmate');
SELECT pg_temp.act_as(3);
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_my_people()->'groups') AS g,
                               jsonb_array_elements(g->'members') AS m
            WHERE g->>'id' = pg_temp.id('classA') AND m->>'user_id' = pg_temp.person(4)::text), 0::bigint,
  'A teenager does not see an adult classmate');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_my_people()->'groups') AS g,
                               jsonb_array_elements(g->'members') AS m
            WHERE g->>'id' = pg_temp.id('classA') AND m->>'user_id' = pg_temp.person(2)::text), 1::bigint,
  'A student sees their teacher');
SELECT is(public.get_my_schools()#>>'{classes,0,teachers,0,display_name}', 'Ms Tess',
  'Your classes names the teacher');
SELECT ok(public.get_my_schools()::text NOT LIKE '%Ada%', 'Your classes never names another student');
SELECT pg_temp.act_as(5);
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_my_people()->'groups') AS g
            WHERE g->>'id' = pg_temp.id('classA')), 0::bigint, 'A parent sees nothing of the class');

-- What a teacher sees -------------------------------------------------------------------
RESET ROLE;
INSERT INTO public.user_concept_state (user_id, concept_id, evidence_count, weighted_correct, weighted_total,
                                       last_evidence_at, retrieval_band)
VALUES (pg_temp.person(4), '5c070000-0000-4000-8000-000000000131', 3, 0, 3, now() - interval '2 days', 'needs_reinforcement'),
       (pg_temp.person(4), '5c070000-0000-4000-8000-000000000132', 3, 0, 3, now(), 'needs_reinforcement');
INSERT INTO public.learning_events (user_id, event_type, item_type, item_id, score, metadata, occurred_at, response) VALUES
 (pg_temp.person(4), 'concept_evidence', 'multipleChoice', '5c070000-0000-4000-8000-000000000141', 0,
  '{"concept_id": "5c070000-0000-4000-8000-000000000131"}', now() - interval '2 days', '{"chosen": "ada-secret-answer"}'),
 (pg_temp.person(4), 'concept_evidence', 'multipleChoice', '5c070000-0000-4000-8000-000000000142', 0,
  '{"concept_id": "5c070000-0000-4000-8000-000000000132"}', now(), NULL);
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT is(jsonb_array_length(public.get_school_class(pg_temp.id('classA')::uuid)->'students'), 2,
  'The class list has both students');
SELECT is(public.get_school_class(pg_temp.id('classA')::uuid)#>>'{students,0,display_name}', 'Ada',
  'The class list is in name order');
SELECT ok(public.get_school_class(pg_temp.id('classA')::uuid)#>>'{students,0,last_studied_at}' IS NOT NULL,
  'It shows when a student last studied the class''s courses');
SELECT is(public.get_school_student_summary(pg_temp.id('classA')::uuid, pg_temp.person(4))#>>'{missed_concepts,0,name}',
  'sc fractions', 'A concept to revisit in the class''s courses');
SELECT is(jsonb_array_length(public.get_school_student_summary(pg_temp.id('classA')::uuid, pg_temp.person(4))->'missed_concepts'),
  1, 'Nothing outside the class''s courses');
SELECT ok(public.get_school_student_summary(pg_temp.id('classA')::uuid, pg_temp.person(4))::text NOT LIKE '%secret%',
  'Never the student''s answer');
SELECT ok(public.get_school_student_summary(pg_temp.id('classA')::uuid, pg_temp.person(4))::text !~* '(score|percent|readiness)',
  'No scores, percentages or readiness');
SELECT is(public.get_school_student_concept_questions(pg_temp.id('classA')::uuid, pg_temp.person(4),
            '5c070000-0000-4000-8000-000000000131')#>>'{0,prompt}', 'sc what is a half of four?',
  'The question behind a concept, on tap');
SELECT is(public.get_school_student_concept_questions(pg_temp.id('classA')::uuid, pg_temp.person(4),
            '5c070000-0000-4000-8000-000000000132'), '[]'::jsonb,
  'No questions outside the class''s courses');
SELECT pg_temp.act_as(1);
SELECT is(jsonb_array_length(public.get_school_class(pg_temp.id('classA')::uuid)->'students'), 2,
  'The school owner can open the class (for a records request)');
SELECT pg_temp.act_as(10);
SELECT throws_ok($$ SELECT public.get_school_student_summary(pg_temp.id('classA')::uuid, pg_temp.person(4)) $$,
  '42501', 'not_allowed', 'Another school''s teacher sees nothing');
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.get_school_class(pg_temp.id('classA')::uuid) $$,
  '42501', 'not_allowed', 'An outsider sees nothing');
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.get_school_student_summary(pg_temp.id('classA')::uuid, pg_temp.person(3)) $$,
  '42501', 'not_allowed', 'A parent cannot use the teacher''s view');
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.get_school_student_summary(pg_temp.id('classA')::uuid, pg_temp.person(4)) $$,
  '42501', 'not_allowed', 'A student cannot see a classmate');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.get_school_student_summary(gen_random_uuid(), pg_temp.person(4)) $$,
  '42501', 'not_allowed', 'A made-up class gets the same answer');
SELECT throws_ok($$ SELECT public.get_school_student_summary(pg_temp.id('classA')::uuid, pg_temp.person(6)) $$,
  '42501', 'not_allowed', 'Someone not in the class gets the same answer');

-- Suggestions and notes -------------------------------------------------------------------
SELECT throws_ok($$ SELECT public.suggest_to_school_class(pg_temp.id('classA')::uuid, NULL, 'target',
                     '5c070000-0000-4000-8000-000000000102') $$,
  '22023', 'course_not_in_group', 'Suggestions come from the class''s courses');
SELECT is((public.suggest_to_school_class(pg_temp.id('classA')::uuid, NULL, 'target',
             '5c070000-0000-4000-8000-000000000101', 'For Friday')->>'sent_to')::integer, 2,
  'A teacher suggests to the whole class');
SELECT is((public.add_school_note(pg_temp.id('classA')::uuid, pg_temp.person(4), 'Good work on fractions')->>'note_id') IS NOT NULL,
  true, 'A teacher leaves a note');
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.add_school_note(pg_temp.id('classA')::uuid, pg_temp.person(4), 'hi') $$,
  '42501', 'not_allowed', 'A student cannot leave notes');
SELECT is(public.get_my_assignments()#>>'{0,leads}', 'false', 'A teacher''s suggestion never leads Learn');
SELECT pg_temp.act_as(4);
SELECT is(public.get_my_assignments()#>>'{0,from_name}', 'Ms Tess', 'The student sees the suggestion from the teacher');
SELECT lives_ok($$ SELECT public.mark_my_assignment_done((public.get_my_assignments()#>>'{0,id}')::uuid, true) $$,
  'A student marks a suggestion done');
SELECT is(public.get_my_people()#>>'{notes,0,body}', 'Good work on fractions', 'The student sees the note');
SELECT throws_ok($$ SELECT public.reply_to_manager_note((public.get_my_people()#>>'{notes,0,id}')::uuid, 'thanks') $$,
  '42501', NULL, 'No replies in a class');

-- The OFF path ------------------------------------------------------------------------------
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.schools';
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.get_school_class(pg_temp.id('classA')::uuid) $$,
  '42501', 'feature_disabled', 'Switch off: teachers see nothing');
SELECT throws_ok($$ SELECT public.get_school_student_summary(pg_temp.id('classA')::uuid, pg_temp.person(4)) $$,
  '42501', 'feature_disabled', 'Switch off: no summaries');
SELECT throws_ok($$ SELECT public.create_school_class_code(pg_temp.id('classA')::uuid) $$,
  '42501', 'feature_disabled', 'Switch off: no codes');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_my_people()->'groups') AS g,
                               jsonb_array_elements(g->'members') AS m
            WHERE g->>'id' = pg_temp.id('classA') AND m->>'user_id' = pg_temp.person(3)::text), 0::bigint,
  'Switch off: teachers no longer see students in People');
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.join_school(pg_temp.id('classCode'), 'Oli') $$,
  '42501', 'feature_disabled', 'Switch off: nobody joins');
SELECT pg_temp.act_as(4);
SELECT is(public.get_my_schools()->>'enabled', 'false', 'Switch off: Your classes still loads');
SELECT is(jsonb_array_length(public.get_my_schools()->'classes'), 1, 'and still lists the class');
SELECT is(public.leave_school_class(pg_temp.id('classA')::uuid)->>'status', 'left', 'Switch off: a student can still leave');
RESET ROLE;
SELECT ok(NOT private.manager_organisation_allows_minors(pg_temp.id('schoolA')::uuid),
  'Switch off: the hook no longer admits teenagers');
SELECT is((SELECT count(*) FROM private.manager_assignments WHERE learner_id = pg_temp.person(4))
        + (SELECT count(*) FROM private.manager_notes WHERE learner_id = pg_temp.person(4)), 0::bigint,
  'Leaving removes the student''s suggestions and notes');
SELECT is((SELECT count(*) FROM public.learning_events WHERE user_id = pg_temp.person(4)), 2::bigint,
  'and keeps their own progress');
SELECT is((SELECT count(*) FROM private.manager_group_members
            WHERE group_id = pg_temp.id('classA')::uuid AND user_id = pg_temp.person(3)), 1::bigint,
  'A teenage student stays in the class when someone else leaves');
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'people.schools';

-- School B: hand-over when the owner's account is deleted -----------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(12);
SELECT pg_temp.keep('schoolB', public.request_school('Vale School', 'Vale School Board', 'Ms Zed', true)->>'organisation_id');
RESET ROLE;
SELECT pg_temp.keep('agreementB', (SELECT a.id::text FROM private.school_agreements AS a
                                    WHERE a.organisation_id = pg_temp.id('schoolB')::uuid));
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(9);
SELECT is(public.record_school_agreement(pg_temp.id('agreementB')::uuid, 'Dr Vale', 'Head', 'v1', 'Signed PDF 2')->>'status',
  'active', 'School B is active');
SELECT pg_temp.act_as(12);
SELECT pg_temp.keep('teacherCodeB', public.create_school_teacher_code(pg_temp.id('schoolB')::uuid)->>'code');
SELECT pg_temp.act_as(10);
SELECT is(public.join_school(pg_temp.id('teacherCodeB'), 'Mr Tom')->>'status', 'joined', 'Tom teaches at school B');
SELECT pg_temp.keep('classB', public.create_school_class(pg_temp.id('schoolB')::uuid, 'Biology',
         '[{"root_type":"target","root_id":"5c070000-0000-4000-8000-000000000101"}]')->>'class_id');
SELECT pg_temp.keep('classCodeB', public.create_school_class_code(pg_temp.id('classB')::uuid)->>'code');
SELECT pg_temp.act_as(13);
SELECT is(public.join_school(pg_temp.id('classCodeB'), 'Ivy')->>'status', 'joined', 'Ivy joins school B');
RESET ROLE;
DELETE FROM auth.users WHERE id = pg_temp.person(12);
SELECT is(private.manager_org_role(pg_temp.id('schoolB')::uuid, pg_temp.person(10)), 'owner',
  'Switch on: deleting the owner''s account hands the school to a teacher');
SELECT is((SELECT count(*) FROM private.manager_group_members WHERE group_id = pg_temp.id('classB')::uuid), 2::bigint,
  'and the class carries on');
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.schools';
DELETE FROM auth.users WHERE id = pg_temp.person(10);
SELECT is((SELECT count(*) FROM private.manager_organisations WHERE id = pg_temp.id('schoolB')::uuid), 0::bigint,
  'Switch off: deleting the last staff member''s account deletes the school');
SELECT is((SELECT count(*) FROM private.manager_group_members WHERE user_id = pg_temp.person(13)), 0::bigint,
  'with its classes');
SELECT ok((SELECT ended_at IS NOT NULL AND organisation_id IS NULL FROM private.school_agreements
            WHERE id = pg_temp.id('agreementB')::uuid),
  'The agreement record stays, marked ended, with no school attached');
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'people.schools';

-- School A: the owner leaves, a teacher takes over, then ends the agreement -------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.end_school_agreement(pg_temp.id('schoolA')::uuid, 'END') $$,
  '42501', 'not_allowed', 'A teacher cannot end the agreement');
SELECT pg_temp.act_as(1);
SELECT is(public.remove_school_staff(pg_temp.id('schoolA')::uuid, pg_temp.person(1))->>'status', 'removed',
  'The owner leaves the school');
RESET ROLE;
SELECT is(private.manager_org_role(pg_temp.id('schoolA')::uuid, pg_temp.person(2)), 'owner',
  'Ownership passes to the teacher (Phase 3''s hand-over runs through the guards)');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.end_school_agreement(pg_temp.id('schoolA')::uuid, 'END') $$,
  '42501', 'not_allowed', 'An outsider cannot end it');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.end_school_agreement(pg_temp.id('schoolA')::uuid, 'end it') $$,
  '22023', 'confirmation_required', 'Ending needs END typed');
SELECT is(public.end_school_agreement(pg_temp.id('schoolA')::uuid, 'END')->>'status', 'ended',
  'The new owner ends the agreement');
RESET ROLE;
SELECT is((SELECT count(*) FROM private.manager_groups WHERE id = pg_temp.id('classA')::uuid)
        + (SELECT count(*) FROM private.school_codes WHERE organisation_id = pg_temp.id('schoolA')::uuid)
        + (SELECT count(*) FROM private.manager_group_members WHERE user_id = pg_temp.person(3)), 0::bigint,
  'Ending deletes every class, code and membership');
SELECT ok((SELECT ended_at IS NOT NULL AND end_reason = 'owner' FROM private.school_agreements
            WHERE id = pg_temp.id('agreementA')::uuid), 'The agreement is marked ended by the owner');

-- Retention -----------------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT pg_temp.keep('schoolC', public.request_school('Old Request School', 'Old Request School', 'Mr Owen', true)->>'organisation_id');
SELECT pg_temp.keep('schoolD', public.request_school('Lapsed School', 'Lapsed School', 'Mr Owen', true)->>'organisation_id');
SELECT pg_temp.keep('schoolE', public.request_school('Quiet School', 'Quiet School', 'Mr Owen', true)->>'organisation_id');
RESET ROLE;
UPDATE private.school_agreements SET requested_at = now() - interval '91 days'
 WHERE organisation_id = pg_temp.id('schoolC')::uuid;
UPDATE private.school_agreements SET recorded_at = now() - interval '2 years', signatory_name = 'Dr L',
       signatory_title = 'Head', agreement_version = 'v1', reference = 'Signed PDF 3', ends_on = current_date - 1
 WHERE organisation_id = pg_temp.id('schoolD')::uuid;
UPDATE private.school_agreements SET recorded_at = now(), signatory_name = 'Dr Q', signatory_title = 'Head',
       agreement_version = 'v1', reference = 'Signed PDF 4'
 WHERE organisation_id = pg_temp.id('schoolE')::uuid;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT pg_temp.keep('classE', public.create_school_class(pg_temp.id('schoolE')::uuid, 'Quiet class',
         '[{"root_type":"target","root_id":"5c070000-0000-4000-8000-000000000101"}]')->>'class_id');
RESET ROLE;
UPDATE private.school_classes SET last_active_at = now() - interval '13 months'
 WHERE group_id = pg_temp.id('classE')::uuid;
SELECT is(private.run_school_retention(), 3, 'The daily job finds three things due');
SELECT is((SELECT count(*) FROM private.manager_organisations
            WHERE id IN (pg_temp.id('schoolC')::uuid, pg_temp.id('schoolD')::uuid)), 0::bigint,
  'A request with no agreement after 90 days and a lapsed agreement are ended');
SELECT is((SELECT end_reason FROM private.school_agreements WHERE school_name = 'Lapsed School'), 'end_date',
  'with the reason recorded');
SELECT is((SELECT count(*) FROM private.manager_groups WHERE id = pg_temp.id('classE')::uuid), 0::bigint,
  'A class nobody used for 12 months is deleted');
SELECT is((SELECT count(*) FROM private.manager_organisations WHERE id = pg_temp.id('schoolE')::uuid), 1::bigint,
  'Its school stays');

-- Account deletion ---------------------------------------------------------------------------
DELETE FROM auth.users WHERE id = pg_temp.person(1);
SELECT is((SELECT count(*) FROM private.manager_organisation_members WHERE user_id = pg_temp.person(1))
        + (SELECT count(*) FROM private.school_codes WHERE created_by = pg_temp.person(1)), 0::bigint,
  'Deleting an account removes its school rows');
SELECT is((SELECT count(*) FROM private.school_agreements WHERE requested_by = pg_temp.person(1)), 0::bigint,
  'Agreement records keep no link to the deleted person');

-- Privileges --------------------------------------------------------------------------------
SELECT ok(NOT has_table_privilege(r, 'private.' || t, 'SELECT'), r || ' cannot read private.' || t)
  FROM unnest(ARRAY['anon', 'authenticated']) AS r,
       unnest(ARRAY['school_legal_reviews', 'school_agreements', 'school_classes', 'school_codes']) AS t;
SELECT is((SELECT count(*) FROM pg_proc p
            WHERE p.pronamespace = 'public'::regnamespace
              AND p.proname IN ('record_schools_legal_review', 'get_school_requests', 'record_school_agreement',
                'request_school', 'get_my_schools', 'create_school_teacher_code', 'create_school_class_code',
                'revoke_school_code', 'preview_school_code', 'join_school', 'hand_over_school',
                'remove_school_staff', 'end_school_agreement', 'create_school_class', 'set_school_class_courses',
                'add_school_class_teacher', 'delete_school_class', 'leave_school_class', 'remove_school_student',
                'get_school_class', 'get_school_student_summary', 'get_school_student_concept_questions',
                'suggest_to_school_class', 'add_school_note')
              AND has_function_privilege('anon', p.oid, 'EXECUTE')), 0::bigint,
  'No school function is callable signed out');
SELECT is((SELECT count(*) FROM pg_proc p
            WHERE p.pronamespace = 'private'::regnamespace AND p.proname LIKE 'school%'
              AND has_function_privilege('authenticated', p.oid, 'EXECUTE')), 0::bigint,
  'No private school helper is callable by signed-in users');

SELECT * FROM finish();
ROLLBACK;
