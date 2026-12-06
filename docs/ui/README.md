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

## Specs, visual rules and accessibility

These files sit in subfolders here. They are not part of the v1.7 baseline text above.

| If the task touches… | Read | What it is |
|---|---|---|
| First run, zero state, Help search | [specs/first-run-zero-state-help.md](specs/first-run-zero-state-help.md) | Approved UX spec |
| Colours, semantic status colours, design tokens | [visual/colors.md](visual/colors.md) | Short rules |
| Text and control contrast, light and dark themes | [accessibility/contrast-audit.md](accessibility/contrast-audit.md) | Audit; `test/theme/contrast_audit_test.dart` enforces it |
| Tap targets, screen-reader labels, 200% text, phone width | [accessibility/learning-support-review.md](accessibility/learning-support-review.md) | Review of the learning-support screens, with the repeatable test method |
| Learners who can't yet read, picture and spoken navigation | [accessibility/pre-reader-audit.md](accessibility/pre-reader-audit.md) | Usability audit and fixes, 2026-11-10 |
| Help for learners who can't yet read (pictures, audio) | [accessibility/non-reader-help.md](accessibility/non-reader-help.md) | Build note and what still needs checking, 2026-11-10 |
| A new study feature (breaks, feedback, review prompts) and the research behind it | [background/learning-ui-research.md](background/learning-ui-research.md) | Research summary with suggestions, not rules; [`../learning_science/README.md`](../learning_science/README.md) §2.2 corrects some claims |

## Related docs in other folders

These belong to other areas but shape what a screen shows. Open one only when the task is in its area.

| If the task touches… | Read | What it is |
|---|---|---|
| How each kind of task (reading, maths, software, …) is presented and checked | [`../learning_science/04_TASK_SPECIFIC_DELIVERY.md`](../learning_science/04_TASK_SPECIFIC_DELIVERY.md) | Delivery spec per task domain |
| Retrieval bands, scheduling (FSRS-6) | [`../learning_science/06_MEASUREMENT_AND_SCHEDULING.md`](../learning_science/06_MEASUREMENT_AND_SCHEDULING.md) | Spec; see drift item 3 below |
| Literacy hub, life milestones, life domains screens | [`../product/LITERACY_ACCESSIBILITY_PLAN.md`](../product/LITERACY_ACCESSIBILITY_PLAN.md) | Plan and build tracker (large; read the section you need) |
| Simulations | [`../product/simulation/SIMULATION_PHASE_0_DESIGN.md`](../product/simulation/SIMULATION_PHASE_0_DESIGN.md), then [`SIMULATION_VIRTUAL_LEARNING_FRAMEWORK.md`](../product/simulation/SIMULATION_VIRTUAL_LEARNING_FRAMEWORK.md) only if needed | Design note (experimental preview); the framework is a discussion draft |
| Export or delete practice history card | [`../exm/EXM_03_COMBINED_PRACTICE_PORTABILITY_UI.md`](../exm/EXM_03_COMBINED_PRACTICE_PORTABILITY_UI.md) | Engineering note for one card |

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
8. **No visual-design layer.** The baseline fixes structure and copy but not color roles, section or track color coding, or the dark-theme button style. (In dark mode, every `FilledButton` is grey `_darkSurfaceContainerHigh`, which conflicts with §7.1 "Filled button, accent colour".) Color rules live in [visual/colors.md](visual/colors.md).
