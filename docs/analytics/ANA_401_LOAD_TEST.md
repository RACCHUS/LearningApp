# ANA-401 — Analytics under far more use than there is

**Status:** Measured and fixed 2026-12-04 (migration `20261212040000`). Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §13, ANA-401.

**Result:** sending events is fast at any size this project can have. Three reports were too slow for a browser, whose questions the database stops after 8 seconds. They are now fast enough. The first real limit is the 500 MB of the free database, not speed.

## How it was measured

`tool/analytics_load_test.py` copies a local database inside its own container, fills the copy with made-up people who opted in, measures, and drops the copy. It cannot reach production. Its use is uneven, as real use is: a few people do most of it.

```powershell
python tool/analytics_load_test.py --container supabase_db_LearningApp --people 10000 --events 1000000
```

10,000 people and a million events in 91 days. Production has no events yet, and 28 accounts. Each report was read twice: **first** with nothing in memory or stored, **then** again. This was on the development machine, in Docker. Production hardware is slower, so the figures show what grows badly, not what production will do.

## Reading

| What | Before: first / then | After: first / then |
|---|---|---|
| Overview | 0.4 s | 0.5 s / 0.4 s |
| Daily totals | **72.3 s** / 6.0 s | **13.4 s** / 1.3 s |
| Usage & discovery | **21.4 s** | 4.8 s |
| First steps (marketing) | **14.6 s** | 0.2 s |
| Learning & content | 3.7 s | 4.1 s / 3.8 s |
| Gaps | 0.6 s | 0.7 s / 0.6 s |
| Operations | 0.8 s | 1.0 s / 0.8 s |
| Daily checks (in the background) | 7.4 s | 2.1 s |
| 90-day clean-up of one day (in the background) | not measured | 0.2 s |

The 13.4 seconds happen only when none of the last 90 days was ever stored. The [daily checks](ANA_403_DAILY_CHECKS.md) store each day as it ends, so the report finds them there.

At 2,000 people and 200,000 events, every report takes about a second or less, and the events take 87 MB.

## Sending

20 devices at once, each sending three events a call, as fast as they can: **about 2,300 calls a second, 9 ms each**. Before the new indexes it was 2,600. A thousand people studying at the same time send about 10 a second.

## What was added

- **An index by person and kind of event**, only for the four kinds that reports look up by person (`product_events_user_kind_time_idx`).
- **A small index by time** (`product_events_occurred_brin_idx`): a few kilobytes, because events arrive in order.
- **Daily totals** read each day as a range of time. Before, they read every event for every day.
- **First steps** goes through the events once. Before, it did so for each person.

No figure in any report changed: the tests of ANA-102, 107, 108, 201 and MKT-104 pass as they were.

## What was not added

- **Partitions.** They make deleting old days cheap. That takes 0.2 seconds now.
- **More stored summaries.** Only *Usage* and *Learning* are over half of the 8 seconds, and only at a million events.

## The real limit: space

One event takes **436 bytes** with its indexes. The free plan's database turns read-only at 500 MB, for everyone's progress too, and production uses 76 MB now. So it can hold **at most about 900,000 events**, with nothing else growing.

| Kept for 90 days | Events | Space |
|---|---|---|
| 1,000 people, 10 events a week each | 130,000 | 56 MB |
| 5,000 people, 10 events a week each | 640,000 | 280 MB |

The daily check `room_left` warns at 400 MB.

## When to measure again

- When about **200,000 events** are stored in production, or a report there takes over two seconds.
- After a change to `record_product_events`, to the events table or to a report.
