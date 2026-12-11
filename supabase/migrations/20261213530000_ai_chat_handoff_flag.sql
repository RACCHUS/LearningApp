-- Help me figure it out: ask an AI chat about this (plan
-- LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09.md §9, §16, step FIO-12).
--   * a fixed prompt the learner copies into ChatGPT, Gemini or Claude; the
--     app never calls an AI and sends nothing to those services;
--   * the learner may paste the answer back; only its fixed headings are
--     read, on the device, into a card labelled "not checked by LearningApp".
-- The pasted answer stays on the device and nothing new is written, so like
-- learning.goal_finder (20261213400000) this switch only decides whether the
-- app offers it. Its only server write is the existing resource nomination,
-- which keeps its own gate (content.resource_nominations). Adults only, never
-- on a child's profile. Default OFF until the walk with real people (FIO-8)
-- and the owner's yes to the words.
INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
  ('learning.ai_chat_handoff', 'Ask an AI chat (Help me figure it out)', 'Learning',
   'release', false, 'experimental', false,
   'Help me figure it out offers Ask an AI chat about this: a fixed prompt to copy into ChatGPT, Gemini or Claude, and a reader for the pasted answer that shows its fixed headings as a plan card marked not checked by LearningApp, with Study it alongside, Make it into a lesson and the existing suggestions to the maintainers. Adults only, never on a child''s profile. No AI call and nothing sent; the pasted answer stays on the device. Off: the button is not shown')
ON CONFLICT (feature_key) DO NOTHING;
