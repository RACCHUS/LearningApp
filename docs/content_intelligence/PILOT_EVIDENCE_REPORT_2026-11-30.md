# Pilot evidence report, 2026-11-30 (ingestion plan v1.2, IN-8)

First report under the [pilot evaluation protocol](PILOT_EVALUATION_PROTOCOL.md). Author: Claude (AI agent), under the owner's delegation. Aggregate data only; the privacy review is [PILOT_OUTCOMES_PRIVACY_REVIEW.md](../privacy/PILOT_OUTCOMES_PRIVACY_REVIEW.md).

## 1. Production data (read-only, 2026-11-30)

| Measure | Value |
|---|---|
| Permanent accounts | 4 (none created in the last 30 days) |
| Guest (anonymous) accounts | 21 |
| Accounts with product-analytics consent | 0 |
| `user_progress` rows | 0 |
| `learner_activity_progress` rows | 0 |
| Learners with progress on any pilot slice | 0 |
| First-attempt held-out answers logged (`private.item_response_log`) | 0 |
| Concept evidence rows / learning events | 0 / 0 |
| Review items / synced learning contexts | 0 / 0 |
| "Rate this lesson" chips | 0 |

**Finding:** there is no learner outcome evidence yet. Every primary outcome in protocol §2 is **missing, not zero**. No statement about effectiveness, efficiency or retention can be made, and none is.

Note: the last four rows were zero partly because of the defects in §3, which would have lost the data of any signed-in learner. They are fixed before the first learner arrives.

## 2. Cold-start walk-through (§8.5 acceptance test)

Done by the AI agent on 2026-11-30 against a local stack at `main` plus this change, signed in as a throwaway local test learner, on **CLEP College Algebra 2026-R2** (120 held-out checks). Each step of the §8.5 acceptance test:

| Step | Result |
|---|---|
| Find the goal and start studying | Pass after fix 1 and fix 2: "Start" opens lesson 1.1 ("Lesson 1 of 20"), then 1.2, 1.3, 1.4 in outline order |
| Study the slice | Pass: lessons render, practice options render as math after fix 5, completion is recorded (`learner_activity_progress`) |
| See the reviews it adds in the daily plan | Pass after fixes 3 and 4: completing 1.3 added 4 terms and 2 questions; when due, the plan leads with "Review · 6 concepts · ~4 min" |
| Take a mock section that draws its items | Pass: the diagnostic drew 8 of the new held-out checks across domains, graded on the server (8/8) |
| See the readiness projection change | Pass after fixes 6 and 7: readiness moved from 0 to 8 of 60 concepts assessed (8 Developing), and objective 1.1 moved from Not started to Building |
| No protected key in any client payload | Pass: the item payload has no `scoring_spec`; asking for all columns is refused (42501) |
| Labels | Pass: readiness says the checks were written and reviewed by AI, not by a person; coverage says "AI-written" for CLEP and Excel lessons |
| As a guest (local SQL, role anon) | Pass: coverage is `full` for CLEP College Algebra 2026-R2 and Excel PILOT-5, `hidden` for CLEP Psychology |

## 3. Defects found and fixed

The walk-through found seven defects in the signed-in learning loop. All are fixed in the same change, with tests:

1. **Start opened a curriculum node as a lesson** ("Try again" for every goal). The server `resolve_scope` fast path listed nodes, not lessons; the client now uses its specified cascade. Production check: 0 of the RPC's activities were lessons, for every target.
2. **Lessons out of order across domains** (CLEP Algebra started at 3.1). Lessons now follow the outline (domain, then objective).
3. **Completed lessons never reached the review queue** in the lesson reader (it used an empty session lesson id).
4. **Every review item was refused** (`metadata` sent as null into a NOT NULL column).
5. **Practice options showed raw LaTeX** (`$\sqrt{x^5}$`).
6. **Concept evidence was refused** (direct client writes to a server-only table); it now goes through `record_events` with explicit sequence numbers.
7. **Concept bands were never computed** for server-written evidence; a trigger (migration `20261130050000`) derives them.

Also fixed: goals never synced to the server (`scope_mode` written as `coreAndPrerequisites`, the database accepts `core_and_prerequisites`; production had 0 synced contexts), and "Close" on the lesson-complete dialog left a blank page.

## 3a. Production release check (2026-12-01)

After #460 merged: migration `20261130050000` deployed through the guarded path (192/192), CLEP Psychology 2026 (run 46581270086), CLEP College Algebra 2026-R2 with 120 checks (run 46581456439) and Excel PILOT-5 (run 46581684842) published, and the web build of `main` `4bd78ed` promoted to live. As a guest on the live site: CLEP Algebra shows 2026-R2 with its readiness card (checks reviewed by AI), and a lesson opens from "Start" ("Lesson 1 of 20", checked on the preview channel against production data). CLEP Psychology shows "Not enough checks yet" with its 13 weighted domains. Guest coverage from the database: CLEP Algebra `full` (20/20), Excel `full`, Psychology `hidden`. The signed-in loop was not exercised on production, because that would need a real account. It is covered by the local walk-through above.

## 4. Limitations

- One AI tester on a local stack is a feasibility check, not a learner. It does not measure clarity, motivation or accessibility for real people.
- The official 90-minute simulation is one attempt per learner and was not taken; the diagnostic exercised the same grading path.
- Delayed retention can't be measured with current instrumentation (protocol §2).

## 5. Decision

Feasibility shown end to end on CLEP College Algebra; the fixes are in shared code, so they apply to every slice. Outcome evidence is absent. Per protocol §4 and plan §16.3: keep shipping gated T1/T2 slices, make no efficacy claims, and extend bounded pilots only (see the [portfolio review](PORTFOLIO_REVIEW_2026-11-30.md)). Next report at the 2026-12-31 review.
