# ANA-004 — Progress source inventory and KPI sources

**Status:** Accepted, 2026-12-01. Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §12, ANA-004.
**Evidence:** every Supabase table/RPC call in `lib/` that reads or writes learner progress, checked against the local database at migration head `20261130050000`. The production ledger has the same head. Grants were read from `information_schema`. Contested paths were run as a real signed-in learner through PostgREST on the local stack. Production row counts were read read-only on 2026-12-01.

**Production has no learner progress yet.** Every store below had 0 rows in production on 2026-12-01, including the canonical ledger, reviews, concept state, XP, assessments, courses and product events. No learner has been affected by the findings below. Nothing earlier than this date is a usable measurement baseline.

## 1. Stores, writers and readers

Kinds: **progress** = what the learner did (presentation); **evidence** = graded or scheduled learning evidence (psychometric); **product** = optional consented product analytics; **local** = this device only.

| Store | Kind | Writers (client path → server) | Readers | Status |
|---|---|---|---|---|
| `private.learner_progress_events` → `public.learner_activity_progress` | progress | `ProgressSyncService` → `record_learner_progress` (definer RPC; browser has SELECT only on the projection). Fed by `StudyNotifier`, `toggleLessonCompletion`, the lesson active-time tracker, offline queue | `dashboardProgressProvider`, `lessonProgressProvider`, `lessonLastStudiedProvider`, `next_action_provider`, `target_readiness_provider`, `ProgressSyncService` (remote projection) | **Canonical.** Owner-only RLS read verified |
| Hive progress box | local | Same writers, before sync | `continueLearningSuggestionProvider` (resume position), `dailyGoalProgressProvider` (this-device time today) | Local cache; never merged into remote totals |
| `public.user_progress` (legacy) | progress | **None** except `ResetService` | **None** | Obsolete. See F1 |
| `public.course_progress` | progress | `CourseService.getCourseProgress` (creates `not_started` row on view); `updateCourseProgress` has **no callers** | `CourseService`, `career_path_service`, `home_courses_list` | Status never advances. See F2 |
| `public.course_lessons` | content | Course owners | `dashboardProgressProvider` (course completion), `CourseService` | Course KPI source from ANA-004 |
| `public.learning_events` | evidence | `record_events` (definer; direct INSERT revoked by ANA-008) via `learning_event_outbox`, `spaced_repetition_service`, `concept_evidence_service` | Server RPCs (readiness, FSRS) | Authoritative evidence stream |
| `public.review_items` | evidence (schedule) | Insert/delete by `spaced_repetition_service`, `word_list_service`, `word_learning_transfer` (`ignoreDuplicates` upserts; no UPDATE grant); scheduling updates via `record_events`; `reset_review_item_progress` | `spaced_repetition_service`, `lessonMasteryProvider` | OK |
| `public.user_concept_state` | evidence | Server only (`record_events`, band derivation) | `concept_evidence_service` (Progress retention summary), readiness | OK |
| Assessment grading (`grade_and_record_assessment_items`, EXM `exam_reference_*`/`exm03_*`, `submit_and_grade_assessment`) | evidence | Server-graded RPCs only | Their own progress/export RPCs | Protected; not changed |
| `public.user_skill_stats`, `assessment_attempts` | evidence | `submit_and_grade_assessment` / `update_skill_stats_after_assessment` (server); browser has SELECT only on `user_skill_stats` | `skill_assessment_service` | OK, but see F1 (reset writes it directly) |
| `public.item_analytics` | evidence (item psychometrics) | `compute_item_analytics` | `get_item_analytics`, moderation/readiness | Not a learner KPI |
| Readiness (`get_target_readiness_v2`, `_coverage`, `_objective_readiness`, `_study_estimates`) | evidence | Derived server-side | `target_readiness_*` | Authoritative for readiness |
| `public.user_xp`, `xp_events`, `user_achievements` | progress (motivation) | `claim_activity_xp` (server; browser SELECT only) | `xp_service` | Gated by `learning.xp_achievements` |
| `public.study_set_progress` | progress | `saved_study_set_service` (direct insert/update; granted) | `studySetProvider` | OK |
| `analytics.product_events` | product | `record_product_events` (consent, eligibility, release latch) | Admin overview RPC | No eligible accounts, so 0 rows |
| `public.user_data_snapshots` | reset safety | `ResetService._createSnapshot` | Reset Center | See F1 |

## 2. One authoritative source per KPI

| KPI (where shown) | Authoritative source | Not to be used |
|---|---|---|
| Lessons completed / started (Progress) | Latest `learner_activity_progress` row per lesson | `user_progress`, Hive, `course_progress.lessons_completed` |
| Courses completed / started (Progress) | `course_lessons` × latest lesson completion. Started = any lesson has activity; completed = every lesson complete | `course_progress.status` (F2) |
| Study time, all time (Progress) | Sum of server-merged `learner_activity_progress.active_seconds`. NULL = not measured | Hive totals, `course_progress.total_time_minutes`, `user_progress.study_time_*` |
| Study time today (goal ring) | Hive measured intervals for the learner's **local** day, this device only (labelled) | UTC projection days |
| Streaks (Progress) | Distinct `learner_activity_progress.reporting_date_utc` (UTC days) | Anything random or sampled (guard test) |
| Mastery per lesson | `review_items.repetition_level` | Completion flags |
| Concept retention bands, readiness | `user_concept_state` and readiness RPCs from `learning_events` | Engagement or time |
| Graded results | Server grading RPCs and their tables | Client-reported scores |
| XP / achievements | `user_xp` via `claim_activity_xp` | Client counters |
| Product usage (DAU, sessions, destinations) | `analytics.product_events`, consented only | `learner_activity_progress` (never DAU) |

Completion is **not** learning evidence. Readiness and mastery never read completion or time.

## 3. Findings

**F1 — Reset does not reset what learners see, and "Reset all" always fails.** `ResetService` (Reset Center, and Progress → Current Context → Reset Goal) clears the legacy `user_progress` table, which nothing reads. It does not touch `learner_activity_progress`, `review_items` or `user_concept_state`, and the browser cannot write the projection. `resetAllProgress` updates `user_skill_stats` first. `authenticated` has SELECT only on that table, so the update is refused (`42501`, reproduced locally), the snapshot auto-reverts, and the reset errors every time. **Fix:** a server reset RPC over the canonical sources with a snapshot/revert story. The event ledger is append-only, so this needs a reset marker that readers honour, not deletion. Tracked as **ANA-011**.

**F2 — `course_progress.status` never advances.** Nothing calls `CourseService.updateCourseProgress`, and therefore nothing calls `increment_course_time`. Rows exist only as `not_started`. **Fixed here:** the Progress tab derives course completion from `course_lessons` and canonical lesson completion. `course_progress` stays as a "course opened" marker; its status and time columns are not a KPI source.

**F3 — Deleting an account leaves its profile data.** `public.users` has no foreign key to `auth.users`, and no trigger deletes it. Deleting an auth user (verified locally) leaves `public.users` and everything cascading from it: courses, study sets, `course_progress`, `user_skill_stats`, snapshots and more. The app has no self-service account deletion today. Belongs to **ANA-007** (erasure paths).

**F4 — `user_progress` is obsolete.** It has no readers, its only writer is F1's reset, and it has 0 rows. After ANA-011 it can be retired with owner-approved obsolescence (AGENTS.md: legacy parity).

**F5 — Two study-time figures, by design.** The goal ring is this device's local day; the Progress tab is the server's cross-device total. They can differ and are labelled that way. Do not reconcile them by summing.

**F6 — Known limits of the canonical projection.** When a lesson's curriculum version is retired, its rows are copied to the replacement lesson id and the old rows are kept. Lesson counts can therefore include both ids. Streaks use UTC reporting days, not the learner's calendar day.

**Stale claims in the ANA-001A ADR, now resolved:** `ProgressNotifier`'s filter on a nonexistent `study_mode` column is gone (`study_mode` survives only as a local preference key). `offline_provider` now syncs through `ProgressSyncService` and the canonical RPC.
