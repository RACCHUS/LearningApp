-- The daily analytics clean-up (migration 20261209010000). pg_cron is not
-- enabled here, so the schedule itself is checked by its absence being harmless.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SET LOCAL search_path = public, extensions;
SELECT plan(13);

INSERT INTO auth.users (id, email, is_anonymous, raw_app_meta_data) VALUES
  ('a1030200-0000-4000-8000-000000000001', 'retention@example.invalid', false,
   '{"product_analytics_eligible":true}');
INSERT INTO public.moderation_roles (user_id, role) VALUES
  ('a1030200-0000-4000-8000-000000000001', 'admin');
INSERT INTO analytics.product_consents (user_id, consented) VALUES
  ('a1030200-0000-4000-8000-000000000001', true)
ON CONFLICT (user_id) DO UPDATE SET consented = true;
DELETE FROM analytics.retention_state;

CREATE FUNCTION pg_temp.retention() RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE v jsonb;
BEGIN
  PERFORM set_config('request.jwt.claims',
    '{"sub":"a1030200-0000-4000-8000-000000000001","role":"authenticated"}', true);
  PERFORM set_config('request.jwt.claim.sub', 'a1030200-0000-4000-8000-000000000001', true);
  SET LOCAL ROLE authenticated;
  v := public.get_product_analytics_operations(1)->'retention';
  RESET ROLE;
  RETURN v;
END $$;

-- Nobody but the database owner, which is who the scheduler runs as.
SELECT ok(NOT has_function_privilege(r, 'analytics.run_retention()', 'EXECUTE'), r || ' cannot run the clean-up')
  FROM unnest(ARRAY['anon', 'authenticated', 'service_role']) AS r;
SELECT ok(NOT has_table_privilege('authenticated', 'analytics.retention_state', 'SELECT')
  AND NOT has_table_privilege('anon', 'analytics.retention_state', 'SELECT'),
  'its state is not readable from the app');

SELECT is(pg_temp.retention(), '{"keep_days":90,"overdue":false,"last_run_at":null}'::jsonb,
  'before the first run the report says so');

INSERT INTO analytics.prompt_quality_events
  (user_id, event_id, received_at, pack_version, ai_label, tier, mode, outcome,
   error_code, requested, accepted, sentinel)
SELECT 'a1030200-0000-4000-8000-000000000001', gen_random_uuid(), now() - d, 'v1',
       'other', 'basic', 'quiz', 'clean', 'none', 5, 5, true
  FROM unnest(ARRAY[interval '91 days', interval '89 days']) AS d;
SELECT is(pg_temp.retention()->'overdue', 'true'::jsonb, 'an old prompt-quality event alone is overdue');

INSERT INTO analytics.product_events
  (user_id, event_id, session_id, event_name, occurred_at_client, received_at, properties, payload_sha256)
SELECT 'a1030200-0000-4000-8000-000000000001', gen_random_uuid(), gen_random_uuid(), 'surface_viewed',
       now() - d, now() - d, '{"surface":"learn"}', 'retention'
  FROM unnest(ARRAY[interval '91 days', interval '89 days']) AS d;

-- A run that leaves anything behind fails, and does not count as a run.
CREATE FUNCTION pg_temp.keep() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RETURN NULL; END $$;
CREATE TRIGGER keep BEFORE DELETE ON analytics.prompt_quality_events
  FOR EACH ROW EXECUTE FUNCTION pg_temp.keep();
SELECT throws_like('SELECT analytics.run_retention()', '%remain after the clean-up%',
  'a clean-up that leaves old events behind fails');
SELECT is(pg_temp.retention()->'last_run_at', 'null'::jsonb, 'and is not recorded as a run');
DROP TRIGGER keep ON analytics.prompt_quality_events;

SELECT lives_ok('SELECT analytics.run_retention()', 'the clean-up runs');
SELECT is((SELECT array_agg(now() - received_at) FROM analytics.product_events
            WHERE user_id = 'a1030200-0000-4000-8000-000000000001'),
  ARRAY[interval '89 days'], 'product events past 90 days are gone, newer ones stay');
SELECT is((SELECT array_agg(now() - received_at) FROM analytics.prompt_quality_events
            WHERE user_id = 'a1030200-0000-4000-8000-000000000001'),
  ARRAY[interval '89 days'], 'and so are prompt-quality events');
SELECT ok((pg_temp.retention()->>'last_run_at')::timestamptz = now()
  AND pg_temp.retention()->'overdue' = 'false'::jsonb, 'the report shows when it last finished');

UPDATE analytics.retention_state SET last_run_at = now() - interval '3 days';
SELECT analytics.run_retention();
SELECT is((SELECT array_agg(last_run_at) FROM analytics.retention_state), ARRAY[now()],
  'a later run moves the time on and keeps one row');

SELECT * FROM finish();
ROLLBACK;
