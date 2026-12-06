-- The administrator marks a confirmed adult as able to opt in, or takes it
-- back (20261213060000). Who may do it, the adult confirmation, guests never,
-- the change log without emails, and that taking it back withdraws consent.
-- All records are synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(19);

-- 1 admin; 2 guest holding the admin role; 3 learner; 4 guest learner.
CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('a1e10000-0000-4000-8000-00000000000' || n)::uuid $$;
INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data)
SELECT pg_temp.person(n), 'elig-' || n || '@example.invalid', n IN (2, 4), '{}'::jsonb
  FROM generate_series(1, 4) AS n;
INSERT INTO public.moderation_roles (user_id, role) VALUES
 (pg_temp.person(1), 'admin'), (pg_temp.person(2), 'admin');

CREATE FUNCTION pg_temp.act_as(n integer) RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true),
         set_config('request.jwt.claims',
           json_build_object('sub', pg_temp.person(n), 'role', 'authenticated')::text, true)
$$;
GRANT EXECUTE ON FUNCTION pg_temp.act_as(integer), pg_temp.person(integer)
  TO authenticated, anon;

CREATE FUNCTION pg_temp.eligible(n integer) RETURNS boolean LANGUAGE sql AS $$
  SELECT coalesce(raw_app_meta_data->>'product_analytics_eligible' = 'true', false)
    FROM auth.users WHERE id = pg_temp.person(n)
$$;

-- Who may call it.
SET LOCAL ROLE anon;
SELECT throws_ok($$ SELECT public.set_product_analytics_eligibility('elig-3@example.invalid', true, true) $$,
  '42501', NULL, 'Signed out: refused');
SELECT throws_ok($$ SELECT public.get_product_analytics_eligibility_summary() $$,
  '42501', NULL, 'Signed out: no summary');
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.set_product_analytics_eligibility('elig-3@example.invalid', true, true) $$,
  '42501', NULL, 'A learner cannot make themselves eligible');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.set_product_analytics_eligibility('elig-3@example.invalid', true, true) $$,
  '42501', NULL, 'A guest holding the admin role is refused');
RESET ROLE;
SELECT is(pg_temp.eligible(3), false, 'Nothing changed by the refused calls');

-- The administrator.
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.set_product_analytics_eligibility('elig-3@example.invalid', true, false) $$,
  '22023', NULL, 'Allowing someone needs the adult confirmation');
SELECT throws_ok($$ SELECT public.set_product_analytics_eligibility('elig-3@example.invalid', true) $$,
  '22023', NULL, 'The confirmation is never assumed');
SELECT is(public.set_product_analytics_eligibility('nobody@example.invalid', true, true)->>'status',
  'not_found', 'An unknown email is reported, not created');
SELECT is(public.set_product_analytics_eligibility('elig-4@example.invalid', true, true)->>'status',
  'not_found', 'A guest is never made eligible');
SELECT is(public.set_product_analytics_eligibility('  ELIG-3@example.invalid ', true, true),
  '{"status": "eligible", "changed": true}'::jsonb,
  'A confirmed adult is allowed; case and spaces in the email do not matter');
SELECT is(public.set_product_analytics_eligibility('elig-3@example.invalid', true, true)->>'changed',
  'false', 'Allowing them again changes nothing');
SELECT is(public.get_product_analytics_eligibility_summary()->>'eligible', '1',
  'The summary counts them');
RESET ROLE;

SELECT is(pg_temp.eligible(3), true, 'The account is now eligible');
SELECT is((SELECT count(*)::int FROM private.product_analytics_eligibility_changes
            WHERE user_id = pg_temp.person(3)), 1, 'One change is logged');
SELECT is((SELECT changed_by FROM private.product_analytics_eligibility_changes
            WHERE user_id = pg_temp.person(3)), pg_temp.person(1),
  'The log names the administrator by id');
SELECT hasnt_column('private', 'product_analytics_eligibility_changes', 'email',
  'The log keeps no email');

-- Taking it back withdraws their opt-in (analytics.revoke_ineligible_product_analytics).
INSERT INTO analytics.product_consents (user_id, consented, changed_at, policy_version)
VALUES (pg_temp.person(3), true, now(), 'kinds-2026-12-05')
ON CONFLICT (user_id) DO UPDATE SET consented = true;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT is(public.set_product_analytics_eligibility('elig-3@example.invalid', false)->>'status',
  'not_eligible', 'Taking it back needs no confirmation');
RESET ROLE;
SELECT is(pg_temp.eligible(3), false, 'The account is no longer eligible');
SELECT is((SELECT consented FROM analytics.product_consents WHERE user_id = pg_temp.person(3)),
  false, 'Their opt-in is withdrawn');

SELECT * FROM finish();
ROLLBACK;
