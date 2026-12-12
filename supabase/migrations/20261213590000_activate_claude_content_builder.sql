-- Activation (2026-12-11 UTC, owner in chat: "Turn on the switches and run
-- the smoke test", in the Claude content builder session) of the master
-- switch ai.claude and of ai.claude_content_builder, both seeded off in
-- 20261213580000 (#642). The owner had earlier decided: one shared budget for
-- every Claude use, a switch per use, and the API used mainly for content
-- generation (docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md §9).
--
-- What this turns on: the owner-run builder only. Submitting a batch still
-- needs the service-role key (the claude-builder Edge Function's database
-- functions are granted to the service role alone) and a run of the
-- approval-gated workflow .github/workflows/claude-builder.yml. Every batch
-- reserves its worst case under the shared ceiling ($80 a credit cycle)
-- before it is sent.
--
-- What it does not turn on: free AI on Claude still needs ai.managed and
-- ai.managed_claude, which stay OFF. Learners see nothing new.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, one audit row each. actor_id is NULL because a migration
-- has no signed-in admin. Only rows still OFF are touched, so re-running is a
-- no-op. Turning either off again goes through the admin UI and stops new
-- batches at once; results of batches already sent can still be collected.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key IN ('ai.claude', 'ai.claude_content_builder')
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
       'Owner-approved activation 2026-12-11 ("Turn on the switches and run the smoke test", in the '
       'Claude content builder session); owner-run batches only, shared $80 ceiling; free AI on Claude '
       'stays OFF (ai.managed, ai.managed_claude); stays labelled Experimental (migration 20261213590000)'
FROM before b JOIN changed USING (feature_key);
