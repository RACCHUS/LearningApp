# ANA-201 — Official links: shown, opened, and what came after

**Status:** Built 2026-12-03 (migration `20261210010000`). Nothing is counted until people opt in. Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §7, ANA-201.

LearningApp sends people to the pages of exam boards, issuers and regulators. This shows how often a link we show is opened, and what the person did in LearningApp in the next seven days. It is part of the **Usage & discovery** tab of `/admin/analytics` ([ANA-108](ANA_108_ADMIN_SURFACES.md)), which is for administrators only.

## What is recorded

One new event, `external_resource_shown`, with the same two fixed values as opening a link ([dictionary](ANA_101_PRODUCT_EVENT_DICTIONARY.md)). Everything after opening comes from records that already existed.

- A link is **shown** when at least half of its control is on the screen at two checks a second apart. A link in another tab, under another page, scrolled past, or on the screen while the app is in the background is not shown.
- It is sent once per link, account and app run. Opening a link records it as shown first, so an opened link was always shown.
- Only links from our reviewed catalog. `OfficialLinkShown` wraps exactly the controls that call `openOfficialLink`. Links people add themselves, outside-study resources and videos are never recorded, shown or opened.
- The server refuses a link that is not in the catalog.

The unit is a **listing**, not an address. A licence with three study links, or a regulator's page and its step citations, is one link of that kind. An exam reference is one revision of the reference list, so it carries its version.

## The figures

| Figure | Counts | Out of |
|---|---|---|
| Links shown | (person, link) pairs shown in the period, by kind | — |
| Of those, opened | Pairs the person opened at or after the time it was first shown | Links shown |
| Share of shown links opened | Opened ÷ shown. Needs 20 people who were shown a link | Links shown |
| Links opened (7 days after) | Openings from a period of the same length that ended 7 days ago, so that each has had all 7 days. Opening one link several times in one app run counts once | — |
| Came back to LearningApp | Started the app again, opened a lesson or answered a question we scored, within 7 days. Looking around in the same app run is not enough | Links opened |
| Share that came back | Needs 20 people who opened a link | Links opened |
| Opened a lesson | A lesson opened within 7 days, in the same app run or later. Activity, not evidence | Links opened |
| Answered a question we scored | An answer in `private.item_response_log` within 7 days. The log keeps only the first answer to each question, so this can be too low, never too high | Links opened |
| Where official links come from | Published listings of each kind today, with the dates of the oldest and newest check. Not about people | — |

The rules are the ones every report follows: five people or zero, parts shown all together or not at all, and no person, session or link named. Until something recorded is seven days old, the seven-day figures read "Not measured yet", not zero.

## What it does not say

- **What happened on the other site.** LearningApp cannot see it. The time between opening a link and coming back is never used as study time.
- **That a link helped.** People who come back may have done so anyway. Comparing links or sources as better or worse would need a planned comparison (ANA-205).

## The notice

The notice said "which official links you open". It now also covers showing a link and counting who comes back, as version `basic-2026-12-03`. The words are in [the dictionary](ANA_101_PRODUCT_EVENT_DICTIONARY.md#the-notice). The new version withdraws every earlier opt-in. Production had none.

## Tests

`supabase/tests/ana_201_official_link_journey_test.sql` (31 assertions; 20 deliberate faults were tried, and each was caught), `ana_106_high_value_events_test.sql`, `test/widgets/official_link_test.dart`, `test/services/product_telemetry_test.dart` and the report tests of ANA-108.
