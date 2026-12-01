-- ANA-011: server-side progress reset and revert.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(40);

-- Fixture ---------------------------------------------------------------
INSERT INTO auth.users(id,email,is_anonymous) VALUES
 ('a0110000-0000-4000-8000-000000000001','ana011-owner@example.invalid',false),
 ('a0110000-0000-4000-8000-000000000002','ana011-other@example.invalid',false),
 ('a0110000-0000-4000-8000-000000000003',NULL,true)
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.users(id,email,display_name) VALUES
 ('a0110000-0000-4000-8000-000000000001','ana011-owner@example.invalid','ANA-011 owner'),
 ('a0110000-0000-4000-8000-000000000002','ana011-other@example.invalid','ANA-011 other')
ON CONFLICT (id) DO NOTHING;
-- The guest deliberately has no public.users profile.
DELETE FROM public.users WHERE id='a0110000-0000-4000-8000-000000000003';

INSERT INTO public.lessons(id,title,user_id) VALUES
 ('a0110000-0000-4000-8000-0000000000a1','ANA-011 lesson in course','a0110000-0000-4000-8000-000000000001'),
 ('a0110000-0000-4000-8000-0000000000a2','ANA-011 lesson outside course','a0110000-0000-4000-8000-000000000001'),
 ('a0110000-0000-4000-8000-0000000000a3','ANA-011 goal lesson','a0110000-0000-4000-8000-000000000001');
INSERT INTO public.courses(id,user_id,title,is_public) VALUES
 ('a0110000-0000-4000-8000-0000000000c1','a0110000-0000-4000-8000-000000000001','ANA-011 course',false),
 ('a0110000-0000-4000-8000-0000000000c2','a0110000-0000-4000-8000-000000000002','Someone else''s private course',false);
INSERT INTO public.course_lessons(course_id,lesson_id,order_index) VALUES
 ('a0110000-0000-4000-8000-0000000000c1','a0110000-0000-4000-8000-0000000000a1',0);
INSERT INTO public.course_progress(user_id,course_id,lessons_completed,total_lessons,status,total_time_minutes)
VALUES ('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000c1',1,1,'completed',12);

INSERT INTO public.learning_targets(id,target_type,title,slug,is_public,status)
VALUES ('a0110000-0000-4000-8000-0000000000d1','certification','ANA-011 goal','ana-011-goal',true,'published');
INSERT INTO public.target_versions(id,target_id,version_code,status)
VALUES ('a0110000-0000-4000-8000-0000000000d2','a0110000-0000-4000-8000-0000000000d1','v1','draft');
INSERT INTO public.curriculum_nodes(id,target_version_id,node_type,title)
VALUES ('a0110000-0000-4000-8000-0000000000d3','a0110000-0000-4000-8000-0000000000d2','unit','ANA-011 unit');
INSERT INTO public.curriculum_node_lessons(curriculum_node_id,lesson_id)
VALUES ('a0110000-0000-4000-8000-0000000000d3','a0110000-0000-4000-8000-0000000000a3');
INSERT INTO public.learning_contexts(id,user_id,label,root_type,root_id,active_focus_type,active_focus_id)
VALUES ('a0110000-0000-4000-8000-0000000000d4','a0110000-0000-4000-8000-000000000001',
 'ANA-011 goal','target','a0110000-0000-4000-8000-0000000000d1','node','a0110000-0000-4000-8000-0000000000d3');

INSERT INTO public.skills(id,name,slug) VALUES
 ('a0110000-0000-4000-8000-0000000000e1','ANA-011 skill','ana-011-skill');
INSERT INTO public.skill_assessments(id,skill_id,title) VALUES
 ('a0110000-0000-4000-8000-0000000000e2','a0110000-0000-4000-8000-0000000000e1','ANA-011 assessment');
-- Server-graded, verified attempt (inserted as the owner role, like the grader).
INSERT INTO public.assessment_attempts(id,assessment_id,user_id,started_at,completed_at,score,is_verified)
VALUES ('a0110000-0000-4000-8000-0000000000e3','a0110000-0000-4000-8000-0000000000e2',
 'a0110000-0000-4000-8000-000000000001',now()-interval '1 hour',now()-interval '50 minutes',90,true);

CREATE FUNCTION pg_temp.ev(p_key text, p_type text, p_lesson text, p_at timestamptz)
RETURNS jsonb LANGUAGE sql AS $$
  SELECT CASE WHEN p_type='active_study_interval' THEN
    jsonb_build_object('idempotency_key',p_key,'event_type',p_type,
      'content_kind','legacy_lesson','content_id',p_lesson,'version_key','unversioned',
      'occurred_at',p_at,'interval_start',p_at-interval '30 seconds','interval_end',p_at)
  ELSE jsonb_build_object('idempotency_key',p_key,'event_type',p_type,
      'content_kind','legacy_lesson','content_id',p_lesson,'version_key','unversioned',
      'occurred_at',p_at) END $$;
CREATE FUNCTION pg_temp.done(p_user uuid, p_lesson text) RETURNS boolean
LANGUAGE sql AS $$ SELECT bool_or(completed) FROM public.learner_activity_progress
  WHERE user_id=p_user AND content_id=p_lesson $$;
CREATE FUNCTION pg_temp.secs(p_user uuid, p_lesson text) RETURNS bigint
LANGUAGE sql AS $$ SELECT sum(active_seconds) FROM public.learner_activity_progress
  WHERE user_id=p_user AND content_id=p_lesson $$;

-- Privileges --------------------------------------------------------------
SELECT ok(NOT has_table_privilege('authenticated','private.progress_resets','SELECT'),
 'Reset records are not browser-readable');
SELECT ok(NOT has_table_privilege('authenticated','private.progress_reset_projection','INSERT'),
 'Reset backups are not browser-writable');
SELECT ok(NOT has_table_privilege('authenticated','private.learner_progress_reset_marks','INSERT'),
 'Reset marks are not browser-writable');
SELECT ok(has_function_privilege('authenticated','public.reset_my_progress(text,uuid,text)','EXECUTE'),
 'Learners can call reset');
SELECT ok(NOT has_function_privilege('anon','public.reset_my_progress(text,uuid,text)','EXECUTE'),
 'Signed-out visitors cannot call reset');
SELECT ok(NOT has_function_privilege('anon','public.revert_my_reset(uuid)','EXECUTE'),
 'Signed-out visitors cannot call revert');
SELECT ok(NOT has_function_privilege('authenticated','private.progress_reset_lessons(text,uuid)','EXECUTE'),
 'Scope resolver is internal');

-- Owner records progress on three lessons ---------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','a0110000-0000-4000-8000-000000000001',true);
SELECT is((public.record_learner_progress(ARRAY[
  pg_temp.ev('a011-1','lesson_completed','a0110000-0000-4000-8000-0000000000a1',now()-interval '2 minutes'),
  pg_temp.ev('a011-2','lesson_completed','a0110000-0000-4000-8000-0000000000a2',now()-interval '2 minutes'),
  pg_temp.ev('a011-3','lesson_completed','a0110000-0000-4000-8000-0000000000a3',now()-interval '2 minutes')
 ])->>'accepted_count')::int, 3, 'Three completions recorded');

-- Input checks --------------------------------------------------------------
SELECT throws_ok($$ SELECT public.reset_my_progress('everything') $$,'22023',NULL,
 'Unknown scope refused');
SELECT throws_ok($$ SELECT public.reset_my_progress('course') $$,'22023',NULL,
 'Scoped reset needs a target');
SELECT throws_ok($$ SELECT public.reset_my_progress('course','a0110000-0000-4000-8000-0000000000c2') $$,
 'P0002',NULL,'Another learner''s private course cannot be reset or probed');

-- Course reset ----------------------------------------------------------------
CREATE TEMP TABLE r1 AS SELECT public.reset_my_progress(
  'course','a0110000-0000-4000-8000-0000000000c1','testing') AS r;
SELECT is((SELECT (r->'summary'->>'progress_rows')::int FROM r1), 1,
 'Course reset moved the course lesson''s row');
SELECT ok(pg_temp.done('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000a1') IS NULL,
 'Course lesson no longer shows progress');
SELECT ok(pg_temp.done('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000a2'),
 'Lesson outside the course is untouched');
SELECT is((SELECT status FROM public.course_progress
            WHERE course_id='a0110000-0000-4000-8000-0000000000c1'), 'not_started',
 'Course progress row reset');

-- A late offline event from before the reset does not bring progress back.
SELECT is((public.record_learner_progress(ARRAY[
  pg_temp.ev('a011-4','active_study_interval','a0110000-0000-4000-8000-0000000000a1',now()-interval '1 minute')
 ])->>'accepted_count')::int, 1, 'Late pre-reset event is still accepted into the ledger');
SELECT ok(pg_temp.done('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000a1') IS NULL,
 'Late pre-reset event does not recreate the lesson row');

-- New activity after the reset counts, without resurrecting the old completion.
SELECT is((public.record_learner_progress(ARRAY[
  pg_temp.ev('a011-5','active_study_interval','a0110000-0000-4000-8000-0000000000a1',
    clock_timestamp()+interval '40 seconds')
 ])->>'accepted_count')::int, 1, 'Post-reset study recorded');
SELECT is(pg_temp.done('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000a1'), false,
 'Old completion is not resurrected by new activity');
SELECT is(pg_temp.secs('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000a1'), 30::bigint,
 'Only post-reset seconds count');

-- Another learner cannot see or revert it.
SELECT set_config('request.jwt.claim.sub','a0110000-0000-4000-8000-000000000002',true);
SELECT throws_ok(format('SELECT public.revert_my_reset(%L)', (SELECT r->>'reset_id' FROM r1)),
 'P0002',NULL,'Another learner cannot revert my reset');
SELECT is(jsonb_array_length(public.list_my_progress_resets()), 0,
 'Another learner sees none of my resets');

-- Revert ------------------------------------------------------------------
SELECT set_config('request.jwt.claim.sub','a0110000-0000-4000-8000-000000000001',true);
SELECT is(jsonb_array_length(public.list_my_progress_resets()), 1, 'Owner sees the reset');
SELECT lives_ok(format('SELECT public.revert_my_reset(%L)', (SELECT r->>'reset_id' FROM r1)),
 'Owner reverts the course reset');
SELECT ok(pg_temp.done('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000a1'),
 'Revert restores the completion');
SELECT is(pg_temp.secs('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000a1'), 30::bigint,
 'Post-reset study is kept after revert');
SELECT is((SELECT status FROM public.course_progress
            WHERE course_id='a0110000-0000-4000-8000-0000000000c1'), 'completed',
 'Course progress restored');
SELECT throws_ok(format('SELECT public.revert_my_reset(%L)', (SELECT r->>'reset_id' FROM r1)),
 '22023',NULL,'A reset is reverted once');

-- Goal reset clears goal lessons and the focus pointer ----------------------
CREATE TEMP TABLE r2 AS SELECT public.reset_my_progress('target','a0110000-0000-4000-8000-0000000000d1') AS r;
SELECT ok(pg_temp.done('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000a3') IS NULL,
 'Goal reset clears the goal''s lessons');
SELECT ok(pg_temp.done('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000a2'),
 'Goal reset leaves other lessons');
SELECT ok((SELECT active_focus_id IS NULL FROM public.learning_contexts
            WHERE id='a0110000-0000-4000-8000-0000000000d4'), 'Goal focus cleared');

-- Reset all, and newest-first revert ---------------------------------------
CREATE TEMP TABLE r3 AS SELECT public.reset_my_progress('all') AS r;
SELECT is((SELECT count(*) FROM public.learner_activity_progress
            WHERE user_id='a0110000-0000-4000-8000-000000000001'), 0::bigint,
 'Reset all clears every lesson');
SELECT is((SELECT is_deleted FROM public.assessment_attempts
            WHERE id='a0110000-0000-4000-8000-0000000000e3'), true,
 'Reset all sets aside skill attempts');
SELECT throws_ok(format('SELECT public.revert_my_reset(%L)', (SELECT r->>'reset_id' FROM r2)),
 '22023',NULL,'Older reset cannot be reverted before a newer one');
SELECT lives_ok(format('SELECT public.revert_my_reset(%L)', (SELECT r->>'reset_id' FROM r3)),
 'Reset all is revertable');
SELECT is((SELECT is_verified FROM public.assessment_attempts
            WHERE id='a0110000-0000-4000-8000-0000000000e3'), true,
 'Revert restores the server-verified flag');
SELECT lives_ok(format('SELECT public.revert_my_reset(%L)', (SELECT r->>'reset_id' FROM r2)),
 'Then the goal reset can be reverted');
SELECT ok((SELECT active_focus_id IS NOT NULL FROM public.learning_contexts
            WHERE id='a0110000-0000-4000-8000-0000000000d4'), 'Goal focus restored');
SELECT ok(pg_temp.done('a0110000-0000-4000-8000-000000000001','a0110000-0000-4000-8000-0000000000a3'),
 'Goal lesson completion restored');

-- Guest without a profile row can reset ------------------------------------
SELECT set_config('request.jwt.claim.sub','a0110000-0000-4000-8000-000000000003',true);
SELECT lives_ok($$ SELECT public.reset_my_progress('all') $$,
 'A guest without a profile row can reset');

RESET ROLE;
SELECT * FROM finish();
ROLLBACK;
