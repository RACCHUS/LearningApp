# Independent AI review: new CLEP concepts and new diagnostic checks (2026-12-09)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), two independent subagent sessions. The author is a separate model (Claude Opus 5.5), and the review follows decision D-16. No person reviewed this.

## What changed

- **19 new concepts** for the 20 held-out checks that the 2026-12-03 review rated a weak fit for every concept of their objective (`../clep_check_concepts/README.md`). There are 7 in CLEP College Algebra and 12 in CLEP Introductory Psychology. Each has a definition and a flashcard, and is listed in its objective's lesson. The 20 checks now link to them, and their questions and keys are unchanged.
- **5 new CLEP College Algebra checks**, single choice, for `alg-linear-models`, `alg-function-evaluation`, `alg-rational-intercepts`, `alg-remainders` and `alg-complex-modulus`. Four of the relinked algebra checks are typed answers, which the diagnostic cannot ask. Without these five, those concepts would have no question the diagnostic can serve, and `alg-linear-models` would have lost its only one.
- **5 new Prealgebra 1e ch. 6 checks**, single choice: two for 6.2 and one each for 6.3, 6.4 and 6.5. Before this, the diagnostic could serve only 5 Prealgebra checks, and none on 6.2, so it could never run (it needs 6). It now has 10, two on each concept. Prealgebra leaves `KNOWN_DIAGNOSTIC_GAPS`.

## Method

1. **Solve blind** (`solve_packet.json` → `solve_results.json`). The reviewer got the 10 new questions in shuffled order, without keys. It solved each one and confirmed it with SymPy. It also searched the course lessons and practice items for copies.
   - Its choice matched the key on all 10.
   - It found two overlaps with protected practice-exam questions: the same rational function in `3-6-i`, and the same taxi fees in `2-1-i`. Both asked a different thing, but the author changed the numbers anyway. The reviewer then solved the new versions blind and approved them (the `-v2` entries).
   - The CI copy check then found that the `$300` in `pa1e-ho-6-3-g` matched a Prealgebra practice question. Its numbers were changed to $7,500 on $250,000 (the key, 3%, is unchanged), and the reviewer approved it blind again (`pa1e-ho-6-3-g-v2`).
2. **Place blind** (`concept_packet.json` → `concept_results.json`). A second session got each affected objective's concepts, the new flashcards, and the 25 checks (20 relinked and 5 new) in shuffled order, without the author's links.
   - Its placements matched the author's on 25 of 25, and it rated all of them a good fit.
   - It judged all 19 concepts accurate and distinct, and all 19 flashcards correct.
   - Its four wording suggestions were adopted: `alg-function-evaluation` (squaring a negative input), `psyc-research-ethics` (risks justified by benefits, not "minimal risk"), `psyc-sampling` (random sampling makes a representative sample likely, not certain) and `psyc-evidence-based-treatment` (matching is disorder by disorder).

`make_packets.py.txt` builds both packets. The author's keys and links were kept outside the repository until the comparison.

## Versions

College Algebra `2026-R7`, Introductory Psychology `2026-R8`, Prealgebra `OPENSTAX-EB2E29D-R10`. `IMPORT_REVISION` is shared, so College Algebra 1e ch. 1 also became `R10`. Its lessons and checks are unchanged, so it was not republished.

Limits: that each reviewer read only the files it was given is its instruction and its own account, not something enforced.
