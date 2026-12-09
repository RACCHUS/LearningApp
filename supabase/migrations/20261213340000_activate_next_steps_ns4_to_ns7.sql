-- Activation (2026-12-08 UTC, owner: "Yes for learner texts") of the
-- next-steps features built with their switches off:
--   * learning.resume_from_app: résumé lines from what the learner studied,
--     O*NET job words and the job-ad comparison (NS-4, 20261213300000, #588).
--   * content.schools_and_programs: College Scorecard programs in Next steps
--     and "Programs that lead here" on occupation pages (NS-5,
--     20261213310000, #589; release 1 imported 2026-12-08).
--   * content.pathway_directory: Paying for school (NS-6, 20261213320000,
--     #590) and Training & apprenticeships with the occupation page's
--     training, license and certification links (NS-7, 20261213330000, #591).
-- The owner approved all their learner texts the same day.
--
-- The app side is in the live web release before this runs. Every one stays
-- hidden on a child's profile; Scorecard pay figures stay hidden for a
-- stated age under 18 (the server leaves them out).
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row per switch. actor_id is NULL because a
-- migration has no signed-in admin. Only a row still OFF is touched, so
-- re-running is a no-op. Turning any of them off again goes through the admin
-- UI and costs nothing: the screens hide and the reads return empty. All
-- stay labelled Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key IN ('learning.resume_from_app', 'content.schools_and_programs',
                          'content.pathway_directory')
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
       'Owner-approved activation 2026-12-08 ("Yes for learner texts", next steps NS-4 to NS-7); the app side is in the live web release; stays labelled Experimental (migration 20261213340000)'
FROM before b JOIN changed USING (feature_key);
