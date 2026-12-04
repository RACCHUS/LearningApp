-- ANA-205: does another version of a lesson teach better?
--
-- Plan: LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md, ANA-205. Rules, wording and
-- how to write a comparison: docs/analytics/ANA_205_LESSON_COMPARISONS.md.
--
-- * A comparison is one published lesson and one other version of its text. What
--   is measured (which questions, for how many days, how many people) is fixed
--   when it is written, before anyone sees it.
-- * Someone who opted in, and has not opened the lesson before, gets one of the
--   two versions at random and keeps it. Everyone else, and every failure, gets
--   the published lesson.
-- * The questions are the same for both groups. Only first answers scored by the
--   server count.
-- * Nobody, administrators included, sees a score before the planned number of
--   people or the end. Looking early and stopping when it looks good finds
--   differences that are not there. The one exception protects learners: the
--   report says when the other version is clearly worse.
-- * The switch `learning.lesson_comparisons` starts off. Off: no version is
--   given out, and the lesson opens as published.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('learning.lesson_comparisons', 'Lesson comparisons', 'Learning', 'release', false, 'experimental', false,
  'Someone who opted in to analytics may get one of two reviewed versions of a lesson, picked at random, so that the two can be compared. Off: every lesson opens as published')
ON CONFLICT (feature_key) DO NOTHING;

-- 1. What is compared ------------------------------------------------------------

CREATE TABLE private.lesson_comparisons (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9][a-z0-9-]{2,79}$'),
  lesson_id uuid NOT NULL REFERENCES public.lessons(id) ON DELETE CASCADE,
  question text NOT NULL CHECK (length(btrim(question)) BETWEEN 10 AND 300),
  difference text NOT NULL CHECK (length(btrim(difference)) BETWEEN 10 AND 600),
  reviewed_by text NOT NULL CHECK (length(btrim(reviewed_by)) >= 3),
  -- The published lesson as it was when the other version was written.
  published_sha256 text NOT NULL,
  -- The questions that decide, the same for both groups.
  question_ids uuid[] NOT NULL CHECK (cardinality(question_ids) BETWEEN 1 AND 100),
  answer_days integer NOT NULL CHECK (answer_days BETWEEN 1 AND 60),
  -- People with an answer, in each group. Twenty is the least a score is shown for.
  people_per_group integer NOT NULL CHECK (people_per_group BETWEEN 20 AND 5000),
  created_at timestamptz NOT NULL DEFAULT now(),
  started_at timestamptz,
  started_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  ends_at timestamptz,
  stopped_at timestamptz,
  stopped_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  CHECK ((started_at IS NULL) = (ends_at IS NULL)),
  CHECK (ends_at <= started_at + interval '180 days'),
  CHECK (stopped_at IS NULL OR started_at IS NOT NULL)
);
CREATE UNIQUE INDEX lesson_comparisons_one_at_a_time
  ON private.lesson_comparisons (lesson_id)
  WHERE started_at IS NOT NULL AND stopped_at IS NULL;

-- The same columns and rules as a lesson's own blocks.
CREATE TABLE private.lesson_comparison_blocks (
  comparison_id uuid NOT NULL REFERENCES private.lesson_comparisons(id) ON DELETE CASCADE,
  LIKE public.lesson_blocks INCLUDING DEFAULTS INCLUDING CONSTRAINTS,
  PRIMARY KEY (comparison_id, id)
);

-- Who got which version, and when they first opened it.
CREATE TABLE analytics.lesson_comparison_people (
  comparison_id uuid NOT NULL REFERENCES private.lesson_comparisons(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  version text NOT NULL CHECK (version IN ('published', 'other')),
  first_opened_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (comparison_id, user_id)
);
CREATE INDEX lesson_comparison_people_user_idx
  ON analytics.lesson_comparison_people (user_id);

ALTER TABLE private.lesson_comparisons ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.lesson_comparison_blocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE analytics.lesson_comparison_people ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.lesson_comparisons, private.lesson_comparison_blocks,
  analytics.lesson_comparison_people FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.lesson_blocks_sha256(p_lesson_id uuid)
RETURNS text
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT encode(extensions.digest(coalesce(pg_catalog.jsonb_agg(
           pg_catalog.jsonb_build_array(b.id, b.block_type, b.content, b.metadata)
           ORDER BY b.sort_order, b.id), '[]')::text, 'sha256'), 'hex')
    FROM public.lesson_blocks AS b WHERE b.lesson_id = p_lesson_id;
$$;
REVOKE ALL ON FUNCTION private.lesson_blocks_sha256(uuid)
  FROM PUBLIC, anon, authenticated, service_role;

-- Written by a reviewed migration, never from the app. p_blocks is the whole other
-- version in order: {"id": ...} takes a published block as it is, anything else is
-- a new block {"block_type", "content", "metadata"}.
CREATE FUNCTION private.add_lesson_comparison(
  p_slug text, p_lesson_id uuid, p_question text, p_difference text, p_blocks jsonb,
  p_question_ids uuid[], p_answer_days integer, p_people_per_group integer,
  p_reviewed_by text
) RETURNS uuid
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_id uuid;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.lessons AS l
                  WHERE l.id = p_lesson_id AND l.visibility = 'public')
     OR NOT EXISTS (SELECT 1 FROM public.lesson_blocks AS b WHERE b.lesson_id = p_lesson_id) THEN
    RAISE EXCEPTION 'Only a published lesson with text can be compared' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.unnest(p_question_ids) AS q(id)
              WHERE NOT EXISTS (SELECT 1 FROM public.assessment_items AS i WHERE i.id = q.id)) THEN
    RAISE EXCEPTION 'A comparison needs questions that exist' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_catalog.jsonb_array_elements(p_blocks) AS b(value)
              WHERE b.value ? 'id' AND NOT EXISTS (
                SELECT 1 FROM public.lesson_blocks AS p
                 WHERE p.lesson_id = p_lesson_id AND p.id::text = b.value->>'id')) THEN
    RAISE EXCEPTION 'A block of another lesson cannot be used' USING ERRCODE = '22023';
  END IF;

  INSERT INTO private.lesson_comparisons (
    slug, lesson_id, question, difference, reviewed_by, published_sha256,
    question_ids, answer_days, people_per_group)
  VALUES (p_slug, p_lesson_id, p_question, p_difference, p_reviewed_by,
          private.lesson_blocks_sha256(p_lesson_id),
          ARRAY(SELECT DISTINCT q.id FROM pg_catalog.unnest(p_question_ids) AS q(id) ORDER BY 1),
          p_answer_days, p_people_per_group)
  RETURNING id INTO v_id;

  INSERT INTO private.lesson_comparison_blocks (
    comparison_id, id, lesson_id, sort_order, block_type, content, metadata)
  SELECT v_id, coalesce(p.id, gen_random_uuid()), p_lesson_id, b.place,
         coalesce(p.block_type, b.value->>'block_type'),
         coalesce(p.content, b.value->'content'),
         coalesce(p.metadata, b.value->'metadata', '{}')
    FROM pg_catalog.jsonb_array_elements(p_blocks) WITH ORDINALITY AS b(value, place)
    LEFT JOIN public.lesson_blocks AS p ON p.id::text = b.value->>'id';

  IF NOT EXISTS (SELECT 1 FROM private.lesson_comparison_blocks AS b WHERE b.comparison_id = v_id)
     OR (SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_array(b.block_type, b.content, b.metadata)
                  ORDER BY b.sort_order)
           FROM private.lesson_comparison_blocks AS b WHERE b.comparison_id = v_id)
      = (SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_array(b.block_type, b.content, b.metadata)
                  ORDER BY b.sort_order, b.id)
           FROM public.lesson_blocks AS b WHERE b.lesson_id = p_lesson_id) THEN
    RAISE EXCEPTION 'The other version must have text, and differ' USING ERRCODE = '22023';
  END IF;
  RETURN v_id;
END;
$$;
REVOKE ALL ON FUNCTION private.add_lesson_comparison(
  text, uuid, text, text, jsonb, uuid[], integer, integer, text)
  FROM PUBLIC, anon, authenticated, service_role;

-- 2. Which version someone gets -----------------------------------------------------

-- Called when a lesson opens. NULL: no comparison for this person, show the
-- published lesson. Otherwise the version, with its blocks when it is the other one.
CREATE FUNCTION public.open_lesson_version(p_lesson_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_comparison private.lesson_comparisons;
  v_version text;
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Authenticated account required' USING ERRCODE = '42501';
  END IF;
  IF NOT private.site_feature_enabled('learning.lesson_comparisons')
     OR NOT private.site_feature_enabled('analytics.product_events') THEN
    RETURN NULL;
  END IF;
  SELECT c.* INTO v_comparison
    FROM private.lesson_comparisons AS c
    JOIN public.lessons AS l ON l.id = c.lesson_id AND l.visibility = 'public'
   WHERE c.lesson_id = p_lesson_id AND c.started_at IS NOT NULL
     AND c.stopped_at IS NULL AND c.ends_at > now()
     -- The lesson was changed since: the two are no longer what was reviewed.
     AND c.published_sha256 = private.lesson_blocks_sha256(c.lesson_id);
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  -- Locked until this is stored, so a withdrawal comes after it and deletes it.
  PERFORM 1
     FROM analytics.product_consents AS c
     JOIN auth.users AS u ON u.id = c.user_id
     JOIN analytics.product_release_gate AS g ON g.id = 1
    WHERE c.user_id = v_user AND c.consented
      AND c.policy_version = g.approved_policy_version AND g.collection_enabled
      AND u.is_anonymous IS FALSE
      AND u.raw_app_meta_data->>'product_analytics_eligible' = 'true'
      FOR SHARE OF c;
  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  SELECT p.version INTO v_version
    FROM analytics.lesson_comparison_people AS p
   WHERE p.comparison_id = v_comparison.id AND p.user_id = v_user;
  IF v_version IS NULL THEN
    -- Someone who already studied the published lesson cannot be in either group.
    IF EXISTS (SELECT 1 FROM private.learner_progress_events AS e
                WHERE e.user_id = v_user AND e.content_id = p_lesson_id::text)
       OR EXISTS (SELECT 1 FROM public.learner_activity_progress AS e
                   WHERE e.user_id = v_user AND e.content_id = p_lesson_id::text)
       OR EXISTS (SELECT 1 FROM private.item_response_log AS r
                   WHERE r.user_id = v_user AND r.item_id = ANY (v_comparison.question_ids)) THEN
      RETURN NULL;
    END IF;
    INSERT INTO analytics.lesson_comparison_people (comparison_id, user_id, version)
    VALUES (v_comparison.id, v_user,
            CASE WHEN random() < 0.5 THEN 'published' ELSE 'other' END)
    ON CONFLICT DO NOTHING;
    -- Two tabs at once: both read what the first one stored.
    SELECT p.version INTO v_version
      FROM analytics.lesson_comparison_people AS p
     WHERE p.comparison_id = v_comparison.id AND p.user_id = v_user;
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'version', v_version,
    'blocks', CASE WHEN v_version = 'other' THEN (
      SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(b) - 'comparison_id' ORDER BY b.sort_order)
        FROM private.lesson_comparison_blocks AS b
       WHERE b.comparison_id = v_comparison.id) END);
END;
$$;
REVOKE ALL ON FUNCTION public.open_lesson_version(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.open_lesson_version(uuid) TO authenticated;

-- 3. Withdrawing, deleting, exporting and checking -----------------------------------

-- Deleting the account deletes the rows too (ON DELETE CASCADE).
CREATE FUNCTION analytics.forget_lesson_versions()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'DELETE' OR NOT NEW.consented THEN
    DELETE FROM analytics.lesson_comparison_people WHERE user_id = OLD.user_id;
  END IF;
  RETURN NULL;
END;
$$;
REVOKE ALL ON FUNCTION analytics.forget_lesson_versions()
  FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER trg_forget_lesson_versions
  AFTER DELETE OR UPDATE OF consented ON analytics.product_consents
  FOR EACH ROW EXECUTE FUNCTION analytics.forget_lesson_versions();

CREATE FUNCTION public.export_my_lesson_versions()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
BEGIN
  IF v_user IS NULL THEN
    RAISE EXCEPTION 'Authenticated account required' USING ERRCODE = '42501';
  END IF;
  RETURN (
    SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
             'lesson_id', c.lesson_id, 'version', p.version,
             'first_opened_at', p.first_opened_at)
             ORDER BY p.first_opened_at, c.lesson_id), '[]'::jsonb)
      FROM analytics.lesson_comparison_people AS p
      JOIN private.lesson_comparisons AS c ON c.id = p.comparison_id
     WHERE p.user_id = v_user);
END;
$$;
REVOKE ALL ON FUNCTION public.export_my_lesson_versions() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.export_my_lesson_versions() TO authenticated, service_role;

-- As in 20261212030000, with the versions people were given.
CREATE OR REPLACE FUNCTION analytics.people_with_records()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT e.user_id FROM analytics.product_events AS e
   UNION SELECT r.user_id FROM private.item_response_log AS r
   UNION SELECT p.user_id FROM analytics.lesson_comparison_people AS p;
$$;

-- 4. The result -------------------------------------------------------------------

-- A share of a group, only when nobody can be picked out of either side of it.
CREATE FUNCTION analytics.group_share(p_some bigint, p_all bigint)
RETURNS numeric
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT CASE WHEN p_all < 20 OR p_some BETWEEN 1 AND 4 OR p_all - p_some BETWEEN 1 AND 4
              THEN NULL ELSE round(p_some::numeric / p_all, 3) END;
$$;
REVOKE ALL ON FUNCTION analytics.group_share(bigint, bigint)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION analytics.lesson_comparison_result(p_id uuid, p_asof timestamptz)
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH c AS (
    SELECT x.*, least(x.ends_at, x.stopped_at) AS closed_at
      FROM private.lesson_comparisons AS x WHERE x.id = p_id
  ), people AS (
    SELECT p.version, p.user_id, p.first_opened_at,
           -- Everyone gets the same number of days to answer.
           p.first_opened_at + make_interval(days => c.answer_days) <= p_asof AS had_time,
           (SELECT avg(r.score) FROM private.item_response_log AS r
             WHERE r.user_id = p.user_id AND r.item_id = ANY (c.question_ids)
               AND r.responded_at >= p.first_opened_at
               AND r.responded_at < p.first_opened_at + make_interval(days => c.answer_days)) AS score,
           EXISTS (SELECT 1 FROM private.learner_progress_events AS e
                    WHERE e.user_id = p.user_id AND e.content_id = c.lesson_id::text
                      AND e.event_type = 'lesson_completed'
                      AND e.occurred_at >= p.first_opened_at
                      AND e.occurred_at < p.first_opened_at
                                          + make_interval(days => c.answer_days)) AS finished
      FROM c JOIN analytics.lesson_comparison_people AS p ON p.comparison_id = c.id
  ), counted AS (
    -- Only the planned number in each group, in the order they started, so that
    -- the result does not move after it is first shown.
    SELECT s.* FROM (
      SELECT p.version, p.score,
             row_number() OVER (PARTITION BY p.version ORDER BY p.first_opened_at, p.user_id) AS place
        FROM people AS p WHERE p.had_time AND p.score IS NOT NULL) AS s, c
     WHERE s.place <= c.people_per_group
  ), groups AS (
    SELECT v.version,
           (SELECT count(*) FROM people AS p WHERE p.version = v.version) AS opened,
           (SELECT count(*) FROM people AS p WHERE p.version = v.version AND p.had_time) AS had_time,
           (SELECT count(*) FROM people AS p
             WHERE p.version = v.version AND p.had_time AND p.finished) AS finished,
           (SELECT count(*) FROM people AS p
             WHERE p.version = v.version AND p.had_time AND p.score IS NOT NULL) AS answered,
           (SELECT count(*) FROM counted AS n WHERE n.version = v.version) AS n,
           (SELECT avg(n.score) FROM counted AS n WHERE n.version = v.version) AS score,
           (SELECT var_samp(n.score) FROM counted AS n WHERE n.version = v.version) AS variance
      FROM (VALUES ('published'), ('other')) AS v(version)
  ), pair AS (
    SELECT a.n AS a_n, b.n AS b_n, b.score - a.score AS change,
           2.1 * sqrt(a.variance / nullif(a.n, 0) + b.variance / nullif(b.n, 0)) AS margin,
           a.opened + b.opened AS opened, a.answered + b.answered AS answered,
           a.opened AS a_opened, b.opened AS b_opened
      FROM groups AS a JOIN groups AS b ON a.version = 'published' AND b.version = 'other'
  ), state AS (
    SELECT CASE
        WHEN c.started_at IS NULL THEN 'not_started'
        WHEN b.a_n >= c.people_per_group AND b.b_n >= c.people_per_group THEN 'complete'
        WHEN c.closed_at IS NULL
          OR c.closed_at + make_interval(days => c.answer_days) > p_asof THEN 'waiting'
        WHEN b.a_n >= 20 AND b.b_n >= 20 THEN 'fewer_than_planned'
        ELSE 'too_few' END AS status
      FROM c, pair AS b
  )
  SELECT pg_catalog.jsonb_build_object(
    'status', s.status,
    'opened', analytics.small_group_count(b.opened, b.opened),
    'answered', analytics.small_group_count(b.answered, b.answered),
    -- By chance this happens about once in a thousand comparisons.
    'uneven', b.opened >= 20 AND abs(b.a_opened - b.b_opened) > 3.3 * sqrt(b.opened::numeric),
    -- The one thing that is said early: the other version teaches clearly less.
    -- The bar is high (3.3 standard errors), because it is looked at every day.
    'other_clearly_worse', s.status <> 'not_started' AND b.a_n >= 20 AND b.b_n >= 20
      AND b.change + b.margin * 3.3 / 2.1 < 0,
    'result', CASE WHEN s.status IN ('complete', 'fewer_than_planned') THEN
      (SELECT pg_catalog.jsonb_build_object(
         'groups', pg_catalog.jsonb_object_agg(g.version, pg_catalog.jsonb_build_object(
           'people', g.n, 'score', round(g.score, 3),
           'answered_share', analytics.group_share(g.answered, g.had_time),
           'finished_share', analytics.group_share(g.finished, g.had_time))),
         'change', round(b.change, 3),
         'low', round(b.change - b.margin, 3), 'high', round(b.change + b.margin, 3))
         FROM groups AS g) END)
    FROM state AS s, pair AS b;
$$;
REVOKE ALL ON FUNCTION analytics.lesson_comparison_result(uuid, timestamptz)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.require_administrator()
RETURNS uuid
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
BEGIN
  IF v_user IS NULL OR NOT coalesce((SELECT public.is_admin()), false)
     OR NOT EXISTS (SELECT 1 FROM auth.users AS u
                     WHERE u.id = v_user AND u.is_anonymous IS FALSE) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  RETURN v_user;
END;
$$;
REVOKE ALL ON FUNCTION private.require_administrator()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.get_lesson_comparisons()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM private.require_administrator();
  RETURN pg_catalog.jsonb_build_object(
    'as_of', now(),
    'switch_on', private.site_feature_enabled('learning.lesson_comparisons')
             AND private.site_feature_enabled('analytics.product_events'),
    'comparisons', (
      SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
               'id', c.id, 'lesson_id', c.lesson_id, 'lesson_title', l.title,
               'question', c.question, 'difference', c.difference,
               'reviewed_by', c.reviewed_by,
               'questions', cardinality(c.question_ids),
               'answer_days', c.answer_days, 'people_per_group', c.people_per_group,
               'started_at', c.started_at, 'ends_at', c.ends_at, 'stopped_at', c.stopped_at,
               'lesson_changed', l.visibility <> 'public'
                 OR c.published_sha256 <> private.lesson_blocks_sha256(c.lesson_id),
               'report', analytics.lesson_comparison_result(c.id, now()))
               ORDER BY c.created_at DESC, c.slug), '[]'::jsonb)
        FROM private.lesson_comparisons AS c
        JOIN public.lessons AS l ON l.id = c.lesson_id));
END;
$$;
REVOKE ALL ON FUNCTION public.get_lesson_comparisons() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_lesson_comparisons() TO authenticated;

-- Starting gives versions out for at most p_days. Stopping is final: everyone gets
-- the published lesson again.
CREATE FUNCTION public.start_lesson_comparison(p_id uuid, p_days integer DEFAULT 180)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.require_administrator();
  v_comparison private.lesson_comparisons;
BEGIN
  IF p_days IS NULL OR p_days NOT BETWEEN 7 AND 180 THEN
    RAISE EXCEPTION 'A comparison runs for 7 to 180 days' USING ERRCODE = '22023';
  END IF;
  SELECT c.* INTO v_comparison FROM private.lesson_comparisons AS c WHERE c.id = p_id FOR UPDATE;
  IF NOT FOUND OR v_comparison.started_at IS NOT NULL THEN
    RAISE EXCEPTION 'This comparison cannot be started' USING ERRCODE = '22023';
  END IF;
  IF v_comparison.published_sha256 <> private.lesson_blocks_sha256(v_comparison.lesson_id) THEN
    RAISE EXCEPTION 'The lesson was changed after the other version was written'
      USING ERRCODE = '22023';
  END IF;
  -- One whose time is over no longer gives versions out.
  UPDATE private.lesson_comparisons AS c SET stopped_at = c.ends_at
   WHERE c.lesson_id = v_comparison.lesson_id AND c.stopped_at IS NULL AND c.ends_at <= now();
  IF EXISTS (SELECT 1 FROM private.lesson_comparisons AS c
              WHERE c.lesson_id = v_comparison.lesson_id
                AND c.started_at IS NOT NULL AND c.stopped_at IS NULL) THEN
    RAISE EXCEPTION 'Another comparison of this lesson is running' USING ERRCODE = '22023';
  END IF;
  UPDATE private.lesson_comparisons
     SET started_at = now(), started_by = v_user, ends_at = now() + make_interval(days => p_days)
   WHERE id = p_id;
END;
$$;
REVOKE ALL ON FUNCTION public.start_lesson_comparison(uuid, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.start_lesson_comparison(uuid, integer) TO authenticated;

CREATE FUNCTION public.stop_lesson_comparison(p_id uuid)
RETURNS void
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := private.require_administrator();
BEGIN
  UPDATE private.lesson_comparisons SET stopped_at = now(), stopped_by = v_user
   WHERE id = p_id AND started_at IS NOT NULL AND stopped_at IS NULL;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'This comparison is not running' USING ERRCODE = '22023';
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.stop_lesson_comparison(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.stop_lesson_comparison(uuid) TO authenticated;
