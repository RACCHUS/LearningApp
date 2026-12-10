-- Help me figure it out: the read-and-tap interview (plan
-- LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09.md §3, §5.1, §5.2, step FIO-2).
--   * fixed questions from content/figure_it_out/question_map.json, which
--     ships with the app; six taps at most, checked in CI;
--   * a plan card built on the device from the answers, the public catalog
--     and the O*NET job lists that ship with the app.
-- Answers stay on the device and nothing is written, so like
-- learning.resume_from_app (20261213300000) this switch only decides whether
-- the app shows the interview. Off: today's Help me figure it out screen.
-- Default OFF until the walk with real people (FIO-8) and the owner's yes.
INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
  ('learning.goal_finder', 'Help me figure it out (interview)', 'Learning',
   'release', false, 'experimental', false,
   'Help me figure it out as a short interview: where you are, what you want, where you are with it now, then a plan card with a first step. Fixed questions, at most six taps, no AI; a parent choosing for a child under 13 gets no outside links and no pay. Answers stay on the device; nothing is sent. Off: the current Help me figure it out screen')
ON CONFLICT (feature_key) DO NOTHING;
