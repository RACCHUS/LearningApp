-- Companion to external resources, EX-4 follow-up (companion plan v1.0 §5.2
-- "During"): a one-off reminder when the planned time for a part is up, which
-- arrives even if LearningApp is closed.
--
-- It rides the study-reminder sender that is already deployed. No Edge
-- Function changes: the sender asks claim_due_study_reminders for what is
-- due and sends each claimed browser the same neutral notification
-- ("Study reminder ... pick up where you left off", opening Learn, where the
-- next outside part is shown).
--
--   * companion_study_reminders: at most one pending reminder per learner,
--     holding only the time it is due. No resource, part, goal or link is
--     stored, so the reminder says nothing about what the learner studies.
--     The row is deleted when it is claimed, cancelled or the account goes.
--   * set_companion_study_reminder(minutes): needs both switches
--     (`content.learner_resources` and `learning.study_reminders`) and a
--     browser the learner already registered for reminders. It never asks
--     for notification permission; that stays in Settings.
--   * cancel_companion_study_reminder(): never depends on a switch.
--   * claim_due_study_reminders is replaced. Its recurring part is unchanged.
--     It now also claims due one-off reminders (deleting them in the same
--     statement, so each is sent at most once) and, like the recurring ones,
--     drops any that are more than 30 minutes late instead of sending them.
--     A one-off is not sent while `content.learner_resources` is off.
--
-- Not evidence of anything: no readiness, coverage or outcome function reads
-- this table. Additive only; no direct writes from browsers.

CREATE TABLE IF NOT EXISTS public.companion_study_reminders (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  due_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS companion_study_reminders_due_idx
  ON public.companion_study_reminders (due_at);

ALTER TABLE public.companion_study_reminders ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.companion_study_reminders FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.companion_study_reminders TO authenticated;
GRANT ALL ON TABLE public.companion_study_reminders TO service_role;

DROP POLICY IF EXISTS "Owners read their companion reminder" ON public.companion_study_reminders;
CREATE POLICY "Owners read their companion reminder"
  ON public.companion_study_reminders FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

-- Sets (or replaces) the caller's one pending reminder, p_minutes from now.
CREATE OR REPLACE FUNCTION public.set_companion_study_reminder(p_minutes integer)
RETURNS timestamptz
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_due timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;
  IF NOT private.site_feature_enabled('content.learner_resources')
     OR NOT private.site_feature_enabled('learning.study_reminders') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
  IF p_minutes IS NULL OR p_minutes < 1 OR p_minutes > 600 THEN
    RAISE EXCEPTION 'invalid_minutes' USING ERRCODE = '22023';
  END IF;
  -- A reminder nobody can receive would be a silent promise.
  IF NOT EXISTS (SELECT 1 FROM public.push_subscriptions s WHERE s.user_id = v_uid) THEN
    RAISE EXCEPTION 'no_push_subscription' USING ERRCODE = 'P0001';
  END IF;
  v_due := now() + make_interval(mins => p_minutes);
  INSERT INTO public.companion_study_reminders AS r (user_id, due_at)
  VALUES (v_uid, v_due)
  ON CONFLICT (user_id) DO UPDATE
    SET due_at = EXCLUDED.due_at, id = gen_random_uuid(), created_at = now();
  RETURN v_due;
END;
$$;

-- Removing your own pending reminder never depends on a switch.
CREATE OR REPLACE FUNCTION public.cancel_companion_study_reminder()
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_uid uuid := (SELECT auth.uid());
  v_found boolean;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'authentication_required' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.companion_study_reminders r WHERE r.user_id = v_uid;
  v_found := FOUND;
  RETURN v_found;
END;
$$;

REVOKE ALL ON FUNCTION public.set_companion_study_reminder(integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.cancel_companion_study_reminder() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_companion_study_reminder(integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_companion_study_reminder() TO authenticated;

-- Service role only. The recurring part is as in 20261115010000: each claimed
-- row's next_fire_at moves on in the same statement, SKIP LOCKED keeps
-- overlapping runs apart, and a reminder more than 30 minutes late is
-- advanced without sending. One-off companion reminders are claimed the same
-- way, by deleting them.
CREATE OR REPLACE FUNCTION public.claim_due_study_reminders(p_limit integer DEFAULT 200)
RETURNS TABLE (reminder_id uuid, subscription_id uuid, endpoint text, p256dh text, auth_secret text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF NOT private.site_feature_enabled('learning.study_reminders') THEN
    RETURN;
  END IF;
  RETURN QUERY
  WITH due AS (
    SELECT r.id, r.user_id, r.next_fire_at AS due_at
      FROM public.study_reminders r
     WHERE r.is_active AND r.next_fire_at <= now()
     ORDER BY r.next_fire_at
     LIMIT greatest(1, least(coalesce(p_limit, 200), 1000))
       FOR UPDATE SKIP LOCKED
  ), advanced AS (
    UPDATE public.study_reminders r
       SET next_fire_at = private.next_study_reminder_fire(
             r.local_time, r.days_of_week, r.timezone, now()),
           last_sent_at = CASE WHEN due.due_at > now() - interval '30 minutes'
                               THEN now() ELSE r.last_sent_at END
      FROM due
     WHERE r.id = due.id
    RETURNING r.id, r.user_id, due.due_at
  ), one_off_due AS (
    SELECT c.user_id
      FROM public.companion_study_reminders c
     WHERE c.due_at <= now()
     ORDER BY c.due_at
     LIMIT greatest(1, least(coalesce(p_limit, 200), 1000))
       FOR UPDATE SKIP LOCKED
  ), one_off AS (
    DELETE FROM public.companion_study_reminders c
     USING one_off_due d
     WHERE c.user_id = d.user_id
    RETURNING c.id, c.user_id, c.due_at
  )
  SELECT a.id, s.id, s.endpoint, s.p256dh, s.auth_secret
    FROM advanced a
    JOIN public.push_subscriptions s ON s.user_id = a.user_id
   WHERE a.due_at > now() - interval '30 minutes'
  UNION ALL
  SELECT o.id, s.id, s.endpoint, s.p256dh, s.auth_secret
    FROM one_off o
    JOIN public.push_subscriptions s ON s.user_id = o.user_id
   WHERE o.due_at > now() - interval '30 minutes'
     AND private.site_feature_enabled('content.learner_resources');
END;
$$;

REVOKE ALL ON FUNCTION public.claim_due_study_reminders(integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_due_study_reminders(integer) TO service_role;
