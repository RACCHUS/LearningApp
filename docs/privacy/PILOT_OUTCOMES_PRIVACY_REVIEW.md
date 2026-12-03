# Privacy review: learner pilot evaluation (ingestion plan v1.2, IN-8)

Date: 2026-11-30. Reviewer: Claude (AI agent), under the owner's delegation. This is an engineering privacy review against plan v1.2 §16.2–§16.3 and the existing analytics controls, in the form of [PROMPT_QUALITY_PRIVACY_REVIEW.md](PROMPT_QUALITY_PRIVACY_REVIEW.md). It is not legal advice.

Reviewed: the [pilot evaluation protocol](../content_intelligence/PILOT_EVALUATION_PROTOCOL.md) and every data source it reads.

## 1. What the pilot reads

The protocol adds **no new collection, table, event or switch**. It reads aggregates of data that already exist under their own consent and review:

| Source | What it holds | Who is in it | Existing control |
|---|---|---|---|
| `private.item_response_log` (`20261124120000`) | First graded answer per item: item, correctness, time | Signed-in learners with product-analytics consent only; guests never | Rows deleted when consent is withdrawn (trigger) and on account deletion (cascade); no learner can read the table |
| `get_item_statistics` / `compute_item_statistics` (`20261124110000`) | Per-item CTT statistics | Consenting learners, first response only | Admins, moderators and service role only; items with fewer than 5 learners keep no statistics |
| `get_learner_signal_report` (`20261125010000`) | Per-objective completion, check failure share, median active time vs estimate | Consenting learners only | Admins and moderators; groups under 5 suppressed (`small_cohort_suppressed`) |
| `learner_activity_progress` (`20261110190000`) | Active-study seconds per lesson | The learner's own progress sync | Read for the pilot only through the consent-filtered reports above |
| `private.generated_lesson_feedback` (`20261121060000`) | "Rate this lesson" chips on AI-written lessons | Signed-in learners who tap a chip | Admin aggregate only; feedback never changes the lesson |

## 2. Checks

| Area | Finding | Result |
|---|---|---|
| Purpose | Feasibility evidence for the pilot slices and revision work (§16.3–§16.4). | Pass |
| Minimisation | Aggregates only; no new fields; no free text; no exam results or self-reports collected. | Pass |
| Consent | Only accounts with product-analytics consent are counted; withdrawal removes them at once. | Pass |
| Age | No route assignment exists; any future assignment excludes accounts under the age threshold (protocol §3). | Pass |
| Disclosure | Every report suppresses groups under 5 accounts and shows sample sizes; reports are admin-only; evidence reports in the repository contain aggregates only. | Pass |
| New processing | None. Route assignment or delayed follow-ups would be new processing: they need a separate opt-in, an addendum to this review, owner approval and a default-OFF key (`analytics.pilot_outcomes`). | Pass (deferred) |
| Third parties | None; data stays in the project's Supabase database. | Pass |
| Learners and AI | Learner data is never sent to an AI model for the pilot; AI agents read only the aggregate reports. | Pass |

## 3. Residual risks (accepted)

- With very few learners, even aggregates could point to one person. The under-5 suppression applies to every report, and evidence reports state counts only where they are 0 or at least 5.
- An admin comparing reports over different windows could narrow a small group. Admin access is the owner alone today; revisit if more admins are added (same finding as the prompt-quality review).

## 4. Verdict

Acceptable as written. Nothing changes for learners. Revisit before any route assignment, delayed-retention follow-up or new pilot instrumentation is built.

## 5. Addendum: scores before and after the lessons (ANA-202, OWNERDATE)

Reviewer: Claude (AI agent), under the owner's delegation. Reviewed: [ANA-202](../analytics/ANA_202_LEARNING_CHANGE.md), migration `20261211010000`.

- **Correction.** This review passed `private.item_response_log` on consent, but missed that the opt-in notice said "never your answers". The notice now names first answers, and its new version withdraws every earlier opt-in. On 2026-12-03 production had no opt-in and no logged answer, so nobody was affected.
- **New use.** First answers are also used to compare a person's scores before finishing an objective's lessons, in the week after, and up to day 60. The notice says so. Nobody is asked to come back, reminded or assigned to anything, so this is not the delayed follow-up that §4 holds back, and `analytics.pilot_outcomes` is still not needed.
- **New record.** `private.item_answers_shown`: item, person and time, for a question whose answer was shown before it was answered. Same consent, same deletion and no reader except the server.
- **Retention.** Both are kept until the person opts out or deletes the account. Comparing needs months, and the notice says it.
- **Access.** The person's export includes both.
- **Disclosure.** Administrators only. Five people or zero, averages from 20 people, directions all together or not at all, and the number who finished is withheld when it would reveal a group of one to four.

Verdict: acceptable once the owner has approved the words of the notice (approved OWNERDATE). §4 still applies to route assignment, reminders to come back, and new pilot instrumentation.
