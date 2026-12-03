# ANA-204 — Gap report

**Status:** Live since 2026-12-03 (migration `20261208010000`). Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §12, ANA-204.

The **Gaps** tab of `/admin/analytics` shows what learners look for and do not find, over the last 1, 7 or 30 days. It is for administrators only and reads `get_product_analytics_gaps`. Nothing new is collected, so the privacy notice does not change. The rules of [ANA-108](ANA_108_ADMIN_SURFACES.md) apply.

## What it shows

| Section | About people? | Counts |
|---|---|---|
| Goals without a full curriculum | No | Public published goals whose published version has no objective, by title |
| — chosen by | Yes, opted in | People who chose that goal in the period. Shown from 5 people up |
| Objectives missing something | No | Objectives of public goals without teaching, a block marked as an example, practice, or 6 independent checks |
| Requests | No | Wanted Board topics that are open, and those waiting for review |
| Searches that found nothing | Yes, opted in | Searches in all of Library and in goals only, how many found nothing, and the share from 20 people up |

A goal in the first list has one of three states:

- **Nothing yet:** the goal has a title and a description, and nothing to study.
- **Outline only:** it has sections but no lessons.
- **Lessons, no objectives:** it can be studied, but nothing can be checked against an objective, so there is no coverage or readiness.

## Rules for the figures about people

- **Per goal, five people or nothing.** Zero to four read the same. If only small numbers were hidden, a hidden number would itself say "someone did".
- **Searches: the whole split or none of it.** The split is place by result (none, 1 to 5, 6 or more). If any part rests on one to four people, no part is shown.
- **No typed word.** The app never records one. A search event holds the place and the result band, as fixed values.

## One definition of a missing part

`private.coverage_objective_gaps()` reads `get_coverage_matrix` for every published curriculum and applies the matrix's own rule: teaching, an example, practice (prompts or graded lesson questions), and 6 independent checks.

The moderators' **fill list** (`get_coverage_fill_list`) now uses it too. Since 24 November the matrix had counted graded lesson questions as practice, and only independent questions as checks, but the list had not changed. It named most objectives as lacking practice, and some with six independent checks as lacking checks. Its fields, order and access are the same as before.

## Not measured, and why

- **What people searched for:** the words are not recorded. A request on the Wanted Board names a topic; a search cannot.
- **Official pages we list but do not teach:** the directory of official pages has no links to our goals yet.

## Known limits

- **Examples are counted by their label.** One rule (`private.is_example_block`, migration `20261208020000`) decides for the matrix, the rescue suggestions and the version evidence: an example block, or reading text that starts with "Example" or with the heading "Applied Problem". An example inside other text, such as a call-out, is not counted. That is why the report says "No block marked as an example".
- **Small groups and periods:** as in ANA-108, comparing two periods can show that one more person did something. It does not show who.

## Tests

`supabase/tests/ana_204_gap_report_test.sql` (42 assertions) covers access, which goals are named, small groups, the split, the period, and agreement with the Learning report, the coverage matrix and the fill list. Twenty-one deliberate faults were tried; each was caught by it or by `coverage_fill_list_test.sql`.

`test/services/product_analytics_reports_test.dart` and `test/widgets/product_analytics_reports_screen_test.dart` read answers captured from the real function (`test/fixtures/analytics/ana_204_gaps.json`). Update that file when the function's answer changes.
