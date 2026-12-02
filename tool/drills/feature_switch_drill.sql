-- FLAG-008: switch-off and switch-on drill for the feature registry.
--
-- Synthetic: it runs inside one transaction that is ROLLED BACK, so it leaves
-- no trace. It uses the real functions the admin panel and the server gates
-- use. Target: `ai.managed` (free AI), because its gate is one call with no
-- provider behind it here: ai_managed_admit refuses with code 'off' while the
-- switch is OFF and admits while it is ON. No provider is called.
--
-- Run on a local database:
--   docker exec -i supabase_db_LearningApp psql -U postgres -d postgres -At \
--     < tool/drills/feature_switch_drill.sql
-- Each check prints one line starting with its step number. The line before
-- the final ROLLBACK says DRILL PASS or DRILL FAIL. Steps are explained in
-- docs/deployment/FEATURE_SWITCH_RUNBOOK.md.
\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('f1a60008-0000-4000-8000-000000000001', 'drill-admin@example.invalid'),
  ('f1a60008-0000-4000-8000-000000000002', 'drill-learner@example.invalid')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.users (id, email) VALUES
  ('f1a60008-0000-4000-8000-000000000001', 'drill-admin@example.invalid'),
  ('f1a60008-0000-4000-8000-000000000002', 'drill-learner@example.invalid')
ON CONFLICT (id) DO NOTHING;
INSERT INTO public.moderation_roles (user_id, role, granted_by)
VALUES ('f1a60008-0000-4000-8000-000000000001', 'admin', 'f1a60008-0000-4000-8000-000000000001')
ON CONFLICT (user_id) DO UPDATE SET role = 'admin';

CREATE TEMP TABLE drill_log (step int, what text, expected text, got text) ON COMMIT DROP;
GRANT ALL ON drill_log TO authenticated, anon;

-- Start from a known state: OFF, whatever the database had.
UPDATE private.site_feature_controls SET enabled = false WHERE feature_key = 'ai.managed';
UPDATE private.ai_managed_settings SET paused_until = NULL, pause_reason = NULL;

-- 1. OFF refuses, and counts nothing.
INSERT INTO drill_log SELECT 1, 'OFF: a request is refused before any provider call', 'off',
  public.ai_managed_admit('f1a60008-0000-4000-8000-000000000002') ->> 'code';

-- 2. Someone who is not an admin cannot switch it on.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'f1a60008-0000-4000-8000-000000000002', true);
DO $$
BEGIN
  PERFORM public.admin_set_site_feature('ai.managed', true, 'experimental',
    0, 'FLAG-008 drill: learner tries to enable');
  INSERT INTO drill_log VALUES (2, 'a learner cannot switch a feature on', 'refused', 'ALLOWED');
EXCEPTION WHEN SQLSTATE '42501' THEN
  INSERT INTO drill_log VALUES (2, 'a learner cannot switch a feature on', 'refused', 'refused');
END $$;

-- 3. The admin switches it ON with a reason (staged enable).
SELECT set_config('request.jwt.claim.sub', 'f1a60008-0000-4000-8000-000000000001', true);
CREATE TEMP TABLE drill_rev ON COMMIT DROP AS
  SELECT (f ->> 'revision')::bigint AS revision
  FROM jsonb_array_elements(public.admin_list_site_features()) f
  WHERE f ->> 'feature_key' = 'ai.managed';
INSERT INTO drill_log SELECT 3, 'admin switches ON with a reason', 'true',
  public.admin_set_site_feature('ai.managed', true, 'experimental',
    (SELECT revision FROM drill_rev), 'FLAG-008 drill: staged enable') ->> 'enabled';
RESET ROLE;

-- 4. ON admits one request, and the public snapshot agrees.
INSERT INTO drill_log SELECT 4, 'ON: one request is admitted', 'true',
  public.ai_managed_admit('f1a60008-0000-4000-8000-000000000002') ->> 'ok';
INSERT INTO drill_log SELECT 4, 'ON: the snapshot the app reads says enabled', 'true',
  public.get_site_feature_snapshot() #>> '{ai.managed,enabled}';

-- 5. Emergency OFF from the panel.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'f1a60008-0000-4000-8000-000000000001', true);
INSERT INTO drill_log SELECT 5, 'admin switches OFF with a reason', 'false',
  public.admin_set_site_feature('ai.managed', false, 'experimental',
    (SELECT revision + 1 FROM drill_rev), 'FLAG-008 drill: emergency off') ->> 'enabled';

-- 6. A second admin tab holding the old revision cannot switch it back on.
DO $$
BEGIN
  PERFORM public.admin_set_site_feature('ai.managed', true, 'experimental',
    (SELECT revision + 1 FROM drill_rev), 'FLAG-008 drill: stale tab re-enables');
  INSERT INTO drill_log VALUES (6, 'a stale panel cannot undo the switch-off', 'refused', 'ALLOWED');
EXCEPTION WHEN SQLSTATE '40001' THEN
  INSERT INTO drill_log VALUES (6, 'a stale panel cannot undo the switch-off', 'refused', 'refused');
END $$;

-- 7. A feature that is not release-ready cannot be switched on from the panel.
DO $$
BEGIN
  PERFORM public.admin_set_site_feature('support.donations', true, 'experimental',
    (SELECT (f ->> 'revision')::bigint
       FROM jsonb_array_elements(public.admin_list_site_features()) f
      WHERE f ->> 'feature_key' = 'support.donations'),
    'FLAG-008 drill: enable an unready key');
  INSERT INTO drill_log VALUES (7, 'an unready feature cannot be switched on', 'refused', 'ALLOWED');
EXCEPTION WHEN SQLSTATE '42501' THEN
  INSERT INTO drill_log VALUES (7, 'an unready feature cannot be switched on', 'refused', 'refused');
END $$;
RESET ROLE;

-- 8. OFF takes effect on the very next request.
INSERT INTO drill_log SELECT 8, 'after OFF: the next request is refused', 'off',
  public.ai_managed_admit('f1a60008-0000-4000-8000-000000000002') ->> 'code';
INSERT INTO drill_log SELECT 8, 'after OFF: the snapshot says disabled', 'false',
  public.get_site_feature_snapshot() #>> '{ai.managed,enabled}';

-- 9. Both changes are in the audit trail with who, when and why.
INSERT INTO drill_log SELECT 9, 'audit rows for the drill, with reasons', '2',
  count(*)::text FROM private.site_feature_change_audit
  WHERE feature_key = 'ai.managed' AND reason LIKE 'FLAG-008 drill:%'
    AND actor_id = 'f1a60008-0000-4000-8000-000000000001';

-- 10. Break-glass: the panel is unreachable, the database is not. The owner
-- switches OFF in the SQL editor. Re-enable from the panel first, then cut.
UPDATE private.site_feature_controls SET enabled = true WHERE feature_key = 'ai.managed';
UPDATE private.site_feature_controls
   SET enabled = false, revision = revision + 1, updated_at = now()
 WHERE feature_key = 'ai.managed';
INSERT INTO drill_log SELECT 10, 'break-glass SQL OFF: the next request is refused', 'off',
  public.ai_managed_admit('f1a60008-0000-4000-8000-000000000002') ->> 'code';

SELECT format('%s. %s: expected %s, got %s  [%s]', step, what, expected, got,
              CASE WHEN expected = got THEN 'ok' ELSE 'FAIL' END)
  FROM drill_log ORDER BY step, what;
SELECT CASE WHEN bool_and(expected = got) AND count(*) = 12
            THEN 'DRILL PASS: 12 of 12 checks'
            ELSE format('DRILL FAIL: %s of %s checks passed (12 expected)',
                        count(*) FILTER (WHERE expected = got), count(*)) END
  FROM drill_log;

ROLLBACK;
