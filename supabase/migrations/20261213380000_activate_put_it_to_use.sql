-- Activation (2026-12-10 UTC, owner: "1. Yes approved 2. Approved 3. Turn on")
-- of next steps NS-9 and NS-10, built and deployed with their switches off in
-- 20261213370000 (#609):
--   * learning.put_it_to_use: the Put it to use page, its Library row, Learn
--     link, Library search result and Help topic, and the ten directory
--     sections for jobs, school, licences, business and hobbies.
--   * learning.learned_items: What I've learned, the learner's own list
--     (account when signed in, this browser for a guest).
-- The owner approved the words (plan decision 8) and the privacy policy
-- sentence (decision 9, now in docs/legal/PRIVACY_POLICY.md §2.1) the same
-- day.
--
-- The app side has been in the live web release since 2026-12-09 (bundle
-- 9dbaf790). Both stay hidden on a child's profile, and the list is never
-- readiness evidence.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row per switch. actor_id is NULL because a
-- migration has no signed-in admin. Only a row still OFF is touched, so
-- re-running is a no-op. Turning either off again goes through the admin UI
-- and costs nothing: the screens hide, the new directory topics return empty
-- and saving is refused (deleting stays allowed). Both stay labelled
-- Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key IN ('learning.put_it_to_use', 'learning.learned_items')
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
       'Owner-approved activation 2026-12-10 (words, privacy sentence and "Turn on", next steps NS-9 and NS-10); the app side is in the live web release; stays labelled Experimental (migration 20261213380000)'
FROM before b JOIN changed USING (feature_key);
