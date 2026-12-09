# Held-out checks for general targets: design note

**Status:** owner chose **option B** on 2026-11-24. Built in migration `20261124020000_held_out_item_reviews`, deployed to production 2026-11-24 (guarded path, 160/160); no approvals recorded yet. Decisions 2 and 3 were settled by the owner's operating model (D-16, 2026-11-24); decision 4 is still open.
**Context:** [ingestion plan v1.2](../../LEARNINGAPP_DEMAND_DRIVEN_CONTENT_INGESTION_PLAN_V1_2_2026-11-23.md) §8.6 and D-14; readiness coverage gate (migration `20261124010000`, switch `learning.readiness_coverage_gate`, OFF).

## The problem

The readiness gate counts an item as **held out** only when it has an approved, published `held_out_transfer` binding in `assessment_item_reference_validity`. That table belongs to the exam-reference system (EXM). EXM was built for open-book licensing exams, where an answer must be located in a specific edition of an exam-permitted reference book. A binding requires all of the following:

- a published **exam part** in the target version's metadata, but published target versions can't be changed;
- an effective-dated **reference manifest revision** listing the permitted book editions;
- an **answer location** (section and page) for each item;
- a **different, qualified reviewer** with evidence of access to that exact edition.

That fits a Florida contractor code-book exam. It's a poor fit for College Algebra, where the answer is computed, not looked up. So the first draft set, [`content/held_out/open_openstax_college_algebra_1e_ch1.yaml`](../../content/held_out/open_openstax_college_algebra_1e_ch1.yaml), can't count toward readiness yet. It has 36 original items, 6 for each of sections 1.1 to 1.6, all checked by `tool/verify_held_out_items.py`.

A second gap: the manifest schema only allows assessment items **inside lessons**, and anything in a lesson is study material, not held out.

## Options

| | A. Reuse EXM bindings | **B. General held-out review record (recommended)** | C. Hidden "readiness check" lessons |
|---|---|---|---|
| **How** | Give the target a new version with an exam part, publish a reference manifest naming OpenStax 1e, and bind each item to a section with a reviewer | New private review table for held-out items, separate from EXM; manifests get objective-level `held_out_items` (no lesson); the coverage function counts approved reviews as well as EXM bindings | Put held-out items in special lessons and filter those lessons out of Library and study flows |
| **Schema change** | None | One additive migration (table, guard trigger, updated coverage function, ingestion of objective-level items) | Small, plus app filtering everywhere lessons are listed |
| **Fit** | Forced: invents an "exam part" and "answer locations" for computed math | Direct: records who wrote and who approved each item, for which target version and item content | Fragile: one missed filter shows the answers in a lesson |
| **Delivery to learners** | EXM drills | Existing diagnostic assessment, which already selects items by target version and concept | Diagnostic, if the filter holds |

**Recommendation: B.** Proposed shape, for review before any SQL is written:

- **Review table:** `private.held_out_item_reviews`, holding item, target version, author, whether AI-drafted, reviewer (who must not be the author), review status, rights status, item-content fingerprint and review date. Approved rows are immutable, and a changed item needs a new review, as in EXM. There are no client read grants.
- **Manifests:** objective-level `held_out_items`. They are ingested with no lesson, linked to the objective's concepts and to `origin_target_version_id`, with answer keys protected like every other item.
- **Coverage function:** `get_target_readiness_coverage` counts an item when either an EXM `held_out_transfer` binding or an approved general review exists.
- **Importer:** `tool/import_open_textbook.py` merges an approved held-out file into the next College Algebra version (R5).

## Decisions needed from the owner

1. **Mechanism:** B (recommended), A or C.
2. **Reviewer (settled by D-16):** an **independent AI review** approves an item: a different model, or a fresh session without the author's context, using the checklist below and its own SymPy check. It is recorded as `reviewer_kind: ai` with the model named. A person's review (`reviewer_kind: human`) is an optional upgrade. The readiness card tells learners when the checks were reviewed by AI.
3. **Item statistics before counting (settled by D-16):** an item counts once its independent review approves it; the §16.4 statistics loop flags weak items later.
4. **Exposure:** a diagnostic shows held-out items to learners, so repeated diagnostics wear them out. Recommendation: cap how often each learner sees each item (the parametric-practice exposure limits are the pattern), and grow the set beyond 6 per objective over time.

## How to approve and ingest (option B, as built)

1. **Review:** an independent reviewer (an AI that did not write the items, or a person) reviews each item in [`content/held_out/open_openstax_college_algebra_1e_ch1.yaml`](../../content/held_out/open_openstax_college_algebra_1e_ch1.yaml), checking the math, the wording, the distractors and that it isn't lesson practice.
2. **Record:** add a `review` block to each approved item, with `reviewer_kind` (`ai` or `human`), `reviewer_model` for AI, `reviewer_ref` (never the author), `reviewer_qualification` (for AI, the checklist version and method), `reviewed_on`, `review_status: approved` and `rights_review_status: approved`. CI runs `tool/verify_held_out_items.py`, which refuses an approval by the author, an AI review without its model, a missing qualification or a future date.
3. **New version:** held-out items can only join a **draft** version, so the next College Algebra import becomes R5 (bump `IMPORT_REVISION`, re-import chapter 1).
4. **Ingest:** run the *Controlled curriculum ingestion* workflow with the R5 manifest and `held_out: content/held_out/open_openstax_college_algebra_1e_ch1.yaml`. Only approved items are sent, each with its approval row and a fingerprint of its content. Then publish with `retire_previous`.
5. **Count:** `get_target_readiness_coverage` counts an item while its approval is in place and its fingerprint still matches the item.

**Name the concept each item tests (2026-12-03).** When an objective has more than one concept, every item needs a `concepts:` list with the slugs it really tests, normally one. The loader links the item only to those. Without the field the item is linked to all of the objective's concepts, and the diagnostic then gives every concept the same score. The verifier refuses a missing list and a slug outside the objective. It also refuses a concept with no item the diagnostic can serve and, in a course with at most four concepts, one with fewer than two. In a wider course the eight questions of a sitting cover about eight different concepts, so two items on each would not help one sitting.

The two CLEP courses were brought under the rule on 2026-12-03 (College Algebra 2026-R4, Introductory Psychology 2026-R6). Two limits were found there. The second was fixed for College Algebra in `2026-R5`:

- **A first sitting always asked about the same eight concepts.** `_selectRepresentativeItems` took the first eight concepts by id and the first item of each. Since ANA-202 a signed-in learner who repeats the diagnostic gets new questions ([ANA_202_LEARNING_CHANGE.md](../analytics/ANA_202_LEARNING_CHANGE.md)); a guest got the same eight again. One sitting asks one question per concept, so it cannot show "strong" evidence, which needs two. **Fixed 2026-12-09:** a sitting now takes one question per objective, then a second concept of each objective, then second questions of a concept, and objectives, concepts and questions come in a new order each sitting. Eight questions therefore cover eight objectives where the course has them, and sittings sample the whole course across learners.
- **Some concepts had no item the diagnostic could serve.** The CLEP lessons' own questions are also the protected practice-exam questions, so the app cannot read them and the diagnostic uses the held-out checks alone. Counted in production on 2026-12-03, before `2026-R5`:

  | Course | Servable checks | Concepts with at least one | With exactly one | With none |
  |---|---|---|---|---|
  | College Algebra | 67 of 120 (the rest are typed answers) | 49 of 60 | 31 | 11 |
  | Introductory Psychology | 150 of 150 | 52 of 52 | 4 | 0 |

  The 11 are arithmetic sequences and series, change of base, end behavior of rational functions, exponential growth and decay, function arithmetic, infinite geometric series, polynomial arithmetic, quadratic applications, linear equations in one variable, the binomial theorem, and verifying inverses. Flashcard reviews record evidence on seven of them. **Four have no flashcard either, so a learner's readiness can never count them as assessed:** end behavior of rational functions, function arithmetic, polynomial arithmetic, and quadratic applications. Before `2026-R4` they only looked covered, because answers about other concepts counted toward them. An earlier version of this note said five, because it counted the protected lesson questions.

  **`2026-R5` adds 22 single-choice checks, two for each of the 11.** The course then has 89 servable checks of 142, on all 60 concepts, 31 of them with exactly one. Review evidence: `content/held_out/reviews/clep_algebra_uncovered_concepts/`. The verifier now refuses a concept that has no single-choice or multi-select check, except in a target listed in `KNOWN_DIAGNOSTIC_GAPS` (Prealgebra), and no longer counts protected questions.

  **2026-12-09:** the list is empty. Prealgebra gained five single-choice checks, so it has 10 the diagnostic can serve, two per concept. The 20 checks that fit none of their objective's concepts now have 19 new concepts of their own, and College Algebra gained five single-choice checks so that every new or affected concept can still be asked: College Algebra `2026-R7`, Introductory Psychology `2026-R8`, Prealgebra `R10`. Review evidence: `content/held_out/reviews/diagnostic_batch_2026_12_09/`.

**Published on 2026-12-03** with the *Controlled curriculum ingestion* workflow from main at `6d6bf589`:

| Course | Dry run | Publish run | Retired |
|---|---|---|---|
| College Algebra `2026-R4` | 47190231628 | 47190493929 | `2026-R3` |
| Introductory Psychology `2026-R6` | 47190932113 | 47191204400 | `2026-R5` |

Checked in production with read-only queries: all 120 and 150 checks have a recorded review, and every link (124 and 150) is identical to the one in the held-out files. Both diagnostics were then taken on the live site as a guest, with some answers wrong on purpose. Each question carried the name of the concept it tests, and each concept got the score of its own answer (Algebra 4 of 8, Psychology 5 of 8), with no console errors. A signed-in sitting was not taken in production.

**Published on 2026-12-09** (owner: "Yes, publish them") with the *Controlled curriculum ingestion* workflow from main at `aea78d11` (#601):

| Course | Dry run | Publish run | Retired |
|---|---|---|---|
| College Algebra `2026-R7` | 48269556709 | 48272832242 | `2026-R6` |
| Introductory Psychology `2026-R8` | 48270032832 | 48273150060 | `2026-R7` |
| Prealgebra `OPENSTAX-EB2E29D-R10` | 48269569791 | 48273496265 | `OPENSTAX-EB2E29D-R9` |

Checked in production as a guest with read-only queries. Each course has one published version. Every concept has at least one single-choice check a guest can be asked (67, 64 and 5 concepts). Prealgebra has 10 such checks, and its readiness coverage is `full` (5 of 5 objectives). College Algebra 1e ch. 1 also became `R10` in the repository, because `IMPORT_REVISION` is shared. Nothing in it changed, so it stays published as `R9`.

The new diagnostic selection reached the live web app on 2026-12-09. The release was built from `aea78d11` (`main.dart.js` `af9b1837`), checked on the preview channel `diagnostic-spread`, then cloned to live. On the preview, a guest Prealgebra sitting asked from all five sections before any section repeated. A guest Psychology sitting asked eight concepts from eight different objectives, among them the new *Hypnosis* concept. Both scored each concept separately and logged no console errors.

**College Algebra `2026-R5` published the same day** from main at `276c7070`: dry run 47207229492, publish run 47207681253, `2026-R4` retired. Production was compared with the held-out file by read-only query: 142 checks, all with a recorded review, all 146 concept links identical, the keys and questions of the 89 single-choice checks identical, and a servable check on all 60 concepts.

All 22 new checks were then answered on the live site as a guest, in sittings of 8, 8 and 6. The normal diagnostic does not show them to a guest, so the question list was filtered inside the test browser; nothing on the server changed. Every question and its formulas displayed correctly under the right concept name, every answer was scored as intended (4 of 8, 6 of 8, 5 of 6), and there were no console errors. No signed-in sitting was taken in production.

**Fault found during that check, not caused by this content, fixed and live the same day:** after a second sitting without reloading the page, "Close report" returned to question 8 of the finished diagnostic instead of the course page. The screen replaced itself with the report through `Navigator.pushReplacement`, which go_router does not see, so the finished diagnostic stayed in the router's stack. The finished sitting could not be submitted again, so nothing was recorded twice. The screen now shows the report itself (RACCHUS/LearningApp#519), and the timed practice exam, which had the same fault, does too (RACCHUS/LearningApp#520).

Both fixes are in the web release of 2026-12-03 from main at `e0b082c5`. On the preview channel, as a guest, repeated sittings without a reload each closed to the course page, and the outline opened from the report led back to the report. On the live site, two sittings in a row closed to the course page, with no console errors. The practice exam fix is covered by widget tests only: the exam needs an account and can be taken once.

**Reversed outline, found during the same check, fixed and live 2026-12-03** (RACCHUS/LearningApp#522, web release from main at `18bb07df`): the outline opened from a course listed its topics from last to first. The cause, a sort direction left out of 41 queries, is described in the pull request. On the live site, as a guest, the College Algebra and Introductory Psychology outlines now start 1.0, 1.1, 1.2, with no console errors. Lists that need an account, such as the moderation queues, were not opened in a browser.

## AI review checklist v1 (R1)

For each item, the reviewer works without the author's notes and records pass or fail with a reason:

1. **Correct:** solve the item independently, and confirm the answer with your own SymPy check, not by reading the key.
2. **Single best answer:** exactly one option is right; any equal-valued option is a deliberate "wrong form" distractor that the question asks for explicitly.
3. **Distractors:** each wrong option reflects a real, named misconception and is not trivially wrong.
4. **Clear:** unambiguous wording and notation; plain language; the LaTeX renders.
5. **Aligned:** tests the stated section objective at the stated difficulty.
6. **Held out:** not a copy or near-copy of the lesson's practice or the book's exercises.
7. **Explanation:** the explanation is correct and would help a learner who chose a wrong option.

For **conceptual items** with no oracle (psychology, 2026-12-01), point 1 means answering each item blind, from a copy with no keys or explanations, saving those answers, and only then checking the key against mainstream sources. The verifier's conceptual mode (`verify: {conceptual: true, key_rationale: ...}`) checks structure, the author's written key rationale, combined options ("all of the above"), 8-word runs copied from the lessons, key-position spread and how often the key is the longest option; the reviewer judges the content.

Approve only when all seven pass. Otherwise mark it `rejected` with the reason, or fix the item, in which case its fingerprint changes and it is reviewed again.

## What the 60% threshold means for College Algebra

The open-textbook version has one domain with no weight, so its six objectives share it equally (reported as editorial weights). Approving all 6 items for 4 of the 6 objectives (24 items) reaches 67%, which is provisional. All 36 reach 100%, which is full.
