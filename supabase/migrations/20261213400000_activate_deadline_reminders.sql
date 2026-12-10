-- Activation (2026-12-10 UTC, owner: "Approved the words and privacy
-- sentences, turn on reminders") of learning.deadline_reminders, built and
-- deployed with its switch off in 20261213390000 (#614): Dates to remember on
-- Settings > Reminders, linked from Put it to use. The owner approved the
-- words (next steps plan decision 11) and both privacy policy sentences
-- (decision 12, now in docs/legal/PRIVACY_POLICY.md §2.1) the same day.
--
-- Reminders still need learning.study_reminders (on since 2026-11-17) and a
-- browser the learner turned reminders on in; saving is for accounts only,
-- never a guest or a child's profile. The notification never names the date.
-- content.federal_jobs stays OFF: it waits for the owner's USAJOBS key.
--
-- Deploy only after the web release that carries #614 is live, so the
-- switch never shows learners an app without the section.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, one audit row. actor_id is NULL because a migration has no
-- signed-in admin. Only a row still OFF is touched, so re-running is a no-op.
-- Turning it off again goes through the admin UI and costs nothing: the
-- section hides, saving is refused (deleting stays allowed) and the sender
-- claims nothing. It stays labelled Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'learning.deadline_reminders'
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
       'Owner-approved activation 2026-12-10 (words, privacy sentences and "turn on reminders", next steps plan section 15.2); the app side is in the live web release; stays labelled Experimental (migration 20261213400000)'
FROM before b JOIN changed USING (feature_key);
