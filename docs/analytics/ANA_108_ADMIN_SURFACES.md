# ANA-108 — Admin analytics reports

**Status:** Live since 2026-12-02 (migration `20261205010000`). Plan: [analytics implementation plan](../../LEARNINGAPP_ANALYTICS_IMPLEMENTATION_PLAN.md) §11 and §12, ANA-108.

`/admin/analytics` has these reports over one period: the last 1, 7 or 30 days. Beside them are the Gaps report ([ANA-204](ANA_204_GAP_REPORT.md)) and the First steps report ([MKT-104](MKT_104_FIRST_STEPS.md)). Administrators only. Nothing new was collected for them. The official-link figures added since need one new event ([ANA-201](ANA_201_OFFICIAL_LINK_JOURNEY.md)).

| Report | Function | Says |
|---|---|---|
| Overview | `get_product_analytics_overview`, `get_product_analytics_daily` | Active people, events, accounts by kind, totals by UTC day |
| Usage & discovery | `get_product_analytics_usage` | Main screens opened, search outcomes, lessons and official links opened, and what came after a link ([ANA-201](ANA_201_OFFICIAL_LINK_JOURNEY.md)) |
| Learning & content | `get_product_analytics_learning` | Scored answers, scores before and after the lessons ([ANA-202](ANA_202_LEARNING_CHANGE.md)), people's own marks and plain activity, kept apart; then what our own curriculum holds |
| Operations & data quality | `get_product_analytics_operations` | Whether collecting is on and approved, late events, failures, stored days, overdue clean-up, managed AI requests |
| Who can opt in | `get_product_analytics_eligibility_summary`, `set_product_analytics_eligibility` | Registered accounts, how many may opt in and how many have; marks one confirmed adult as able to opt in, or takes it back ([ANA-007](ANA_007_ELIGIBILITY_AND_ERASURE.md)). Not a report: the period does not apply |

## Rules for every figure

- **Administrators only**, checked by the server on every call. A guest is refused even if they hold the role.
- **Five people or zero.** A count of what people did is shown when nobody did it or at least five people did. Otherwise it is withheld. If fewer than five people are in the whole group, the report has no counts at all.
- **No working it out.** When a total is shown with its parts, all parts are shown or none is.
- **A share or an average needs 20 people.** There are three shares: searches that found nothing, shown links that were opened, and openings the person came back from. The averages are the scores before and after the lessons.
- **Unknown is never zero.** Nothing recorded reads "Not measured". Each report lists what it cannot measure, with the reason.
- **No one and nothing is named.** No report returns a person, a session, a lesson, a link, a question or one person's score.

The overview follows the second rule since this migration. Before, it showed each total once five people were active, even if one person had done the thing counted.

Two limits remain, both for an administrator who does arithmetic:

- The overview shows all events of the period together. Subtracting every shown count gives how many *events* a withheld group caused, but not who, or how many people.
- Each period is checked alone. Comparing two periods, or the same one before and after a new event, can show that one more person did something. It does not show who.

## Definitions

The period is the last N × 24 hours by the time the server received the event, as in the Overview. Study progress is stored per UTC day, so for it the period is today and the N − 1 days before.

### Usage & discovery (people who opted in, from product events)

| Figure | Counts |
|---|---|
| Main screens opened | `surface_viewed` by `surface` |
| Searches | `resource_search_submitted` by `result_band` (none, 1 to 5, 6 or more) |
| Share that found nothing | Searches with no result ÷ all searches. 20 people who searched, and every band shown |
| Lessons | `lesson_engaged` |
| Lessons for a gap in outside study | `resource_opened` from a companion gap |
| Official links | `external_resource_clicked` by `provider_category`. Links people add themselves are never recorded |

### Learning & content

People: accounts with an active opt-in. Nothing shows how well one person did. The scores before and after the lessons are defined in [ANA-202](ANA_202_LEARNING_CHANGE.md).

| Figure | Kind | Counts |
|---|---|---|
| Questions answered | Evidence, scored by the server | `private.item_response_log`, which keeps each person's first answer to each question. So it counts questions, not attempts |
| Timed exams finished | Evidence, scored by the server | `clep_simulation_attempts` submitted |
| Lessons marked complete | The person's own mark | (person, lesson) pairs in `learner_activity_progress` with `completed`. A lesson marked on two days counts once |
| Study time | Activity | Active seconds in `learner_activity_progress`, in minutes |
| Goals chosen | Activity | `learning_contexts` created in the period, by type |

Our content today. These figures are not about people and do not depend on the period. Only goals that are public and published count.

| Figure | Counts |
|---|---|
| Goals with a curriculum | Goals whose published version has at least one objective, of all public goals |
| Objectives with a lesson | As in the [coverage matrix](../../LEARNINGAPP_DEMAND_DRIVEN_CONTENT_INGESTION_PLAN_V1_2_2026-11-23.md) |
| Objectives with 6 or more independent checks | Same rule as `get_coverage_matrix`: approved, unchanged since its review, not reported as unreliable. A test compares the two |
| Objectives whose checks can be compared before and after | Two or more of those checks of the same kind ([ANA-202](ANA_202_LEARNING_CHANGE.md)) |
| Lessons with a recorded source | Lessons in those curricula with a `content_source_mappings` row |
| Review date, overdue | `private.target_version_freshness` |

### Operations & data quality

| Figure | Counts |
|---|---|
| Accounts | Guests, registered, reviewed as eligible, opted in. The last is withheld for 1 to 4 people |
| More than an hour late, clock ahead | As in [ANA-107](ANA_107_DAILY_ROLLUP.md) |
| Failures people met | `feature_error_observed` by feature and by cause |
| Events older than 90 days | Product or prompt-quality events. Present means the clean-up has not run |
| Last daily clean-up | When `analytics.run_retention()` last finished. A failed run is not counted. Two days without one shows as stopped |
| Daily checks | What the checks of every morning found ([ANA-403](ANA_403_DAILY_CHECKS.md)) |
| Managed AI requests | `private.ai_managed_daily`: a server meter with no person in it. Requests, not a cost |

## Not measured, and why

- **Activation and retention:** they need people who opted in when they signed up, followed for at least 30 days. There is none yet. The first seven days after choosing a goal are in [First steps](MKT_104_FIRST_STEPS.md).
- **What happens on the other site, or whether a link helped:** LearningApp cannot see other sites, and coming back does not show why ([ANA-201](ANA_201_OFFICIAL_LINK_JOURNEY.md)).
- **Whether LearningApp caused a change, timed exams before and after, verified goal completion, readiness across people:** see [ANA-202](ANA_202_LEARNING_CHANGE.md#what-it-does-not-say).
- **Refused and repeated events:** the server keeps no record of them.
- **Estimated cost:** only bills typed in by an administrator exist, under Support and costs (`/admin/support`).
- **Speed for real visitors:** measured by hand in [ANA-006](ANA_006_PERFORMANCE_BASELINE.md).

## Today

On 2026-12-02 production had no eligible account and no opt-in. Every figure about people therefore reads "Not measured". The content, account, collection and AI figures are real.

## Tests

`supabase/tests/ana_108_admin_surfaces_test.sql` (67 assertions) covers access, small groups, withheld parts, the period, opted-in people only, content counts and the pipeline. Thirteen deliberate faults were tried, and each was caught.

`test/services/product_analytics_reports_test.dart` and `test/widgets/product_analytics_reports_screen_test.dart` read answers captured from the real functions (`test/fixtures/analytics/ana_108_reports.json`). Update that file when a function's answer changes.
