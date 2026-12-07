-- Activation (2026-12-07 UTC, owner: "Yes, after release") of Manager mode for
-- the family: people.manager_mode (People in Progress, invitations, sharing,
-- the manager summary, suggestions and notes; 20261213070000, #555) and
-- people.assignments_in_learn (a suggestion beside Learn's next action; the app
-- side shipped in #556 and is in the live web release).
--
-- On its own this shares nothing. Nobody's progress is visible to anyone until
-- they start or join a group and choose to share; under-18s share only with a
-- parent or guardian in the group.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row per switch. actor_id is NULL because a
-- migration has no signed-in admin. Only a row still OFF is touched, so
-- re-running is a no-op. Turning either off again goes through the admin UI;
-- that keeps every group and share, it only stops reads and writes.
WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key IN ('people.manager_mode', 'people.assignments_in_learn')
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
       'Owner-approved activation 2026-12-07 after the web release with #556 and a local walk as adults, a teen, an outsider and a guest; stays labelled Experimental (migration 20261213100000)'
FROM before b
JOIN changed USING (feature_key);
