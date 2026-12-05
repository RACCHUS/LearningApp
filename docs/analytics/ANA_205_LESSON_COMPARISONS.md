# ANA-205 — Comparing two versions of a lesson

**Status:** Built 2026-12-04 (migrations `20261213020000`, `20261213030000`). The switch `learning.lesson_comparisons` is on since 2026-12-05 (`20261213040000`). No comparison has been started, so every lesson opens as published. Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §7, ANA-205.

Does another version of a lesson teach better? [ANA-202](ANA_202_LEARNING_CHANGE.md) cannot say what caused a change, because people choose what they study. Here chance decides who gets which version, so a difference between the groups comes from the version.

## What a person sees

1. Someone who opted in to analytics opens a lesson that is being compared, for the first time.
2. The server picks the published or the other version at random, stores it, and always gives that person the same one.
3. The questions, the progress and everything else are the same for both.

**Everyone else gets the published lesson:** visitors, guests, people who did not opt in, people who opened the lesson or answered one of its questions before, and everyone when the switch is off, the lesson was changed, or the server does not answer within three seconds.

Nobody has to opt in to get a lesson, and neither version is worse than what is published today, as far as a review can tell.

## Who works from day one, and what does not

The first person who opts in gets a version, and their answers count. **A result needs many people on the same lesson:** at least 20 in each group before a score is ever shown, and as many as planned for an answer worth trusting.

| Difference between the versions | People needed in each group |
|---|---|
| Very large (0.8 of the spread between people) | 25 |
| Large for a change in one lesson (0.5) | 64 |
| Realistic for a small change (0.2) | 393 |

These find a real difference of that size four times out of five. So compare big differences, on lessons many people open, one at a time.

## The rules

| Rule | Why |
|---|---|
| The lesson, the other version, the questions, the number of days and the number of people are fixed in a reviewed migration before it starts | Otherwise one can choose, afterwards, the measure that looks good |
| Only first answers scored by the server count, within the same number of days after first opening the lesson. A person counts when those days are over | Answers are shown after scoring. Everyone gets the same time |
| Each person counts once: the average of their answers | Someone who answers more does not weigh more |
| Only the planned number in each group counts, in the order they started | The result does not move after it is first shown |
| No score is shown to anyone before that number, or before the comparison is over | Looking every day and stopping when it looks good finds differences that are not there |
| **Exception:** the report says when the other version is *clearly worse* (over 3.3 standard errors, 20 people in each group) | To stop it early for the learners' sake |
| It ends after 180 days at most, and starts once | Nobody stays in a forgotten comparison |
| One comparison for each lesson at a time | Two would mix |
| It stops giving out versions when the published lesson changes | The two are no longer what was reviewed |

## The result

On the **Comparisons** tab of `/admin/analytics`, for administrators only:

- The average score of each group, the difference, and its plausible range (± 2.1 standard errors, about 95%). When the range includes zero, there is no clear difference, and the published version stays.
- The share of each group that answered a question, and that finished the lesson. A large difference there can make the scores misleading. A share is hidden when it would point at one to four people.
- A warning when the groups differ in size more than chance explains.

When the other version wins, publish it as the next version of the lesson, in the usual way. Nothing is published automatically.

## Privacy

- **Asked first.** The notice says it: "We may show you one of two reviewed versions of a lesson, picked at random, and compare how each group does. We only show results for groups of 20 or more people."
- **Kept:** which version, and when it was first opened (`analytics.lesson_comparison_people`). It is deleted when the person opts out or deletes the account, and is in their export (`export_my_lesson_versions()`).
- **The daily checks** ([ANA-403](ANA_403_DAILY_CHECKS.md)) look for such a record of someone who did not opt in.
- **Not for this:** prices, what is free, hints in a graded check, accessibility, or anything that would keep something from half of the people that they need. Only how a lesson explains.

## Writing one

In a migration, with `private.add_lesson_comparison(...)`. The other version is the whole list of blocks in order: `{"id": …}` takes a published block as it is, and anything else is a new block. Review the new text as any lesson text, and give the questions that decide: the lesson's own, unless there are none. Plan the number of people with the table above.

An open-textbook lesson gets a new id with every new version of its goal. Write the comparison for the version that is live, and expect to write it again after an import.

### The first one

`percent-summary-first`: Prealgebra 6.1 *Understand Percent*. The other version adds a summary of five lines after the list of objectives. The lesson's own 12 questions decide, within 14 days, with 64 people in each group. It is written and **not started**.

## Limits

- **Someone who read the lesson under an earlier version of the goal** has another lesson id there, and can join.
- **A version can be stored and not shown** when the answer takes longer than three seconds. The person then sees the published lesson once and the stored version next time. This makes a difference look slightly smaller, never larger.
- **The people are those who opted in.** They may differ from everyone else.

## Tests

`supabase/tests/ana_205_lesson_comparisons_test.sql` (72 assertions), `test/services/analytics/lesson_comparisons_test.dart`, `test/widgets/analytics/lesson_comparisons_view_test.dart`, `test/services/lesson/lesson_version_test.dart`.
