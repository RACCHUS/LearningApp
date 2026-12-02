-- ANA-007: a person can delete their own account
-- (docs/analytics/ANA_007_ELIGIBILITY_AND_ERASURE.md).
--
-- Deleting the auth.users row already erases the person's data in one
-- transaction (20261202040000). This adds the only way to do that without the
-- operator: a function that deletes the caller's own row and nothing else.
--
-- * New gate `account.self_service_deletion`, default OFF, not release-ready.
--   While it is off the function refuses before it looks at anything, and the
--   operator's dashboard procedure works as before.
-- * It takes no user id. A registered account must have signed in during the
--   last 15 minutes, in the session that is calling. A guest cannot sign in
--   again, so for a guest a live session is enough.
-- * It also removes what Supabase Auth keeps about the person outside the rows
--   that cascade. No record that names the person is written.

INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
 ('account.self_service_deletion', 'Delete my account', 'Account', 'release', false, 'experimental', false,
  'A signed-in person or guest may permanently delete their own account and its data from Settings; registered accounts must have signed in recently. Off: only the operator can delete an account')
ON CONFLICT (feature_key) DO NOTHING;

-- What Supabase Auth keeps without a foreign key to the account: log entries
-- (with the email address), sign-in attempts (which can hold provider tokens)
-- and refresh tokens older than sessions. The operator runs this too, after
-- deleting an account in the dashboard, because that deletion is itself logged.
CREATE FUNCTION private.purge_account_auth_traces(p_user_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  DELETE FROM auth.audit_log_entries e
   WHERE e.payload ->> 'actor_id' = p_user_id::text
      OR e.payload -> 'traits' ->> 'user_id' = p_user_id::text;
  DELETE FROM auth.flow_state f WHERE f.user_id = p_user_id;
  DELETE FROM auth.refresh_tokens t WHERE t.user_id = p_user_id::text;
END;
$function$;
REVOKE ALL ON FUNCTION private.purge_account_auth_traces(uuid) FROM PUBLIC, anon, authenticated, service_role;

-- Messages are stable codes that the app turns into text.
-- The timeout replaces the 8 seconds of the API role: an account with years of
-- history has to fit in one statement.
CREATE FUNCTION public.delete_my_account(p_confirmation text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
 SET statement_timeout TO '55s'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_is_guest boolean;
  v_signed_in_at timestamptz;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'not_signed_in' USING ERRCODE = '42501';
  END IF;
  IF NOT private.site_feature_enabled('account.self_service_deletion') THEN
    RAISE EXCEPTION 'feature_disabled' USING ERRCODE = '42501';
  END IF;
  -- A token issued to a connected app (OAuth client) acts for the person but
  -- must not be able to end their account.
  IF auth.jwt() ? 'client_id' THEN
    RAISE EXCEPTION 'app_session_required' USING ERRCODE = '42501';
  END IF;
  IF p_confirmation IS DISTINCT FROM 'DELETE' THEN
    RAISE EXCEPTION 'confirmation_required' USING ERRCODE = '22023';
  END IF;

  SELECT coalesce(u.is_anonymous, false) INTO v_is_guest
    FROM auth.users u WHERE u.id = v_uid FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'account_not_found' USING ERRCODE = 'P0002';
  END IF;

  -- The session that is calling, not the account's last sign-in: someone
  -- holding an old session must not profit from a sign-in elsewhere.
  SELECT s.created_at INTO v_signed_in_at
    FROM auth.sessions s
   WHERE s.id::text = auth.jwt() ->> 'session_id'
     AND s.user_id = v_uid
     AND (s.not_after IS NULL OR s.not_after > now());
  IF v_signed_in_at IS NULL THEN
    RAISE EXCEPTION 'session_ended' USING ERRCODE = '42501';
  END IF;
  IF NOT v_is_guest AND v_signed_in_at < now() - interval '15 minutes' THEN
    RAISE EXCEPTION 'recent_sign_in_required' USING ERRCODE = '42501';
  END IF;

  -- Deleting the rows would leave the workbook itself in storage, where only
  -- the storage API can remove it.
  IF EXISTS (
    SELECT 1 FROM storage.objects o
     WHERE o.bucket_id = 'learningapp-excel-private'
       AND starts_with(o.name, v_uid::text || '/')
  ) THEN
    RAISE EXCEPTION 'stored_files_remain' USING ERRCODE = '55000';
  END IF;

  DELETE FROM auth.users u WHERE u.id = v_uid;
  PERFORM private.purge_account_auth_traces(v_uid);
END;
$function$;
REVOKE ALL ON FUNCTION public.delete_my_account(text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.delete_my_account(text) TO authenticated;

COMMENT ON FUNCTION public.delete_my_account(text) IS
  'Deletes the caller''s own account. Gated by account.self_service_deletion; registered accounts need a sign-in from the last 15 minutes.';
