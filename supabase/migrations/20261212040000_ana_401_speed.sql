-- ANA-401: the reports still answer with a million events.
--
-- Measured with tool/analytics_load_test.py, 10,000 people and 1,000,000 events:
-- docs/analytics/ANA_401_LOAD_TEST.md. Three reports took longer than the 8
-- seconds the server allows. No figure changes; the tests of ANA-107, MKT-104
-- and ANA-201 hold the same answers.
--
-- Nothing else was added. Sending is fast enough, and partitions are not needed
-- at any size this database can hold.

-- What one person did after something, by kind: official_link_journey().
CREATE INDEX product_events_user_kind_time_idx
  ON analytics.product_events (user_id, event_name, occurred_at_client)
  WHERE event_name IN ('app_session_started', 'lesson_engaged', 'resource_opened',
                       'external_resource_clicked');

-- Events arrive almost in the order they happened, so a block-range index finds
-- a day, and takes kilobytes.
CREATE INDEX product_events_occurred_brin_idx
  ON analytics.product_events USING brin (occurred_at_client) WITH (pages_per_range = 16);

-- Same totals (20261201040000), without reading every event for each day.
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
          -- The day as a range, which the index on occurred_at_client can use.
          SELECT count(DISTINCT ev.user_id)::integer AS active_users,
                 count(DISTINCT ev.session_id)::integer AS sessions,
                 count(*)::integer AS events,
                 (count(*) FILTER (WHERE ev.received_at
                    > ev.occurred_at_client + interval '1 hour'))::integer AS late,
                 (count(*) FILTER (WHERE ev.occurred_at_client
                    > ev.received_at))::integer AS ahead
            FROM analytics.product_events AS ev
           WHERE ev.occurred_at_client >= (v_day::timestamp AT TIME ZONE 'UTC')
             AND ev.occurred_at_client < ((v_day + 1)::timestamp AT TIME ZONE 'UTC')) AS e
        CROSS JOIN (
          SELECT pg_catalog.jsonb_object_agg(x.event_name, x.n) AS counts
            FROM (SELECT ev.event_name, count(*) AS n
                    FROM analytics.product_events AS ev
                   WHERE ev.occurred_at_client >= (v_day::timestamp AT TIME ZONE 'UTC')
             AND ev.occurred_at_client < ((v_day + 1)::timestamp AT TIME ZONE 'UTC')
                   GROUP BY ev.event_name) AS x) AS n
        CROSS JOIN (
          SELECT pg_catalog.jsonb_object_agg(x.surface, x.n) AS counts
            FROM (SELECT ev.properties->>'surface' AS surface, count(*) AS n
                    FROM analytics.product_events AS ev
                   WHERE ev.occurred_at_client >= (v_day::timestamp AT TIME ZONE 'UTC')
             AND ev.occurred_at_client < ((v_day + 1)::timestamp AT TIME ZONE 'UTC')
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

-- Same report (20261210020000), without looking every person up in a list.
CREATE OR REPLACE FUNCTION public.get_product_analytics_first_steps(p_days integer DEFAULT 7)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user uuid := (SELECT auth.uid());
  v_asof timestamptz := now();
  v_today date := (v_asof AT TIME ZONE 'UTC')::date;
  v_opted_in bigint;
  v_status text;
  v_out jsonb;
  v_steps jsonb;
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
  SELECT count(*) INTO v_opted_in
    FROM analytics.product_consents AS c WHERE c.consented;
  v_status := CASE WHEN v_opted_in = 0 THEN 'not_measured'
                   WHEN v_opted_in < 5 THEN 'small_cohort_suppressed'
                   ELSE 'measured' END;

  -- Goals chosen on p_days whole UTC days, the last one seven days ago, so that
  -- everyone counted has had seven whole days, the day of choosing included.
  v_out := pg_catalog.jsonb_build_object(
    'status', v_status, 'window_days', p_days, 'as_of', v_asof,
    'first_day', v_today - (p_days + 6), 'last_day', v_today - 7,
    'follow_days', 7, 'coverage', 'opted_in_before_choosing_only',
    'min_people', 5, 'min_people_for_share', 20,
    'not_measured', pg_catalog.jsonb_build_array(
      pg_catalog.jsonb_build_object('measure', 'Where people came from',
        'reason', 'The app does not record which page, search or message brought someone. Search Console counts visits to the guide pages from Google, once the site is verified there.'),
      pg_catalog.jsonb_build_object('measure', 'Guests and people who did not opt in',
        'reason', 'They are never counted, so this is not a share of all new learners.'),
      pg_catalog.jsonb_build_object('measure', 'Whether someone learned',
        'reason', 'Studying or answering soon after choosing a goal is a start, not a result.')));
  IF v_status <> 'measured' THEN
    RETURN v_out;
  END IF;

  WITH cohort AS (
    -- The first goal of the account, chosen once the person had opted in.
    SELECT g.user_id, g.at, (g.at AT TIME ZONE 'UTC')::date AS day
      FROM (SELECT x.user_id, min(x.created_at) AS at
              FROM public.learning_contexts AS x GROUP BY x.user_id) AS g
      JOIN analytics.product_consents AS c
        ON c.user_id = g.user_id AND c.consented AND c.changed_at <= g.at
     WHERE (g.at AT TIME ZONE 'UTC')::date
           BETWEEN v_today - (p_days + 6) AND v_today - 7
  ), study AS (
    -- Study is kept per UTC day. On the day of choosing, only a record touched
    -- after the choice counts.
    SELECT c.user_id, bool_or(p.reporting_date_utc > c.day) AS another_day
      FROM cohort AS c
      JOIN public.learner_activity_progress AS p ON p.user_id = c.user_id
     WHERE p.reporting_date_utc BETWEEN c.day AND c.day + 6
       AND p.updated_at >= c.at AND (p.completed OR p.active_seconds > 0)
     GROUP BY c.user_id
  ), scored AS (
    SELECT c.user_id, bool_or((s.at AT TIME ZONE 'UTC')::date > c.day) AS another_day
      FROM cohort AS c
      JOIN (SELECT r.user_id, r.responded_at AS at FROM private.item_response_log AS r
            UNION ALL
            SELECT a.user_id, a.submitted_at FROM public.clep_simulation_attempts AS a
             WHERE a.submitted_at IS NOT NULL) AS s ON s.user_id = c.user_id
     WHERE s.at >= c.at AND (s.at AT TIME ZONE 'UTC')::date <= c.day + 6
     GROUP BY c.user_id
  ), person AS (
    -- One row for each person, joined once: looking each person up in the
    -- lists above took 15 seconds with 10,000 people.
    SELECT s.user_id IS NOT NULL AS studied, r.user_id IS NOT NULL AS answered,
           coalesce(s.another_day, false) OR coalesce(r.another_day, false) AS another_day
      FROM cohort AS c
      LEFT JOIN study AS s ON s.user_id = c.user_id
      LEFT JOIN scored AS r ON r.user_id = c.user_id
  ), n AS (
    SELECT count(*) AS chose,
           count(*) FILTER (WHERE p.studied OR p.answered) AS started,
           count(*) FILTER (WHERE p.studied) AS studied,
           count(*) FILTER (WHERE p.answered) AS answered,
           count(*) FILTER (WHERE p.another_day) AS another_day
      FROM person AS p
  )
  -- A step is shown only when the people who did it, and the people who did
  -- not, are each nobody or at least five.
  SELECT pg_catalog.jsonb_build_object(
    'chose_goal', analytics.small_group_count(n.chose, n.chose),
    'steps', CASE WHEN n.chose >= 5 THEN (
      SELECT pg_catalog.jsonb_agg(
               CASE WHEN n.chose - v.people BETWEEN 1 AND 4
                 THEN pg_catalog.jsonb_build_object('status', 'withheld')
                 ELSE analytics.small_group_count(v.people, v.people) END
               || pg_catalog.jsonb_build_object('key', v.key) ORDER BY v.ord)
        FROM (VALUES (1, 'started', n.started), (2, 'studied', n.studied),
                     (3, 'answered', n.answered), (4, 'another_day', n.another_day))
          AS v(ord, key, people)) END,
    'started_share', CASE WHEN n.chose >= 20
                           AND n.started NOT BETWEEN 1 AND 4
                           AND n.chose - n.started NOT BETWEEN 1 AND 4
      THEN round(n.started::numeric / n.chose, 3) END)
    INTO v_steps FROM n;
  RETURN v_out || v_steps;
END;
$$;
