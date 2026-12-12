-- Activation (2026-12-12 UTC, owner: "Approve and turn on", in the GJ-4
-- session, and "Approve both", in the figure-it-out session, after seeing the
-- words table and the plan) of content.pay_and_demand, seeded off in
-- 20261213630000 (#656): typical pay (BLS OEWS national median, May 2025)
-- and projected job openings (BLS Employment Projections 2025-35) on the job
-- page, job cards, the goal page's career list and the Help me figure it out
-- plan card (GJ-4, docs/product/CHOOSING_GOALS_AND_AFTER_LEARNING.md Part 4A). The same yes
-- approved the words in Part 4A, as built.
--
-- The data is already in production (BLS pay import run 48971540029, owner
-- yes 2026-12-12: wages release 1, 843 occupations; projections release 2,
-- 831 occupations). The only read, public.get_pay_and_demand, checks this
-- switch before any table is read; it never returns pay to a teen or younger
-- (private.manager_age_band), and the client also hides it on a child's
-- profile. The private tables stay closed to anon and authenticated
-- (pay_and_demand_test checks the bypasses and the teen rule).
--
-- Either deploy order is safe: a web build without #656 (GJ-4) never calls
-- the read, so turning this on first shows nothing until the web release that
-- carries the cards is live.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, one audit row. actor_id is NULL because a migration has no
-- signed-in admin. Only a row still OFF is touched, so re-running is a no-op.
-- Turning it off again goes through the admin UI and costs nothing: the read
-- returns nothing before touching a table and the cards draw nothing. It
-- stays labelled Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'content.pay_and_demand'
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
       'Owner-approved activation 2026-12-12 ("Approve and turn on", in the GJ-4 session, and "Approve both", in the figure-it-out session; CHOOSING_GOALS_AND_AFTER_LEARNING.md Part 4A words); data imported by run 48971540029; pay never shown to under-18s; the cards ship in the web release carrying #656; stays labelled Experimental (migration 20261213640000)'
FROM before b JOIN changed USING (feature_key);
