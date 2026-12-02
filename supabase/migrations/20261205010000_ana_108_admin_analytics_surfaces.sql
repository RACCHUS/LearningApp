-- ANA-108: the three admin analytics reports beside the Overview.
--
--   get_product_analytics_usage       Usage & Discovery
--   get_product_analytics_learning    Learning & Content
--   get_product_analytics_operations  Operations & Data Quality
--
-- Nothing new is collected. The reports count what the server already holds:
-- product events, study progress, scored answers and goals of people who opted
-- in, and figures about our own content and pipeline that are not about people.
-- Definitions: docs/analytics/ANA_108_ADMIN_SURFACES.md.
--
-- Rules every figure follows:
--   * An administrator only, checked on every call. Guests are refused even if
--     they hold the role.
--   * A count of what people did is shown when it is zero or rests on at least
--     five people. Otherwise it is withheld.
--   * When a total is shown with its parts, the parts are shown all together or
--     not at all, so a withheld part cannot be worked out by subtraction.
--   * Nothing recorded is "not_measured", never zero.
--   * No report returns a user, a session, a lesson, a link or a score.
--
-- get_product_analytics_overview is replaced for the second rule: it used to
-- show each total once five people were active, even if only one of them had
-- done the thing counted.

CREATE FUNCTION analytics.small_group_count(p_people bigint, p_count bigint)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT CASE
    WHEN p_people IS NULL OR p_count IS NULL THEN
      pg_catalog.jsonb_build_object('status', 'not_measured')
    WHEN p_people BETWEEN 1 AND 4 THEN
      pg_catalog.jsonb_build_object('status', 'withheld')
    ELSE pg_catalog.jsonb_build_object(
      'status', 'measured', 'people', p_people, 'count', p_count)
  END;
$$;
REVOKE ALL ON FUNCTION analytics.small_group_count(bigint, bigint)
  FROM PUBLIC, anon, authenticated;

-- One event type since p_since: its total, and the total split by one property.
CREATE FUNCTION analytics.product_event_breakdown(
  p_event text, p_key text, p_values text[], p_since timestamptz)
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH ev AS (
    SELECT e.user_id, e.properties->>p_key AS value
      FROM analytics.product_events AS e
     WHERE e.received_at >= p_since
       AND e.event_name = p_event
       AND e.properties->>p_key = ANY (p_values)
  ), parts AS (
    SELECT v.value, v.ord, count(DISTINCT ev.user_id) AS people,
           count(ev.user_id) AS n
      FROM pg_catalog.unnest(p_values) WITH ORDINALITY AS v(value, ord)
      LEFT JOIN ev ON ev.value = v.value
     GROUP BY v.value, v.ord
  )
  SELECT pg_catalog.jsonb_build_object(
    'total', (SELECT analytics.small_group_count(
                       count(DISTINCT ev.user_id), count(*)) FROM ev),
    'parts', (SELECT CASE WHEN bool_or(p.people BETWEEN 1 AND 4) THEN NULL
                ELSE pg_catalog.jsonb_agg(
                  analytics.small_group_count(p.people, p.n)
                    || pg_catalog.jsonb_build_object('key', p.value)
                  ORDER BY p.ord) END
                FROM parts AS p));
$$;
REVOKE ALL ON FUNCTION analytics.product_event_breakdown(text, text, text[], timestamptz)
  FROM PUBLIC, anon, authenticated;

-- Overview: the same answer, with each total held to the five-person rule.
CREATE OR REPLACE FUNCTION public.get_product_analytics_overview(p_days integer DEFAULT 7)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_active integer;
  v_events integer;
  v_sessions jsonb;
  v_resource_opens jsonb;
  v_external_clicks jsonb;
  v_window timestamptz;
  v_asof timestamptz := now();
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
  v_window := v_asof - make_interval(days => p_days);
  SELECT count(DISTINCT e.user_id)::integer, count(*)::integer,
         analytics.small_group_count(
           count(DISTINCT e.user_id) FILTER (WHERE e.event_name = 'app_session_started'),
           count(*) FILTER (WHERE e.event_name = 'app_session_started')),
         analytics.small_group_count(
           count(DISTINCT e.user_id) FILTER (WHERE e.event_name = 'resource_opened'),
           count(*) FILTER (WHERE e.event_name = 'resource_opened')),
         analytics.small_group_count(
           count(DISTINCT e.user_id) FILTER (WHERE e.event_name = 'external_resource_clicked'),
           count(*) FILTER (WHERE e.event_name = 'external_resource_clicked'))
    INTO v_active, v_events, v_sessions, v_resource_opens, v_external_clicks
    FROM analytics.product_events AS e
   WHERE e.received_at >= v_window;
  RETURN pg_catalog.jsonb_build_object(
    'status', CASE WHEN v_events = 0 THEN 'not_measured'
                   WHEN v_active < 5 THEN 'small_cohort_suppressed'
                   ELSE 'measured' END,
    'window_days', p_days, 'as_of', v_asof, 'window_start', v_window,
    'coverage', 'opted_in_eligible_accounts_only',
    'unique_active_users', CASE WHEN v_active >= 5 THEN v_active END,
    'event_count', CASE WHEN v_active >= 5 THEN v_events END,
    'session_starts', CASE WHEN v_active >= 5 THEN v_sessions->'count' END,
    'resource_opens', CASE WHEN v_active >= 5 THEN v_resource_opens->'count' END,
    'external_clicks', CASE WHEN v_active >= 5 THEN v_external_clicks->'count' END);
END;
$$;

-- Usage & Discovery: where people go, what searching and opening lead to.
CREATE FUNCTION public.get_product_analytics_usage(p_days integer DEFAULT 7)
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
  v_people bigint;
  v_events bigint;
  v_status text;
  v_searches jsonb;
  v_no_result numeric;
  v_out jsonb;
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
  SELECT count(DISTINCT e.user_id), count(*) INTO v_people, v_events
    FROM analytics.product_events AS e WHERE e.received_at >= v_since;
  v_status := CASE WHEN v_events = 0 THEN 'not_measured'
                   WHEN v_people < 5 THEN 'small_cohort_suppressed'
                   ELSE 'measured' END;

  v_out := pg_catalog.jsonb_build_object(
    'status', v_status, 'window_days', p_days, 'as_of', v_asof,
    'window_start', v_since, 'coverage', 'opted_in_eligible_accounts_only',
    'min_people', 5, 'min_people_for_share', 20,
    'not_measured', pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('measure', 'Activation and retention',
        'reason', 'They need a group of people who opted in when they signed up, followed for at least 30 days. There is none yet.'),
      pg_catalog.jsonb_build_object('measure', 'How often a link shown is opened',
        'reason', 'The app does not record that a link was shown, only that it was opened.'),
      pg_catalog.jsonb_build_object('measure', 'What happens on the other site',
        'reason', 'LearningApp cannot see other sites and does not try to.')));
  IF v_status <> 'measured' THEN
    RETURN v_out;
  END IF;

  v_searches := analytics.product_event_breakdown(
    'resource_search_submitted', 'result_band',
    ARRAY['none', 'few', 'many'], v_since);
  -- A share needs the whole breakdown and at least 20 people who searched.
  IF (v_searches->'total'->>'people')::bigint >= 20
     AND jsonb_typeof(v_searches->'parts') = 'array' THEN
    v_no_result := round(
      (v_searches->'parts'->0->>'count')::numeric
        / (v_searches->'total'->>'count')::numeric, 3);
  END IF;

  RETURN v_out || pg_catalog.jsonb_build_object(
    'active_people', v_people,
    'destinations', analytics.product_event_breakdown(
      'surface_viewed', 'surface', ARRAY['learn', 'library', 'progress'], v_since),
    'searches', v_searches,
    'no_result_share', v_no_result,
    'lessons_opened', analytics.product_event_breakdown(
      'lesson_engaged', 'mode', ARRAY['open'], v_since)->'total',
    'gap_lessons_opened', analytics.product_event_breakdown(
      'resource_opened', 'source_tier', ARRAY['companion_gap'], v_since)->'total',
    'official_links', analytics.product_event_breakdown(
      'external_resource_clicked', 'provider_category',
      ARRAY['issuer', 'regulator', 'preparation', 'exam_reference'], v_since));
END;
$$;
REVOKE ALL ON FUNCTION public.get_product_analytics_usage(integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_product_analytics_usage(integer)
  TO authenticated, service_role;

-- What learners can be offered today, from public published goals. A goal with
-- no objectives has no curriculum, so it is counted apart. The two bars are the
-- coverage matrix's: an objective has a lesson, and has at least six independent
-- checks. The rule for an independent check is the one in get_coverage_matrix:
-- approved, unchanged since its review, and not reported as unreliable.
CREATE FUNCTION analytics.content_coverage()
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
  ), held AS (
    SELECT mr.target_version_id, ai.id, ai.lesson_id
      FROM public.assessment_item_reference_validity AS r
      JOIN public.exam_reference_manifest_revisions AS mr
        ON mr.id = r.manifest_revision_id
      JOIN versions AS v ON v.id = mr.target_version_id
      JOIN public.assessment_items AS ai ON ai.id = r.assessment_item_id
     WHERE mr.publication_status = 'published'
       AND r.usage_role = 'held_out_transfer'
       AND r.publication_status = 'published'
       AND r.review_status = 'approved'
       AND r.rights_review_status = 'approved'
       AND NOT private.held_out_item_unreliable(ai.id)
    UNION
    SELECT r.target_version_id, ai.id, ai.lesson_id
      FROM private.held_out_item_reviews AS r
      JOIN versions AS v ON v.id = r.target_version_id
      JOIN public.assessment_items AS ai ON ai.id = r.assessment_item_id
     WHERE r.review_status = 'approved'
       AND r.item_content_sha256 = public.exam_reference_item_fingerprint(ai.id)
       AND NOT private.held_out_item_unreliable(ai.id)
  ), checks AS (
    SELECT x.objective_id, count(DISTINCT x.item_id) AS n
      FROM (
        SELECT o.id AS objective_id, h.id AS item_id
          FROM held AS h
          JOIN public.assessment_item_concepts AS aic ON aic.assessment_item_id = h.id
          JOIN public.curriculum_node_concepts AS cnc ON cnc.concept_id = aic.concept_id
          JOIN objectives AS o ON o.id = cnc.curriculum_node_id
           AND o.target_version_id = h.target_version_id
        UNION
        SELECT o.id, h.id
          FROM held AS h
          JOIN public.curriculum_node_lessons AS cnl ON cnl.lesson_id = h.lesson_id
          JOIN objectives AS o ON o.id = cnl.curriculum_node_id
           AND o.target_version_id = h.target_version_id
      ) AS x
     GROUP BY x.objective_id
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
    'checks_per_objective', 6);
$$;
REVOKE ALL ON FUNCTION analytics.content_coverage() FROM PUBLIC, anon, authenticated;

-- Learning & Content: scored answers, what people marked themselves, and plain
-- activity, kept apart. Then our own content, which is not about people.
CREATE FUNCTION public.get_product_analytics_learning(p_days integer DEFAULT 7)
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
      pg_catalog.jsonb_build_object('measure', 'How much people learned',
        'reason', 'It needs matched checks before and after studying, scored the same way. Those are not paired yet.'),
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
    -- Scored by the server. The log keeps each person's latest answer to each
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
REVOKE ALL ON FUNCTION public.get_product_analytics_learning(integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_product_analytics_learning(integer)
  TO authenticated, service_role;

-- Operations & Data Quality: can the other three reports be trusted?
CREATE FUNCTION public.get_product_analytics_operations(p_days integer DEFAULT 7)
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
  v_people bigint;
  v_events bigint;
  v_late bigint;
  v_ahead bigint;
  v_last timestamptz;
  v_status text;
  v_pipeline jsonb;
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
  SELECT count(DISTINCT e.user_id), count(*),
         count(*) FILTER (WHERE e.received_at > e.occurred_at_client + interval '1 hour'),
         count(*) FILTER (WHERE e.occurred_at_client > e.received_at),
         max(e.received_at)
    INTO v_people, v_events, v_late, v_ahead, v_last
    FROM analytics.product_events AS e WHERE e.received_at >= v_since;
  v_status := CASE WHEN v_events = 0 THEN 'not_measured'
                   WHEN v_people < 5 THEN 'small_cohort_suppressed'
                   ELSE 'measured' END;
  v_pipeline := pg_catalog.jsonb_build_object('status', v_status);
  IF v_status = 'measured' THEN
    v_pipeline := v_pipeline || pg_catalog.jsonb_build_object(
      'events_accepted', v_events, 'late_events', v_late,
      'clock_ahead_events', v_ahead, 'last_received_at', v_last,
      'failures_by_feature', analytics.product_event_breakdown(
        'feature_error_observed', 'feature',
        ARRAY['library_search', 'library_catalog', 'goal', 'lesson', 'progress'], v_since),
      'failures_by_cause', analytics.product_event_breakdown(
        'feature_error_observed', 'error_category',
        ARRAY['offline', 'timeout', 'denied', 'not_found', 'server', 'unknown'], v_since));
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'window_days', p_days, 'as_of', v_asof, 'window_start', v_since,
    'accounts', (
      SELECT pg_catalog.jsonb_build_object(
        'guests', count(*) FILTER (WHERE u.is_anonymous),
        'registered', count(*) FILTER (WHERE u.is_anonymous IS FALSE),
        'eligible', count(*) FILTER (WHERE u.is_anonymous IS FALSE
          AND u.raw_app_meta_data->>'product_analytics_eligible' = 'true'),
        'opted_in', (
          SELECT analytics.small_group_count(count(*), count(*))
            FROM analytics.product_consents AS c WHERE c.consented))
        FROM auth.users AS u),
    'collection', (
      SELECT pg_catalog.jsonb_build_object(
        'switch_on', private.site_feature_enabled('analytics.product_events'),
        'notice_approved', g.approved_policy_version IS NOT NULL AND g.collection_enabled,
        'notice_version', g.approved_policy_version,
        'notice_approved_at', g.policy_approved_at)
        FROM analytics.product_release_gate AS g WHERE g.id = 1),
    'pipeline', v_pipeline,
    'daily_totals', (
      SELECT pg_catalog.jsonb_build_object(
        'days_stored', count(*), 'latest_day', max(r.day),
        'last_refreshed_at', max(r.computed_at))
        FROM analytics.product_daily_rollup AS r),
    'retention', pg_catalog.jsonb_build_object(
      'keep_days', 90,
      'overdue', EXISTS (SELECT 1 FROM analytics.product_events AS e
                          WHERE e.received_at < v_asof - interval '90 days')),
    'managed_ai', pg_catalog.jsonb_build_object(
      'switch_on', private.site_feature_enabled('ai.managed'),
      'requests', (
        SELECT coalesce(sum(d.requests), 0) FROM private.ai_managed_daily AS d
         WHERE d.usage_day >= (v_asof AT TIME ZONE 'UTC')::date - (p_days - 1)),
      'daily_limit', (SELECT s.shared_daily_limit FROM private.ai_managed_settings AS s
                       WHERE s.id),
      'paused_until', (SELECT s.paused_until FROM private.ai_managed_settings AS s
                        WHERE s.id AND s.paused_until > v_asof)),
    'not_measured', pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('measure', 'Refused and repeated events',
        'reason', 'The server refuses a bad event and ignores a repeat without keeping a record of either.'),
      pg_catalog.jsonb_build_object('measure', 'Events lost on a device',
        'reason', 'A device that never sends them cannot be counted.'),
      pg_catalog.jsonb_build_object('measure', 'Estimated AI and hosting cost',
        'reason', 'Only bills an administrator typed in are kept, under Support and costs.'),
      pg_catalog.jsonb_build_object('measure', 'Speed for real visitors',
        'reason', 'Speed is measured by hand against a baseline, not from visitors.')));
END;
$$;
REVOKE ALL ON FUNCTION public.get_product_analytics_operations(integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_product_analytics_operations(integer)
  TO authenticated, service_role;
