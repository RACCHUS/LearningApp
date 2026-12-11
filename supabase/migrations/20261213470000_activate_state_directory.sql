-- Activation (2026-12-10 UTC, owner: "Approve the state directory words, turn
-- it on") of content.state_directory, seeded OFF in 20261213460000: the
-- "Your state" picker on Paying for school, Training & apprenticeships and the
-- Put it to use pages, and every state's own offices in the pathway
-- directory (next steps plan section 17). The owner approved the words the
-- same day. The state is kept on the device only, so no privacy change.
--
-- Release order: with the switch on, a read that names no state returns only
-- the nationwide sections, so an app from before 20261213460000 (which sends
-- no state and has no picker) stops showing Florida's sections. Ship the web
-- release that carries the picker together with this migration.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, one audit row. actor_id is NULL because a migration has no
-- signed-in admin. Only a row still OFF is touched, so re-running is a no-op.
-- Turning it off again goes through the admin UI and costs nothing: the
-- picker hides and the directory is the nationwide and Florida sections, as
-- before. It stays labelled Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'content.state_directory'
    AND c.enabled = false
  FOR UPDATE
),
changed AS (
  UPDATE private.site_feature_controls c
  SET release_ready = true, enabled = true, revision = b.revision + 1, updated_at = now()
  FROM before b WHERE c.feature_key = b.feature_key
  RETURNING c.feature_key
)
INSERT INTO private.site_feature_change_audit
  (feature_key, actor_id, prior_enabled, next_enabled, prior_maturity,
   next_maturity, previous_revision, new_revision, reason)
SELECT b.feature_key, NULL, b.enabled, true, b.maturity, b.maturity,
       b.revision, b.revision + 1,
       'Owner-approved activation 2026-12-10 ("Approve the state directory words, turn it on", next steps plan section 17); stays labelled Experimental (migration 20261213470000)'
FROM before b JOIN changed USING (feature_key);
