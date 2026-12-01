-- ANA-006: save_study_reminder no longer scans pg_timezone_names on every call.
--
-- Production pg_stat_statements (2026-12-01) showed save_study_reminder as the
-- slowest learner-facing RPC: mean 552 ms. Its timezone check reads the
-- pg_timezone_names view, which enumerates the time zone files on each call
-- (~100 ms locally, ~300 ms in production). The function now checks a cached
-- copy of the zone names first. A name missing from the cache (for example a
-- zone added by a later Postgres upgrade) still falls back to the view, so the
-- set of accepted names is unchanged. Body otherwise identical to production.

CREATE TABLE IF NOT EXISTS private.known_timezones (name text PRIMARY KEY);
INSERT INTO private.known_timezones (name)
SELECT name FROM pg_catalog.pg_timezone_names
ON CONFLICT (name) DO NOTHING;
REVOKE ALL ON TABLE private.known_timezones FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE private.known_timezones TO service_role;

CREATE OR REPLACE FUNCTION public.save_study_reminder(p_id uuid, p_local_time time without time zone, p_days smallint[], p_timezone text, p_is_active boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_days smallint[];
  v_row public.study_reminders%ROWTYPE;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING errcode = '42501';
  END IF;
  IF NOT private.site_feature_enabled('learning.study_reminders') THEN
    RAISE EXCEPTION 'feature_disabled' USING errcode = '42501';
  END IF;
  IF p_local_time IS NULL THEN
    RAISE EXCEPTION 'invalid_time' USING errcode = '22023';
  END IF;
  SELECT array_agg(DISTINCT d ORDER BY d) INTO v_days FROM unnest(p_days) AS d;
  IF v_days IS NULL OR NOT v_days <@ ARRAY[1, 2, 3, 4, 5, 6, 7]::smallint[] THEN
    RAISE EXCEPTION 'invalid_days' USING errcode = '22023';
  END IF;
  -- ANA-006: check the cached zone list first (index lookup); only a name
  -- not in the cache falls back to pg_timezone_names (~100-300 ms scan of
  -- the zone files), so accepted names are exactly as before.
  IF p_timezone IS NULL THEN
    RAISE EXCEPTION 'invalid_timezone' USING errcode = '22023';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM private.known_timezones WHERE name = p_timezone) THEN
    IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name = p_timezone) THEN
      RAISE EXCEPTION 'invalid_timezone' USING errcode = '22023';
    END IF;
  END IF;

  IF p_id IS NULL THEN
    IF (SELECT count(*) FROM public.study_reminders WHERE user_id = v_uid) >= 5 THEN
      RAISE EXCEPTION 'reminder_limit' USING errcode = '54000';
    END IF;
    INSERT INTO public.study_reminders (user_id, local_time, days_of_week, timezone, is_active)
    VALUES (v_uid, p_local_time, v_days, p_timezone, coalesce(p_is_active, true))
    RETURNING * INTO v_row;
  ELSE
    UPDATE public.study_reminders
       SET local_time = p_local_time,
           days_of_week = v_days,
           timezone = p_timezone,
           is_active = coalesce(p_is_active, true),
           updated_at = now()
     WHERE id = p_id AND user_id = v_uid
    RETURNING * INTO v_row;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'not_found' USING errcode = 'P0002';
    END IF;
  END IF;

  UPDATE public.study_reminders
     SET next_fire_at = CASE WHEN v_row.is_active
           THEN private.next_study_reminder_fire(v_row.local_time, v_row.days_of_week,
                                                 v_row.timezone, now())
           ELSE NULL END
   WHERE id = v_row.id
  RETURNING * INTO v_row;

  RETURN to_jsonb(v_row) - 'user_id';
END;
$function$;

REVOKE ALL ON FUNCTION public.save_study_reminder(uuid, time without time zone, smallint[], text, boolean)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_study_reminder(uuid, time without time zone, smallint[], text, boolean)
  TO authenticated, service_role;
