-- MKT-104: what people do in the week after choosing their first goal.
--
-- Plan: LEARNINGAPP_MARKETING_ADVERTISING_FINANCIAL_SUSTAINABILITY_MASTER_PLAN.md,
-- MKT-104 (private conversion model). Definitions: docs/analytics/MKT_104_FIRST_STEPS.md.
--
-- Nothing new is collected, so the privacy notice does not change. The report
-- reads goals, study days and scored answers the server already keeps, for
-- people who opted in before they chose. Scored answers are only recorded from
-- the day someone opts in, so a person who opted in later would look as if
-- they had answered nothing.
--
-- It does not say where anyone came from. The app does not record that.

CREATE FUNCTION public.get_product_analytics_first_steps(p_days integer DEFAULT 7)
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
    SELECT c.user_id, p.reporting_date_utc AS day
      FROM cohort AS c
      JOIN public.learner_activity_progress AS p ON p.user_id = c.user_id
     WHERE p.reporting_date_utc BETWEEN c.day AND c.day + 6
       AND p.updated_at >= c.at AND (p.completed OR p.active_seconds > 0)
  ), scored AS (
    SELECT c.user_id, (s.at AT TIME ZONE 'UTC')::date AS day
      FROM cohort AS c
      JOIN (SELECT r.user_id, r.responded_at AS at FROM private.item_response_log AS r
            UNION ALL
            SELECT a.user_id, a.submitted_at FROM public.clep_simulation_attempts AS a
             WHERE a.submitted_at IS NOT NULL) AS s ON s.user_id = c.user_id
     WHERE s.at >= c.at AND (s.at AT TIME ZONE 'UTC')::date <= c.day + 6
  ), person AS (
    SELECT EXISTS (SELECT 1 FROM study AS s WHERE s.user_id = c.user_id) AS studied,
           EXISTS (SELECT 1 FROM scored AS s WHERE s.user_id = c.user_id) AS answered,
           EXISTS (SELECT 1 FROM study AS s WHERE s.user_id = c.user_id AND s.day > c.day)
           OR EXISTS (SELECT 1 FROM scored AS s WHERE s.user_id = c.user_id AND s.day > c.day)
             AS another_day
      FROM cohort AS c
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
REVOKE ALL ON FUNCTION public.get_product_analytics_first_steps(integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_product_analytics_first_steps(integer)
  TO authenticated, service_role;
