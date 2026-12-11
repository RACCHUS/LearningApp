-- Activation (2026-12-11 UTC, owner: "Approve and turn on", answering
-- "Approve FIO-12's 'Ask an AI chat' words?" in the LearningApp session) of
-- learning.ai_chat_handoff, seeded off in 20261213530000 (#631): "Ask an AI
-- chat about this" on the Help me figure it out plan card (figure-it-out plan
-- FIO-12, section 9). The same yes approved the words in plan section 15.7,
-- including the prompt the learner copies, as built.
--
-- A client switch: the learner copies the prompt into an AI chat themselves,
-- and the pasted answer is read and kept in the browser only, so nothing is
-- written to the server (ai_chat_handoff_flag_test checks that no AI-chat
-- table, function or bucket exists). The page also needs learning.goal_finder
-- and is never shown on a child's profile or a child's run; the learner
-- confirms they are 18 or older first. Suggesting a source goes through the
-- existing nominate_learner_resource, which keeps its own switches.
--
-- Deploy only after the web release that carries #631 (FIO-12) is live, so
-- the switch never points at a missing page.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, one audit row. actor_id is NULL because a migration has no
-- signed-in admin. Only a row still OFF is touched, so re-running is a no-op.
-- Turning it off again goes through the admin UI and costs nothing: the plan
-- card loses the button and the page says it is not available. It stays
-- labelled Experimental.

WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key = 'learning.ai_chat_handoff'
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
       'Owner-approved activation 2026-12-11 ("Approve and turn on", answering "Approve FIO-12''s ''Ask an AI chat'' words?"; figure-it-out plan section 15.7); the app side is in the live web release; adults only, never on a child''s profile; stays labelled Experimental (migration 20261213550000)'
FROM before b JOIN changed USING (feature_key);
