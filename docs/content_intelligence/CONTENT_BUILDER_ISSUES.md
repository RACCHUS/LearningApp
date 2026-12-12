# Content builder: known problems and their fixes

Read this before changing a prompt pack, a checker or the builder, and before building a new course. Each entry says:
- what showed up;
- why it happened;
- what fixed it, in the engine and not only the course;
- what now catches it.

**Rule:** a change to the engine adds or updates an entry here in the same PR, with its test. A change that is not tied to a problem written down here is a guess. Make it a question first.

The source of most entries is the first course built this way, CLEP College Mathematics (2026-12-11/12, `docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md`). The earlier CLEP Algebra and Psychology hand reviews add a few.

## A. What Claude writes

| # | Symptom | Cause | Fix | Caught by |
|---|---|---|---|---|
| A1 | A wrong option has a blank note: three notes, and the key's slot is empty | The pack asked for "a note per wrong option" | Pack v2 asks for one note per option, with `correct` in the key's slot. The import repair drops a `correct` note in the key's slot (sets too) | `item_set` check in `claude_builder.py` |
| A2 | The explanation contains second thoughts ("Wait: 12+4=16", "recheck", "is not listed") | The model works the problem in the explanation | The pack says no working in explanations | `DRAFT_REMARK` check |
| A3 | A `verify` uses `solve(...)` and fails or times out | The pack allowed any SymPy | Pack v2: plain arithmetic checks only | lesson checks on import |
| A4 | A correct question fails because its option shows a rounded number ("About 81.7 inches") | The checker compared exact values | An option is checked as the rounded number it shows when its `verify` is that number. The held-out checker has `verify: {round_to: n}` | lesson checks; `verify_held_out_items.py` |
| A5 | Wrong answer key, or no correct option | Model error | Never hand-edit. Resend the set, or drop the question | SymPy check on import; blind review (E1) |
| A6 | The explanation names an option by its place ("the second option") | Options are shuffled later | The pack forbids it | `item_set` check |
| A7 | Two options have the same value in different forms ($10\times10^5$ and $1\times10^6$) | The model varies the form, not the value | The `DISTINCT_VALUES` rule in the pack's avoid text | lesson checks (four distinct values) |
| A8 | Markup shows as typed text: `{,}`, `\$`, `$$90` | Money and thousands separators written in LaTeX habits | Write money as `$40` in text, or inside math | `MARKUP_OUTSIDE_MATH`; `check_notation.py` ignores an escaped `\$` |
| A9 | Math written as plain text ("x^2", "3/4") in explanations or flashcard backs | Default prose habits | Write the math as LaTeX (`FLASHCARD_BACKS` in the generator). Never raise the notation baseline to pass | `check_notation.py` `plain_math` baseline |
| A10 | The key's position clusters (0,1,2,3 in file order) | Generation order | A seeded, balanced shuffle in the assembler | `verify_practice_items.py` |

## B. Batches and top-ups

| # | Symptom | Cause | Fix | Caught by |
|---|---|---|---|---|
| B1 | A whole set is lost to one bad question | Sets were accepted or rejected as a whole | `sound_questions()` keeps every question no problem names, when the set has no problem beyond its count | builder tests |
| B2 | Four top-up rounds, each with its own owner yes, PR and merge | Checker false positives (C1–C4) found one at a time; top-ups asked for the exact shortfall | Fix the checkers before sending. Ask for about 1.5 times the shortfall. Run every checker and list the gaps before rendering a request | (planned: one gap-report command) |
| B3 | An inputs file changed after its batch was sent | Regenerating inputs | Inputs are frozen once sent | test compares inputs with the ledger |

## C. Independence checks (held-out and practice)

The checks keep held-out questions from repeating what learners see. Each false positive here threw away good questions.

| # | Symptom | Cause | Fix | Caught by |
|---|---|---|---|---|
| C1 | A check "reuses" `$40` or `$\frac{1}{2}$` from a lesson | Short amounts and simple fractions were counted as shared math | Only expressions with `_content_length` ≥ 8 count | `test_verify_held_out_items.py` |
| C2 | `$f(x)=g(x)$` counted as reused | Notation without numbers was counted | Only segments containing a digit count (exponents removed first) | same |
| C3 | $4.2\times10^8$ equalled $42\times10^8$ | `_option_norm` dropped decimal points | A `.` before a digit is kept | same |
| C4 | The same sentence around a different expression counted as copied wording ("changed to $y=f(-x)$" and "… $y=f(x+2)$") | The 8-word shingles split math into its letters and digits | Each `$…$` is one word (its normalized content) in the shingles | same |
| C5 | A practice question mirrors a held-out check | Generated separately | Practice segments are checked as substrings of the normalized held-out prompts | `verify_practice_items.py`; `clep_math_item_banks.py` |

## D. Assembly and pipeline

| # | Symptom | Cause | Fix | Caught by |
|---|---|---|---|---|
| D1 | Stage A fails: no `instructional_reference` | Builder lessons cite `further_reading` | Stage A accepts either | `test_clep_content_pipeline.py` |
| D2 | Stage D reports an option-length imbalance on `$2$` against `$-\frac{1}{2}$` | Markup length was counted | The length ratio applies only when the longest option has at least 16 characters | same |
| D3 | The ingest dry run shows 0 flashcards | The generator made none | One flashcard per concept, where it is first taught | generator tests |
| D4 | The exam does not reach 60, or misses a domain quota | Too few candidates per domain | The assembler picks by domain weights. Top-ups ask per domain | `clep_content_pipeline.py --require-simulation` |

## E. Review

| # | Symptom | Cause | Fix | Caught by |
|---|---|---|---|---|
| E1 | Questions that pass every check are still wrong (35 of 704: wrong keys, no correct option, ambiguity) | Checks test form, not sense | A blind review by a model other than the author is a required stage. The reviewer solves every question without the key. Disagreements are settled and recorded in `reviews/items.yaml` | the review itself; the banks only take approved items |
| E2 | The bank's count is overstated | Rejected questions stay in the file as review records | Count and report only `review_status: approved`; the ingest skips the rest | `verify_held_out_items.py` (≥6 approved per objective) |

## F. Loading into the database

| # | Symptom | Cause | Fix | Caught by |
|---|---|---|---|---|
| F1 | The held-out ingest fails with check constraint 23514 on `assessment_items` | The packs say `foundational` / `understanding`; the database takes `beginner` / `comprehension` | `verify_held_out_items.app_vocab()` maps them, and the banks tool and the generator use it | `check_vocab` in `verify_held_out_items.py` (CI) |
| F2 | A local load fails: "canonical_concept … does not exist in knowledge_concepts" | The course reuses concepts from other courses (College Mathematics uses 25 from CLEP College Algebra and 3 from OpenStax Prealgebra) | Load those manifests first on a local stack. Production already has them | the ingest RPC (fails closed) |
| F3 | A problem shows up only in production | The dry run does not touch the database constraints | Rehearse the whole production sequence on your own local stack before the production run: draft, held-out, review-ready, publish with retire | this checklist |
