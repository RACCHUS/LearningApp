# ANA-404 — Our own analytics or a platform

**Status:** Decided 2026-12-04: **keep our own, buy nothing.** Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §13, ANA-404. PostHog stands for the dedicated platforms here: it is the one the plan names, it has the largest free allowance we know of, and it can be self-hosted. Its figures are from its own pages on 2026-12-04 ([sources](#sources)).

## Why

Money is not the reason: PostHog would be free at our size. The reasons are these.

1. **The reports are built, and what matters most in them is not clicks.** Whether someone learned is decided by first answers that the database scored ([ANA-202](ANA_202_LEARNING_CHANGE.md)), by progress and by the catalog. A platform sees none of that unless we send it there.
2. **The promise to learners gets weaker.** Today what is recorded stays in our own database, and withdrawing deletes it at once. With a platform, a second company holds it.
3. **There is nothing to explore yet.** No account has opted in. A better tool for asking questions does not help before there is something to ask about.

## Compared

| | Our own (now) | PostHog Cloud | PostHog on our own server |
|---|---|---|---|
| **Cost** | $0. Uses the free database, up to about 900,000 events ([ANA-401](ANA_401_LOAD_TEST.md)) | $0 for a million events a month, one project, a year of history. Above that $0.00005 an event, or $0.000198 when it belongs to a known person, which ours do | A server with 4 processors and 16 GB of memory, all year, and someone to look after it |
| **Who holds the data** | We do, in one database | PostHog (EU or US) | We do |
| **Consent** | The server refuses an event without a current opt-in | The app must not send. Nothing on the server checks it | Same |
| **Withdrawing or deleting an account** | Deletes the events in the same step | A second request, done in the background. Copies stay in backups until those expire | A second request |
| **Small groups** | Counts of 1 to 4 people are never shown | Everyone with access sees single people | Same |
| **Asking a new question** | A new report: a migration, tests and a release. Hours, with an AI building it | Minutes, in a browser, without code. **Clearly better** | Same |
| **Comparing two versions** | One kind, for lessons (ANA-205) | Any kind, with the statistics built in. It would measure clicks, not first answers | Same |
| **Recordings of the screen** | None, on purpose | Yes. Our notice promises not to record what people type | Same |
| **In the app** | Nothing to download: part of the app. Cost measured in [ANA-402](ANA_402_COST_ON_THE_DEVICE.md) | 131 KB more to download, and another address to allow in the security policy | Same |
| **Support** | None | Community | None, and no guarantee |
| **Moving there** | — | A new notice, so every opt-in is asked again. A second deletion path, export and test. The reports rebuilt, or two sets of figures that differ | Same, and the server |

## What would change the decision

Look at it again when one of these is true:

- **Space:** the daily check `room_left` warns and shorter keeping is not acceptable. The paid Supabase plan comes first in that comparison, because it fixes the database for everything.
- **Questions:** three or more new questions in a month each needed a new report, and there were enough people to answer them.
- **Someone else needs the figures** who cannot open `/admin/analytics` or should not.

Even then, send only what the notice names, keep scored answers here, and have the owner approve the vendor, its data agreement and the new notice first.

## Sources

- [PostHog pricing](https://posthog.com/pricing) and [product analytics pricing](https://posthog.com/docs/product-analytics/pricing)
- [PostHog data storage, deletion and backups](https://posthog.com/docs/privacy/data-storage)
- [Self-hosting PostHog](https://posthog.com/docs/self-host)
- Download size: `array.js` from PostHog's US address, compressed with gzip, 2026-12-04
