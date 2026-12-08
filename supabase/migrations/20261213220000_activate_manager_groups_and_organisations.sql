-- Activation (2026-12-08 UTC, owner: "Phase 3 is a yes so go and you can turn
-- them on") of the two Manager mode Phase 3 switches that were built and
-- deployed OFF in 20261213210000 (#574):
--   people.group_tools    - suggest to everyone, group suggestions, roles, a
--                           parent's one-step approval, delete group.
--   people.organisations  - organisations (workplace, volunteer group, other),
--                           staff invitations and teams. Schools stay refused
--                           (`schools_later`) until Phase 7.
-- Both still need people.manager_mode, which is on (20261213100000).
--
-- With that answer the owner approved the wording listed in #574 and its terms
-- paragraph, now in docs/legal/TERMS_OF_SERVICE.md section 4. The live web
-- release carries the Phase 3 screens before this runs.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row per switch. actor_id is NULL because a
-- migration has no signed-in admin. Only a row still OFF is touched, so
-- re-running is a no-op. Turning either off again goes through the admin UI;
-- that deletes nothing, and the workplace limits (row triggers) hold either way.
WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key IN ('people.group_tools', 'people.organisations')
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
       'Owner-approved activation 2026-12-08 ("Phase 3 is a yes so go and you can turn them on") after the web release with #574 (migration 20261213220000)'
FROM before b
JOIN changed USING (feature_key);
