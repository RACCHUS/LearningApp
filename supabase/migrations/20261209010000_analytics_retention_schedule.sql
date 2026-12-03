-- Delete analytics events after 90 days, every day, from inside the database.
--
-- The privacy notice says events are kept for 90 days. The purge functions have
-- existed since ANA-102, but nothing ran them: the GitHub job that was meant to
-- needed a database password kept outside the database, and was never set up.
-- pg_cron already runs the study reminders in production, needs no password,
-- and nothing leaves the database.
--
--   analytics.run_retention()   purges both event tables, checks, notes the time
--   analytics.retention_state   when it last finished; no person in it
--
-- A failed run rolls back, so last_run_at is always the last complete run.

CREATE TABLE analytics.retention_state (
  id boolean PRIMARY KEY DEFAULT true CHECK (id),
  last_run_at timestamptz NOT NULL
);
ALTER TABLE analytics.retention_state ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON analytics.retention_state FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION analytics.run_retention()
RETURNS void
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  PERFORM analytics.purge_expired_product_events();
  PERFORM analytics.purge_expired_prompt_quality_events();
  IF EXISTS (SELECT 1 FROM analytics.product_events AS e
              WHERE e.received_at < now() - interval '90 days')
     OR EXISTS (SELECT 1 FROM analytics.prompt_quality_events AS e
                 WHERE e.received_at < now() - interval '90 days') THEN
    RAISE EXCEPTION 'Analytics events past 90 days remain after the clean-up';
  END IF;
  INSERT INTO analytics.retention_state (id, last_run_at) VALUES (true, now())
  ON CONFLICT (id) DO UPDATE SET last_run_at = excluded.last_run_at;
END;
$$;
REVOKE ALL ON FUNCTION analytics.run_retention()
  FROM PUBLIC, anon, authenticated, service_role;

-- 05:20 UTC daily. Scheduling by name replaces the job if it exists. Where
-- pg_cron is not enabled (local, CI, some self-hosted databases) nothing is
-- scheduled, and the Operations report says the clean-up has not run.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_catalog.pg_extension WHERE extname = 'pg_cron') THEN
    PERFORM cron.schedule('purge-expired-analytics', '20 5 * * *',
                          'SELECT analytics.run_retention()');
  ELSE
    RAISE NOTICE 'pg_cron is not enabled: the analytics clean-up is not scheduled';
  END IF;
END;
$$;

-- Same report (20261205010000), with when the clean-up last finished, and with
-- prompt-quality events counted as overdue too.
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
