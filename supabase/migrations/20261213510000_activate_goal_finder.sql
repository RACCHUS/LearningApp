-- Activation (2026-12-11 UTC, owner: "I approve switch on", typed in the
-- FIO-5 and FIO-11 sessions and confirmed in the figure-it-out session as
-- "Turn on after FIO-4 merges") of learning.goal_finder, seeded off in
-- 20261213400000 (#616): "Help me figure it out", the read-and-tap
-- interview that ends in a plan card, with Your plans, the ways in, deep
-- dives and hand-offs, the pictures path's "What do you want to do?" and our
-- own checks (figure-it-out plan FIO-1 to FIO-5 and FIO-11). The same yes
-- approved the words in plan sections 15.1, 15.3, 15.4 and 15.5 as built and
-- stands in for the FIO-8 walk as the gate.
--
-- A client switch: answers and plans stay on the device and nothing is
-- written to the server (goal_finder_flag_test checks no goal-finder table,
-- function or bucket exists). Asking us to add a goal (FIO-6) has its own
-- switch, content.goal_finder_requests, and is not turned on here.
--
-- Deploy only after the web release that carries #627 (FIO-4) is live, so
-- the switch never shows learners part of the interview.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, one audit row. actor_id is NULL because a migration has no
-- signed-in admin. Only a row still OFF is touched, so re-running is a no-op.
-- Turning it off again goes through the admin UI and costs nothing: today's
-- goal finder screen comes back, with the FIO-0 fixes. It stays labelled
-- Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'learning.goal_finder'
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
       'Owner-approved activation 2026-12-11 ("I approve switch on", confirmed as "Turn on after FIO-4 merges"; figure-it-out plan sections 15.1, 15.3, 15.4, 15.5, in place of the FIO-8 walk); the app side is in the live web release; stays labelled Experimental (migration 20261213510000)'
FROM before b JOIN changed USING (feature_key);
