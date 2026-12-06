# UI architecture — Migration map (P0–P5 era)

Part of the [UI architecture baseline](../README.md). Covers §10 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 10. Migration map — what moves where

| Today | Destination |
|---|---|
| `HomeScreen` 3-tab TabBar (`Lessons`/`Courses`/`Study Sets`) — `lib/screens/home_screen.dart` | **Deleted.** Replaced by app shell + `LearnScreen`; the three tabs become sections of Library. |
| `LevelBadge` (app bar) | Progress §4 |
| `DailyGoalRing` (app bar) | Progress §3; hidden when daily goal is off |
| `StreakBadge` (app bar) | Progress §4 |
| `ReviewBadge` (app bar) | **Deleted.** Replaced by the conditional review section on Learn. |
| `HomeSearchBar` — `lib/screens/home/` | Library only |
| `HomeCategoryFilters` | Library › Discover only |
| `ContinueLearningHero` | Rewritten as the Continue card; now context-scoped and driven by `NextAction` |
| `ReviewDueCard` | Kept, but renders **only** when `dueCount > 0`; no empty state |
| `HomeLessonsList` | Library › Your Learning › Lessons |
| Create buttons on home | Library › Create |
| `GlobalVoiceIndicator`, `SyncStatusIndicator` | Retained; **render only in non-nominal state** |
| `/careers`, `/my-careers`, `/course-management`, `/lesson-selection`, `/content-picker` | Reachable from Library; removed from top-level nav |
| `/progress` (`ProgressDashboardScreen`) | Becomes the Progress destination, restructured per §5.5 |

New routes: `/learn` (default), `/library`, `/progress`, `/course/:courseId/outline`.
`/` redirects to `/learn`. All existing deep-link routes keep working.
