# ANA-107 — Daily product analytics read model

**Status:** Shipped 2026-12-01 (migration `20261201040000`). Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §12, ANA-107.

## What it is

`analytics.product_daily_rollup` holds one row per UTC day of aggregates. It has no user IDs and is not readable by browsers.

| Column | Meaning |
|---|---|
| `active_users`, `sessions`, `events` | Distinct users, distinct session IDs, and accepted events whose `occurred_at_client` falls on that UTC day |
| `event_counts`, `surface_views` | Counts by event name, and `surface_viewed` counts by surface |
| `late_events` | Data quality: events received more than 1 hour after they occurred (offline queue) |
| `clock_ahead_events` | Data quality: events whose client clock was ahead of the server |
| `learners_studying`, `lesson_days_completed`, `active_study_seconds` | Learning outcomes for **opted-in learners only**, aggregated from the canonical `learner_activity_progress` projection (reset-aware). Nothing is copied |
| `raw_complete` | False only if the day had already passed raw-event retention when it was first computed |

Only opted-in, eligible accounts are counted, the same cohort rule as `get_learner_signal_report`.

## Late arrivals and finality

Events may arrive up to 7 days late, because the ingest RPC accepts `occurred_at_client` up to 7 days back. Every refresh recomputes the last 8 days, so a late batch corrects its own day. The admin read marks a day **final** once it is older than that window (`final_through`); newer days are shown as provisional.

## Refresh without a scheduler

`pg_cron` is installed in production for study reminders, but ANA-010 decided analytics adds no cron jobs ([ANA-010](ANA_010_SECURITY_AND_SCHEDULER.md#scheduler-pg_cron)). Instead:

- `public.get_product_analytics_daily(7|30|90)`, which is admin-only and denies anonymous users, refreshes the late-arrival window and any missing day in range before reading.
- `analytics.purge_expired_product_events()` rolls up the days it is about to delete (from complete raw data) before deleting. Daily history therefore outlives the 90-day raw retention. The purge runs only when the owner enables `.github/workflows/analytics-retention.yml`.
- `analytics.refresh_product_daily_rollup(from, to)` is the manual refresh, for `service_role` only.

## Privacy on read

A day with fewer than 5 active users (or fewer than 5 studying learners, for the learning fields) is returned as `small_cohort_suppressed`, with no counts. A day with nothing recorded is `not_measured`, never zero. Withdrawing consent deletes a learner's raw events (ANA-103). Rollups of days already computed keep their counts, because they are non-user-level and the small-cohort floor still applies on read.

## Where it shows

Product Analytics (admin) → **Daily (UTC)**. Each day shows active users, sessions, events, the quality counters and the learning fields, marked *provisional* until final.

## Tests

`supabase/tests/ana_107_product_daily_rollup_test.sql` (24 assertions) covers:
- privileges, and denial for learners, anonymous guests and unsupported windows;
- correct counts, the quality counters, and learning for consented learners only;
- suppression, and late-arrival correction;
- the purge rolling up before deleting, and history kept past raw retention.

Two mutations were checked: removing the late-window refresh, and dropping the consent filter. Both are caught.

Flutter: `test/services/product_analytics_overview_service_test.dart` (strict parsing) and `test/widgets/product_analytics_overview_screen_test.dart`.
