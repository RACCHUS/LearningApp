-- Activation (2026-12-08 UTC, owner: "Approve both") of two next-steps
-- features that were built with their switches off:
--   * learning.job_search_guide: the *Getting the job* lesson in
--     Library -> Discover -> Next steps (NS-2, 20261213260000, #583).
--   * learning.resume_builder: the Résumé entry in Your Learning (NS-3,
--     20261213270000, #585).
-- The owner approved both sets of learner texts and the résumé sentence in
-- the privacy policy (§2.3) the same day.
--
-- The app side of both is in the live web release (main 22e6e1c7) before
-- this runs. The lesson lives only in the database: the sync_gated_lessons
-- trigger on private.site_feature_controls publishes it when its switch turns
-- on. The résumé stays in the learner's browser; there is nothing on the
-- server to publish. Both stay hidden on a child's profile.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row per switch. actor_id is NULL because a
-- migration has no signed-in admin. Only a row still OFF is touched, so
-- re-running is a no-op. Turning either off again goes through the admin UI;
-- that hides the lesson again (nobody's progress is deleted) and hides the
-- Résumé entry (a résumé already saved stays on the device and can still be
-- deleted from Settings). Both stay labelled Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key IN ('learning.job_search_guide', 'learning.resume_builder')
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
       'Owner-approved activation 2026-12-08 ("Approve both": the learner texts and, for the résumé, the privacy-policy sentence); the app side is in the live web release; stays labelled Experimental (migration 20261213290000)'
FROM before b JOIN changed USING (feature_key);
