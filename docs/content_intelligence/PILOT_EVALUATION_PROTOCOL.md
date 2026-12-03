# Pilot evaluation protocol (ingestion plan v1.2, IN-8)

Date: 2026-11-30. Author: Claude (AI agent), under the owner's delegation (D-16, "all your calls"). Status: **in force for descriptive reporting; the comparison has not started** (its start conditions below are not met).

This protocol fixes, before any data is analyzed, what the pilot measures, how competence is defined, what the comparison would be and when it may start (plan §16.2–§16.3). The privacy review is [PILOT_OUTCOMES_PRIVACY_REVIEW.md](../privacy/PILOT_OUTCOMES_PRIVACY_REVIEW.md). Results go in dated evidence reports, the first being [PILOT_EVIDENCE_REPORT_2026-11-30.md](PILOT_EVIDENCE_REPORT_2026-11-30.md).

## 1. Pilot slices

| Slice | Target and version | Task family | Readiness |
|---|---|---|---|
| Algebra (faithful route) | `open-openstax-college-algebra-1e` R9, chapter 1 (6 objectives) | Math, imported open textbook | 36 held-out checks, AI-reviewed |
| Numeracy (underserved lane) | `open-openstax-prealgebra-1e` R9, chapter 6 (5 objectives) | Math, imported open textbook | 30 held-out checks, AI-reviewed |
| Excel | `software-excel-fundamentals` EXCEL-PILOT-5 | Software skill with a hands-on performance task | 6 held-out checks, AI-reviewed |
| Algebra (optimized route) | `clep-college-algebra` 2026-R2 (20 objectives) | Math, original lessons on an exam blueprint | 120 held-out checks, AI-reviewed |
| Psychology (study material) | `clep-introductory-psychology` 2026 (25 objectives) | Conceptual, non-math | Hidden: no independent checks yet |

The two algebra targets are the faithful and optimized routes of §16.3. They overlap on the objectives mapped in `data/concept_mappings/` (3 exact, 2 partial), so a comparison is only possible on those objectives.

## 2. Competence and outcome definitions (fixed now)

- **Objective competence:** at least 80% of an objective's held-out checks right on the **first** attempt, with at least 4 answered. Practice, revealed answers and repeated attempts never count (D-14).
- **Primary outcomes** (§16.2):
  1. first-attempt held-out accuracy per objective (from `private.item_response_log`);
  2. study effort to competence: active study seconds on the objective's lessons before the first held-out answer (from `learner_activity_progress`, an active-study proxy, not total time);
  3. delayed performance: since ANA-202 ([definitions](../analytics/ANA_202_LEARNING_CHANGE.md)), a person's first answers to *different* questions of the same kind, 7 to 60 days after finishing the objective's lessons. Asking people to come back at a fixed time would still need new instrumentation (see §6).
- **Secondary:** completion of every linked lesson, the §16.4 learner signals (`get_learner_signal_report`), "Rate this lesson" chips on AI-written lessons, and return after a gap. Self-reported exam results are not collected.
- Absence of evidence is reported as missing, never as failure.

## 3. Comparison plan

- **Design:** faithful route (open-textbook College Algebra) vs optimized route (CLEP College Algebra), on the shared mapped objectives, with the same held-out standard. Volunteers only; nobody is denied either route (both stay open to everyone).
- **Sample size:** to detect a 10-point difference in first-attempt held-out accuracy (assumed SD 20 points, two-sided α = 0.05, power 0.8) needs about **63 learners per route** who answer the shared objectives' checks. Below that, results are **descriptive only**: counts, medians, ranges, missingness, no p-values and no causal language.
- **Analysis when reached:** difference in mean accuracy with a 95% confidence interval, adjusted for baseline (the learner's first check on the target) where available; attrition and accessibility issues reported alongside.
- **Start conditions for any route assignment** (all required, none met on 2026-11-30):
  1. at least 130 eligible, consenting adult accounts active on algebra in 30 days;
  2. a separate opt-in for the assignment, on top of base analytics consent;
  3. a privacy-review addendum for the assignment data;
  4. the owner's explicit approval of the assignment;
  5. no assignment for accounts under the age threshold.

## 4. Cold-start validation (in force now)

Until enough learners exist (§16.3 "Cold start"), each slice is validated by:

1. a walk-through against the §8.5 acceptance test (study the slice, see its reviews in the daily plan, take a mock section that draws its items, see the projection change, no protected key in any client payload), done by the AI agent on a local stack and on the live site as a guest, recorded in the evidence report;
2. the automatic and independent-AI checks already required by each slice's tier (§9.2);
3. descriptive item statistics only when the existing engines produce them, with their sample sizes.

Outcome evidence never blocks T1/T2 content that passes its gates; it blocks only claims and scaling decisions.

## 5. Reporting

- A dated evidence report at each monthly portfolio review (§17), aggregate only, groups under 5 accounts suppressed, sample sizes and missingness always shown.
- Never: individual data, small-group data, efficacy claims from descriptive data, or the words "proven", "effective" or "will pass".

## 6. Instrumentation decision

No new pilot-outcome data is collected. Everything above comes from existing, consented sources. The proposed key `analytics.pilot_outcomes` (plan §13) is **not registered**, because nothing exists for it to control. It is added, default OFF, only if delayed-retention follow-ups or route assignment are built, after the addendum and owner approval in §3.

## 7. Recruitment

Pilot recruitment belongs to the [marketing and sustainability plan](../../LEARNINGAPP_MARKETING_ADVERTISING_FINANCIAL_SUSTAINABILITY_MASTER_PLAN.md). Inviting volunteers is outward-facing, so it is the owner's step; nothing has been sent.
