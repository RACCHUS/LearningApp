# Independent AI review: 22 College Algebra checks for 11 uncovered concepts (2026-12-03)

Reviewers: two sessions of Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Opus 5.5), run as independent subagents under decision D-16 and AI review checklist v1 (docs/content_intelligence/HELD_OUT_CHECKS_DESIGN.md). No person reviewed these items.

Until `2026-R5` the diagnostic had no question for 11 of the course's 60 concepts: their checks were typed numbers, which it does not serve, or there were none. These 22 single-choice checks give each of the 11 two questions. They are `clepalg-ho-1-2-g`/`-h`, `1-5-g`/`-h`, `2-1-g`/`-h`, `2-2-g`/`-h`, `2-5-g`/`-h`, `3-2-g`/`-h`, `3-5-g`/`-h`, `3-6-g`/`-h`, `4-3-g` to `-j` and `4-4-g`/`-h`.

**Method.** Each reviewer worked in two steps. It first got only the questions, shuffled, with no keys, explanations or concept links, and saved an answer and a concept for each. Only then was it told where the keyed items and the course material were. It then judged all seven points of the checklist and named the closest existing match for every question.

| Pass | Questions | Keys matched blind | Concepts matched blind | Verdict |
|---|---|---|---|---|
| 1 (`blind_answers.json`, `review.json`) | 22 | 22 | 22 | 20 approved, 2 changes required |
| 2, a fresh reviewer (`blind_answers2.json`, `review2.json`) | 6 | 6 | 5 | 6 approved |

**Changes required in pass 1, both replaced by new questions:**

- `clepalg-ho-2-2-h` (fencing a garden) was a near-copy of lesson 3.3's worked example, with the same intercepts and the same answer.
- `clepalg-ho-1-2-h` asked for a polynomial quotient. No lesson of the course teaches long or synthetic division.

Four more were reworded after its smaller notes and reviewed again in pass 2: `1-5-h` and `2-5-h` (explanation), `2-2-g` (explanation), `3-5-g` (one option and the explanation). The other 16 are unchanged since pass 1.

**The one concept difference.** The second reviewer first linked `2-2-h` (when is a kicked ball 40 meters high?) to quadratic methods; the author had linked it to quadratic applications. Asked to decide on the merits, it chose quadratic applications: the wrong options are mistakes about the model, not the algebra.

**Notes kept, not acted on:**

- The course teaches some of what its checks need only thinly: no lesson shows polynomial division, though the older check `clepalg-ho-1-2-c` needs a remainder; the vertex formula is not stated; and lesson 3.6 does not say what happens to the values when the numerator has the higher degree.
- `2-5-h` could also be linked to exponential equations.
- `3-6-h` has the same layout as `3-6-f` and asks about a different property.
- Weak wrong options: 245 feet in `2-2-g`, (3, ∞) in `3-2-h`. "Analysis" is a generous label for `3-5-g`.

**Limits.** The citations were judged from memory, not against the book. The keyed files were on the same computer during the blind step: that the reviewers opened nothing else is their instruction and their own account, not something enforced. Nothing was tried on learners.

Files: the blind answers and reviews above, and the reviewers' own SymPy scripts with their output, stored as text (`check*.py.txt`, `check*_output.txt`; `check3` belongs to pass 2).
