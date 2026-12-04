-- ANA-403: check the analytics every day, and say so when something is wrong.
--
-- Plan: LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md, ANA-403. What each check
-- means and what to do: docs/analytics/ANA_403_DAILY_CHECKS.md.
--
--   analytics.run_daily_checks()           refreshes the daily totals, then
--                                          stores how many problems each check
--                                          found; 05:40 UTC, after the clean-up
--   public.get_analytics_check_status()    for the GitHub job that fails, and so
--                                          emails the owner; service_role only
--
-- The job can only report what ran, so both readers treat a missing run as a
-- problem. Nothing here names a person, and nothing is repaired: a difference
-- needs someone to find out why.

CREATE TABLE analytics.daily_checks (
  day date NOT NULL,
  check_key text NOT NULL CHECK (check_key IN (
    'clean_up_ran', 'nothing_too_old', 'only_opted_in', 'totals_match',
    'totals_possible', 'study_time_matches', 'events_arriving', 'room_left')),
  problems bigint NOT NULL CHECK (problems >= 0),
  checked_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (day, check_key)
);
ALTER TABLE analytics.daily_checks ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON analytics.daily_checks FROM PUBLIC, anon, authenticated, service_role;

-- Study time and completion that differ from the records they are made of, in
-- rows changed since p_since. The rules are those of
-- private.record_learner_progress_core(), worked out a second time on purpose.
-- A row carried over from an earlier version of the lesson
-- (private.carry_lessons_from_version) is not made of records of its own, so
-- there is nothing to compare it with.
CREATE FUNCTION analytics.study_time_differences(p_since timestamptz)
RETURNS bigint
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH changed AS (
    SELECT p.user_id, p.content_kind, p.content_id, p.version_key,
           p.reporting_date_utc AS day, p.completed, p.active_seconds,
           (p.reporting_date_utc::timestamp AT TIME ZONE 'UTC') AS day_start,
           ((p.reporting_date_utc + 1)::timestamp AT TIME ZONE 'UTC') AS day_end,
           (SELECT max(m.reset_at)
              FROM private.learner_progress_reset_marks AS m
              JOIN private.progress_resets AS r ON r.id = m.reset_id
             WHERE m.user_id = p.user_id AND r.reverted_at IS NULL
               AND (m.content_id IS NULL OR m.content_id = p.content_id)) AS floor
      FROM public.learner_activity_progress AS p
     WHERE p.updated_at >= p_since
       AND EXISTS (SELECT 1 FROM private.learner_progress_events AS e
                    WHERE e.user_id = p.user_id AND e.content_kind = p.content_kind
                      AND e.content_id = p.content_id AND e.version_key = p.version_key)
       AND NOT EXISTS (
             SELECT 1 FROM private.lesson_lineage AS g
               JOIN public.learner_activity_progress AS o
                 ON o.content_id = g.old_lesson_id::text
              WHERE g.new_lesson_id::text = p.content_id AND o.user_id = p.user_id
                AND o.content_kind = p.content_kind AND o.version_key = p.version_key
                AND o.reporting_date_utc = p.reporting_date_utc)
  )
  SELECT count(*)
    FROM changed AS c
    LEFT JOIN LATERAL (
      SELECT e.event_type = 'lesson_completed' AS completed
        FROM private.learner_progress_events AS e
       WHERE e.user_id = c.user_id AND e.content_kind = c.content_kind
         AND e.content_id = c.content_id AND e.version_key = c.version_key
         AND e.event_type IN ('lesson_completed', 'lesson_uncompleted')
         AND e.occurred_at < c.day_end
         AND (c.floor IS NULL OR e.occurred_at >= c.floor)
       ORDER BY e.occurred_at DESC, e.received_at DESC, e.id DESC
       LIMIT 1) AS done ON true
    LEFT JOIN LATERAL (
      SELECT sum(extract(epoch FROM upper(s.span) - lower(s.span)))::integer AS seconds
        FROM (SELECT pg_catalog.unnest(pg_catalog.range_agg(pg_catalog.tstzrange(
                       greatest(e.interval_start, c.day_start),
                       least(e.interval_end, c.day_end), '[)'))) AS span
                FROM private.learner_progress_events AS e
               WHERE e.user_id = c.user_id AND e.content_kind = c.content_kind
                 AND e.content_id = c.content_id AND e.version_key = c.version_key
                 AND e.event_type = 'active_study_interval'
                 AND e.interval_start < c.day_end AND e.interval_end > c.day_start
                 AND (c.floor IS NULL OR e.occurred_at >= c.floor)) AS s) AS studied ON true
   WHERE c.completed IS DISTINCT FROM coalesce(done.completed, false)
      OR c.active_seconds IS DISTINCT FROM studied.seconds;
$$;
REVOKE ALL ON FUNCTION analytics.study_time_differences(timestamptz)
  FROM PUBLIC, anon, authenticated, service_role;

-- Everyone with something kept under the analytics opt-in. Add a table here when
-- it keeps more.
CREATE FUNCTION analytics.people_with_records()
RETURNS SETOF uuid
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT e.user_id FROM analytics.product_events AS e
   UNION SELECT r.user_id FROM private.item_response_log AS r;
$$;
REVOKE ALL ON FUNCTION analytics.people_with_records()
  FROM PUBLIC, anon, authenticated, service_role;

-- p_size_limit: 80% of the 500 MB of the free plan. Past 500 MB the whole
-- database turns read-only, and nobody's progress can be saved.
CREATE FUNCTION analytics.run_daily_checks(p_size_limit bigint DEFAULT 400000000)
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_today date := (now() AT TIME ZONE 'UTC')::date;
  v_gate analytics.product_release_gate;
BEGIN
  SELECT * INTO STRICT v_gate FROM analytics.product_release_gate WHERE id = 1;
  -- Events may arrive for seven days, so the last eight days can still change.
  PERFORM analytics.refresh_product_daily_rollup(v_today - 8, v_today);

  INSERT INTO analytics.daily_checks AS d (day, check_key, problems)
  SELECT v_today, c.key, c.problems
    FROM (
      -- The clean-up runs at 05:20, so the last one is at most a day old.
      SELECT 'clean_up_ran' AS key, (NOT EXISTS (
               SELECT 1 FROM analytics.retention_state AS s
                WHERE s.last_run_at >= now() - interval '26 hours'))::int::bigint AS problems
      UNION ALL
      -- A day of grace for what turned 90 days old since the clean-up.
      SELECT 'nothing_too_old',
             (SELECT count(*) FROM analytics.product_events AS e
               WHERE e.received_at < now() - interval '91 days')
           + (SELECT count(*) FROM analytics.prompt_quality_events AS e
               WHERE e.received_at < now() - interval '91 days')
           + (SELECT count(*) FROM analytics.daily_checks AS o WHERE o.day < v_today - 91)
      UNION ALL
      -- Only permanent, eligible accounts that agreed to the notice of today.
      SELECT 'only_opted_in', (
        SELECT count(*)
          FROM analytics.people_with_records() AS p(user_id)
          JOIN auth.users AS u ON u.id = p.user_id
          LEFT JOIN analytics.product_consents AS c ON c.user_id = p.user_id
         WHERE c.consented IS DISTINCT FROM true
            OR c.policy_version IS DISTINCT FROM v_gate.approved_policy_version
            OR u.is_anonymous IS DISTINCT FROM false
            OR u.raw_app_meta_data->>'product_analytics_eligible' IS DISTINCT FROM 'true')
      UNION ALL
      -- A stored day may be higher than the events left (someone withdrew), but
      -- never lower or absent.
      SELECT 'totals_match', (
        SELECT count(*)
          FROM (SELECT (e.occurred_at_client AT TIME ZONE 'UTC')::date AS day, count(*) AS n
                  FROM analytics.product_events AS e GROUP BY 1) AS raw
          LEFT JOIN analytics.product_daily_rollup AS r ON r.day = raw.day
         WHERE r.events IS NULL OR r.events < raw.n)
      UNION ALL
      SELECT 'totals_possible', (
        SELECT count(*) FROM analytics.product_daily_rollup AS r
         WHERE r.active_users > r.events OR r.sessions > r.events
            OR r.late_events > r.events OR r.clock_ahead_events > r.events
            OR r.events <> (SELECT coalesce(sum(x.value::bigint), 0)
                              FROM pg_catalog.jsonb_each_text(r.event_counts) AS x)
            OR r.active_study_seconds > r.learners_studying::bigint * 86400
            OR (r.learners_studying = 0 AND r.lesson_days_completed > 0)
            OR r.day > v_today + 1)
      UNION ALL
      SELECT 'study_time_matches', analytics.study_time_differences(now() - interval '2 days')
      UNION ALL
      -- Five people agreed at least three days ago, and nothing arrives.
      SELECT 'events_arriving', (
          v_gate.collection_enabled
          AND private.site_feature_enabled('analytics.product_events')
          AND (SELECT count(*) FROM analytics.product_consents AS c
                WHERE c.consented AND c.changed_at < now() - interval '3 days') >= 5
          AND NOT EXISTS (SELECT 1 FROM analytics.product_events AS e
                           WHERE e.received_at >= now() - interval '3 days'))::int::bigint
      UNION ALL
      SELECT 'room_left', (pg_catalog.pg_database_size(pg_catalog.current_database())
                           > p_size_limit)::int::bigint
    ) AS c
  ON CONFLICT (day, check_key) DO UPDATE
    SET problems = excluded.problems, checked_at = excluded.checked_at;

  DELETE FROM analytics.daily_checks WHERE day < v_today - 90;
END;
$$;
REVOKE ALL ON FUNCTION analytics.run_daily_checks(bigint)
  FROM PUBLIC, anon, authenticated, service_role;

-- The last run: when, and which checks found something. A run older than 26
-- hours, or none, is a problem in itself.
CREATE FUNCTION analytics.latest_checks(p_asof timestamptz)
RETURNS jsonb
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  WITH last AS (
    SELECT d.* FROM analytics.daily_checks AS d
     WHERE d.day = (SELECT max(x.day) FROM analytics.daily_checks AS x)
  )
  SELECT pg_catalog.jsonb_build_object(
    'status', CASE WHEN count(*) = 0
                     OR max(l.checked_at) < p_asof - interval '26 hours' THEN 'not_running'
                   WHEN bool_or(l.problems > 0) THEN 'problem' ELSE 'ok' END,
    'last_run_at', max(l.checked_at),
    'checks', coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'key', l.check_key, 'ok', l.problems = 0) ORDER BY l.check_key), '[]'))
    FROM last AS l;
$$;
REVOKE ALL ON FUNCTION analytics.latest_checks(timestamptz)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.get_analytics_check_status()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$ SELECT analytics.latest_checks(now()) $$;
REVOKE ALL ON FUNCTION public.get_analytics_check_status()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_analytics_check_status() TO service_role;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.schedule('check-analytics', '40 5 * * *',
                          'SELECT analytics.run_daily_checks()');
    -- Not a day with a missing run between the release and tomorrow morning.
    PERFORM analytics.run_daily_checks();
  ELSE
    RAISE NOTICE 'pg_cron is not enabled: the daily analytics checks are not scheduled';
  END IF;
END;
$$;

-- Same report (20261209010000), with the daily checks.
CREATE OR REPLACE FUNCTION public.get_product_analytics_operations(p_days integer DEFAULT 7)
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
                          WHERE e.received_at < v_asof - interval '90 days')
              OR EXISTS (SELECT 1 FROM analytics.prompt_quality_events AS e
                          WHERE e.received_at < v_asof - interval '90 days'),
      'last_run_at', (SELECT s.last_run_at FROM analytics.retention_state AS s)),
    'daily_checks', analytics.latest_checks(v_asof),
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
