-- ANA-202: do scores go up after studying, and do they stay up?
--
-- Plan: LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md, ANA-202. Definitions:
-- docs/analytics/ANA_202_LEARNING_CHANGE.md.
--
-- 1. The Learning & content report compares the same person on the same
--    objective, with different questions that carry the same labels: before
--    they finished its lessons, in the week after, and later. Only independent
--    checks count. Lessons opened, study time and people's own marks never do;
--    finishing the lessons only says which answers came before and which after.
-- 2. The answer log keeps first answers. A question left unanswered in a
--    practice exam was logged as a wrong first answer, and its answer was then
--    shown. It is now kept apart as "answer shown", and a later answer to it is
--    not a first answer.
-- 3. People can export the first answers kept about them.
-- 4. The notice said we never record answers, but the log has kept first
--    answers of people who opted in since 20261124120000. The notice now says
--    so (owner approved, OWNERDATE), so its version changes.
--    analytics.invalidate_old_product_policy() then withdraws every earlier
--    consent. On 2026-12-03 production had no consent, no event and no logged
--    answer.

-- 1. The answer log --------------------------------------------------------------

CREATE TABLE private.item_answers_shown (
  item_id uuid NOT NULL REFERENCES public.assessment_items(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  shown_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (item_id, user_id)
);
CREATE INDEX item_answers_shown_user_idx ON private.item_answers_shown (user_id);
ALTER TABLE private.item_answers_shown ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.item_answers_shown FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE private.item_answers_shown TO service_role;
COMMENT ON TABLE private.item_answers_shown IS
  'Opted-in learners only: a question whose answer was shown before they answered it. Deleted with the consent or the account.';

CREATE OR REPLACE FUNCTION private.forget_item_responses_on_consent_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    DELETE FROM private.item_response_log WHERE user_id = OLD.user_id;
    DELETE FROM private.item_answers_shown WHERE user_id = OLD.user_id;
    RETURN OLD;
  END IF;
  IF NOT NEW.consented THEN
    DELETE FROM private.item_response_log WHERE user_id = NEW.user_id;
    DELETE FROM private.item_answers_shown WHERE user_id = NEW.user_id;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.grade_and_record_assessment_items(p_responses jsonb)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_results jsonb;
BEGIN
  v_results := public.grade_assessment_items(p_responses);
  IF v_uid IS NOT NULL AND EXISTS (
    SELECT 1 FROM analytics.product_consents pc WHERE pc.user_id = v_uid AND pc.consented
  ) THEN
    -- Left unanswered: the app sends false to see the answer. Not an answer.
    INSERT INTO private.item_answers_shown (item_id, user_id)
    SELECT DISTINCT ai.id, v_uid
    FROM jsonb_array_elements(v_results) r
    JOIN public.assessment_items ai ON ai.id::text = r.value->>'item_id'
    WHERE r.value->>'error' IS NULL
      AND EXISTS (SELECT 1 FROM jsonb_array_elements(p_responses) q
                   WHERE q.value->>'item_id' = r.value->>'item_id'
                     AND q.value->'response' = 'false'::jsonb)
      AND NOT EXISTS (SELECT 1 FROM private.item_response_log l
                       WHERE l.item_id = ai.id AND l.user_id = v_uid)
    ON CONFLICT (item_id, user_id) DO NOTHING;
    INSERT INTO private.item_response_log (item_id, user_id, score, selected)
    SELECT DISTINCT ON (ai.id) ai.id, v_uid,
           greatest(0, least(1, (r.value->>'score')::numeric)),
           CASE WHEN ai.interaction_type = 'single_choice'
                 AND (req.value->'response') #>> '{}' ~ '^\s*[0-9]{1,3}\s*$'
                THEN btrim((req.value->'response') #>> '{}') END
    FROM jsonb_array_elements(v_results) r
    JOIN public.assessment_items ai ON ai.id::text = r.value->>'item_id'
    JOIN LATERAL (
      SELECT q.value FROM jsonb_array_elements(p_responses) q
      WHERE q.value->>'item_id' = r.value->>'item_id' LIMIT 1
    ) req ON true
    WHERE r.value->>'error' IS NULL
      AND jsonb_typeof(r.value->'score') = 'number'
      -- Nothing answered after its answer was shown is a first answer.
      AND NOT EXISTS (SELECT 1 FROM private.item_answers_shown s
                       WHERE s.item_id = ai.id AND s.user_id = v_uid)
    ON CONFLICT (item_id, user_id) DO NOTHING;
  END IF;
  RETURN v_results;
END;
$$;

-- The first answers kept about the signed-in person. Nobody else's.
CREATE FUNCTION public.export_my_scored_answers()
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
  RETURN pg_catalog.jsonb_build_object(
    'first_answers', (
      SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
               'question_id', r.item_id, 'score', r.score,
               'option_chosen', r.selected, 'answered_at', r.responded_at)
               ORDER BY r.responded_at, r.item_id), '[]'::jsonb)
        FROM private.item_response_log AS r WHERE r.user_id = v_user),
    'answers_shown', (
      SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
               'question_id', s.item_id, 'shown_at', s.shown_at)
               ORDER BY s.shown_at, s.item_id), '[]'::jsonb)
        FROM private.item_answers_shown AS s WHERE s.user_id = v_user));
END;
$$;
REVOKE ALL ON FUNCTION public.export_my_scored_answers() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.export_my_scored_answers() TO authenticated, service_role;

-- 2. Independent checks, in one place ----------------------------------------------

-- The rule of get_coverage_matrix: approved, unchanged since its review, and not
-- reported as unreliable. Retired versions are included because people answered
-- them; current_version says which are live. The content hash finds the same
-- question again in another version, where it has another id.
CREATE FUNCTION analytics.independent_checks()
RETURNS TABLE (
  target_version_id uuid, current_version boolean, objective_id uuid, item_id uuid,
  difficulty text, cognitive_level text, interaction_type text, content_sha256 text
)
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH versions AS (
    SELECT v.id, v.status = 'published' AS current_version
      FROM public.target_versions AS v
      JOIN public.learning_targets AS t ON t.id = v.target_id
     WHERE v.status IN ('published', 'retired') AND t.status = 'published' AND t.is_public
  ), held AS (
    SELECT mr.target_version_id, r.assessment_item_id AS item_id,
           public.exam_reference_item_fingerprint(r.assessment_item_id) AS sha
      FROM public.assessment_item_reference_validity AS r
      JOIN public.exam_reference_manifest_revisions AS mr
        ON mr.id = r.manifest_revision_id
      JOIN versions AS v ON v.id = mr.target_version_id
     WHERE mr.publication_status = 'published'
       AND r.usage_role = 'held_out_transfer'
       AND r.publication_status = 'published'
       AND r.review_status = 'approved'
       AND r.rights_review_status = 'approved'
    UNION
    SELECT r.target_version_id, r.assessment_item_id, r.item_content_sha256
      FROM private.held_out_item_reviews AS r
      JOIN versions AS v ON v.id = r.target_version_id
     WHERE r.review_status = 'approved'
       AND r.item_content_sha256 = public.exam_reference_item_fingerprint(r.assessment_item_id)
  ), links AS (
    SELECT h.target_version_id, cnc.curriculum_node_id AS objective_id, h.item_id, h.sha
      FROM held AS h
      JOIN public.assessment_item_concepts AS aic ON aic.assessment_item_id = h.item_id
      JOIN public.curriculum_node_concepts AS cnc ON cnc.concept_id = aic.concept_id
    UNION
    SELECT h.target_version_id, cnl.curriculum_node_id, h.item_id, h.sha
      FROM held AS h
      JOIN public.assessment_items AS ai ON ai.id = h.item_id
      JOIN public.curriculum_node_lessons AS cnl ON cnl.lesson_id = ai.lesson_id
  )
  SELECT l.target_version_id, v.current_version, l.objective_id, l.item_id,
         ai.difficulty, ai.cognitive_level, ai.interaction_type, l.sha
    FROM links AS l
    JOIN versions AS v ON v.id = l.target_version_id
    JOIN public.curriculum_nodes AS n ON n.id = l.objective_id
     AND n.target_version_id = l.target_version_id AND n.node_type = 'objective'
    JOIN public.assessment_items AS ai ON ai.id = l.item_id
   WHERE NOT private.held_out_item_unreliable(l.item_id);
$$;
REVOKE ALL ON FUNCTION analytics.independent_checks() FROM PUBLIC, anon, authenticated;

-- As in 20261205010000, with the shared rule above and objectives_comparable.
CREATE OR REPLACE FUNCTION analytics.content_coverage()
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH versions AS (
    SELECT v.id, v.target_id
      FROM public.target_versions AS v
      JOIN public.learning_targets AS t ON t.id = v.target_id
     WHERE v.status = 'published' AND t.status = 'published' AND t.is_public
  ), objectives AS (
    SELECT n.id, n.target_version_id
      FROM public.curriculum_nodes AS n
      JOIN versions AS v ON v.id = n.target_version_id
     WHERE n.node_type = 'objective'
  ), taught AS (
    SELECT v.id, v.target_id FROM versions AS v
     WHERE EXISTS (SELECT 1 FROM objectives AS o WHERE o.target_version_id = v.id)
  ), lessons AS (
    SELECT DISTINCT c.lesson_id
      FROM objectives AS o
      JOIN public.curriculum_node_lessons AS c ON c.curriculum_node_id = o.id
  ), checks AS (
    SELECT c.objective_id, count(DISTINCT c.item_id) AS n
      FROM analytics.independent_checks() AS c
     WHERE c.current_version
     GROUP BY c.objective_id
  ), comparable AS (
    -- Two different questions that analytics.learning_change could compare.
    SELECT DISTINCT c.objective_id
      FROM analytics.independent_checks() AS c
     WHERE c.current_version AND c.cognitive_level IS NOT NULL
     GROUP BY c.objective_id, c.difficulty, c.cognitive_level, c.interaction_type
    HAVING count(DISTINCT c.content_sha256) >= 2
  )
  SELECT pg_catalog.jsonb_build_object(
    'goals', (SELECT count(DISTINCT v.target_id) FROM versions AS v),
    'goals_with_curriculum', (SELECT count(DISTINCT v.target_id) FROM taught AS v),
    'goals_with_review_date', (SELECT count(DISTINCT v.target_id) FROM taught AS v
      JOIN private.target_version_freshness AS f ON f.target_version_id = v.id
     WHERE f.review_by IS NOT NULL),
    'goals_review_overdue', (SELECT count(DISTINCT v.target_id) FROM taught AS v
      JOIN private.target_version_freshness AS f ON f.target_version_id = v.id
     WHERE f.review_by < (now() AT TIME ZONE 'UTC')::date),
    'lessons', (SELECT count(*) FROM lessons),
    'lessons_with_source', (SELECT count(*) FROM lessons AS l
      WHERE EXISTS (SELECT 1 FROM public.content_source_mappings AS m
                     WHERE m.entity_type = 'lesson' AND m.entity_id = l.lesson_id)),
    'objectives', (SELECT count(*) FROM objectives),
    'objectives_with_lesson', (SELECT count(*) FROM objectives AS o
      WHERE EXISTS (SELECT 1 FROM public.curriculum_node_lessons AS c
                     WHERE c.curriculum_node_id = o.id)),
    'objectives_with_checks', (SELECT count(*) FROM checks AS c WHERE c.n >= 6),
    'objectives_comparable', (SELECT count(*) FROM comparable),
    'checks_per_objective', 6);
$$;

-- 3. Before, after and later --------------------------------------------------------

-- One comparison. Counts follow the five-or-zero rule. The averages need 20
-- people. The range is the difference plus or minus 2.1 standard errors: a 95%
-- range, slightly wide on purpose.
CREATE FUNCTION analytics.learning_change_part(
  p_people bigint, p_objectives bigint, p_first numeric, p_second numeric,
  p_deviation numeric, p_higher bigint, p_same bigint, p_lower bigint
) RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT pg_catalog.jsonb_build_object(
    'compared', analytics.small_group_count(p_people, p_objectives),
    'averages', CASE WHEN p_people >= 20 THEN pg_catalog.jsonb_build_object(
      'first', round(p_first, 3), 'second', round(p_second, 3),
      'change', round(p_second - p_first, 3),
      'low', round(p_second - p_first - 2.1 * p_deviation / sqrt(p_people::numeric), 3),
      'high', round(p_second - p_first + 2.1 * p_deviation / sqrt(p_people::numeric), 3)) END,
    'directions', CASE
      WHEN p_higher BETWEEN 1 AND 4 OR p_same BETWEEN 1 AND 4 OR p_lower BETWEEN 1 AND 4
        THEN NULL
      ELSE pg_catalog.jsonb_build_object(
        'higher', p_higher, 'same', p_same, 'lower', p_lower) END);
$$;
REVOKE ALL ON FUNCTION analytics.learning_change_part(
  bigint, bigint, numeric, numeric, numeric, bigint, bigint, bigint)
  FROM PUBLIC, anon, authenticated;

-- People who opted in and finished an objective's lessons in the last 180 days.
CREATE FUNCTION analytics.learning_change(p_asof timestamptz)
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH checks AS MATERIALIZED (
    SELECT * FROM analytics.independent_checks()
  ), people AS (
    SELECT c.user_id FROM analytics.product_consents AS c WHERE c.consented
  ), lessons AS (
    SELECT DISTINCT n.curriculum_node_id AS objective_id, n.lesson_id
      FROM public.curriculum_node_lessons AS n
     WHERE n.curriculum_node_id IN (SELECT c.objective_id FROM checks AS c)
  ), done AS (
    -- When the person first marked the lesson complete, unless they took it back.
    SELECT e.user_id, e.content_id,
           min(e.occurred_at) FILTER (WHERE e.event_type = 'lesson_completed') AS at
      FROM private.learner_progress_events AS e
      JOIN people AS p ON p.user_id = e.user_id
     WHERE e.content_kind = 'legacy_lesson'
       AND e.event_type IN ('lesson_completed', 'lesson_uncompleted')
     GROUP BY e.user_id, e.content_id
    HAVING (array_agg(e.event_type ORDER BY e.occurred_at DESC, e.received_at DESC, e.id DESC))[1]
             = 'lesson_completed'
  ), finished AS (
    SELECT d.user_id, l.objective_id, max(d.at) AS at
      FROM lessons AS l
      JOIN done AS d ON d.content_id = l.lesson_id::text
     GROUP BY d.user_id, l.objective_id
    HAVING count(*) = (SELECT count(*) FROM lessons AS x WHERE x.objective_id = l.objective_id)
       AND max(d.at) >= p_asof - interval '180 days'
  ), questions AS (
    SELECT DISTINCT c.item_id, c.content_sha256 FROM checks AS c
  ), seen AS (
    SELECT r.user_id, q.content_sha256, r.item_id, r.score, r.responded_at AS at
      FROM private.item_response_log AS r
      JOIN questions AS q ON q.item_id = r.item_id
      JOIN people AS p ON p.user_id = r.user_id
    UNION ALL
    SELECT s.user_id, q.content_sha256, s.item_id, NULL, s.shown_at
      FROM private.item_answers_shown AS s
      JOIN questions AS q ON q.item_id = s.item_id
      JOIN people AS p ON p.user_id = s.user_id
  ), firsts AS (
    -- A new version of a goal copies its questions. Only the first time counts.
    SELECT DISTINCT ON (s.user_id, s.content_sha256) s.*
      FROM seen AS s
     ORDER BY s.user_id, s.content_sha256, s.at, s.score NULLS FIRST
  ), marks AS (
    SELECT a.user_id, c.objective_id, c.difficulty, c.cognitive_level, c.interaction_type,
           a.score, a.at < f.at AS before_lessons,
           a.at >= f.at AND a.at < f.at + interval '7 days' AS first_week,
           a.at >= f.at + interval '7 days' AND a.at < f.at + interval '60 days' AS later
      FROM firsts AS a
      JOIN checks AS c ON c.item_id = a.item_id AND c.cognitive_level IS NOT NULL
      JOIN finished AS f ON f.user_id = a.user_id AND f.objective_id = c.objective_id
     WHERE a.score IS NOT NULL
  ), matched AS (
    -- Questions are compared only with questions carrying the same three labels.
    SELECT m.user_id, m.objective_id,
           avg(m.score) FILTER (WHERE m.before_lessons) AS before_lessons,
           avg(m.score) FILTER (WHERE m.first_week) AS first_week,
           avg(m.score) FILTER (WHERE m.later) AS later
      FROM marks AS m
     GROUP BY m.user_id, m.objective_id, m.difficulty, m.cognitive_level, m.interaction_type
  ), objectives AS (
    SELECT 'after' AS kind, m.user_id, m.objective_id,
           avg(m.before_lessons) AS a, avg(m.first_week) AS b
      FROM matched AS m
     WHERE m.before_lessons IS NOT NULL AND m.first_week IS NOT NULL
     GROUP BY m.user_id, m.objective_id
    UNION ALL
    SELECT 'later', m.user_id, m.objective_id, avg(m.first_week), avg(m.later)
      FROM matched AS m
     WHERE m.first_week IS NOT NULL AND m.later IS NOT NULL
     GROUP BY m.user_id, m.objective_id
  ), persons AS (
    -- Each person counts once, however many objectives they studied.
    SELECT o.kind, o.user_id, count(*) AS objectives, avg(o.a) AS a, avg(o.b) AS b,
           round(avg(o.b) - avg(o.a), 6) AS change
      FROM objectives AS o
     GROUP BY o.kind, o.user_id
  ), totals AS (
    SELECT k.kind, count(p.user_id) AS people, coalesce(sum(p.objectives), 0)::bigint AS n,
           analytics.learning_change_part(
             count(p.user_id), coalesce(sum(p.objectives), 0)::bigint, avg(p.a), avg(p.b),
             stddev_samp(p.change), count(*) FILTER (WHERE p.change > 0),
             count(*) FILTER (WHERE p.change = 0), count(*) FILTER (WHERE p.change < 0)) AS part
      FROM (VALUES ('after'), ('later')) AS k(kind)
      LEFT JOIN persons AS p ON p.kind = k.kind
     GROUP BY k.kind
  ), coverage AS (
    SELECT count(DISTINCT f.user_id) AS people, count(*) AS n FROM finished AS f
  )
  SELECT pg_catalog.jsonb_build_object(
    'days', 180, 'first_week_days', 7, 'later_until_days', 60, 'min_people_average', 20,
    -- Withheld when the people left over could be worked out.
    'finished', CASE WHEN c.people - a.people BETWEEN 1 AND 4
                     THEN pg_catalog.jsonb_build_object('status', 'withheld')
                     ELSE analytics.small_group_count(c.people, c.n) END,
    'after', a.part, 'later', l.part)
    FROM coverage AS c
    JOIN totals AS a ON a.kind = 'after'
    JOIN totals AS l ON l.kind = 'later';
$$;
REVOKE ALL ON FUNCTION analytics.learning_change(timestamptz) FROM PUBLIC, anon, authenticated;

-- As in 20261205010000, with learning_change.
CREATE OR REPLACE FUNCTION public.get_product_analytics_learning(p_days integer DEFAULT 7)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_asof timestamptz := now();
  v_since timestamptz;
  v_first_day date;
  v_people bigint;
  v_status text;
  v_out jsonb;
  v_goals jsonb;
  v_goal_types jsonb;
BEGIN
  IF v_user IS NULL OR NOT coalesce((SELECT public.is_admin()), false)
     OR NOT EXISTS (
       SELECT 1 FROM auth.users u WHERE u.id = v_user AND u.is_anonymous IS FALSE
     ) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  IF p_days IS NULL OR p_days NOT IN (1, 7, 30) THEN
    RAISE EXCEPTION 'Unsupported analytics window' USING ERRCODE = '22023';
  END IF;
  v_since := v_asof - make_interval(days => p_days);
  -- Study progress is stored per UTC day: today and the days before it.
  v_first_day := (v_asof AT TIME ZONE 'UTC')::date - (p_days - 1);
  SELECT count(*) INTO v_people
    FROM analytics.product_consents AS c WHERE c.consented;
  v_status := CASE WHEN v_people = 0 THEN 'not_measured'
                   WHEN v_people < 5 THEN 'small_cohort_suppressed'
                   ELSE 'measured' END;

  v_out := pg_catalog.jsonb_build_object(
    'status', v_status, 'window_days', p_days, 'as_of', v_asof,
    'window_start', v_since, 'first_day', v_first_day,
    'coverage', 'opted_in_accounts_only', 'min_people', 5,
    'content', analytics.content_coverage(),
    'not_measured', pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('measure', 'Whether LearningApp caused a change',
        'reason', 'People choose what to study and when to take checks. Only a planned comparison could show a cause.'),
      pg_catalog.jsonb_build_object('measure', 'Timed exams before and after',
        'reason', 'Each person can take a goal''s timed exam once, so there is no second result to compare.'),
      pg_catalog.jsonb_build_object('measure', 'Verified goal completion',
        'reason', 'No outside result, such as a passed exam, is recorded.'),
      pg_catalog.jsonb_build_object('measure', 'Readiness across people',
        'reason', 'Readiness is worked out for one person at a time and is not added up.')));
  IF v_status <> 'measured' THEN
    RETURN v_out;
  END IF;

  WITH g AS (
    SELECT x.user_id, x.root_type
      FROM public.learning_contexts AS x
      JOIN analytics.product_consents AS c ON c.user_id = x.user_id AND c.consented
     WHERE x.created_at >= v_since
  ), parts AS (
    SELECT t.kind, t.ord, count(DISTINCT g.user_id) AS people, count(g.user_id) AS n
      FROM pg_catalog.unnest(ARRAY['target', 'path', 'course', 'module',
             'lesson', 'concept', 'studySet']) WITH ORDINALITY AS t(kind, ord)
      LEFT JOIN g ON g.root_type = t.kind
     GROUP BY t.kind, t.ord
  )
  SELECT (SELECT analytics.small_group_count(count(DISTINCT g.user_id), count(*)) FROM g),
         (SELECT CASE WHEN bool_or(p.people BETWEEN 1 AND 4) THEN NULL
            ELSE pg_catalog.jsonb_agg(
              analytics.small_group_count(p.people, p.n)
                || pg_catalog.jsonb_build_object('key', p.kind) ORDER BY p.ord) END
            FROM parts AS p)
    INTO v_goals, v_goal_types;

  RETURN v_out || pg_catalog.jsonb_build_object(
    'opted_in_people', v_people,
    'goals_created', pg_catalog.jsonb_build_object(
      'total', v_goals, 'parts', v_goal_types),
    'learning_change', analytics.learning_change(v_asof),
    -- Scored by the server. The log keeps each person's first answer to each
    -- question, so this counts questions, not attempts.
    'scored_questions', (
      SELECT analytics.small_group_count(count(DISTINCT r.user_id), count(*))
        FROM private.item_response_log AS r
        JOIN analytics.product_consents AS c ON c.user_id = r.user_id AND c.consented
       WHERE r.responded_at >= v_since),
    'timed_exams_finished', (
      SELECT analytics.small_group_count(count(DISTINCT a.user_id), count(*))
        FROM public.clep_simulation_attempts AS a
        JOIN analytics.product_consents AS c ON c.user_id = a.user_id AND c.consented
       WHERE a.submitted_at >= v_since),
    -- The person's own mark. It is not evidence that they learned it.
    'lessons_marked_complete', (
      SELECT analytics.small_group_count(
               count(DISTINCT p.user_id), count(DISTINCT (p.user_id, p.content_id)))
        FROM public.learner_activity_progress AS p
        JOIN analytics.product_consents AS c ON c.user_id = p.user_id AND c.consented
       WHERE p.reporting_date_utc >= v_first_day AND p.completed),
    -- Activity only.
    'study_minutes', (
      SELECT analytics.small_group_count(
               count(DISTINCT p.user_id),
               coalesce(round(sum(p.active_seconds) / 60.0), 0)::bigint)
        FROM public.learner_activity_progress AS p
        JOIN analytics.product_consents AS c ON c.user_id = p.user_id AND c.consented
       WHERE p.reporting_date_utc >= v_first_day AND p.active_seconds > 0));
END;
$$;

-- 4. The notice ----------------------------------------------------------------------

UPDATE analytics.product_release_gate
   SET approved_policy_version = 'basic-2026-12-04',
       policy_approved_at = now(),
       reviewed_by = 'owner (notice wording approved in chat, OWNERDATE)',
       changed_at = now()
 WHERE id = 1
   AND approved_policy_version IS DISTINCT FROM 'basic-2026-12-04';
