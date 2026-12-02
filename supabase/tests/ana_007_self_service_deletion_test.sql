-- ANA-007: a person deletes their own account (public.delete_my_account).
-- What the deletion removes is tested in ana_007_account_erasure_test.sql.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(33);

-- ...01 registered, ...02 a guest, ...03 another registered learner, ...04
-- registered with a stored Excel workbook.
INSERT INTO auth.users (id, email, is_anonymous)
SELECT ('a007d000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid,
       CASE WHEN n <> 2 THEN 'ana007d-' || n || '@example.invalid' END, n = 2
  FROM generate_series(1, 4) AS n;
INSERT INTO public.users (id, email, display_name)
SELECT id, email, 'ana007d' FROM auth.users WHERE id::text LIKE 'a007d000-%';
INSERT INTO public.learning_targets (target_type, title, slug, status, is_public, review_status, created_by)
SELECT 'career', 'ana007d goal', 'ana007d-' || right(id::text, 2), 'draft', false, 'unreviewed', id
  FROM auth.users WHERE id::text LIKE 'a007d000-%';

-- Sessions: ...11 recent, ...12 sixteen minutes old, ...13 recent but ended,
-- all of account 01; ...21 the guest's, months old; ...31 and ...41 recent.
INSERT INTO auth.sessions (id, user_id, created_at, not_after) VALUES
 ('a007d000-0000-4000-8000-000000000011', 'a007d000-0000-4000-8000-000000000001', now() - interval '14 minutes', NULL),
 ('a007d000-0000-4000-8000-000000000012', 'a007d000-0000-4000-8000-000000000001', now() - interval '16 minutes', NULL),
 ('a007d000-0000-4000-8000-000000000013', 'a007d000-0000-4000-8000-000000000001', now() - interval '5 minutes', now() - interval '1 minute'),
 ('a007d000-0000-4000-8000-000000000021', 'a007d000-0000-4000-8000-000000000002', now() - interval '90 days', NULL),
 ('a007d000-0000-4000-8000-000000000031', 'a007d000-0000-4000-8000-000000000003', now(), NULL),
 ('a007d000-0000-4000-8000-000000000041', 'a007d000-0000-4000-8000-000000000004', now(), NULL);

-- What Supabase Auth keeps outside the cascades, for accounts 01 and 03.
INSERT INTO auth.audit_log_entries (instance_id, id, payload, created_at, ip_address)
SELECT '00000000-0000-0000-0000-000000000000', gen_random_uuid(), p::json, now(), ''
  FROM (VALUES
    ('{"action":"login","actor_id":"a007d000-0000-4000-8000-000000000001","actor_username":"ana007d-1@example.invalid"}'),
    ('{"action":"user_signedup","actor_id":"00000000-0000-0000-0000-000000000000","traits":{"user_id":"a007d000-0000-4000-8000-000000000001","user_email":"ana007d-1@example.invalid"}}'),
    ('{"action":"login","actor_id":"a007d000-0000-4000-8000-000000000003","actor_username":"ana007d-3@example.invalid"}')) AS v (p);
INSERT INTO auth.flow_state (id, user_id, provider_type, authentication_method, auth_code, code_challenge, code_challenge_method)
SELECT gen_random_uuid(), id, 'google', 'oauth', 'x', 'x', 's256' FROM auth.users
 WHERE id IN ('a007d000-0000-4000-8000-000000000001', 'a007d000-0000-4000-8000-000000000003');
INSERT INTO auth.refresh_tokens (instance_id, token, user_id)
SELECT '00000000-0000-0000-0000-000000000000', 'ana007d-' || id, id::text FROM auth.users
 WHERE id IN ('a007d000-0000-4000-8000-000000000001', 'a007d000-0000-4000-8000-000000000003');
INSERT INTO storage.objects (bucket_id, name) VALUES
 ('learningapp-excel-private', 'a007d000-0000-4000-8000-000000000004/a007d000-0000-4000-8000-000000000042/workbook.xlsx');

-- Acts as account p_user in session p_session (the last two digits of each).
CREATE FUNCTION pg_temp.sign_in(p_user text, p_session text, p_extra jsonb DEFAULT '{}') RETURNS void
LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claims', (jsonb_build_object(
    'sub', 'a007d000-0000-4000-8000-0000000000' || p_user, 'role', 'authenticated',
    'session_id', 'a007d000-0000-4000-8000-0000000000' || p_session) || p_extra)::text, true);
END;
$$;
CREATE FUNCTION pg_temp.accounts() RETURNS bigint LANGUAGE sql SECURITY DEFINER AS $$
  SELECT count(*) FROM auth.users u JOIN public.users p USING (id)
   WHERE u.id::text LIKE 'a007d000-%';
$$;

-- Who may call it ------------------------------------------------------------
SELECT ok(NOT has_function_privilege('anon', 'public.delete_my_account(text)', 'EXECUTE'),
  'Signed-out visitors cannot call it');
SELECT ok(NOT has_function_privilege('service_role', 'public.delete_my_account(text)', 'EXECUTE'),
  'Neither can the service role, which is nobody in particular');
SELECT ok(has_function_privilege('authenticated', 'public.delete_my_account(text)', 'EXECUTE'),
  'Signed-in people and guests can');
SELECT ok(NOT has_function_privilege(r, 'private.purge_account_auth_traces(uuid)', 'EXECUTE'),
  r || ' cannot clear the sign-in log of an account')
  FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) r;
SELECT is((SELECT array_agg(pg_get_function_identity_arguments(p.oid)) FROM pg_proc p
            WHERE p.proname = 'delete_my_account'),
  ARRAY['p_confirmation text'], 'No variant takes a user id');
SELECT is((SELECT count(*) FROM private.site_feature_change_audit
            WHERE feature_key = 'account.self_service_deletion'
              AND NOT prior_enabled AND next_enabled AND reason LIKE '%20261203045000%'),
  1::bigint, 'Switching it on left one audit row');

-- Switched off: refuses, whatever is sent ------------------------------------
-- It was seeded off and later activated (20261203045000), so the test turns it
-- off itself to prove the refusal.
UPDATE private.site_feature_controls SET enabled = false
 WHERE feature_key = 'account.self_service_deletion';
SET LOCAL ROLE anon;
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '42501', NULL,
  'Signed out: refused');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"role":"authenticated"}', true);
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '42501', 'not_signed_in',
  'A token without a person: refused');
SELECT pg_temp.sign_in('01', '11');
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '42501', 'feature_disabled',
  'Switched off: a registered account is refused');
SELECT pg_temp.sign_in('02', '21', '{"is_anonymous":true}');
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '42501', 'feature_disabled',
  'Switched off: a guest is refused');
RESET ROLE;

UPDATE private.site_feature_controls SET enabled = true, release_ready = true
 WHERE feature_key = 'account.self_service_deletion';
SET LOCAL ROLE authenticated;

-- Confirmation ---------------------------------------------------------------
SELECT pg_temp.sign_in('01', '11');
SELECT throws_ok($$SELECT public.delete_my_account(NULL)$$, '22023', 'confirmation_required',
  'No confirmation: refused');
SELECT throws_ok($$SELECT public.delete_my_account('delete')$$, '22023', 'confirmation_required',
  'Anything but the exact word: refused');

-- Someone else's account -----------------------------------------------------
SELECT throws_ok($$SELECT public.delete_my_account('a007d000-0000-4000-8000-000000000003')$$,
  '22023', 'confirmation_required', 'Naming another account does not select it');
SELECT pg_temp.sign_in('03', '11');
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '42501', 'session_ended',
  'A session that belongs to another person does not count as a sign-in');
SELECT throws_ok($$DELETE FROM auth.users WHERE id = 'a007d000-0000-4000-8000-000000000001'$$,
  '42501', NULL, 'The table itself stays closed');

-- Sign-in freshness ----------------------------------------------------------
SELECT pg_temp.sign_in('01', '12');
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '42501', 'recent_sign_in_required',
  'A sign-in from 16 minutes ago is too old, even with a newer one in another browser');
SELECT pg_temp.sign_in('01', '12', '{"is_anonymous":true}');
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '42501', 'recent_sign_in_required',
  'Whether it is a guest is read from the account, not from the token');
SELECT pg_temp.sign_in('01', '13');
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '42501', 'session_ended',
  'An ended session: refused');
SELECT set_config('request.jwt.claims',
  '{"sub":"a007d000-0000-4000-8000-000000000001","role":"authenticated"}', true);
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '42501', 'session_ended',
  'A token without a session: refused');
SELECT pg_temp.sign_in('01', '11', '{"client_id":"a007d000-0000-4000-8000-000000000099"}');
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '42501', 'app_session_required',
  'A connected app acting for the person: refused');

-- Stored files ---------------------------------------------------------------
SELECT pg_temp.sign_in('04', '41');
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, '55000', 'stored_files_remain',
  'An account with a stored workbook: refused with its own error');
SELECT is(pg_temp.accounts(), 4::bigint, 'Every refusal left every account in place');

-- A registered account -------------------------------------------------------
SELECT pg_temp.sign_in('01', '11');
SELECT lives_ok($$SELECT public.delete_my_account('DELETE')$$,
  'A registered account that signed in 14 minutes ago is deleted');
SELECT throws_ok($$SELECT public.delete_my_account('DELETE')$$, 'P0002', 'account_not_found',
  'Asking again with the same token says the account is gone');
RESET ROLE;
SELECT is((SELECT count(*) FROM auth.users WHERE id = 'a007d000-0000-4000-8000-000000000001')
        + (SELECT count(*) FROM public.users WHERE id = 'a007d000-0000-4000-8000-000000000001')
        + (SELECT count(*) FROM auth.sessions WHERE user_id = 'a007d000-0000-4000-8000-000000000001')
        + (SELECT count(*) FROM public.learning_targets WHERE slug = 'ana007d-01'),
  0::bigint, 'Account, profile, sessions and private goal are gone');
SELECT is((SELECT count(*) FROM auth.audit_log_entries
            WHERE payload::text LIKE '%a007d000-0000-4000-8000-000000000001%'
               OR payload::text LIKE '%ana007d-1@example.invalid%')
        + (SELECT count(*) FROM auth.flow_state WHERE user_id = 'a007d000-0000-4000-8000-000000000001')
        + (SELECT count(*) FROM auth.refresh_tokens WHERE user_id = 'a007d000-0000-4000-8000-000000000001'),
  0::bigint, 'So are its sign-in log, sign-in attempts and refresh tokens');

-- A guest --------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.sign_in('02', '21', '{"is_anonymous":true}');
SELECT lives_ok($$SELECT public.delete_my_account('DELETE')$$,
  'A guest is deleted however old the session is');
RESET ROLE;
SELECT is((SELECT count(*) FROM auth.users WHERE id = 'a007d000-0000-4000-8000-000000000002')
        + (SELECT count(*) FROM public.learning_targets WHERE slug = 'ana007d-02'),
  0::bigint, 'The guest and the private goal of the guest are gone');

-- Everyone else --------------------------------------------------------------
SELECT is(pg_temp.accounts(), 2::bigint, 'The other two accounts are untouched');
SELECT is((SELECT count(*) FROM public.learning_targets WHERE slug IN ('ana007d-03', 'ana007d-04')),
  2::bigint, 'With their private goals');
SELECT is((SELECT count(*) FROM auth.audit_log_entries
            WHERE payload ->> 'actor_id' = 'a007d000-0000-4000-8000-000000000003')
        + (SELECT count(*) FROM auth.flow_state WHERE user_id = 'a007d000-0000-4000-8000-000000000003')
        + (SELECT count(*) FROM auth.refresh_tokens WHERE user_id = 'a007d000-0000-4000-8000-000000000003'),
  3::bigint, 'And their own sign-in records');

SELECT * FROM finish();
ROLLBACK;
