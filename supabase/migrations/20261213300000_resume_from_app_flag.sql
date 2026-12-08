-- Résumé help from the app (plan LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md
-- §5.2, step NS-4), inside the résumé builder:
--   * lines about goals studied here ("Studied ...: 12 of 40 topics practiced"),
--     from the readiness reads the app already makes;
--   * skill and task words for a job from the O*NET 31.0 Database, shipped
--     with the app (assets/onet/onet_31_0_job_words.json) and searched on the
--     device, so the job a learner looks up is never sent anywhere;
--   * a comparison with a pasted job ad, in memory, never saved.
-- Nothing reaches the server, so like learning.resume_builder (20261213270000)
-- this switch only decides whether the app offers it. Default OFF until the
-- owner approves its words.
INSERT INTO private.site_feature_controls
  (feature_key, label, category, kind, enabled, maturity, release_ready, description)
VALUES
  ('learning.resume_from_app', 'Résumé help from the app', 'Learning',
   'release', false, 'experimental', false,
   'Inside the résumé builder: suggested lines about goals studied in LearningApp, O*NET skill and task words for a job, and a comparison with a pasted job ad. All on the device; nothing is sent. Hidden wherever the résumé builder is hidden')
ON CONFLICT (feature_key) DO NOTHING;
