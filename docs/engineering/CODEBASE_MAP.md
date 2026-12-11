# LearningApp Codebase Map

Read **one section**, not the whole file. Each section gives the owner, the contract that must not break, and the tests to run. Line numbers were verified at `06221ed`; if they have drifted, search for the named symbol and fix the section.

**How to use:** open the owner at the listed lines; read the contract before editing; run the listed tests and `flutter analyze`. Root plans, `supabase/migrations/`, `content/`, `data/` and generated files are not default reading unless a section or the task points there. Moved an owner? Update its section in the same PR.

## Navigation shell and destinations {#nav}

Three destinations (Learn, Library, Progress). Routes live in the router; the buttons live in `AppShell`.

<!-- map-ref path="lib/widgets/app_shell.dart" role="owner" lines="128-192" -->
- Owner: `lib/widgets/app_shell.dart` — NavigationRail (≥900dp) and NavigationBar destinations.
<!-- map-ref path="lib/providers/router_provider.dart" role="owner" -->
- Routes: `lib/providers/router_provider.dart` — GoRouter; `ShellRoute` wraps pages in `AppShell`. Not the place for destination UI.
<!-- map-ref path="docs/ui/navigation.md" role="policy" lines="28-28" -->
- Rule: no badge/dot/count on a top-level destination; counts inside Library/Progress are fine (`docs/ui/navigation.md` §3, B3).
<!-- map-ref path="test/widgets/direct_access_rule_test.dart" role="test" -->
- Tests: `test/widgets/direct_access_rule_test.dart` (ship gates incl. "no nav destination shows a badge"), `test/widgets/app_shell_sidebar_test.dart`.

## Learn and Next Action {#learn}

<!-- map-ref path="lib/screens/learn/learn_screen.dart" role="owner" -->
- Owner: `lib/screens/learn/learn_screen.dart`.
<!-- map-ref path="lib/services/next_action_engine.dart" role="contract" -->
- Contract: `lib/services/next_action_engine.dart` (content-neutral ranking), wired by `lib/providers/next_action_provider.dart`.
<!-- map-ref path="test/services/next_action_engine_test.dart" role="test" -->
- Tests: `test/services/next_action_engine_test.dart`, `test/providers/next_action_provider_test.dart`, `test/widgets/direct_access_rule_test.dart`.
<!-- map-ref path="lib/models/goal_finder/ai_chat_answer.dart" role="owner" -->
- FIO-12 (`learning.ai_chat_handoff`): `ai_chat_screen.dart`; tests `ai_chat_answer_test`, `figure_it_out_ai_chat_test`. FIO-6 (`content.goal_finder_requests`): `ask_us_to_add_this.dart`, `/admin/goal-requests`; tests `ask_us_to_add_this_test`, `goal_finder_requests_test.sql`. FIO-10 `data/directory/`, `topic_directory.dart`, `topic_screen.dart`.

## Library catalog and source filter {#library}

<!-- map-ref path="lib/screens/library/catalog_source.dart" role="owner" -->
- Owner: `lib/screens/library/catalog_source.dart` (`CatalogSource.shows`); picker `library_sections/category_chips.dart`.
<!-- map-ref path="lib/models/learning_target.dart" role="contract" lines="266-281" -->
- Contract: `LearningTarget.isTrustedPublic` / `sourceLabel`; server mirror is the `targets_read` RLS policy in `supabase/migrations/20261009000005_learning_target_catalog_provenance.sql` (lines 103-110).
<!-- map-ref path="test/screens/library/catalog_source_test.dart" role="test" -->
- Tests: that file, `test/widgets/library_source_filter_test.dart`, `library_create_chooser_test.dart`, `library_v2_test.dart`.
- Trap: the source filter does **not** use `scope_resolver.dart`.

## Learning contexts and scope {#scope}

<!-- map-ref path="lib/services/scope_resolver.dart" role="owner" -->
- Owner: `lib/services/scope_resolver.dart`; provider `lib/providers/scope_resolver_provider.dart`; contexts in `lib/providers/learning_context_provider.dart`; retired lessons: `retired_lesson_context_provider.dart`.
<!-- map-ref path="test/services/scope_resolver_test.dart" role="test" -->
- Tests: `test/services/scope_resolver_test.dart`, `test/services/scope_resolver_rpc_test.dart`, `test/services/learning_context_sync_service_test.dart`, `test/providers/retired_lesson_context_test.dart`.

## TEL Fast strategy and offline CAS sync {#fast}

Protected: CAS conflict semantics, replay idempotency, account separation. Independent review required for changes.

<!-- map-ref path="lib/services/fast_preference_store.dart" role="owner" lines="371-554" -->
- Owner: store/CAS/queue `lib/services/fast_preference_store.dart` (371-554); notifier replay in `learning_strategy_provider.dart` (178-208).
<!-- map-ref path="lib/services/learning_context_sync_service.dart" role="contract" lines="177-226" -->
- Contract: `update_context_fast_preferences` RPC client (`learning_context_sync_service.dart` 177-226); server function in `supabase/migrations/20261111030000_tel_01b_context_fast_preferences.sql` (54-346).
<!-- map-ref path="test/providers/learning_strategy_provider_test.dart" role="test" -->
- Tests: `test/providers/learning_strategy_provider_test.dart`, `supabase/tests/tel_01b_context_fast_preferences_test.sql`.

## Assessment rendering and server grading {#assessment}

Protected: hidden answer keys never reach the client.

<!-- map-ref path="lib/widgets/assessment/assessment_item_renderer.dart" role="owner" lines="245-409" -->
- Owner: `assessment_item_renderer.dart`: answer state, submit and grading (245-409), view wiring (706-818). Views (display only): `assessment_answer_views.dart`.
<!-- map-ref path="lib/services/assessment/assessment_grading_service.dart" role="contract" -->
- Contract: `lib/services/assessment/assessment_grading_service.dart` (server grading for hidden-key items).
<!-- map-ref path="test/widgets/assessment_item_server_grading_test.dart" role="test" -->
- Tests: `assessment_item_server_grading_test.dart`, `assessment_item_renderer_test.dart`, `assessment_item_renderer_exam_mode_test.dart`.

## CLEP simulation {#simulation}

<!-- map-ref path="lib/services/assessment/clep_simulation_service.dart" role="owner" -->
- Owner: `lib/services/assessment/clep_simulation_service.dart`; screen `lib/screens/simulation/simulation_screen.dart`.
<!-- map-ref path="test/services/clep_simulation_service_test.dart" role="test" -->
- Tests: `test/services/clep_simulation_service_test.dart`, `test/widgets/simulation_exam_launch_card_test.dart`. Item privacy and eligibility are enforced in SQL (`*clep_simulation*` migrations); read them for eligibility changes.

## Excel software learning {#excel}

Learner feature (switch `learning.excel_workbook_check`): a workbook is checked in memory, never stored. Design and limits: `docs/product/EXCEL_WORKBOOK_CHECK.md`. The two older Budget rubrics are dormant, differ **on purpose** and award nothing (`unverified_checker_only`).

<!-- map-ref path="supabase/functions/excel-workbook-check/handler.ts" role="owner" -->
- Check: `supabase/functions/excel-workbook-check/handler.ts`; its reader (`xlsx_reader.ts`, `formula_check.ts`, `assess.ts`) must stay import-free. Attempts, evidence writer and the `learning_events` guard: migration `20261204010000`. Card: `lib/widgets/software_learning/excel_workbook_check_card.dart`.
<!-- map-ref path="tool/software_learning/pilot_pipeline.py" role="contract" -->
- Dormant stored-file checker: `tool/software_learning/excel_budget_total.py`, called only through `pilot_pipeline.py` `grade_parsed_snapshot` (envelope `parsed_unverified`).
<!-- map-ref path="lib/services/software_learning/software_learning_workbook_evaluator.dart" role="owner" -->
- Browser preview rubric: `SoftwareLearningWorkbookEvaluator` (cached total against fixed demo inputs); trust guard `_submitWorkbook` in `lib/widgets/software_learning/excel_upload_card.dart`.
<!-- map-ref path="supabase/tests/software_learning_excel_check_test.sql" role="test" -->
- Tests: `supabase/tests/software_learning_excel_check_test.sql`; the function's `*_test.ts` (`deno test --allow-read`); `test/widgets/software_learning/`; `tool/tests/test_software_learning_excel_checker.py`, `tool/tests/test_excel_pilot_pipeline.py`.

## Community Q&A {#qa}

<!-- map-ref path="lib/widgets/community/in_context_qa_sheet.dart" role="owner" lines="703-795" -->
- Owner: `in_context_qa_sheet.dart`: review handlers 703-795, build 953. Tabs `qa_sheet/`; dialogs `qa_review_dialogs.dart`.
<!-- map-ref path="lib/widgets/community/qa_audit_log_list.dart" role="owner" -->
- Audit log: `lib/widgets/community/qa_audit_log_list.dart` (shows internal notes: moderator queue only).
<!-- map-ref path="lib/services/community/community_qa_service.dart" role="contract" lines="505-553" -->
- Contract: `reviewQuestion` / `reviewAnswer` RPCs (505-553). Keep question and answer paths separate.
<!-- map-ref path="lib/widgets/community/answer_revisions_dialog.dart" role="owner" -->
- Answer history (`learning.answer_revisions`): `answer_revisions_dialog.dart`; RPCs in migration `20261115050000`. Author and moderators only; never internal notes.
<!-- map-ref path="test/widgets/community/in_context_qa_sheet_test.dart" role="test" -->
- Tests: `in_context_qa_sheet_test.dart`, `qa_audit_log_list_test.dart`, `community_qa_service_test.dart`, `community_answer_revisions_service_test.dart`, pgTAP `community_answer_revisions_test.sql`.

## Content freshness {#freshness}
<!-- map-ref path="lib/widgets/content/freshness_label.dart" role="owner" -->
- FR-3 labels (`content.freshness_labels`); FR-6 answers: `freshness_report_back.dart`; review list: `get_curriculum_freshness`, `check_official_links.py`.
<!-- map-ref path="test/widgets/content/freshness_label_test.dart" role="test" -->
- Tests: this, `freshness_report_back_test.dart`, `verify_content_freshness.py`.

## Community lessons and refresh proposals {#contributions}

<!-- map-ref path="lib/services/community/lesson_contribution_service.dart" role="owner" -->
- Owner: `lib/services/community/lesson_contribution_service.dart`; gates in `lib/providers/lesson_contribution_provider.dart`; review UI `lib/screens/governance/contribution_review_screen.dart`.
<!-- map-ref path="test/widgets/refresh_proposals_test.dart" role="test" -->
- Tests: `test/widgets/refresh_proposals_test.dart`, `test/widgets/contribution_review_screen_test.dart`, `supabase/tests/content_refresh_proposals_test.sql`.

## Feature controls {#flags}

<!-- map-ref path="AGENTS.md" role="policy" lines="83-90" -->
- Policy: `AGENTS.md` FLAG-010/016 (BYOK hard-off latch; TEL Fast stays Experimental).
<!-- map-ref path="lib/models/governance/site_feature_keys.dart" role="owner" -->
- Keys: `lib/models/governance/site_feature_keys.dart`; client check `isSiteFeatureEnabled` in `lib/providers/site_feature_provider.dart`.
- **Server gate is SQL**: gated RPCs call `private.site_feature_enabled('<key>')`; grep it in `supabase/migrations/` for enforcement points (helper `20261110220000_*`). `site_feature_service.dart` only fetches snapshots.
<!-- map-ref path="supabase/functions/mcp-public/protocol.ts" role="owner" -->
- MCP (OFF): public `mcp_public_call` (`20261203010000`, `mcp-public/`, `MKT_105_*.md`); signed-in `mcp_personal_call`, guard `api_guard`, app `outside_assistant*` (`mcp-personal/`, `MKT_205_*.md`); pgTAP `*mcp*_test.sql`
- Off: support `docs/implementation/MKT_103_VOLUNTARY_SUPPORT.md`; ad spend `MKT_302_PAID_ACQUISITION.md`. Emergency OFF, drill: `docs/deployment/FEATURE_SWITCH_RUNBOOK.md`.
<!-- map-ref path="tool/tests/test_verify_feature_registry.py" role="test" -->
- Tests: `tool/tests/test_verify_feature_registry.py`; per-feature refused-while-OFF pgTAP in `supabase/tests/<feature>_test.sql`.

## XP and achievements {#xp}

Gate `learning.xp_achievements`. Shown only in Progress §4 and session summaries (`docs/ui/gamification.md` §9).
<!-- map-ref path="supabase/migrations/20261115000000_learning_xp_achievements.sql" role="contract" -->
- Contract: `claim_activity_xp` (server fixes amounts and limits) and `private.evaluate_user_achievements` in that migration.
<!-- map-ref path="lib/services/xp_service.dart" role="owner" -->
- Owner: `xp_service.dart`; gate + `ActivityXpRecorder` in `xp_achievements_provider.dart`; `models/achievement.dart` mirrors the SQL CHECK. UI `motivation_xp_rows.dart`; claims from `ReviewSessionNotifier`, `LessonScreen._onLessonComplete`.
<!-- map-ref path="supabase/tests/learning_xp_achievements_test.sql" role="test" -->
- Tests: that pgTAP file, `test/services/xp_service_test.dart`, `test/widgets/progress/`.
- Trap: `record_xp_award` is service-role only; browsers must never call it.

## Study reminders (web push) {#reminders}

Gate `learning.study_reminders`. Owner setup: `docs/deployment/STUDY_REMINDERS_WEB_PUSH.md`.
<!-- map-ref path="supabase/migrations/20261115010000_study_reminders_web_push.sql" role="contract" -->
- Contract: gated save/register RPCs; service-role `claim_due_study_reminders` / `record_push_delivery`. `public.reminders` is unused.
<!-- map-ref path="lib/screens/settings/study_reminders_screen.dart" role="owner" -->
- Owner: it and `study_reminder_service.dart`; interop `notifications/web_push_web.dart`; handler `web/push_sw.js`; sender `supabase/functions/send-study-reminders/`.
<!-- map-ref path="supabase/tests/study_reminders_web_push_test.sql" role="test" -->
- Tests: that file, `dispatch_test.ts`, `study_reminders_screen_test`, `study_reminder_service_test`.
- Dates (`learning.deadline_reminders`, `learning.date_tools` ON): `deadline_reminders_section.dart`, `content_date_actions.dart`; pgTAP `federal_jobs_and_deadline_reminders_test`, `date_tools_test`.

## Question scratchpad {#scratchpad}

Gate `learning.scratchpad` (OFF) plus a Settings opt-in. One blank pad per question, nothing stored (§5.6).
<!-- map-ref path="lib/widgets/whiteboard/question_scratchpad.dart" role="owner" -->
- Owner: that file (in `McqScreen`, `AssessmentItemRenderer`); canvas `whiteboard_widget.dart`; gate in `scratchpad_provider.dart`.
<!-- map-ref path="test/widgets/whiteboard/question_scratchpad_test.dart" role="test" -->
- Tests: that file, `settings_scratchpad_switch_test.dart`, `mcq_screen_test.dart`. Trap: keep the canvas's eager pan recognizer, or touch strokes scroll.

## Progress reinforcement list {#reinforce}

<!-- map-ref path="lib/services/progress/reinforcement_suggestion_service.dart" role="owner" -->
- Gate `learning.reinforcement_suggestions` (read-only): the §5.5 list in Retention. Owner: that service; UI `widgets/progress/reinforcement_suggestions_list.dart`; gate and hiding in its provider.
<!-- map-ref path="test/widgets/progress/reinforcement_suggestions_list_test.dart" role="test" -->
- Tests: that file and `reinforcement_suggestion_service_test.dart`. Trap: `/review?concepts=` takes review-item ids, not concept ids. No percentages or "mastery" in its copy (§6.1).

## Help when stuck {#stuck}
<!-- map-ref path="lib/services/learning_support/practice_hint_library.dart" role="owner" -->
- Hints (`learning.hints`): `content/hints/practice_hints.json` maps prompt SHAs to Bridge blocks, shown only via `RichLessonReader`; hinted answers skip the first-answer log. Catch-up (`learning.return_catch_up`): `return_catch_up_policy.dart`, engine `catchUp`.
<!-- map-ref path="supabase/tests/help_when_stuck_test.sql" role="test" -->
- Tests: that, `practice_hint*`, `return_catch_up*`.

## Pre-reader and literacy {#prereader}

<!-- map-ref path="lib/screens/library/library_screen.dart" role="owner" lines="350-351" -->
- Library inserts the grid when `preReaderProvider.enabled` (`library_screen.dart` 107, 350-351).
<!-- map-ref path="lib/widgets/literacy/pre_reader_picture_grid_widget.dart" role="owner" -->
- Grid: that file: 8 tiles to `/milestones?…`, `/domains?…`, `/literacy` (parsed in `router_provider.dart`). Narration is tap-only (`preReaderAudioServiceProvider`).
<!-- map-ref path="lib/providers/pre_reader_provider.dart" role="owner" -->
- State: that file (`autoSpeakScreens` persisted, default true in `pre_reader_profile.dart`); playback `pre_reader_audio_service.dart`.
<!-- map-ref path="lib/screens/literacy/life_milestones_screen.dart" role="owner" lines="40-61" -->
- Speak on open: `who_is_learning_`, `watch_how_`, `foundational_literacy_`, `life_milestones_`, `life_domains_screen.dart` 40-60.
<!-- map-ref path="lib/screens/literacy/what_do_you_want_screen.dart" role="owner" -->
- FIO-5 (`learning.goal_finder`): `/literacy/want`; goals `models/literacy/picture_goal.dart`; interview book and speaker `widgets/goal_finder/`. Tests `pre_reader_picture_goal_`, `figure_it_out_speaker_test.dart`.
<!-- map-ref path="test/widgets/pre_reader_literacy_test.dart" role="test" -->
- Tests: `pre_reader_pictures_path_test.dart` (§5.1F: `picture_path_feedback.dart`), `watch_how_demo_`, `phase_5_pwa_ux_`, `pre_reader_audio_service_test.dart`.

## Help {#help}

<!-- map-ref path="lib/widgets/help/help_center_sheet.dart" role="owner" -->
- Owner: `lib/widgets/help/help_center_sheet.dart`; search `lib/services/help_search_service.dart`. Help must stay reachable top-right and never carries a badge.
<!-- map-ref path="test/widgets/help_center_test.dart" role="test" -->
- Tests: `test/widgets/help_center_test.dart`, `test/services/help_search_service_test.dart`.

## Lesson import and generation {#lessons}

<!-- map-ref path="lib/services/lesson/lesson_import_service.dart" role="owner" -->
- Import: `lib/services/lesson/lesson_import_service.dart`. Guided generation: `lib/screens/lessons/guided_generation_screen.dart` (session recovery).
<!-- map-ref path="test/services/lesson_import_service_test.dart" role="test" -->
- Tests: `test/services/lesson_import_service_test.dart`, `test/integration/lesson_import_local_supabase_test.dart` (database job), `test/widgets/guided_session_recovery_test.dart`.

## People and Manager mode {#people}

Gates `people.manager_mode` (RPCs), `.assignments_in_learn` (Learn), `.note_replies`, `.study_partners`. Plans: `LEARNINGAPP_MANAGER_MODE_*`.
<!-- map-ref path="supabase/migrations/20261213070000_manager_mode_foundation.sql" role="owner" -->
- Server: `private` tables, no grants; RPCs start with `private.manager_require_caller()`; another person only via `private.manager_can_see`.
<!-- map-ref path="supabase/tests/manager_mode_test.sql" role="test" -->
<!-- map-ref path="lib/screens/people/people_screen.dart" role="owner" -->
- App: `lib/*/people/`, `people_provider.dart`; Learn's suggestion in `next_action_engine.dart` (case 2a). Tests: `test/screens/people/`.
<!-- map-ref path="supabase/migrations/20261213150000_child_profiles.sql" role="owner" -->
<!-- map-ref path="supabase/migrations/20261213210000_manager_groups_and_organisations.sql" role="owner" -->
- Groups and orgs (Phase 3): `people.group_tools`, `people.organisations`; workplace limits are row triggers. App: `group_tools.dart`, `organisations_card.dart`, `organisation_screen.dart`. Tests: `manager_mode_groups_orgs_test.sql`, `people_groups_orgs_test.dart`.
<!-- map-ref path="supabase/migrations/20261213230000_manager_mode_schools.sql" role="owner" -->
- Latched OFF until a lawyer's review: `people.child_profiles` (`private.is_child_profile()`, `family_device.dart`; tests `child_profiles_test.sql`, `child_profiles_card_test.dart`) and `people.schools` (plus each school's agreement; classes are Phase 3 groups written only by `school_*` RPCs; app `schools_card.dart`, `school_*_screen.dart`; tests `manager_mode_schools_test.sql`, `schools_test.dart`).

## Auth {#auth}

<!-- map-ref path="lib/providers/auth_provider.dart" role="owner" -->
- Owner: that file; tests `test/providers/auth_notifier_test.dart`, `test/auth_provider_test.dart`. RLS changes need independent review.
<!-- map-ref path="test/services/guest_progress_adoption_test.dart" role="test" -->
- Guest work at sign-in (`learn.md` §5.1D): `GuestProgressAdoption` and prompt; tests: that, `test/widgets/account/`.
- Delete my account (`account.self_service_deletion`, ON): `account_deletion_service.dart`, `local_account_data.dart`; RPC in migration `20261203020000`.

## Product analytics and privacy {#analytics}

<!-- map-ref path="lib/services/analytics/product_analytics_privacy_service.dart" role="owner" -->
- Consent/erasure: `lib/services/analytics/product_analytics_privacy_service.dart`; events `product_analytics_service.dart`, outbox `product_event_outbox.dart`; admin reports `product_analytics_reports.dart`.
<!-- map-ref path="test/services/product_analytics_privacy_service_test.dart" role="test" -->
- Tests: `test/services/product_analytics_privacy_service_test.dart`, `test/widgets/product_analytics_privacy_screen_test.dart`.

## Taxonomy {#taxonomy}

<!-- map-ref path="lib/services/taxonomy/taxonomy_crosswalk_service.dart" role="owner" -->
- Owner: `lib/services/taxonomy/taxonomy_crosswalk_service.dart` (offline samples: `taxonomy_crosswalk_fallbacks.dart`); official sources `official_taxonomy_sources.dart`. Read `CANONICAL_TAXONOMY_ARCHITECTURE.md` for taxonomy policy.
<!-- map-ref path="test/services/taxonomy_crosswalk_service_test.dart" role="test" -->
- Tests: `test/services/taxonomy_crosswalk_service_test.dart`, `test/services/official_taxonomy_sources_test.dart`.
<!-- map-ref path="lib/screens/taxonomy/occupation_detail_screen.dart" role="owner" -->
- Job pages: that file and the explorer `taxonomy_explorer_screen.dart`; plain words while `learning.goal_finder` is on in `lib/models/goal_finder/job_page_words.dart` (FIO-7). Tests `test/screens/taxonomy/`.

## Curriculum ingestion (protected) {#ingestion}

Read to understand; no refactor proposals.

<!-- map-ref path="tool/ingest_curriculum.dart" role="owner" lines="1-56" -->
- Owner: `tool/ingest_curriculum.dart` (pipeline doc 1-56; schema validation 132-149).
<!-- map-ref path="tool/lint_manifest.dart" role="contract" -->
- Contracts: `tool/lint_manifest.dart` (stable item IDs), `content/schema/curriculum_manifest.schema.json`, `tool/ci/check_algebra_manifest_parity.py`.
<!-- map-ref path="test/tool/curriculum_stable_ids_test.dart" role="test" -->
- Tests: `test/tool/curriculum_stable_ids_test.dart`, `test/services/curriculum_manifest_test.dart`, `tool/tests/test_check_algebra_manifest_parity.py`. Known gap: REST transport has no direct test.

## Outside-resource companion {#companion}

Gates `content.learner_resources`, `.companion_capture` (`add_resource_screen.dart`), `.companion_embeds`, `.companion_extension` (`extension/`), `.resource_recommendations` (`ways_to_study_card.dart`), `.resource_nominations`. Plan (archived): `docs/history/LEARNINGAPP_EXTERNAL_RESOURCE_COMPANION_PLAN_*`. "Studied" is self-report, never readiness.
<!-- map-ref path="lib/screens/companion/learner_resource_screen.dart" role="owner" -->
- Owner: that screen; gaps `goal_gaps_screen.dart`; outline `resource_outline_screen.dart`; steps `companion_screen.dart`, float `floating_companion.dart`; card `learner_resources_card.dart`; `outside_study_widgets.dart`; storage `learner_resource_store.dart`.
<!-- map-ref path="supabase/migrations/20261125030000_learner_external_resources.sql" role="contract" -->
- Contract: gated RPCs there and in later migrations; catalog `tool/verify_external_resources.py`.
<!-- map-ref path="supabase/tests/learner_external_resources_test.sql" role="test" -->
- Tests: that file and `learner_resource_*_test.sql`; `*companion*_test.dart`, `*resource*_flow_test.dart`.

## Database and deployment (protected) {#database}

<!-- map-ref path="tool/guarded_supabase_deploy.dart" role="owner" -->
- Deploy only via `tool/guarded_supabase_deploy.dart` (`AGENTS.md`). Migrations are append-only; never repair versions.
<!-- map-ref path="test/services/governance/guarded_supabase_deploy_test.dart" role="test" -->
- Tests: `test/services/governance/guarded_supabase_deploy_test.dart`, `supabase/tests/` (pgTAP, `verify-database` job).

## Public study-roadmap site {#public-site}

<!-- map-ref path="tool/build_public_site.py" role="owner" -->
- `tool/build_public_site.py` builds static HTML from `public_site/content/pages.json`; own host (`firebase.public-site.json`). Pages need `owner_approved`. Steps: `public_site/README.md`.
<!-- map-ref path="tool/tests/test_public_site_build.py" role="test" -->
- Tests: `tool/tests/test_public_site_build.py`, `test_verify_public_site.py`, `test_public_site_commercial.py`, `test_paid_acquisition_plan.py`.

## CI and test policy {#ci}

<!-- map-ref path="docs/testing/TEST_QUALITY_POLICY.md" role="policy" -->
- Policy: `docs/testing/TEST_QUALITY_POLICY.md`. Required check `Analyze, test, and build` (gate job in `.github/workflows/flutter-ci.yml`); never rename it.
<!-- map-ref path="tool/tests/test_check_required_results.py" role="test" -->
- Tests: `tool/tests/test_check_required_results.py` (fail-closed gate), `tool/tests/test_check_test_inventory.py` (every suite runs in CI).
- This map is checked by `tool/verify_codebase_map.py` (paths and line ranges only, advisory `early-feedback` job). It cannot tell whether an owner is still the owner: update the section when you move one.

## Device-local avatar and résumé {#avatar}

Browser-only, per account; nothing uploaded. Gates `learning.avatar_customizer`, `learning.resume_builder` (OFF; résumé never on children's profiles, no analytics).
<!-- map-ref path="lib/providers/device_avatar_provider.dart" role="owner" -->
- Avatar gate: that file; store `lib/services/avatar/avatar_persistence_service.dart` (never the unscoped key); editor `lib/widgets/avatar/avatar_customizer_sheet.dart`.
<!-- map-ref path="lib/providers/resume_provider.dart" role="owner" -->
- Résumé gate: that file; Hive `lib/services/resume/resume_store.dart` (cleared by `local_account_data.dart`); screen `/resume`; `resume_export.dart`; words `resume_texts.dart`.
<!-- map-ref path="supabase/tests/resume_builder_device_only_test.sql" role="test" -->
- Tests: that file (no server storage), `test/**/resume/`, avatar service test, `profile_display_name_test.dart`.

## Put it to use {#put-to-use}

One page for after learning (NS-9) and the learner's own list (NS-10). Gates `learning.put_it_to_use`, `learning.learned_items` (ON since 2026-12-10; never on children's profiles).
<!-- map-ref path="lib/providers/put_it_to_use_provider.dart" role="owner" -->
- Gates and list: that file; stores `lib/services/put_to_use/learned_item_store.dart`; screens `/put-it-to-use(/:door)`; words `put_to_use_texts.dart`. Server: `20261213370000_put_it_to_use.sql`; directory topics in `content/pathways/`.
<!-- map-ref path="supabase/tests/put_it_to_use_test.sql" role="test" -->
- Tests: that file, `test/**/put_to_use/`.
<!-- map-ref path="supabase/functions/usajobs-search/index.ts" role="owner" -->
- Federal jobs (`content.federal_jobs`, OFF; setup `USAJOBS_FEDERAL_JOBS.md`): that function; app `federal_jobs_section.dart`.
