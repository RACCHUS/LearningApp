-- Activation (2026-12-02, owner: "Yes, make it live") of
-- account.self_service_deletion: a signed-in person or guest may permanently
-- delete their own account from Settings (20261203020000, #478).
--
-- What the function checks and what a deletion removes are unchanged. Both are
-- described in docs/analytics/ANA_007_ELIGIBILITY_AND_ERASURE.md.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row. actor_id is NULL because a migration has
-- no signed-in admin. Only a row still OFF is touched, so re-running is a
-- no-op. Turning it off again goes through the admin UI.
WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'account.self_service_deletion'
    AND c.enabled = false
  FOR UPDATE
),
changed AS (
  UPDATE private.site_feature_controls c
  SET release_ready = true,
      enabled = true,
      revision = b.revision + 1,
      updated_at = now()
  FROM before b
  WHERE c.feature_key = b.feature_key
  RETURNING c.feature_key
)
INSERT INTO private.site_feature_change_audit
  (feature_key, actor_id, prior_enabled, next_enabled, prior_maturity,
   next_maturity, previous_revision, new_revision, reason)
SELECT b.feature_key, NULL, b.enabled, true, b.maturity, b.maturity,
       b.revision, b.revision + 1,
       'Owner-approved activation 2026-12-02 after local verification as guest and registered account (migration 20261203040000)'
FROM before b
JOIN changed USING (feature_key);
