-- Résumé builder (plan LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md
-- §5, step NS-3). The résumé is kept in the learner's browser only: there is
-- no table, function, bucket or sync for it, and
-- supabase/tests/resume_builder_device_only_test.sql fails if one appears.
-- So, like learning.avatar_customizer (20261115020000), this switch only
-- decides whether the app offers the builder. Default OFF until the owner
-- approves its words and the privacy-policy sentence.
INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
  ('learning.resume_builder', 'Résumé builder (this browser only)', 'Learning',
   'release', false, 'experimental', false,
   'Lets learners, guests and teens included, write a résumé and export it as PDF, Word, text or JSON Resume. Stored in this browser only; never sent to the server. Hidden on children''s profiles. No analytics')
ON CONFLICT (feature_key) DO NOTHING;
