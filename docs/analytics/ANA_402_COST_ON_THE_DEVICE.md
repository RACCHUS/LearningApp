# ANA-402 — What collecting analytics costs on the device

**Status:** Measured and fixed 2026-12-04. Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §13, ANA-402.

**Result:** with collection on, the app starts as fast and answers a click as fast as with collection off. It makes 3 more requests in a visit and sends 8 KB more. Before this work it made 19 more requests, and on a slow phone a click took about 70 ms longer.

## Why not two groups of real people

The plan asks to compare people whose app collects with a control group. The control group would be people who did not agree to anything, and their speed would have to be recorded. So the same build is compared with itself, on one machine, with made-up accounts. Nothing is collected from anyone.

## How it was measured

`tool/analytics_client_cost.mjs` opens the release build in Chrome as the same signed-in person, with the `analytics.product_events` switch off and on in turn, in a fresh browser profile each time. It clicks Library, Progress and Learn four times, and waits until everything is sent. It works only against a local Supabase, and fails if the switch was not really off, or if an event did not arrive. The commands are at the top of the file.

- **Desktop:** 8 pairs of visits, full speed.
- **Phone:** 12 pairs, a small screen and a processor slowed four times.

Each visit with collection on recorded 14 events.

| Measure | Desktop: off | Desktop: difference with it on | Phone: off | Phone: difference with it on | Allowed (desktop / phone) |
|---|---|---|---|---|---|
| First picture | 938 ms | −24 ms (−76 to 112) | 2,856 ms | +10 ms (−176 to 192) | 100 / 400 ms |
| Work of the main thread in the visit | 5,456 ms | +21 ms (−67 to 132) | 11,902 ms | +94 ms (−568 to 640) | 100 / 400 ms |
| A click, median | 44 ms | +2 ms (−4 to 8) | 220 ms | −6 ms (−128 to 40) | 16 / 64 ms |
| The slowest click | 104 ms | +4 ms (−16 to 16) | 612 ms | +8 ms (−96 to 256) | 50 / 200 ms |
| Requests to the server | 19 | +3 | 19 | +3 | 6 |
| Sent to the server | 28 KB | +8 KB | 28 KB | +8 KB | 15 KB |
| Waiting on the device, at most | 0 | 6 KB | 0 | 6 KB | 10 KB |

The difference is the median over the pairs, with the lowest and highest. Most are smaller than how much two visits differ anyway. Event Timing is the data behind INP. LCP is not given, because the app paints into a canvas, which LCP does not count ([ANA-006](ANA_006_PERFORMANCE_BASELINE.md)).

## What was wrong and is fixed

- **One request for each event.** The server takes 25 at once, but the app sent them one by one: 14 requests for 14 events. It now sends what is waiting together. The server takes all of a batch or none, so if it refuses one, the app tries smaller batches, and only the refused event and those after it wait.
- **The Progress screen asked the server on every visit whether the person had opted in**, to decide about showing the invitation. It now uses the answer the app already has, for ten minutes or until the person changes their choice.
- **Storing an event held up the screen that was just opened.** Everything stored on the device was read four times for each event, before the screen could paint. It is now read once, after the screen has painted.

## When to measure again

- After a change to `ProductTelemetry` or `ProductEventOutbox`.
- After adding an event that is recorded often.
- When the app starts using a newer Flutter version, together with [ANA-006](ANA_006_PERFORMANCE_BASELINE.md).

The tool exits with an error when a measure passes its limit. It is not part of CI: shared machines vary more than the limits.
