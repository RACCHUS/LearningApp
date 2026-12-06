-- Let the administrator mark a confirmed adult as able to opt in to product
-- analytics, or take that back, from Admin → Product Analytics.
--
-- Until now eligibility (auth.users.raw_app_meta_data.product_analytics_eligible)
-- could only be set by hand in the database, so no account had it and nothing
-- could be collected. The runbook (ANA_103_ACTIVATION_AND_RETENTION_RUNBOOK.md,
-- owner action 4) asks for a protected, server-side path: this is it.
--
-- Rules:
--   * An administrator only, checked on every call; guests are refused.
--   * One account at a time, by its sign-in email. Never guests.
--   * Allowing someone needs the administrator's confirmation that the person
--     is an adult. Nothing guesses an age.
--   * Taking it back fires analytics.revoke_ineligible_product_analytics(),
--     which withdraws that person's opt-in and deletes their events.
--   * Every change is logged by account id, never by email.
-- Nothing is collected by this: a person still has to read the notice and opt
-- in themselves.

CREATE TABLE private.product_analytics_eligibility_changes (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  eligible boolean NOT NULL,
  confirmed_adult boolean NOT NULL,
  -- The administrator; empty once their account is deleted.
  changed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  changed_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT eligible_needs_adult CHECK (NOT eligible OR confirmed_adult)
);
ALTER TABLE private.product_analytics_eligibility_changes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.product_analytics_eligibility_changes
  FROM PUBLIC, anon, authenticated;

-- How many registered accounts there are, how many may opt in and how many have.
CREATE FUNCTION public.get_product_analytics_eligibility_summary()
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM private.require_administrator();
  RETURN pg_catalog.jsonb_build_object(
    'registered', (SELECT count(*) FROM auth.users AS u
                    WHERE u.is_anonymous IS FALSE),
    'eligible', (SELECT count(*) FROM auth.users AS u
                  WHERE u.is_anonymous IS FALSE
                    AND u.raw_app_meta_data->>'product_analytics_eligible' = 'true'),
    'opted_in', (SELECT count(*) FROM analytics.product_consents AS c
                  JOIN auth.users AS u ON u.id = c.user_id
                 WHERE c.consented AND u.is_anonymous IS FALSE
                   AND u.raw_app_meta_data->>'product_analytics_eligible' = 'true'));
END;
$$;
REVOKE ALL ON FUNCTION public.get_product_analytics_eligibility_summary()
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_product_analytics_eligibility_summary()
  TO authenticated;

-- Allow (p_eligible true, with p_confirmed_adult) or take back (false) one
-- registered account. Returns status 'not_found' when no registered account
-- has that email.
CREATE FUNCTION public.set_product_analytics_eligibility(
  p_email text, p_eligible boolean, p_confirmed_adult boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
VOLATILE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_admin uuid := (SELECT auth.uid());
  v_user uuid;
  v_was boolean;
BEGIN
  PERFORM private.require_administrator();
  IF p_eligible IS NULL OR p_email IS NULL OR pg_catalog.btrim(p_email) = '' THEN
    RAISE EXCEPTION 'An email and a choice are required' USING ERRCODE = '22023';
  END IF;
  IF p_eligible AND p_confirmed_adult IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Confirm that this person is an adult first'
      USING ERRCODE = '22023';
  END IF;

  SELECT u.id, u.raw_app_meta_data->>'product_analytics_eligible' = 'true'
    INTO v_user, v_was
    FROM auth.users AS u
   WHERE pg_catalog.lower(u.email) = pg_catalog.lower(pg_catalog.btrim(p_email))
     AND u.is_anonymous IS FALSE
   LIMIT 1;
  IF v_user IS NULL THEN
    RETURN pg_catalog.jsonb_build_object('status', 'not_found');
  END IF;

  IF coalesce(v_was, false) IS DISTINCT FROM p_eligible THEN
    UPDATE auth.users AS u
       SET raw_app_meta_data = coalesce(u.raw_app_meta_data, '{}'::jsonb)
             || pg_catalog.jsonb_build_object('product_analytics_eligible', p_eligible)
     WHERE u.id = v_user;
    INSERT INTO private.product_analytics_eligibility_changes
      (user_id, eligible, confirmed_adult, changed_by)
    VALUES (v_user, p_eligible, coalesce(p_confirmed_adult, false), v_admin);
  END IF;

  RETURN pg_catalog.jsonb_build_object(
    'status', CASE WHEN p_eligible THEN 'eligible' ELSE 'not_eligible' END,
    'changed', coalesce(v_was, false) IS DISTINCT FROM p_eligible);
END;
$$;
REVOKE ALL ON FUNCTION public.set_product_analytics_eligibility(text, boolean, boolean)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_product_analytics_eligibility(text, boolean, boolean)
  TO authenticated;
