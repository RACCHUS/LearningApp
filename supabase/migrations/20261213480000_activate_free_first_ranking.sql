-- Activation (2026-12-10 UTC, owner: "approve FIO-9 wording", then "Yes,
-- turn on") of content.free_first_ranking, built and deployed with its switch
-- off in 20261213430000 (#620): "Best free ways to learn this" on a goal page
-- and the plan card's Start here (figure-it-out plan FIO-9, §6). The owner
-- approved the words in plan §15.2 the same day. The Modern States CLEP
-- courses it ranks first were approved by an independent AI review (#622).
--
-- A client switch over public data: the list is ranked on the device from the
-- shipped catalog and the public Coverage Matrix, and nothing is written.
-- Free ways only; a course that pays the exam fee first, then coverage, who
-- made and checked it, practice and captions; ours leads only when it scores
-- better. While it is on, "Other ways to study this" is hidden and Start
-- Learning is our entry's button.
--
-- Deploy only after the web release that carries #620 and #622 is live, so
-- the switch never shows learners an app without the list.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, one audit row. actor_id is NULL because a migration has no
-- signed-in admin. Only a row still OFF is touched, so re-running is a no-op.
-- Turning it off again goes through the admin UI and costs nothing: the goal
-- page goes back to Start Learning and Other ways to study this. It stays
-- labelled Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'content.free_first_ranking'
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
       'Owner-approved activation 2026-12-10 ("approve FIO-9 wording", then "Yes, turn on"; figure-it-out plan section 15.2); the app side is in the live web release; stays labelled Experimental (migration 20261213480000)'
FROM before b JOIN changed USING (feature_key);
