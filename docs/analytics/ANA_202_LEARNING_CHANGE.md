# ANA-202 — Scores before and after the lessons

**Status:** Built 2026-12-03 (migration `20261211010000`). Nothing is counted until people opt in. Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §7, ANA-202.

Do people score higher on an objective after finishing its lessons, and does it last? This is part of the **Learning & content** tab of `/admin/analytics` ([ANA-108](ANA_108_ADMIN_SURFACES.md)), for administrators only. It shows groups, never a person.

## What is compared

The same person, on the same objective, with **different questions of the same kind**.

| Rule | Why |
|---|---|
| Only independent checks: not used in lessons, approved, unchanged since their review, not reported as unreliable (`analytics.independent_checks()`, the rule of `get_coverage_matrix`) | A lesson's own questions can be answered from memory of the lesson |
| Only questions with the same difficulty, thinking level and question type are compared with each other. A question without a thinking level is never compared | An easier second test would look like learning |
| Only a person's **first** answer to a question, scored by the server | Answers are shown after scoring, so a second try proves nothing |
| When a new version of a goal copies a question, only the first meeting counts | It is the same question |
| The dividing time is when the person had marked every lesson of the objective complete, and not taken one back | It only says which answers came before. It is never counted as a result |

Lessons opened, study time, marks people give themselves and scores sent by the app are never used.

## The figures

People who opted in and finished an objective's lessons in the last 180 days. This does not follow the 1, 7 or 30 days chosen for the rest of the report: those are too short for a before and an after.

| Figure | Counts |
|---|---|
| Finished all lessons | (person, objective) pairs, whether or not they can be compared. Withheld also when the people left out of the comparison would be one to four |
| Scores before and after: could be compared | Pairs with at least one answer before finishing and one, of the same kind, in the 7 days after |
| Did it last: could be compared | Pairs with at least one answer in those 7 days and one, of the same kind, from day 7 to day 60 |
| Scored higher, the same, lower | People. Shown all together or not at all |
| Averages and change | Needs 20 people. Scores are averaged by kind of question, then objective, then person, so each person counts once |
| Plausible range | The change ± 2.1 standard errors, about 95%. When it includes zero, the report says that this may be no change |
| Objectives whose checks can be compared | Our content today: objectives with two or more questions of the same kind. Not about people |

## What it does not say

- **That the lessons caused a change.** People choose what to study and when to take checks. Only a planned comparison could show a cause (ANA-205).
- **How the people did who left.** Only those who took checks on both sides are compared.
- **Timed exams before and after.** Each person can take a goal's timed exam once.
- **Work marked with a rubric.** Learners mark lesson rubrics themselves, which is not evidence. Nothing the server scores with a rubric has a comparable before and after.
- **Verified goal completion.** No outside result, such as a passed exam, is recorded.
- **Readiness across people.** It is worked out for one person at a time.

## Where the answers come from

Today, only from a goal's **diagnostic**. Timed exams use protected questions and are scored apart, and lesson questions are not independent checks. The diagnostic used to ask the same eight questions every time, so a repeat could never give a second first answer, and this report would have stayed empty.

A repeat now asks new questions: first one like each earlier question (same objective, difficulty, thinking level and type), then any new one. Old questions come back only when the new ones run out. The app reads the person's own `learning_events` to know what they answered; nothing new is recorded. The diagnostic card says that a second sitting asks new questions.

A limit to know: the diagnostic uses choice questions only. On 2026-12-03, in a local copy, 5 of the 8 questions of a first College Algebra sitting and 3 of 8 in Psychology had a question like them in the same objective. More alike questions per objective would let more sittings be compared.

## First answers: what is kept

`private.item_response_log` (since `20261124120000`) keeps the first answer of people who opted in: the score, the option picked and the time. Three things changed here:

- **The notice said "never your answers".** It was wrong from 2026-11-24. It now names first answers ([words](ANA_101_PRODUCT_EVENT_DICTIONARY.md#the-notice), version `basic-2026-12-04`, approved by the owner on 2026-12-03). On 2026-12-03 production had no opt-in and no logged answer, so nobody was affected.
- **A question sent unanswered, only to see its answer, was logged as a wrong first answer.** It is no longer logged. No screen does this today. If the practice exam that does (`MockExamGeneratorService`, not connected) is ever connected, record that the answer was shown first, or a later answer would pass for a first one.
- **The export now includes first answers** (`export_my_scored_answers()`, the person's own only).
- **An answer after a hint is not a first answer** (Phase 6, `20261213130000`). The app sends `"hinted": true` with an answer given after opening a practice hint. Instead of a log row, `private.item_hint_marks` records that the person opened a hint on that question, and no later answer of theirs to it is logged. Every report above therefore sees independent first answers only and needed no change. Marks are a detail of first answers, inside the notice's existing kind, so the notice version did not change; they exist only for people who opted in, are deleted with the answers, and are exported (`export_my_hint_marks()`, `hints_opened` in the export).

They are deleted when the person opts out or deletes their account. They are not part of the 90-day clean-up.

## Tests

`supabase/tests/ana_202_learning_change_test.sql` (39 assertions; 26 deliberate faults were tried, and each was caught), the report tests of ANA-108, `test/widgets/product_analytics_privacy_screen_test.dart`, `test/services/product_analytics_privacy_service_test.dart`, and for the repeated diagnostic `test/services/assessment/diagnostic_assessment_service_test.dart`.
