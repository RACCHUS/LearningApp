-- Activation (2026-12-07 UTC, owner: "Turn both on") of the content freshness
-- labels and reports for learners:
--   content.freshness_labels  - "Checked on ... by ..." lines and the "How this
--     was checked" sheet on goal pages, issuer sources, licence checklists,
--     exam reference lists and built-in FAQ answers (FR-3, 20261213080000, #559).
--   content.freshness_reports - "This looks out of date" in that sheet, for
--     visitors, guests and signed-in learners (FR-5, 20261213120000, #564).
--
-- The app side of both is in the live web release before this runs. Reports
-- store no identity for visitors and guests, only signed-in learners may add a
-- note or link, and the daily limits stay in force. Overdue facts stay visible
-- with a calm re-check note (owner decision 2026-12-06).
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row per switch. actor_id is NULL because a
-- migration has no signed-in admin. Only a row still OFF is touched, so
-- re-running is a no-op. Turning either off again goes through the admin UI;
-- that keeps every check and report, it only stops the reads and new reports.
WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key IN ('content.freshness_labels', 'content.freshness_reports')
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
       'Owner-approved activation 2026-12-07 after the web release with #559 and #564 and a local walk as a visitor, a guest, a signed-in learner and the owner; stays labelled Experimental (migration 20261213180000)'
FROM before b
JOIN changed USING (feature_key);
