-- Activation (2026-12-10 UTC, owner: "Approved the date tools and
-- privacy-policy changes. Can turn date tools on.") of learning.date_tools,
-- seeded OFF in 20261213420000: Remind me and Add to calendar next to checked
-- dates (the FAFSA, Florida aid, Bright Futures and every state's FAFSA date),
-- repeating renewal reminders with 2 and 3 month lead times, Remind me to
-- renew in What I've learned, and a calendar-only card on Settings > Reminders
-- for guests. The owner approved the words (next steps plan decision 14) and
-- the privacy policy changes (decision 15, now in docs/legal/PRIVACY_POLICY.md
-- §2.1) the same day.
--
-- Safe before or after the web release that carries 20261213420000: the
-- older app never reads this key, and the server only starts accepting
-- repeats and 60/90-day lead times, which that app never sends.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, one audit row. actor_id is NULL because a migration has no
-- signed-in admin. Only a row still OFF is touched, so re-running is a no-op.
-- Turning it off again goes through the admin UI and costs nothing: the
-- buttons hide, repeats and long lead times are refused, and saved repeating
-- dates are kept but not moved on. It stays labelled Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'learning.date_tools'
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
       'Owner-approved activation 2026-12-10 (date tools words, privacy policy changes and "Can turn date tools on", next steps plan section 16); stays labelled Experimental (migration 20261213430000)'
FROM before b JOIN changed USING (feature_key);
