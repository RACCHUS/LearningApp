-- Activation (2026-11-30, owner: "You can turn on anything that seems ready
-- so we can test") of two switches that were built, tested and seeded OFF:
--
--   content.resource_nominations   a learner may suggest one of their own
--                                  outside resources for the catalog
--                                  (companion plan v1.0 EX-5; migration
--                                  20261130030000, #455)
--   learning.auto_gap_suggestions  rule-based, dismissible suggestions from a
--                                  learner's own wrong answers (master plan
--                                  v2.6 PR-D; registry row 20261112050000;
--                                  #237, #320, #322)
--
-- What each was waiting for:
--
-- * Suggestions for the catalog waited only on the owner's decision, because
--   they send learner-typed names and links to a queue only the owner works.
--   Nothing is published by a suggestion or by accepting one.
--
-- * Gap suggestions waited on a review of the misconception labels. The
--   labels were reviewed on 2026-11-30 BY AN AI MODEL, NOT BY A PERSON
--   (operating decision D-16: AI review, honestly labelled). All 21 labelled
--   wrong answers in content/bridges were recomputed from the mistake their
--   label names and match; test/models/bridge_misconception_labels_test.dart
--   keeps that true in CI. `evidence.human_reviewed` in the Bridge files is
--   unchanged (false).
--
-- Both were verified in a real browser on the local stack, as a guest and
-- signed in, before this migration.
--
-- Left OFF on purpose: ai.managed (needs the owner's own Gemini key),
-- learning.community_qa, learning.answer_revisions and
-- learning.educator_profiles (the owner's 2026-11-17 decision ties them to a
-- Community Q&A decision), and every switch that involves money, an outside
-- account or the hard-disabled BYOK latch.
--
-- Mirrors public.admin_set_site_feature: release-ready plus enabled, the
-- revision bumped, and one audit row per change. actor_id is NULL because a
-- migration has no signed-in admin. Only rows still OFF are touched, so
-- re-running is a no-op. Turning either off again goes through the admin UI.
WITH targets(feature_key) AS (
  VALUES ('content.resource_nominations'),
         ('learning.auto_gap_suggestions')
),
before AS (
  SELECT c.feature_key, c.enabled, c.maturity, c.revision
  FROM private.site_feature_controls c
  JOIN targets t USING (feature_key)
  WHERE c.enabled = false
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
       'Owner-approved activation 2026-11-30 after local verification as guest and signed in (migration 20261130040000)'
FROM before b
JOIN changed USING (feature_key);
