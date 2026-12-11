-- Activation (2026-12-11 UTC, owner: "Approve FIO-6 words and build its
-- turn-on", in the figure-it-out session) of content.goal_finder_requests,
-- seeded off in 20261213540000 (#632): "Ask us to add this" on the Help me
-- figure it out plan card, a job page with nothing to study, a goal page with
-- no lessons and a field sheet (figure-it-out plan FIO-6, sections 5.3 and
-- 5.4). The same yes approved the words in plan section 15.8, as built.
--
-- The only server write of the goal finder, public.ask_us_to_add_this, checks
-- this switch first, before any table is read; it keeps only the words and the
-- path they were asked from, refuses links, and is rate-limited per account
-- (10 a day) and for all visitors together (50 a day). The private tables stay
-- closed to anon and authenticated (goal_finder_requests_test checks the
-- bypasses, the limits and that nobody reads anyone else's requests).
--
-- Deploy only after the web release that carries #632 (FIO-6) is live, so
-- the switch never points at a missing button.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, one audit row. actor_id is NULL because a migration has no
-- signed-in admin. Only a row still OFF is touched, so re-running is a no-op.
-- Turning it off again goes through the admin UI and costs nothing: nothing
-- about it shows, the app makes no call and the server refuses requests; what
-- was asked stays on the owner's review list. It stays labelled Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'content.goal_finder_requests'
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
       'Owner-approved activation 2026-12-11 ("Approve FIO-6 words and build its turn-on", in the figure-it-out session; figure-it-out plan section 15.8); the app side is in the live web release; words and path only, rate-limited; stays labelled Experimental (migration 20261213560000)'
FROM before b JOIN changed USING (feature_key);
