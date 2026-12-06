# UI architecture baseline

**Status:** current baseline, content of v1.7. The product owner approves it; changes go through [change-control.md](change-control.md) and are recorded in [history/decision-log.md](history/decision-log.md).
**Split on 2026-12-06** from the single root file `UI_ARCHITECTURE_LOCKED.md` (about 79 KB), so an agent reads only the part a task needs. The text of every rule is unchanged. Section numbers are unchanged too, so references in code and other docs such as "`UI_ARCHITECTURE_LOCKED.md` §5.2" still find the same text through the table below.

## Read only what the task needs

| If the task touches… | Read |
|---|---|
| Anything UI (always start here) | [principles.md](principles.md) — 5 rules and the one test for new features |
| Nav bar, rail, app bar, Help/Account placement, badges | [navigation.md](navigation.md) |
| Learn home, zero state, Continue card, context switcher, course outline | [learn.md](learn.md) |
| What Learn's primary action is, review prompt, finished contexts | [next-action-engine.md](next-action-engine.md) |
| Library, search, filters, Create, Create Goal | [library.md](library.md) |
| Progress screen | [progress.md](progress.md) |
| Lesson / study screen chrome | [study-screen.md](study-screen.md) |
| Help surface | [help.md](help.md) |
| Settings | [settings.md](settings.md) |
| Completion %, retrieval bands, "mastery" wording | [measurement.md](measurement.md) |
| Buttons, hierarchy, responsive widths, the Direct Access Rule | [interaction-laws.md](interaction-laws.md) |
| Recommendations, locking, overriding the learner | [recommendation-ethics.md](recommendation-ethics.md) |
| XP, levels, streaks, daily goal, exclamation marks | [gamification.md](gamification.md) |
| `LearningContext`, `ResumePointer`, hierarchy | [data-model.md](data-model.md) |
| Shipping or reviewing a UI PR | [acceptance-checklist.md](acceptance-checklist.md) |
| Proposing a change to any of the above | [change-control.md](change-control.md) |

Background, not needed for most tasks: [deferred.md](deferred.md), [evidence-confidence.md](evidence-confidence.md), and `history/` ([decision-log.md](history/decision-log.md): why each rule exists and every amendment A1–H3; [migration-map.md](history/migration-map.md) and [implementation-phases.md](history/implementation-phases.md): the P0–P5 rebuild).

Related specs that stay where they are: [`../design/FIRST_RUN_ZERO_STATE_HELP_SPEC.md`](../design/FIRST_RUN_ZERO_STATE_HELP_SPEC.md), [`../design/COLOR_SYSTEM_GUIDELINES.md`](../design/COLOR_SYSTEM_GUIDELINES.md), [`../design/CONTRAST_AUDIT.md`](../design/CONTRAST_AUDIT.md).

## Old section number → file

| Former section | File |
|---|---|
| Header changelog, §1 (1.1–1.10, including A1–A6, B1–B5, C1–C2, D1–D5, E1, F1–F2, G1–G3, H1–H3) | [history/decision-log.md](history/decision-log.md) |
| §0, §2 | [principles.md](principles.md) |
| §3 | [navigation.md](navigation.md) |
| §4 (4.1–4.3) | [data-model.md](data-model.md) |
| §5 intro, §5.1 (A zero state, B active state, C switcher), §5.3 | [learn.md](learn.md) |
| §5.2, §5.2.1 | [next-action-engine.md](next-action-engine.md) |
| §5.4 | [library.md](library.md) |
| §5.5 | [progress.md](progress.md) |
| §5.6 | [study-screen.md](study-screen.md) |
| §5.7 | [settings.md](settings.md) |
| §5.8 | [help.md](help.md) |
| §6 (6.1–6.2) | [measurement.md](measurement.md) |
| §7 (7.1–7.3) | [interaction-laws.md](interaction-laws.md) |
| §8 | [recommendation-ethics.md](recommendation-ethics.md) |
| §9 (9.1–9.2) | [gamification.md](gamification.md) |
| §10 | [history/migration-map.md](history/migration-map.md) |
| §11 | [history/implementation-phases.md](history/implementation-phases.md) |
| §12 | [acceptance-checklist.md](acceptance-checklist.md) |
| §13 | [deferred.md](deferred.md) |
| §14 | [change-control.md](change-control.md) |
| Appendix | [evidence-confidence.md](evidence-confidence.md) |

## Known drift: open, not yet decided

Found on 2026-12-06 by checking the baseline against `main` (`6d0ff92`). The split did **not** change any rule to fix these. Each needs an owner decision: amend the baseline to match the app, or change the app to match the baseline.

1. **Active Learn shows more than §5.1B allows.** `learn_screen.dart` renders `LearningApproachSelector` (TEL-04, Standard/Fast) and `PreReaderEntryBanner`. §5.1B says anything not in its diagram does not appear on Learn. No amendment covers either.
2. **The zero state has three choices, not two.** `zero_state.dart` adds the reading-track card under the two options in §5.1A, against the checklist item "Zero state offers exactly two options". `first_run_zero_state_test.dart` doesn't check the count.
3. **§6 describes SM-2; scheduling now runs FSRS-6.** `spaced_repetition_service.dart` rates with FSRS, and `docs/learning_science/06_MEASUREMENT_AND_SCHEDULING.md` specifies FSRS-6. §6 and `retrieval_state.dart` still classify bands by SM-2 `repetitionLevel`. Check whether that field still carries meaning under FSRS, then reconcile §6 with doc 06.
4. **Motivation question.** §5.7 and §9.1 call it a single *onboarding* question, but F1 removed onboarding. The code asks it at `/settings/motivation`.
5. **Stale P0 risk.** history/implementation-phases.md describes an async `hasCompletedOnboarding()` redirect that no longer exists in `lib/`. It's history, so it's harmless, but it shouldn't be read as current.
6. **Dead reference.** §4.3 cites `/memories/repo/flutter_app_patterns.md`, which is not in the repository.
7. **The information architecture covers a fraction of the app.** §3 and §5.4 place about 10 routes. `router_provider.dart` has 77. Companion, diagnostic, Overview/Fast mode, literacy, words, simulation, software practice, community, moderation and admin have no stated home in Learn, Library or Progress.
8. **No visual-design layer.** The baseline fixes structure and copy but not color roles, section or track color coding, or the dark-theme button style. (In dark mode, every `FilledButton` is grey `_darkSurfaceContainerHigh`, which conflicts with §7.1 "Filled button, accent colour".) Color rules live separately in `../design/`.
