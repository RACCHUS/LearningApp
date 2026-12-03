# MKT-104 — First steps after choosing a goal

**Status:** Live since 2026-12-03 (migration `20261210020000` and that day's web release). Checked signed out: the function and the page refuse. Not yet opened by a signed-in administrator in production. Plan: [marketing plan](../../LEARNINGAPP_MARKETING_ADVERTISING_FINANCIAL_SUSTAINABILITY_MASTER_PLAN.md), MKT-104 (private conversion model).

The "First steps" tab on `/admin/analytics` answers one question: of the people who chose their first goal, how many started on it within seven days? Administrators only. Function: `get_product_analytics_first_steps`.

**Nothing new is collected.** The notice `basic-2026-12-04` says that this is counted (owner approved, 2026-12-03); earlier notices did not. The report reads goals, study days and scored answers the server already keeps, and only for people who opted in.

## Who is counted

People who had opted in **before** they chose their first goal, and chose it on one of N whole UTC days (1, 7 or 30) ending seven days ago. So everyone counted has had seven days, the day of choosing included.

- Someone who opted in after choosing is left out. Their earlier scored answers were never recorded, so they would look as if they had answered nothing.
- Someone who opts out leaves the figures at once, for past periods too. A changed privacy notice withdraws every opt-in, so after one, people count from the day they opt in again.
- A second goal does not count. Guests are never counted.

## Figures

| Figure | Counts people who, after choosing and within the seven days |
|---|---|
| Chose a first goal | Everyone followed |
| Studied or answered a question | Did either of the next two |
| Studied a lesson (activity) | Had active study time or marked a lesson complete |
| Answered a question we scored | Answered a scored question, right or wrong, or handed in a timed exam |
| Did so on another day too | Did either on a later UTC day than the day of choosing |
| Share that started | Studied or answered ÷ chose |

Two details of how the app stores things:

- Study is stored per lesson and UTC day. On the day of choosing, a record counts if it was last touched after the choice, so study begun just before and continued after counts.
- The answer log keeps each person's first answer to each question and never changes it. Answering the same question again is not recorded, so someone who only repeats questions on another day is missed and that figure can be slightly low.

## Withholding

The rules of [ANA-108](ANA_108_ADMIN_SURFACES.md) apply, and one more: a step is withheld when one to four people did it **or** one to four people did not. The share needs 20 people and no such group. If fewer than five people chose a goal, no step is shown.

The steps overlap, and an administrator can subtract one from another. For example, "studied or answered" less "studied" is how many only answered, and that can be fewer than five. It does not say who.

## Not measured, and why

- **Where people came from.** The app does not record which page, search or message brought someone, and nothing here adds that. Search Console counts visits from Google to the guide pages once the owner verifies the site there. Nothing joins the two.
- **Guests and people who did not opt in.** So this is not a share of all new learners, and people who opt in may differ from those who do not.
- **Whether an advertisement became a learner.** That would need new collection, a changed notice and a new decision by the owner.
- **Whether someone learned.** Starting is not a result.

## Today

On 2026-12-03 production had no opt-in, so the report reads "Not measured" until there is one.

## Tests

`supabase/tests/mkt_104_first_steps_test.sql` (27 assertions) covers access, who is followed, each edge of the seven days, and small groups on both sides. Eighteen deliberate faults were planted, and each was caught. The app tests read answers captured from the real function (`test/fixtures/analytics/mkt_104_first_steps.json`). Update that file when the answer changes.
