# ANA-403 — Daily analytics checks

**Status:** Built 2026-12-04 (migration `20261212030000`). Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §13, ANA-403.

Every morning the database checks that the analytics are complete, possible, and only about people who agreed. If something is wrong, the owner gets an email.

## How it runs

1. **05:20 UTC:** the 90-day clean-up ([runbook](ANA_103_ACTIVATION_AND_RETENTION_RUNBOOK.md)).
2. **05:40 UTC:** `analytics.run_daily_checks()`, also by `pg_cron`. It first refreshes the daily totals of the last eight days, so they no longer wait for someone to open the report. Then it stores how many problems each check found, in `analytics.daily_checks`, for 90 days.
3. **07:50 UTC:** the GitHub job [`analytics-daily-check.yml`](../../.github/workflows/analytics-daily-check.yml) asks for the result. It fails when a check failed or when there is no run from the last 26 hours. GitHub then emails whoever last changed the job's schedule.

Step 3 is outside the database on purpose: a database that has stopped cannot say so. The job uses the repository's existing Supabase secrets and prints only the names of the checks, because the repository is public.

The same result is under **Daily checks** on the **Operations & data quality** tab of `/admin/analytics`.

## The checks

Each one found its own fault, and no other check did, in the tests.

| Check | Finds | If it fails |
|---|---|---|
| `clean_up_ran` | No finished clean-up in the last 26 hours | Read `cron.job_run_details` for `purge-expired-analytics` |
| `nothing_too_old` | Events or check results older than 91 days | Same. The privacy notice promises 90 days, so do this first |
| `only_opted_in` | Events, first answers or a lesson version ([ANA-205](ANA_205_LESSON_COMPARISONS.md)) of a guest, an account that is not eligible, or someone who opted out or agreed to an older notice | Turn the `analytics.product_events` switch off, find how they got in, then delete them. This is a privacy fault |
| `totals_match` | A stored day with fewer events than there are, or no stored day | `SELECT analytics.refresh_product_daily_rollup(from, to)`, then find out why |
| `totals_possible` | A stored day with more people than events, parts that do not make the total, or more than 24 hours of study for each person | A fault in the daily totals. Do not trust the Overview until it is found |
| `study_time_matches` | Study time or completion that differs from the records it is made of, in rows changed in the last two days. Worked out a second time, without the app's function | A fault in `private.record_learner_progress_core()`. It concerns every learner's progress, not only analytics |
| `room_left` | A database over 400 MB, of the 500 MB of the free plan. Past that, Supabase makes it read-only and nobody's progress is saved | See what is large with `pg_total_relation_size`. Analytics first: switch collection off, or keep events for fewer days ([ANA-401](ANA_401_LOAD_TEST.md)) |
| `events_arriving` | Five people or more agreed over three days ago, and nothing has arrived for three days | The app and the server may disagree: a notice version or an event the server refuses |

A higher stored total than the events left is normal: withdrawing deletes the events, and the totals stay ([ANA-107](ANA_107_DAILY_ROLLUP.md)). Progress carried over from an earlier version of a lesson has no records of its own and is left out.

Nothing is repaired automatically. A repair would hide the fault.

## Not checked

- **Events lost on a device.** The server never hears of them.
- **Revenue.** There is none (ANA-301 to 304).

## Self-hosting

Without `pg_cron` nothing is scheduled, and the report says that the checks have not run. The GitHub job only runs in this repository.

## Tests

`supabase/tests/ana_403_daily_checks_test.sql` (38 assertions), and the report tests of [ANA-108](ANA_108_ADMIN_SURFACES.md#tests).
