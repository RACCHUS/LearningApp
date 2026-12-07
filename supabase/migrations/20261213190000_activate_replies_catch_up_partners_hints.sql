-- Activation (2026-12-07 UTC, owner: "Approve all four") of four switches that
-- were built and deployed OFF:
--   people.note_replies       - short replies to a note, with report and block
--                               (Manager mode Phase 4, 20261213130000, #567).
--   learning.return_catch_up  - a short catch-up of at most 10 reviews after a
--                               week or more away (Phase 6, 20261213160000, #566).
--   people.study_partners     - opt-in study partners for adults, per course,
--                               with report and block (Phase 8, 20261213170000,
--                               #569).
--   learning.hints            - "Show a hint" on lesson practice questions
--                               (Phase 6, #566), after the independent AI review
--                               of every pairing in content/hints/practice_hints.json
--                               (content/hints/reviews/2026-12-07/).
--
-- The owner approved the learner-facing wording of #567, #566 and #569 with
-- this answer. The live web release carries the app side of all four before
-- this runs.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row per switch. actor_id is NULL because a
-- migration has no signed-in admin. Only a row still OFF is touched, so
-- re-running is a no-op. Turning any of them off again goes through the admin
-- UI; that deletes nothing, it only stops the reads and writes.
WITH before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  WHERE c.feature_key IN ('people.note_replies', 'learning.return_catch_up',
                          'people.study_partners', 'learning.hints')
    AND c.enabled = false
  FOR UPDATE
),
changed AS (
  UPDATE private.site_feature_controls c
  SET release_ready = true,
      enabled = true,
      revision = b.revision + 1,
      updated_at = now()
  FROM before b
  WHERE c.feature_key = b.feature_key
  RETURNING c.feature_key
)
INSERT INTO private.site_feature_change_audit
  (feature_key, actor_id, prior_enabled, next_enabled, prior_maturity,
   next_maturity, previous_revision, new_revision, reason)
SELECT b.feature_key, NULL, b.enabled, true, b.maturity, b.maturity,
       b.revision, b.revision + 1,
       'Owner-approved activation 2026-12-07 ("Approve all four") after the web release with #566, #567 and #569; stays labelled Experimental (migration 20261213190000)'
FROM before b
JOIN changed USING (feature_key);
