-- Next steps NS-2 (20261213260000): the "Getting the job" lesson behind
-- learning.job_search_guide. While the switch is off its catalog row and every
-- part of its content are refused to guests, anonymous learners and signed-in
-- learners, through the table policies and through the SECURITY DEFINER paths
-- that read public lessons. It cannot be published by hand while off; on, it
-- reads like any lesson; off again, it hides and nothing is deleted. All
-- records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(45);

CREATE FUNCTION pg_temp.lesson() RETURNS uuid LANGUAGE sql AS
$$ SELECT 'a5e00002-0000-4000-8000-000000000001'::uuid $$;
CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a5e00002-0000-4000-8000-0000000009' || lpad(n::text, 2, '0'))::uuid $$;
-- 1 a signed-in learner · 2 a guest (anonymous sign-in)
INSERT INTO auth.users (id, email, is_anonymous) VALUES
  (pg_temp.person(1), 'jsg-1@example.invalid', false),
  (pg_temp.person(2), NULL, true);
INSERT INTO public.users (id, email) VALUES (pg_temp.person(1), 'jsg-1@example.invalid');
CREATE FUNCTION pg_temp.act_as(n integer) RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true),
         set_config('request.jwt.claims',
           json_build_object('sub', pg_temp.person(n), 'role', 'authenticated',
                             'is_anonymous', n = 2)::text, true)
$$;
CREATE FUNCTION pg_temp.as_anon() RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claim.sub', '', true),
         set_config('request.jwt.claims', '{"role":"anon"}', true)
$$;
GRANT EXECUTE ON FUNCTION pg_temp.act_as(integer), pg_temp.as_anon(), pg_temp.lesson(),
  pg_temp.person(integer) TO authenticated, anon;

-- What one caller can read of the lesson, as "lessons/concepts/terms/questions/visible".
CREATE FUNCTION pg_temp.reads() RETURNS text LANGUAGE sql AS $$
  SELECT concat_ws('/',
    (SELECT count(*) FROM public.lessons WHERE id = pg_temp.lesson()),
    (SELECT count(*) FROM public.concepts WHERE lesson_id = pg_temp.lesson()),
    (SELECT count(*) FROM public.terms WHERE lesson_id = pg_temp.lesson()),
    (SELECT count(*) FROM public.questions WHERE lesson_id = pg_temp.lesson()),
    public.is_lesson_visible(pg_temp.lesson())::text)
$$;
GRANT EXECUTE ON FUNCTION pg_temp.reads() TO authenticated, anon;
-- How many rows a caller's write reached (RLS filters silently, so count them).
CREATE FUNCTION pg_temp.write(what text) RETURNS integer LANGUAGE plpgsql AS $$
DECLARE n integer;
BEGIN
  IF what = 'publish' THEN
    UPDATE public.lessons SET visibility = 'public' WHERE id = pg_temp.lesson();
  ELSIF what = 'retitle' THEN
    UPDATE public.lessons SET title = 'x' WHERE id = pg_temp.lesson();
  ELSE
    DELETE FROM public.questions WHERE lesson_id = pg_temp.lesson();
  END IF;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END $$;
GRANT EXECUTE ON FUNCTION pg_temp.write(text) TO authenticated, anon;

-- Another public lesson sharing the "career" tag, so rescue suggestions have
-- something to compare with.
INSERT INTO public.lessons (id, title, tags, user_id, visibility)
VALUES ('a5e00002-0000-4000-8000-000000000990', 'jsg other career lesson', ARRAY['career', 'job-search'], NULL, 'public');
UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'learning.quick_rescue';

-- Seeded off by 20261213260000, turned on by 20261213290000.
SELECT ok((SELECT enabled AND release_ready FROM private.site_feature_controls
            WHERE feature_key = 'learning.job_search_guide'),
          'the switch is on');
SELECT is((SELECT count(*)::int FROM private.site_feature_change_audit AS a
             JOIN private.site_feature_controls AS c USING (feature_key)
            WHERE a.feature_key = 'learning.job_search_guide'
              AND a.new_revision = c.revision
              AND a.reason LIKE '%migration 20261213290000%'), 1,
          'turning it on was recorded once');
SELECT is((SELECT visibility FROM public.lessons WHERE id = pg_temp.lesson()), 'public',
          'turning it on published the lesson');

-- Start from the seeded state, whatever this database had.
UPDATE private.site_feature_controls SET enabled = false, release_ready = false
 WHERE feature_key = 'learning.job_search_guide';

-- The seed -------------------------------------------------------------------

SELECT is((SELECT kind || '/' || enabled || '/' || release_ready || '/' || maturity
             FROM private.site_feature_controls WHERE feature_key = 'learning.job_search_guide'),
          'release/false/false/experimental', 'turned off for the checks below, still experimental');
SELECT has_table('private', 'lesson_feature_gates', 'the gate table exists');
SELECT is((SELECT feature_key FROM private.lesson_feature_gates WHERE lesson_id = pg_temp.lesson()),
          'learning.job_search_guide', 'the lesson follows learning.job_search_guide');
SELECT is((SELECT title || '/' || visibility || '/' || coalesce(user_id::text, 'ownerless')
             FROM public.lessons WHERE id = pg_temp.lesson()),
          'Getting the job/private/ownerless', 'the lesson is seeded ownerless and private');
SELECT is((SELECT count(*)::int FROM public.concepts WHERE lesson_id = pg_temp.lesson()), 15, '15 tips');
SELECT is((SELECT count(*)::int FROM public.terms WHERE lesson_id = pg_temp.lesson()), 8, '8 flashcards');
SELECT is((SELECT count(*)::int FROM public.questions WHERE lesson_id = pg_temp.lesson()), 13, '13 practice questions');
SELECT ok(NOT EXISTS (SELECT 1 FROM public.concepts WHERE lesson_id = pg_temp.lesson()
                       AND example_text NOT LIKE '%' || E'\n\n' || 'Evidence: %'),
          'every tip shows its evidence label');

-- OFF: refused to everyone ------------------------------------------------------

SET LOCAL ROLE anon;
SELECT pg_temp.as_anon();
SELECT is(pg_temp.reads(), '0/0/0/0/false', 'OFF: a signed-out visitor reads nothing');
SELECT throws_ok($$ SELECT count(*) FROM private.lesson_feature_gates $$, '42501', NULL,
                 'OFF: the gate table is closed to visitors');
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT is(pg_temp.reads(), '0/0/0/0/false', 'OFF: a guest reads nothing');
SELECT pg_temp.act_as(1);
SELECT is(pg_temp.reads(), '0/0/0/0/false', 'OFF: a signed-in learner reads nothing');
SELECT ok(NOT (public.find_rescue_candidates('a5e00002-0000-4000-8000-000000000990', 10)
               @> jsonb_build_array(jsonb_build_object('lesson_id', pg_temp.lesson()))),
          'OFF: rescue suggestions never offer it');
SELECT throws_ok($$ SELECT private.sync_gated_lessons('learning.job_search_guide') $$, '42501', NULL,
                 'learners cannot run the sync');
SELECT is(pg_temp.write('publish'), 0, 'learners cannot touch the row');
RESET ROLE;
SELECT is((SELECT visibility FROM public.lessons WHERE id = pg_temp.lesson()), 'private',
          'OFF: still private after the learner tried');
SELECT ok(NOT private.manager_item_public('lesson', pg_temp.lesson()),
          'OFF: Manager mode cannot suggest it');

-- Publishing by hand while off does not stick.
UPDATE public.lessons SET visibility = 'public' WHERE id = pg_temp.lesson();
SELECT is((SELECT visibility FROM public.lessons WHERE id = pg_temp.lesson()), 'private',
          'OFF: a hand edit to public is held at private');
UPDATE public.lessons SET title = 'Getting the job' WHERE id = pg_temp.lesson();
SELECT is((SELECT visibility FROM public.lessons WHERE id = pg_temp.lesson()), 'private',
          'OFF: an ordinary edit leaves it private');

-- Enabled without release_ready is still off (site_feature_enabled reads both).
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'learning.job_search_guide';
SELECT is((SELECT visibility FROM public.lessons WHERE id = pg_temp.lesson()), 'private',
          'enabled but not release-ready: still private');
SET LOCAL ROLE anon;
SELECT pg_temp.as_anon();
SELECT is(pg_temp.reads(), '0/0/0/0/false', 'enabled but not release-ready: a visitor reads nothing');
RESET ROLE;

-- ON: reads like any lesson ----------------------------------------------------

UPDATE private.site_feature_controls SET release_ready = true WHERE feature_key = 'learning.job_search_guide';
SELECT is((SELECT visibility FROM public.lessons WHERE id = pg_temp.lesson()), 'public', 'ON: the row is published');
SET LOCAL ROLE anon;
SELECT pg_temp.as_anon();
SELECT is(pg_temp.reads(), '1/15/8/13/true', 'ON: a signed-out visitor reads it all');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT is(pg_temp.reads(), '1/15/8/13/true', 'ON: a guest reads it all');
SELECT pg_temp.act_as(1);
SELECT is(pg_temp.reads(), '1/15/8/13/true', 'ON: a signed-in learner reads it all');
SELECT ok(public.find_rescue_candidates('a5e00002-0000-4000-8000-000000000990', 10)
            @> jsonb_build_array(jsonb_build_object('lesson_id', pg_temp.lesson())),
          'ON: rescue suggestions may offer it');
SELECT is(pg_temp.write('retitle'), 0, 'ON: learners still cannot edit it');
SELECT is(pg_temp.write('delete'), 0, 'ON: learners cannot delete its questions');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM public.questions WHERE lesson_id = pg_temp.lesson()), 13,
          'ON: the questions are all still there');
SELECT ok(private.manager_item_public('lesson', pg_temp.lesson()), 'ON: Manager mode can suggest it');

-- OFF again: hidden, nothing deleted --------------------------------------------

UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'learning.job_search_guide';
SELECT is((SELECT visibility FROM public.lessons WHERE id = pg_temp.lesson()), 'private', 'OFF again: private');
SET LOCAL ROLE anon;
SELECT pg_temp.as_anon();
SELECT is(pg_temp.reads(), '0/0/0/0/false', 'OFF again: a visitor reads nothing');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT is(pg_temp.reads(), '0/0/0/0/false', 'OFF again: a signed-in learner reads nothing');
RESET ROLE;
SELECT is((SELECT count(*)::int FROM public.concepts WHERE lesson_id = pg_temp.lesson())
        + (SELECT count(*)::int FROM public.terms WHERE lesson_id = pg_temp.lesson())
        + (SELECT count(*)::int FROM public.questions WHERE lesson_id = pg_temp.lesson()), 36,
          'OFF again: nothing was deleted');

-- The ownerless rule -------------------------------------------------------------

SELECT throws_ok($$ INSERT INTO public.lessons (id, title, user_id, visibility)
                    VALUES ('a5e00002-0000-4000-8000-000000000991', 'jsg unlisted', NULL, 'unlisted') $$,
                 '23514', NULL, 'an ownerless lesson cannot be unlisted');
SELECT throws_ok($$ INSERT INTO public.lessons (id, title, user_id, visibility)
                    VALUES ('a5e00002-0000-4000-8000-000000000992', 'jsg hidden orphan', NULL, 'private') $$,
                 '23514', NULL, 'an ownerless private lesson with no switch is refused');
SELECT throws_ok($$ UPDATE public.lessons SET visibility = 'private'
                     WHERE id = 'a5e00002-0000-4000-8000-000000000990' $$,
                 '23514', NULL, 'an ungated ownerless lesson cannot be made private');
SELECT lives_ok($$ INSERT INTO public.lessons (id, title, user_id, visibility)
                   VALUES ('a5e00002-0000-4000-8000-000000000993', 'jsg my own lesson',
                           'a5e00002-0000-4000-8000-000000000901', 'private') $$,
                'a learner''s own private lesson is unaffected');
SELECT is((SELECT visibility FROM public.lessons WHERE id = 'a5e00002-0000-4000-8000-000000000993'), 'private',
          'an ungated lesson keeps the visibility it was given');
UPDATE public.lessons SET visibility = 'public' WHERE id = 'a5e00002-0000-4000-8000-000000000993';
SELECT is((SELECT visibility FROM public.lessons WHERE id = 'a5e00002-0000-4000-8000-000000000993'), 'public',
          'the hold trigger leaves ungated lessons alone');

-- Privileges ---------------------------------------------------------------------

SELECT ok(NOT has_function_privilege('anon', 'private.sync_gated_lessons(text)', 'EXECUTE')
          AND NOT has_function_privilege('authenticated', 'private.sync_gated_lessons(text)', 'EXECUTE'),
          'only the service role may run the sync');
SELECT ok(NOT has_table_privilege('authenticated', 'private.lesson_feature_gates', 'SELECT')
          AND NOT has_table_privilege('anon', 'private.lesson_feature_gates', 'SELECT'),
          'learners have no privilege on the gate table');

SELECT * FROM finish();
ROLLBACK;
