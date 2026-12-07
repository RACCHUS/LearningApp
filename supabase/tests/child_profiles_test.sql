-- Children's profiles, Manager mode Phase 5 (20261213130000): every way round
-- the server checks. The legal-review latch, the switch, who may create and
-- claim a profile, parent-only reads, the child's locked guest status, what a
-- child cannot write, the AI provider, Manager mode and analytics, deletion,
-- the parent's account deletion, and the retention job. All records are
-- synthetic; the whole fixture rolls back.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(97);

-- 1 Pam (adult parent) · 2 Oli (adult outsider) · 3 old guest · 4 fresh guest (Ana)
-- 5 Tee (15) · 6 Reg (no age stated) · 7 Ada (administrator) · 8 fresh guest (Bo)
-- 9 Ula (adult parent who deletes her account) · 10 Ula's child · 11, 12 retention
CREATE FUNCTION pg_temp.person(n integer) RETURNS uuid LANGUAGE sql AS
$$ SELECT ('cb0d0000-0000-4000-8000-0000000000' || lpad(n::text, 2, '0'))::uuid $$;
INSERT INTO auth.users (id, email, is_anonymous, created_at)
SELECT pg_temp.person(n),
       CASE WHEN n IN (1, 2, 5, 6, 7, 9) THEN 'cp-' || n || '@example.invalid' END,
       n NOT IN (1, 2, 5, 6, 7, 9),
       CASE WHEN n = 3 THEN now() - interval '1 hour' ELSE now() END
  FROM generate_series(1, 12) AS n;
INSERT INTO private.manager_age_statements (user_id, birth_year, birth_month)
SELECT pg_temp.person(n), CASE WHEN n = 5 THEN date_part('year', now())::integer - 15 ELSE 1980 END, 1
  FROM unnest(ARRAY[1, 2, 5, 7, 9]) AS n;
INSERT INTO public.users (id, email) VALUES (pg_temp.person(7), 'cp-7@example.invalid');
-- A guest's own users row, as the app makes one, so a child's private lesson can be saved.
INSERT INTO public.users (id) VALUES (pg_temp.person(4));
INSERT INTO public.moderation_roles (id, user_id, role) VALUES (gen_random_uuid(), pg_temp.person(7), 'admin');

CREATE FUNCTION pg_temp.act_as(n integer, p_session uuid DEFAULT NULL) RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claim.sub', pg_temp.person(n)::text, true),
         set_config('request.jwt.claims',
           json_build_object('sub', pg_temp.person(n), 'role', 'authenticated',
                             'is_anonymous', n NOT IN (1, 2, 5, 6, 7, 9),
                             'session_id', p_session)::text, true)
$$;
CREATE FUNCTION pg_temp.years_ago(n integer) RETURNS integer LANGUAGE sql AS
$$ SELECT date_part('year', now() AT TIME ZONE 'UTC')::integer - n $$;
CREATE FUNCTION pg_temp.this_month() RETURNS integer LANGUAGE sql AS
$$ SELECT date_part('month', now() AT TIME ZONE 'UTC')::integer $$;
CREATE TEMP TABLE ids (k text PRIMARY KEY, v text);
CREATE FUNCTION pg_temp.id(k text) RETURNS text LANGUAGE sql AS $$ SELECT v FROM ids WHERE ids.k = $1 $$;
GRANT ALL ON ids TO authenticated, anon;
GRANT EXECUTE ON FUNCTION pg_temp.act_as(integer, uuid), pg_temp.person(integer), pg_temp.years_ago(integer),
  pg_temp.this_month(), pg_temp.id(text) TO authenticated, anon;

CREATE FUNCTION pg_temp.rows_naming(p_text text) RETURNS TABLE (tbl text, n bigint)
LANGUAGE plpgsql AS $$
DECLARE r record;
BEGIN
  FOR r IN SELECT c.oid::regclass::text AS t
             FROM pg_class c JOIN pg_namespace ns ON ns.oid = c.relnamespace
            WHERE c.relkind IN ('r', 'p')
              AND ns.nspname IN ('public', 'private', 'analytics', 'software_learning_private')
            ORDER BY 1
  LOOP
    RETURN QUERY EXECUTE format(
      'SELECT %L::text, count(*) FROM %s x WHERE strpos(to_jsonb(x)::text, %L) > 0 HAVING count(*) > 0',
      r.t, r.t, p_text);
  END LOOP;
END;
$$;

-- The switch and the legal-review latch ----------------------------------------
SELECT ok((SELECT NOT enabled AND NOT release_ready FROM private.site_feature_controls
            WHERE feature_key = 'people.child_profiles'),
  'The switch is seeded off and not release-ready');
SELECT is((SELECT count(*) FROM private.child_profile_legal_reviews), 0::bigint,
  'No legal review is recorded by any migration');
SELECT throws_ok($$ UPDATE private.site_feature_controls SET enabled = true
                     WHERE feature_key = 'people.child_profiles' $$,
  '42501', 'legal_review_required', 'Without a review the switch cannot be turned on, even directly');
SELECT throws_ok($$ UPDATE private.site_feature_controls SET release_ready = true
                     WHERE feature_key = 'people.child_profiles' $$,
  '42501', 'legal_review_required', 'Without a review it cannot be marked release-ready');

SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(7);
SELECT throws_ok($$ SELECT public.admin_set_site_feature('people.child_profiles', true, 'experimental',
                     (SELECT 0::bigint), 'turning it on early') $$,
  NULL, NULL, 'An administrator cannot turn it on from the switch screen');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.create_child_profile('Ana', pg_temp.years_ago(8), 1, true,
                     'child-profiles-2026-12-07') $$,
  '42501', 'feature_disabled', 'Switch off: a parent cannot create a profile');
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ SELECT public.claim_child_profile('anything') $$,
  '42501', 'feature_disabled', 'Switch off: nobody can claim');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.record_child_profiles_legal_review('A clinic', 'Answers to every question in section two.', 'Letter 1') $$,
  '42501', 'administrator_required', 'A non-administrator cannot record the review');
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.record_child_profiles_legal_review('A clinic', 'Answers to every question in section two.', 'Letter 1') $$,
  '42501', 'administrator_required', 'A guest cannot record the review');
SELECT pg_temp.act_as(7);
SELECT throws_ok($$ SELECT public.record_child_profiles_legal_review('A clinic', 'short', 'Letter 1') $$,
  '22023', 'review_details_required', 'A review needs a real summary');
SELECT is(public.record_child_profiles_legal_review('Law school clinic', 'Answers to every question in section two.', 'Letter of 2027-01-10')->>'release_ready',
  'true', 'An administrator records the review');
RESET ROLE;
SELECT ok((SELECT release_ready AND NOT enabled FROM private.site_feature_controls
            WHERE feature_key = 'people.child_profiles'),
  'Recording the review marks it release-ready and leaves it off');
SELECT is((SELECT count(*) FROM private.site_feature_change_audit
            WHERE feature_key = 'people.child_profiles' AND reason LIKE 'Legal review recorded:%'),
  1::bigint, 'The change is in the switch audit');
SELECT lives_ok($$ UPDATE private.site_feature_controls SET enabled = true
                    WHERE feature_key = 'people.child_profiles' $$,
  'With a review recorded the switch can be turned on');

-- The gate checks the review on every call.
CREATE TEMP TABLE saved_reviews AS SELECT * FROM private.child_profile_legal_reviews;
ALTER TABLE private.child_profiles DISABLE TRIGGER USER;
DELETE FROM private.child_profile_legal_reviews;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.create_child_profile('Ana', pg_temp.years_ago(8), 1, true,
                     'child-profiles-2026-12-07') $$,
  '42501', 'feature_disabled', 'Switch on but no review: refused');
RESET ROLE;
INSERT INTO private.child_profile_legal_reviews OVERRIDING SYSTEM VALUE SELECT * FROM saved_reviews;
ALTER TABLE private.child_profiles ENABLE TRIGGER USER;

-- Who may create a profile ---------------------------------------------------------
SET LOCAL ROLE anon;
SELECT throws_ok($$ SELECT public.create_child_profile('Ana', 2018, 1, true, 'child-profiles-2026-12-07') $$,
  '42501', NULL, 'Signed out: refused');
SELECT throws_ok($$ SELECT public.get_my_child_profile() $$, '42501', NULL,
  'Signed out: cannot even ask');
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.create_child_profile('Ana', pg_temp.years_ago(8), 1, true,
                     'child-profiles-2026-12-07') $$,
  '42501', 'account_required', 'A guest cannot create a profile');
SELECT pg_temp.act_as(6);
SELECT throws_ok($$ SELECT public.create_child_profile('Ana', pg_temp.years_ago(8), 1, true,
                     'child-profiles-2026-12-07') $$,
  'P0001', 'age_needed', 'An account with no stated age is asked for it first');
SELECT pg_temp.act_as(5);
SELECT throws_ok($$ SELECT public.create_child_profile('Ana', pg_temp.years_ago(8), 1, true,
                     'child-profiles-2026-12-07') $$,
  '42501', 'adults_only', 'A teenager cannot create a profile');
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.create_child_profile('Ana', pg_temp.years_ago(13), pg_temp.this_month(), true,
                     'child-profiles-2026-12-07') $$,
  'P0001', 'too_old', 'A child who is 13 uses their own account');
SELECT throws_ok($$ SELECT public.create_child_profile('Ana', pg_temp.years_ago(-1), 1, true,
                     'child-profiles-2026-12-07') $$,
  '22023', 'bad_birth_month', 'A birth month in the future is refused');
SELECT throws_ok($$ SELECT public.create_child_profile('Ana', pg_temp.years_ago(8), 1, false,
                     'child-profiles-2026-12-07') $$,
  '22023', 'consent_required', 'No consent: refused');
SELECT throws_ok($$ SELECT public.create_child_profile('Ana', pg_temp.years_ago(8), 1, true, 'old-notice') $$,
  '22023', 'consent_required', 'Consent to an older notice: refused');
SELECT throws_ok($$ SELECT public.create_child_profile('  ', pg_temp.years_ago(8), 1, true,
                     'child-profiles-2026-12-07') $$,
  '22023', 'bad_name', 'A blank name: refused');
INSERT INTO ids SELECT 'ana', public.create_child_profile('Ana', pg_temp.years_ago(12), pg_temp.this_month(), true,
                                                           'child-profiles-2026-12-07')::text;
SELECT ok(pg_temp.id('ana')::jsonb ? 'code' AND pg_temp.id('ana')::jsonb ? 'profile_id',
  'A parent creates a profile for a child of 12 and gets a one-time code');
INSERT INTO ids SELECT 'bo', public.create_child_profile('Bo', pg_temp.years_ago(6), 3, true,
                                                          'child-profiles-2026-12-07')::text;
RESET ROLE;
SELECT ok((SELECT c.claim_code_hash = encode(extensions.digest(pg_temp.id('ana')::jsonb->>'code', 'sha256'), 'hex')
                  AND c.consent_version = 'child-profiles-2026-12-07' AND c.parent_id = pg_temp.person(1)
             FROM private.child_profiles c WHERE c.id = (pg_temp.id('ana')::jsonb->>'profile_id')::uuid),
  'The code is stored only as a hash, with the consent and its notice version');
SELECT is((SELECT count(*) FROM private.child_profiles c
            WHERE strpos(to_jsonb(c)::text, pg_temp.id('ana')::jsonb->>'code') > 0), 0::bigint,
  'The code itself is stored nowhere');
-- Ten is the most.
INSERT INTO private.child_profiles (parent_id, display_name, birth_year, birth_month, consent_version)
SELECT pg_temp.person(1), 'Extra ' || n, 2020, 1, 'child-profiles-2026-12-07' FROM generate_series(1, 8) AS n;
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT throws_ok($$ SELECT public.create_child_profile('Eleven', pg_temp.years_ago(8), 1, true,
                     'child-profiles-2026-12-07') $$,
  'P0001', 'too_many', 'An eleventh profile is refused');
RESET ROLE;
DELETE FROM private.child_profiles WHERE display_name LIKE 'Extra %';

-- Claiming on the family device --------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.claim_child_profile(pg_temp.id('ana')::jsonb->>'code') $$,
  '42501', 'fresh_guest_required', 'A registered account cannot become a child profile');
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.claim_child_profile(pg_temp.id('ana')::jsonb->>'code') $$,
  '42501', 'fresh_guest_required', 'An older guest, with someone''s history, cannot');
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ SELECT public.claim_child_profile('made-up-code') $$,
  '42501', 'invalid_code', 'A made-up code fails');
RESET ROLE;
UPDATE private.child_profiles SET claim_expires_at = now() - interval '1 minute'
 WHERE id = (pg_temp.id('bo')::jsonb->>'profile_id')::uuid;
SET LOCAL ROLE authenticated;
SELECT throws_ok($$ SELECT public.claim_child_profile(pg_temp.id('bo')::jsonb->>'code') $$,
  '42501', 'invalid_code', 'An expired code fails');
SELECT is(public.claim_child_profile(pg_temp.id('ana')::jsonb->>'code')->>'display_name', 'Ana',
  'A fresh guest on the family device becomes Ana''s profile');
SELECT pg_temp.act_as(8);
SELECT throws_ok($$ SELECT public.claim_child_profile(pg_temp.id('ana')::jsonb->>'code') $$,
  '42501', 'invalid_code', 'A used code fails');
SELECT pg_temp.act_as(1);
INSERT INTO ids SELECT 'bo2', public.renew_child_profile_code((pg_temp.id('bo')::jsonb->>'profile_id')::uuid)::text;
SELECT throws_ok($$ SELECT public.renew_child_profile_code((pg_temp.id('ana')::jsonb->>'profile_id')::uuid) $$,
  'P0001', 'already_started', 'A started profile gets no new code');
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ SELECT public.claim_child_profile(pg_temp.id('bo2')::jsonb->>'code') $$,
  '42501', 'fresh_guest_required', 'A child cannot claim a second profile');
SELECT is(public.get_my_child_profile()->>'display_name', 'Ana', 'The device learns it is Ana''s profile');
SELECT pg_temp.act_as(2);
SELECT is(public.get_my_child_profile()->>'is_child', 'false', 'Another account is not a child');
SELECT pg_temp.act_as(8);
SELECT is(public.claim_child_profile(pg_temp.id('bo2')::jsonb->>'code')->>'display_name', 'Bo',
  'A renewed code works');

-- Only the parent ---------------------------------------------------------------------
INSERT INTO ids VALUES ('ana_id', pg_temp.id('ana')::jsonb->>'profile_id'),
                       ('bo_id', pg_temp.id('bo')::jsonb->>'profile_id');
SELECT pg_temp.act_as(2);
SELECT throws_ok($$ SELECT public.get_child_profile_summary(pg_temp.id('ana_id')::uuid) $$,
  '42501', 'not_found', 'Another adult cannot read the summary');
SELECT throws_ok($$ SELECT public.get_child_profile_summary(gen_random_uuid()) $$,
  '42501', 'not_found', 'A made-up id gives the same error');
SELECT throws_ok($$ SELECT public.get_child_profile_concept_questions(pg_temp.id('ana_id')::uuid, gen_random_uuid()) $$,
  '42501', 'not_found', 'Another adult cannot read the questions');
SELECT throws_ok($$ SELECT public.rename_child_profile(pg_temp.id('ana_id')::uuid, 'Mine') $$,
  '42501', 'not_found', 'Another adult cannot rename it');
SELECT throws_ok($$ SELECT public.delete_child_profile(pg_temp.id('ana_id')::uuid, 'DELETE') $$,
  '42501', 'not_found', 'Another adult cannot delete it');
SELECT throws_ok($$ SELECT public.renew_child_profile_code(pg_temp.id('bo_id')::uuid) $$,
  '42501', 'not_found', 'Another adult cannot get a code for it');
SELECT is(public.get_my_child_profiles()->'profiles', '[]'::jsonb, 'Another adult lists no profiles');
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ SELECT public.get_child_profile_summary(pg_temp.id('ana_id')::uuid) $$,
  '42501', 'account_required', 'The child cannot use the parent''s functions');
SELECT pg_temp.act_as(3);
SELECT throws_ok($$ SELECT public.get_my_child_profiles() $$,
  '42501', 'account_required', 'A guest cannot list profiles');
RESET ROLE;
INSERT INTO public.learner_activity_progress (user_id, content_kind, content_id, version_key, reporting_date_utc, completed)
VALUES (pg_temp.person(4), 'legacy_lesson', 'cp-lesson-1', 'v1', (now() AT TIME ZONE 'UTC')::date, true);
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1);
SELECT ok((SELECT (s->'lessons_finished'->>'total')::integer = 1 AND (s->'activity'->>'days_last_7')::integer = 1
                  AND (s->>'started')::boolean AND (s->>'age_years')::integer = 12
             FROM (SELECT public.get_child_profile_summary(pg_temp.id('ana_id')::uuid) AS s) AS x),
  'The parent sees the child''s activity and lessons finished');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_my_child_profiles()->'profiles') p
            WHERE p->>'child_id' = pg_temp.person(4)::text AND (p->>'started')::boolean), 1::bigint,
  'The parent''s list shows Ana as started, with her account id for the device');
SELECT is(public.rename_child_profile(pg_temp.id('ana_id')::uuid, 'Annie')->>'display_name', 'Annie',
  'The parent can rename the profile');
SELECT throws_ok($$ SELECT public.get_manager_learner_summary(gen_random_uuid(), pg_temp.person(4)) $$,
  '42501', NULL, 'Manager mode gives no way to the child');
RESET ROLE;

-- A child's account stays a guest -------------------------------------------------
SELECT throws_ok($$ UPDATE auth.users SET email = 'ana@example.invalid' WHERE id = pg_temp.person(4) $$,
  '42501', 'child_profile', 'A child''s account cannot get an email');
SELECT throws_ok($$ UPDATE auth.users SET email_change = 'ana@example.invalid' WHERE id = pg_temp.person(4) $$,
  '42501', 'child_profile', 'Nor a pending email change');
SELECT throws_ok($$ UPDATE auth.users SET phone = '15550100' WHERE id = pg_temp.person(4) $$,
  '42501', 'child_profile', 'Nor a phone number');
SELECT throws_ok($$ UPDATE auth.users SET is_anonymous = false WHERE id = pg_temp.person(4) $$,
  '42501', 'child_profile', 'Nor stop being a guest');
SELECT throws_ok($$ INSERT INTO auth.identities (provider_id, user_id, identity_data, provider)
                     VALUES ('g-1', pg_temp.person(4), '{}', 'google') $$,
  '42501', 'child_profile', 'Nor a Google sign-in');
SELECT lives_ok($$ UPDATE auth.users SET email = 'guest3@example.invalid', is_anonymous = false
                    WHERE id = pg_temp.person(3) $$,
  'An ordinary guest can still become an account');
UPDATE auth.users SET email = NULL, is_anonymous = true WHERE id = pg_temp.person(3);
SELECT lives_ok($$ UPDATE auth.users SET last_sign_in_at = now() WHERE id = pg_temp.person(4) $$,
  'A child''s sign-in still works');

-- What a child cannot write ---------------------------------------------------------
SELECT is((SELECT count(*) FROM pg_trigger WHERE tgname = 'refuse_child_profile_rows' AND NOT tgisinternal),
  15::bigint, 'Fifteen tables refuse a child''s rows');
SELECT is((SELECT count(*) FROM pg_trigger WHERE tgname = 'keep_child_content_private' AND NOT tgisinternal),
  4::bigint, 'Four tables keep a child''s content private');
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ INSERT INTO public.push_subscriptions (user_id, endpoint, p256dh, auth_secret)
                     VALUES (pg_temp.person(4), 'https://push.example.invalid/a', 'BKey-0123456789abcdef', 'secret-123') $$,
  '42501', 'child_profile', 'No push subscription for a child');
SELECT throws_ok($$ INSERT INTO public.reminders (user_id, time_of_day) VALUES (pg_temp.person(4), '08:00') $$,
  '42501', 'child_profile', 'No reminders for a child');
SELECT throws_ok($$ INSERT INTO public.community_questions (author_id, title, body_markdown)
                     VALUES (pg_temp.person(4), 'A child question', 'A child question body') $$,
  '42501', 'child_profile', 'No community question from a child');
SELECT throws_ok($$ INSERT INTO public.reminders (user_id, time_of_day) VALUES (pg_temp.person(1), '08:00') $$,
  '42501', 'child_profile', 'A child''s session cannot write a row naming someone else either');
SELECT pg_temp.act_as(3);
SELECT lives_ok($$ INSERT INTO public.push_subscriptions (user_id, endpoint, p256dh, auth_secret)
                    VALUES (pg_temp.person(3), 'https://push.example.invalid/g', 'BKey-0123456789abcdef', 'secret-123') $$,
  'A guest is not affected by these triggers');
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ INSERT INTO public.lessons (title, user_id, visibility) VALUES ('cp public', pg_temp.person(4), 'public') $$,
  '42501', 'child_profile', 'A child cannot make a public lesson');
SELECT throws_ok($$ INSERT INTO public.lessons (title, user_id, visibility) VALUES ('cp link', pg_temp.person(4), 'unlisted') $$,
  '42501', 'child_profile', 'Nor one shared by link');
SELECT lives_ok($$ INSERT INTO public.lessons (id, title, user_id, visibility)
                    VALUES ('cb0d0000-0000-4000-8000-000000000201', 'cp private', pg_temp.person(4), 'private') $$,
  'A child can make a private lesson');
SELECT throws_ok($$ UPDATE public.lessons SET visibility = 'public' WHERE id = 'cb0d0000-0000-4000-8000-000000000201' $$,
  '42501', 'child_profile', 'And cannot make it public later');
SELECT throws_ok($$ INSERT INTO public.courses (user_id, title, is_public) VALUES (pg_temp.person(4), 'cp course', true) $$,
  '42501', 'child_profile', 'A child cannot make a public course');
SELECT lives_ok($$ INSERT INTO public.learning_targets (id, target_type, title, slug, status, is_public, review_status, created_by)
                    VALUES ('cb0d0000-0000-4000-8000-000000000202', 'career', 'cp goal', 'cp-goal', 'draft', false,
                            'unreviewed', pg_temp.person(4)) $$,
  'A child can keep a private goal');
SELECT throws_ok($$ UPDATE public.learning_targets SET review_status = 'pending'
                     WHERE id = 'cb0d0000-0000-4000-8000-000000000202' $$,
  '42501', 'child_profile', 'A child cannot send a goal for community review');

-- The AI provider, Manager mode and analytics ------------------------------------
SELECT is(public.ai_managed_admit(pg_temp.person(4))->>'code', 'child_profile',
  'The managed AI provider refuses a child');
SELECT isnt(public.ai_managed_admit(pg_temp.person(3))->>'code', 'child_profile',
  'A guest gets the usual answer');
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(4);
SELECT throws_ok($$ SELECT public.state_my_birth_month(2014, 1) $$, '42501', NULL,
  'A child cannot enter Manager mode');
SELECT throws_ok($$ SELECT public.create_manager_group('Kids', 'together', 'Ana') $$, '42501', NULL,
  'A child cannot start a group');
SELECT throws_ok($$ SELECT public.set_product_analytics_consent(true) $$, '42501', NULL,
  'A child cannot opt in to analytics');
RESET ROLE;

-- Deleting a profile ------------------------------------------------------------------
INSERT INTO auth.sessions (id, user_id, created_at) VALUES
 ('cb0d0000-0000-4000-8000-000000000301', pg_temp.person(1), now() - interval '1 hour'),
 ('cb0d0000-0000-4000-8000-000000000302', pg_temp.person(1), now());
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1, 'cb0d0000-0000-4000-8000-000000000301');
SELECT throws_ok($$ SELECT public.delete_child_profile(pg_temp.id('ana_id')::uuid, 'DELETE') $$,
  '42501', 'recent_sign_in_required', 'Deleting needs a recent sign-in in the asking session');
SELECT pg_temp.act_as(1, 'cb0d0000-0000-4000-8000-000000000302');
SELECT throws_ok($$ SELECT public.delete_child_profile(pg_temp.id('ana_id')::uuid, 'delete') $$,
  '22023', 'confirmation_required', 'Deleting needs DELETE typed');
RESET ROLE;
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'people.child_profiles';
SET LOCAL ROLE authenticated;
SELECT pg_temp.act_as(1, 'cb0d0000-0000-4000-8000-000000000302');
SELECT is((SELECT count(*) FROM jsonb_array_elements(public.get_my_child_profiles()->'profiles')), 2::bigint,
  'Switch off: the parent still sees their profiles');
SELECT is(public.delete_child_profile(pg_temp.id('ana_id')::uuid, 'DELETE')->>'deleted', 'true',
  'Switch off: the parent can still delete');
RESET ROLE;
SELECT is_empty($$ SELECT * FROM pg_temp.rows_naming(pg_temp.person(4)::text) $$,
  'No row in any app table names the child afterwards');
SELECT is((SELECT count(*) FROM auth.users WHERE id = pg_temp.person(4))
        + (SELECT count(*) FROM private.child_profiles WHERE id = pg_temp.id('ana_id')::uuid), 0::bigint,
  'The child''s account and the profile are gone');
SELECT is((SELECT count(*) FROM auth.users WHERE id = pg_temp.person(1)), 1::bigint,
  'The parent''s account is untouched');

-- The child deletes their own account: the profile goes with it.
DELETE FROM auth.users WHERE id = pg_temp.person(8);
SELECT is((SELECT count(*) FROM private.child_profiles WHERE id = pg_temp.id('bo_id')::uuid), 0::bigint,
  'A child''s own deletion removes the profile');

-- The parent deletes their account: every child account under it goes.
INSERT INTO private.child_profiles (parent_id, child_id, claimed_at, display_name, birth_year, birth_month, consent_version)
VALUES (pg_temp.person(9), pg_temp.person(10), now(), 'Uma', 2018, 1, 'child-profiles-2026-12-07');
INSERT INTO public.learner_activity_progress (user_id, content_kind, content_id, version_key, reporting_date_utc, completed)
VALUES (pg_temp.person(10), 'legacy_lesson', 'cp-lesson-2', 'v1', (now() AT TIME ZONE 'UTC')::date, true);
DELETE FROM auth.users WHERE id = pg_temp.person(9);
SELECT is((SELECT count(*) FROM auth.users WHERE id = pg_temp.person(10)), 0::bigint,
  'Deleting the parent''s account deletes the child''s account');
SELECT is_empty($$ SELECT * FROM pg_temp.rows_naming(pg_temp.person(10)::text) $$,
  'And leaves no row naming the child');

-- Retention ---------------------------------------------------------------------------
INSERT INTO private.child_profiles (parent_id, child_id, claimed_at, created_at, parent_viewed_at,
                                    display_name, birth_year, birth_month, consent_version)
VALUES (pg_temp.person(1), pg_temp.person(11), now() - interval '13 months', now() - interval '13 months',
        NULL, 'Idle', 2018, 1, 'child-profiles-2026-12-07'),
       (pg_temp.person(1), pg_temp.person(12), now() - interval '13 months', now() - interval '13 months',
        now() - interval '1 month', 'Viewed', 2018, 1, 'child-profiles-2026-12-07');
INSERT INTO private.child_profiles (parent_id, display_name, birth_year, birth_month, consent_version,
                                    claim_code_hash, claim_expires_at)
VALUES (pg_temp.person(1), 'Never started', 2018, 1, 'child-profiles-2026-12-07',
        repeat('a', 64), now() - interval '2 days'),
       (pg_temp.person(1), 'Fresh', 2018, 1, 'child-profiles-2026-12-07',
        repeat('b', 64), now() + interval '10 minutes');
UPDATE auth.users SET created_at = now() - interval '13 months' WHERE id IN (pg_temp.person(11), pg_temp.person(12));
SELECT is(private.run_child_profile_retention(), 2,
  'The daily job deletes the idle profile and the expired unstarted one');
SELECT is((SELECT count(*) FROM auth.users WHERE id = pg_temp.person(11)), 0::bigint,
  'The idle child''s account went with it');
SELECT is((SELECT array_agg(display_name ORDER BY display_name) FROM private.child_profiles
            WHERE parent_id = pg_temp.person(1)), ARRAY['Fresh', 'Viewed']::text[],
  'A profile the parent opened recently, and a new unstarted one, stay');
SELECT is(private.run_child_profile_retention(), 0, 'Nothing more is due');

-- Privileges ---------------------------------------------------------------------------
SELECT ok(NOT has_table_privilege('authenticated', 'private.child_profiles', 'SELECT')
          AND NOT has_table_privilege('anon', 'private.child_profiles', 'SELECT')
          AND NOT has_table_privilege('authenticated', 'private.child_profile_legal_reviews', 'SELECT')
          AND NOT has_table_privilege('authenticated', 'private.child_profile_legal_reviews', 'INSERT'),
  'Neither table is readable or writable by the browser');
SELECT is((SELECT count(*) FROM pg_proc p
            WHERE p.pronamespace = 'public'::regnamespace
              AND p.proname IN ('create_child_profile', 'renew_child_profile_code', 'get_my_child_profiles',
                                'get_child_profile_summary', 'get_child_profile_concept_questions',
                                'rename_child_profile', 'delete_child_profile', 'claim_child_profile',
                                'get_my_child_profile', 'record_child_profiles_legal_review')
              AND p.prosecdef AND NOT has_function_privilege('anon', p.oid, 'EXECUTE')
              AND has_function_privilege('authenticated', p.oid, 'EXECUTE')
              AND 'search_path=""' = ANY (p.proconfig)), 10::bigint,
  'Every function is a checked definer function, closed to signed-out callers');
SELECT is((SELECT count(*) FROM pg_proc p
            WHERE p.pronamespace = 'private'::regnamespace
              AND p.proname IN ('is_child_profile', 'run_child_profile_retention', 'child_profiles_require_on')
              AND (has_function_privilege('authenticated', p.oid, 'EXECUTE')
                   OR has_function_privilege('anon', p.oid, 'EXECUTE'))), 0::bigint,
  'The helpers are not callable by the browser');
-- Bo was deleted above; Ula's and the idle child's rows are gone.
SELECT is((SELECT count(*) FROM private.child_profiles WHERE child_id IS NOT NULL
             AND child_id NOT IN (SELECT id FROM auth.users)), 0::bigint,
  'No profile points at a deleted account');

SELECT * FROM finish();
ROLLBACK;
