# UI architecture — Implementation phases P0–P5

Part of the [UI architecture baseline](../README.md). Covers §11 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 11. Implementation phases

Each phase ships independently and leaves the app usable.

**P0 — Shell + context model** *(foundation; the only phase with no visible change — and the highest-risk phase in the plan)*
- `LearningContext` + `ResumePointer` models, Hive adapters (ids 10/11), `lib/core/hive_type_ids.dart` update, Supabase migration.
- `learningContextsProvider`, `activeLearningContextProvider`, `resumePointerProvider`.
- Backfill: create one context per enrolled career path / started course / used study set.
- `AppShell` with `NavigationBar` / `NavigationRail`; `ShellRoute` in `lib/providers/router_provider.dart`.

**P0 risk register** — verified against the code, and the reason P0 rather than P4 is the hard phase:

| Risk | Detail |
|---|---|
| **Hive typeId landmine** | Adapter registration in `lib/services/hive_service.dart` is guarded by `Hive.isAdapterRegistered(HiveTypeIds.x)`, and `hive_type_ids.dart` has been wrong before. Id 3 is already double-claimed — the custom `ConceptAdapter` is registered there while `question.g.dart` also claims 3 unregistered. Ids 10/11 must be added to the registry **and** the guard in the same commit. A wrong id corrupts existing boxes. |
| **Async global redirect vs `ShellRoute`** *(no longer applies: F1 removed the onboarding redirect, and `hasCompletedOnboarding()` is gone from `lib/`)* | The router ran an `async` redirect awaiting `hasCompletedOnboarding()` on **every** navigation, across 29 flat routes with no shell today. Introducing a shell (and per-destination state) while keeping that redirect and all existing deep links is the sharpest integration point in the phase. |
| **Backfill idempotency** | The migration must not duplicate contexts when re-run, when a second device syncs, or when Hive and Supabase disagree. This is the **only irreversible step in the entire plan** — every other phase is UI and revertible. |
| **Sync surface** | A new synced entity lands amid existing offline/sync tests (`offline_provider_test`, `sync_provider_test`, `progress_sync_service_test`). Offline-created contexts need conflict resolution before P1 depends on them. |

By contrast **P4 is now the easiest phase**, which is counterintuitive: after B5 de-escalated it to a display layer over a single-input algorithm, it is a mapping function and a copy change.

**P1 — Learn**
- `NextActionEngine` (§5.2) + unit tests covering all 6 precedence cases **for each `rootType`**, including a bare study set and a bare lesson (B1, B2).
- `LearnScreen`, `ContinueCard`, `ContextSwitcher`, conditional `ReviewPrompt`.
- Strip the app bar. Delete `HomeScreen`.
- `test/widgets/direct_access_rule_test.dart` (§7.3).

**P2 — Library + Course outline**
- `LibraryScreen` absorbing the three old tabs, search, destination/source filters, create goal.
- `CourseOutlineScreen` with direct lesson access.
- "Start learning this" → creates a `LearningContext`.

**P3 — Progress**
- Restructure `ProgressDashboardScreen` into the four collapsible sections.
- Relocate `LevelBadge` / `DailyGoalRing` / `StreakBadge` here.

**P4 — Retrieval strength**
- `RetrievalState` band+confidence (§6.1) over the existing **single-input** SM-2 algorithm — display layer only, per §6.2 (B5).
- Map `DifficultyCategory` to §6.1 copy so `mastered` never reaches a user-facing string.
- Remove every remaining mastery-as-percentage rendering.
- Targeted "needs reinforcement" review entry point.

**P5 — Settings**
- Learning / Home / Motivation preference groups; the §9.1 onboarding question; wire `studyBatchSize`.
- Verify: Minimal preset ⇒ zero gamification surface anywhere; every preset ⇒ zero gamification on Learn.
