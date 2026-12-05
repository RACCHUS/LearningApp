-- Activation (2026-12-05 UTC, owner: "Yes, turn it on") of
-- learning.lesson_comparisons: someone who opted in to analytics may get one of
-- two reviewed versions of a lesson, picked at random (20261213020000, #537).
--
-- On its own this changes no lesson. A version is given out only after an
-- administrator starts a comparison, and none has been started.
-- Rules and limits: docs/analytics/ANA_205_LESSON_COMPARISONS.md.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row. actor_id is NULL because a migration has
-- no signed-in admin. Only a row still OFF is touched, so re-running is a
-- no-op. Turning it off again goes through the admin UI.
WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'learning.lesson_comparisons'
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
       'Owner-approved activation 2026-12-05 after local verification as administrator, opted in, not opted in and signed out; stays labelled Experimental (migration 20261213040000)'
FROM before b
JOIN changed USING (feature_key);
