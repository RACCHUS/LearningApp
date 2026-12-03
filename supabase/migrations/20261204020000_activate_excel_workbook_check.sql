-- Activation (2026-12-02, owner: "Yes, switch on") of
-- learning.excel_workbook_check: a signed-in learner may upload the Budget
-- practice workbook and have its total formula checked (20261204010000, #491).
-- The owner was told before approving that the workbook is read inside the
-- Edge Function rather than in a separate isolated worker.
--
-- What the check does, what it keeps and its known limits are unchanged and
-- are described in docs/product/EXCEL_WORKBOOK_CHECK.md. In particular the
-- workbook is read inside the Edge Function and is never stored.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row. actor_id is NULL because a migration has
-- no signed-in admin. Only a row still OFF is touched, so re-running is a
-- no-op. Turning it off again goes through the admin UI.
WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'learning.excel_workbook_check'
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
       'Owner-approved activation 2026-12-02 after local verification as guest and registered account; stays labelled Experimental (migration 20261204020000)'
FROM before b
JOIN changed USING (feature_key);
