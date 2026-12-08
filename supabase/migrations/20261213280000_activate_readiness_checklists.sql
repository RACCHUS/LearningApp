-- Activation (2026-12-08 UTC, owner: "Turn them on") of the readiness
-- checklists on the goal page (next-steps plan NS-1, 20261213250000, #582).
-- The owner approved the learner texts the same day ("Texts approved").
--
-- The app side is in the live web release (main 22e6e1c7) before this runs.
-- Ticks stay on the learner's device and never count toward readiness; the
-- card is hidden on a child's profile whatever this switch says.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row. actor_id is NULL because a migration
-- has no signed-in admin. Only a row still OFF is touched, so re-running is a
-- no-op. Turning it off again goes through the admin UI; that hides the card
-- and the server read returns nothing, and nothing is deleted.
WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'learning.readiness_checklists'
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
       'Owner-approved activation 2026-12-08 after the web release with #582 and a local walk as a visitor and a signed-in learner; texts approved the same day; stays labelled Experimental (migration 20261213280000)'
FROM before b
JOIN changed USING (feature_key);
