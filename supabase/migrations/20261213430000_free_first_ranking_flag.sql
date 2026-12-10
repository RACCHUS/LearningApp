-- Best free ways to learn a goal (plan
-- LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09.md §6, step FIO-9).
--   * one ranked list on the goal page and the plan card: our own lessons
--     scored on the same measures as reviewed outside courses;
--   * free only; a course that pays the official exam fee counts first
--     (Modern States for CLEP, §6.4), then coverage, who made and checked it,
--     practice and captions; pay, partnerships and popularity never count.
-- The list is built on the device from the catalog that ships with the app
-- and the public Coverage Matrix, and nothing is written, so like
-- content.resource_recommendations this switch only decides whether the app
-- shows it. Off: Start Learning and "Other ways to study this" as today.
-- Default OFF until the owner says yes to the new words.
INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
  ('content.free_first_ranking', 'Best free ways to learn this', 'Content',
   'release', false, 'experimental', false,
   'Client feature: a goal page opens with one ranked list of free ways to learn it, LearningApp''s lessons scored alongside reviewed outside courses; a course that pays the official exam fee first, then coverage, maker and checks, practice; paid resources never listed; no paid placement. Off: Start Learning and Other ways to study this')
ON CONFLICT (feature_key) DO NOTHING;
