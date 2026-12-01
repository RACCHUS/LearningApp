-- ANA-107: UTC daily read model for consented product analytics.
--
-- analytics.product_daily_rollup holds one row of aggregates per UTC day
-- (no user ids). Product events are attributed to the UTC day of
-- occurred_at_client (server-bounded to 7 days back / 5 minutes ahead), so a
-- refresh always recomputes the last 8 days: late offline batches correct
-- their day. A day is final once it is older than that window.
--
-- Learning outcomes are referenced, not copied: they are aggregated from the
-- canonical learner_activity_progress projection (ANA-001B, reset-aware per
-- ANA-011) for learners who opted in to product analytics, the same cohort
-- rule as get_learner_signal_report.
--
-- Scheduling: pg_cron stays uninstalled (plan ANA-010 decision pending). The
-- admin read RPC refreshes stale days on read (controlled refresh), and the
-- 90-day raw purge rolls up a day before deleting its events, so history
-- outlives raw retention. Small cohorts (< 5 active users) are withheld on
-- read, never stored per user.

CREATE TABLE IF NOT EXISTS analytics.product_daily_rollup (
  day date PRIMARY KEY,
  active_users integer NOT NULL,
  sessions integer NOT NULL,
  events integer NOT NULL,
  event_counts jsonb NOT NULL,
  surface_views jsonb NOT NULL,
  late_events integer NOT NULL,
  clock_ahead_events integer NOT NULL,
  learners_studying integer NOT NULL,
  lesson_days_completed integer NOT NULL,
  active_study_seconds bigint NOT NULL,
  raw_complete boolean NOT NULL,
  computed_at timestamptz NOT NULL DEFAULT now(),
  CHECK (jsonb_typeof(event_counts) = 'object'),
  CHECK (jsonb_typeof(surface_views) = 'object')
);
ALTER TABLE analytics.product_daily_rollup ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON analytics.product_daily_rollup FROM PUBLIC, anon, authenticated;
GRANT ALL ON analytics.product_daily_rollup TO service_role;

COMMENT ON COLUMN analytics.product_daily_rollup.late_events IS
  'Events received more than 1 hour after they occurred (offline queue).';
COMMENT ON COLUMN analytics.product_daily_rollup.clock_ahead_events IS
  'Events whose client clock was ahead of the server at receipt.';
COMMENT ON COLUMN analytics.product_daily_rollup.lesson_days_completed IS
  'Consented learners'' lesson-days that ended with the lesson complete.';
COMMENT ON COLUMN analytics.product_daily_rollup.raw_complete IS
  'False when the day had passed raw-event retention when last computed.';

-- Recompute [p_from, p_to] (inclusive, UTC days). Days whose raw events are
-- past retention keep their stored product counts (learning counts are
-- always recomputed from the canonical projection). p_force_raw is used by
-- the purge, which runs this before deleting anything, so every raw row of
-- those days is still present.
CREATE OR REPLACE FUNCTION analytics.refresh_product_daily_rollup(
  p_from date, p_to date, p_force_raw boolean DEFAULT false)
RETURNS integer
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_day date;
  v_written integer := 0;
  v_raw_floor date := ((now() - interval '90 days') AT TIME ZONE 'UTC')::date + 1;
BEGIN
  IF p_from IS NULL OR p_to IS NULL OR p_to < p_from
     OR p_to - p_from > 400 THEN
    RAISE EXCEPTION 'Invalid rollup range' USING ERRCODE = '22023';
  END IF;

  FOR v_day IN
    SELECT d::date FROM pg_catalog.generate_series(
      p_from::timestamp, p_to::timestamp, interval '1 day') AS d
  LOOP
    IF NOT p_force_raw AND v_day < v_raw_floor AND EXISTS (
        SELECT 1 FROM analytics.product_daily_rollup r WHERE r.day = v_day) THEN
      UPDATE analytics.product_daily_rollup AS r
         SET learners_studying = l.learners, lesson_days_completed = l.completed,
             active_study_seconds = l.seconds, computed_at = now()
        FROM (
          SELECT count(DISTINCT p.user_id)::integer AS learners,
                 (count(*) FILTER (WHERE p.completed))::integer AS completed,
                 coalesce(sum(p.active_seconds), 0)::bigint AS seconds
            FROM public.learner_activity_progress AS p
            JOIN analytics.product_consents AS c
              ON c.user_id = p.user_id AND c.consented
           WHERE p.reporting_date_utc = v_day) AS l
       WHERE r.day = v_day;
    ELSE
      INSERT INTO analytics.product_daily_rollup AS r (
        day, active_users, sessions, events, event_counts, surface_views,
        late_events, clock_ahead_events, learners_studying,
        lesson_days_completed, active_study_seconds, raw_complete, computed_at)
      SELECT v_day,
             coalesce(e.active_users, 0), coalesce(e.sessions, 0),
             coalesce(e.events, 0),
             coalesce(n.counts, '{}'::jsonb), coalesce(s.counts, '{}'::jsonb),
             coalesce(e.late, 0), coalesce(e.ahead, 0),
             l.learners, l.completed, l.seconds,
             p_force_raw OR v_day >= v_raw_floor, now()
        FROM (
          SELECT count(DISTINCT ev.user_id)::integer AS active_users,
                 count(DISTINCT ev.session_id)::integer AS sessions,
                 count(*)::integer AS events,
                 (count(*) FILTER (WHERE ev.received_at
                    > ev.occurred_at_client + interval '1 hour'))::integer AS late,
                 (count(*) FILTER (WHERE ev.occurred_at_client
                    > ev.received_at))::integer AS ahead
            FROM analytics.product_events AS ev
           WHERE (ev.occurred_at_client AT TIME ZONE 'UTC')::date = v_day) AS e
        CROSS JOIN (
          SELECT pg_catalog.jsonb_object_agg(x.event_name, x.n) AS counts
            FROM (SELECT ev.event_name, count(*) AS n
                    FROM analytics.product_events AS ev
                   WHERE (ev.occurred_at_client AT TIME ZONE 'UTC')::date = v_day
                   GROUP BY ev.event_name) AS x) AS n
        CROSS JOIN (
          SELECT pg_catalog.jsonb_object_agg(x.surface, x.n) AS counts
            FROM (SELECT ev.properties->>'surface' AS surface, count(*) AS n
                    FROM analytics.product_events AS ev
                   WHERE (ev.occurred_at_client AT TIME ZONE 'UTC')::date = v_day
                     AND ev.event_name = 'surface_viewed'
                     AND ev.properties ? 'surface'
                   GROUP BY 1) AS x) AS s
        CROSS JOIN (
          SELECT count(DISTINCT p.user_id)::integer AS learners,
                 (count(*) FILTER (WHERE p.completed))::integer AS completed,
                 coalesce(sum(p.active_seconds), 0)::bigint AS seconds
            FROM public.learner_activity_progress AS p
            JOIN analytics.product_consents AS c
              ON c.user_id = p.user_id AND c.consented
           WHERE p.reporting_date_utc = v_day) AS l
      ON CONFLICT (day) DO UPDATE SET
        active_users = excluded.active_users, sessions = excluded.sessions,
        events = excluded.events, event_counts = excluded.event_counts,
        surface_views = excluded.surface_views,
        late_events = excluded.late_events,
        clock_ahead_events = excluded.clock_ahead_events,
        learners_studying = excluded.learners_studying,
        lesson_days_completed = excluded.lesson_days_completed,
        active_study_seconds = excluded.active_study_seconds,
        raw_complete = excluded.raw_complete,
        computed_at = excluded.computed_at;
    END IF;
    v_written := v_written + 1;
  END LOOP;
  RETURN v_written;
END;
$$;
REVOKE ALL ON FUNCTION analytics.refresh_product_daily_rollup(date, date, boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION analytics.refresh_product_daily_rollup(date, date, boolean)
  TO service_role;

-- Retention keeps the history: roll up the days being purged first.
CREATE OR REPLACE FUNCTION analytics.purge_expired_product_events()
RETURNS integer LANGUAGE plpgsql SECURITY INVOKER SET search_path = ''
AS $$
DECLARE
  v_deleted integer;
  v_first date;
  v_last date;
BEGIN
  SELECT min((occurred_at_client AT TIME ZONE 'UTC')::date),
         max((occurred_at_client AT TIME ZONE 'UTC')::date)
    INTO v_first, v_last
    FROM analytics.product_events
   WHERE received_at < now() - interval '90 days';
  IF v_first IS NOT NULL THEN
    -- Raw events are only ever deleted here, so they are all still present:
    -- recompute those days from raw before deleting them.
    PERFORM analytics.refresh_product_daily_rollup(
      v_first, least(v_last, v_first + 400), true);
  END IF;
  DELETE FROM analytics.product_events
  WHERE received_at < now() - interval '90 days';
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  RETURN v_deleted;
END;
$$;
REVOKE ALL ON FUNCTION analytics.purge_expired_product_events()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION analytics.purge_expired_product_events()
  TO service_role;

-- Admin daily series. Refreshes the late-arrival window and any missing or
-- stale (> 1 hour) day in the requested range before reading.
CREATE OR REPLACE FUNCTION public.get_product_analytics_daily(p_days integer DEFAULT 30)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_today date := (now() AT TIME ZONE 'UTC')::date;
  v_from date;
  v_final_through date;
  v_days jsonb;
BEGIN
  IF v_user IS NULL OR NOT coalesce((SELECT public.is_admin()), false)
     OR NOT EXISTS (
       SELECT 1 FROM auth.users u WHERE u.id = v_user AND u.is_anonymous IS FALSE
     ) THEN
    RAISE EXCEPTION 'Administrator authorization required' USING ERRCODE = '42501';
  END IF;
  IF p_days IS NULL OR p_days NOT IN (7, 30, 90) THEN
    RAISE EXCEPTION 'Unsupported analytics window' USING ERRCODE = '22023';
  END IF;

  v_from := v_today - p_days;
  v_final_through := v_today - 9;

  -- Late-arrival window (always) plus missing/stale days in range.
  PERFORM analytics.refresh_product_daily_rollup(
    greatest(v_from, v_today - 8), v_today - 1);
  PERFORM analytics.refresh_product_daily_rollup(d.day, d.day)
     FROM (SELECT g::date AS day FROM pg_catalog.generate_series(
             v_from::timestamp, (v_today - 9)::timestamp, interval '1 day') AS g) AS d
     LEFT JOIN analytics.product_daily_rollup AS r ON r.day = d.day
    WHERE r.day IS NULL;

  SELECT coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'day', r.day,
      'status', CASE WHEN r.events = 0 AND r.learners_studying = 0 THEN 'not_measured'
                     WHEN r.active_users < 5 AND r.learners_studying < 5
                       THEN 'small_cohort_suppressed'
                     ELSE 'measured' END,
      'final', r.day <= v_final_through,
      'raw_complete', r.raw_complete,
      'computed_at', r.computed_at,
      'active_users', CASE WHEN r.active_users >= 5 THEN r.active_users END,
      'sessions', CASE WHEN r.active_users >= 5 THEN r.sessions END,
      'events', CASE WHEN r.active_users >= 5 THEN r.events END,
      'event_counts', CASE WHEN r.active_users >= 5 THEN r.event_counts END,
      'surface_views', CASE WHEN r.active_users >= 5 THEN r.surface_views END,
      'late_events', CASE WHEN r.active_users >= 5 THEN r.late_events END,
      'clock_ahead_events', CASE WHEN r.active_users >= 5 THEN r.clock_ahead_events END,
      'learners_studying', CASE WHEN r.learners_studying >= 5 THEN r.learners_studying END,
      'lesson_days_completed', CASE WHEN r.learners_studying >= 5 THEN r.lesson_days_completed END,
      'active_study_minutes', CASE WHEN r.learners_studying >= 5
                                   THEN round(r.active_study_seconds / 60.0) END)
      ORDER BY r.day), '[]'::jsonb)
    INTO v_days
    FROM analytics.product_daily_rollup AS r
   WHERE r.day >= v_from AND r.day < v_today;

  RETURN pg_catalog.jsonb_build_object(
    'window_days', p_days,
    'as_of', now(),
    'final_through', v_final_through,
    'coverage', 'opted_in_eligible_accounts_only',
    'min_cohort', 5,
    'days', v_days);
END;
$$;
REVOKE ALL ON FUNCTION public.get_product_analytics_daily(integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_product_analytics_daily(integer)
  TO authenticated, service_role;
