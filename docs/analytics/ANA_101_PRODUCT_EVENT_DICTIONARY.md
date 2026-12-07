# Product event dictionary (ANA-101, ANA-106, ANA-201, ANA-203)

**Status:** Live code. Nothing is collected today, because no account has been made eligible ([ANA-007](ANA_007_ELIGIBILITY_AND_ERASURE.md)). This page is the contract for every optional product event in [the analytics plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md).

## When an event is recorded

All of these must hold. The server checks every one except the first again, and refuses otherwise.

1. The `analytics.product_events` switch is on.
2. The person is signed in to a permanent account, not a guest.
3. The account has been marked eligible by a trusted server process.
4. The person opted in to the notice the server currently approves.
5. `analytics.product_release_gate` allows collection.

## The events

Every value comes from the fixed list shown, except the resource ids. The server refuses anything else, so a changed app cannot store typed words.

| Event | Values | When |
|---|---|---|
| `app_session_started` | `surface`: `learn`, `library`, `progress` | Once per app run |
| `surface_viewed` | `surface`: `learn`, `library`, `progress` | The main destination changes |
| `lesson_engaged` | `resource_id`; `mode`: `open` | A lesson opens |
| `resource_opened` | `resource_id`; `resource_type`: `objective`; `source_tier`: `companion_gap` | A lesson is opened from a gap on a goal |
| `resource_search_submitted` | `source_type`: `library`, `library_goal`; `result_band`: `none`, `few` (1 to 5), `many` (6 or more) | A Library search has loaded and stayed unchanged for a second. `library_goal` means it was limited to the active goal |
| `external_resource_shown` | `resource_id`; `provider_category`: `issuer`, `regulator`, `preparation`, `exam_reference` | An official link from our reviewed catalog was on the screen for a second. Once per link per app run |
| `external_resource_clicked` | `resource_id`; `provider_category`: `issuer`, `regulator`, `preparation`, `exam_reference` | An official link from our reviewed catalog opened |
| `feature_error_observed` | `error_category`: `offline`, `timeout`, `denied`, `not_found`, `server`, `unknown`; `feature`: `library_search`, `library_catalog`, `goal`, `lesson`, `progress` | Something did not load. Once per pair per app run |
| `simulation_started` | `simulation_id`: a simulation of `SimulationActivityRegistry` | A simulation opened |
| `simulation_ended` | `simulation_id`; `outcome`: `completed`, `left`, `failed` | It was finished, closed before the end, or did not load. At most one for each start |

Details that matter when reading the numbers:

- **Searches.** The words are compared in memory and never sent. A search is skipped when any source was still loading or failed, because an incomplete count would read as "found nothing". Searches on other screens are not counted.
- **Official links.** `resource_id` is `<source_namespace>:<source_key>` in `catalog_verified_destinations`, or the id of the exam reference revision. The server checks that the row exists. Links people add, outside-study resources and videos do not go through `openOfficialLink`, so they are never recorded. A click is not evidence of learning. What counts as shown, and the figures made from both events: [ANA-201](ANA_201_OFFICIAL_LINK_JOURNEY.md).
- **Simulations.** No choice, score or typed value has a place in these events, and nothing that decides mastery reads them ([ANA-203](ANA_203_SIMULATIONS.md)).
- **Failures.** The category comes from the error's type and status code. Its message is never read.

## Not sent, because the server already knows

| Question | Where the answer is |
|---|---|
| Which type of goal was chosen, and when | `public.learning_contexts` (`root_type`, `created_at`) |
| How long someone studied | `private.learner_progress_events` |
| Whether a follow-up check was taken | The checks themselves, as [the companion report](COMPANION_OUTCOME_REPORT.md) counts them |

Opening a practice hint (Phase 6) sends no event: the answer that follows is marked hinted for grading, and the server keeps it out of the first answers ([ANA-202](ANA_202_LEARNING_CHANGE.md#first-answers-what-is-kept)).

Reports on these must still count opted-in accounts only. `goal_selected` was in the first version of this list and was never sent; the server no longer accepts it.

## The notice

The app shows the notice in the opt-in dialog, on **Settings → Privacy → Product analytics** and, shortened, on the Learn card. Its words and version are in `lib/services/analytics/analytics_notice.dart`; the server's version is `analytics.product_release_gate.approved_policy_version`. When they differ, the app neither offers the opt-in nor records, and the server refuses consent, so a learner with an old cached app cannot opt in until it updates.

**Since `kinds-2026-12-05` the notice names kinds of information, not events:** what you use, when something fails, first answers to scored questions, and group comparisons. It tells learners that new details within these kinds may be recorded without asking again, and that a new kind needs a new opt-in. Each event names its kind in `ProductEventKindNotice.dataKind` (`lib/services/analytics/product_event.dart`), so a new event cannot compile without one.

**Changing the notice is expensive.** A new version withdraws every opt-in and deletes every event collected under the old one (`analytics.invalidate_old_product_policy()`). Before 2026-12-05 the notice listed events, and its version changed five times in ten days. So:

- A new event, value or report that fits a kind: no notice change, no new version.
- Something that fits no kind: get the owner's approval for the words, and save such changes up so learners are asked again rarely, never in the middle of a pilot without telling testers first. Then in one PR change `analytics_notice.dart` (words and version), the approved words in `test/services/analytics_notice_test.dart`, `docs/legal/PRIVACY_POLICY.md` §2.4 and the server's version in a new migration. Deploy the database and the web app together.

| Version | Change |
|---|---|
| `basic-2026-11-26` | Outside-study counts |
| `basic-2026-12-02` | "We also record whether a search found anything, which official links you open, the type of goal you choose and when something fails. We never record the words you search for." |
| `basic-2026-12-03` | "We also record whether a search found anything, which official links we show you and which you open, the type of goal you choose and when something fails. In groups of five or more people, we count how many come back to study after opening a link. We never record the words you search for." |
| `basic-2026-12-04` | Adds: "When we score a question, we also keep your first answer to it: whether it was right and, for multiple choice, which option you picked. We use this to find faulty questions and, in groups of five or more people, to see whether scores go up after studying. We keep it until you opt out or delete your account. In groups of five or more people, we also count how many study or answer a question in the week after choosing their first goal." "Never your answers" is gone: it was wrong ([ANA-202](ANA_202_LEARNING_CHANGE.md#first-answers-what-is-kept)) |
| `basic-2026-12-05` | Adds to the second sentence of `basic-2026-12-03`: "which simulations you start and whether you finish, leave or hit a fault," after the official links. And: "We may show you one of two reviewed versions of a lesson, picked at random, and compare how each group does. We only show results for groups of 20 or more people." ([ANA-203](ANA_203_SIMULATIONS.md), ANA-205) |
| `kinds-2026-12-05` | Rewritten as four kinds of information (what you use, when something fails, first answers, group comparisons), what is never recorded, how long it is kept, and that a new kind needs a new opt-in. Nothing new is collected. |

## Adding an event or value

1. Ask whether the server already knows it.
2. Pick its kind in `ProductEventKindNotice.dataKind`. If none fits, the notice needs new words and a new version (see above).
3. Add it to `ProductEvent.allowedValues` **and** to `analytics.product_event_value_allowed` in a new migration. `test/services/product_event_contract_test.dart` fails until they match. Deploy the database first: the app keeps an event the server refuses and stops sending until it expires after 7 days.

## Separate streams

- `public.learning_events` is verified learning evidence, and `private.learner_progress_events` and `public.learner_activity_progress` are progress. Product events never mix with them.
- `public.usage_events` is API and quota use, not people.

## Tests

`test/services/product_event_contract_test.dart`, `library_search_observer_test.dart`, `feature_failures_test.dart`, `product_telemetry_test.dart`, `test/widgets/official_link_test.dart`, `test/widgets/simulation/simulation_telemetry_test.dart`, `supabase/tests/ana_106_high_value_events_test.sql`, `ana_201_official_link_journey_test.sql` and `ana_203_simulations_test.sql`.
