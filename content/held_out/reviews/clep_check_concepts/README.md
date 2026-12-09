# Independent AI review: which concept each CLEP check tests (2026-12-03)

Reviewers: two sessions of Claude Sonnet 5.5 (`claude-sonnet-5-5`), one per course, a separate model from the author (Claude Opus 5.5), run as independent subagents under decision D-16. No person reviewed this.

Until now every held-out check was linked to all two or three concepts of its objective, so one answer counted toward all of them. Each check now names the concept it tests. The questions, keys and explanations are unchanged; their own reviews are in `../clep_college_algebra/` and `../clep_introductory_psychology/`.

**Method.** Each reviewer was given the concept definitions and the checks of one course in shuffled order, with no keys and without the author's links, and was told to read nothing else. It chose a concept for every check and saved its choices. The author then compared them by script and sent the reviewer only the differences still in dispute.

| Course | Checks | Matched blind | Reviewer's choice adopted | Author's choice kept |
|---|---|---|---|---|
| College Algebra | 120 | 115 | 3 (`1-1-a`, `1-5-c`, `3-6-e`) | 2 (`3-4-b`, `3-4-d`), agreed by the reviewer on a second look |
| Introductory Psychology | 150 | 149 | 1 (`1-1-c`) | 0 |

Four algebra checks name two concepts because they cannot be answered without both: `1-1-a`, `3-4-b`, `3-4-c` and `3-4-d`. The rest name one.

**Weak fits.** The reviewers marked 8 algebra and 12 psychology checks as testing something none of their objective's concepts covers well. Each is linked to the nearest concept. The clearest cases:

- Psychology 1.2 has only "experimental methodology" and "correlational research", but also asks about operational definitions, ethics review, random sampling and longitudinal designs.
- Psychology: Gestalt psychology (`1-1-c`), top-down processing (`3-1-f`), hypnosis (`4-2-c`), levels of processing (`6-1-c`) and deindividuation (`12-2-b`) have no concept of their own.
- Algebra: evaluating a function (`3-1-a`, `3-1-f`), the line through two points (`2-1-d`) and an x-intercept of a rational function (`3-6-e`).

A learner who misses one of these is told to reinforce the nearest concept, which is only roughly right. Fixing that means adding concepts to the courses. **Done 2026-12-09:** 19 new concepts, and all 20 checks moved to them. A blind review rated each move a good fit; see `../diagnostic_batch_2026_12_09/`.

Neither reviewer found a wrong key or a question with two right answers.

Files: `algebra_blind_concepts.json`, `algebra_adjudication.json`, `psychology_blind_concepts.json`.

Limits: that the reviewers read only the file they were given is their instruction and their own account, not something enforced.
