# Independent AI review: CLEP College Algebra practice items (2026-12-08)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Opus 5.5). It ran as an independent subagent under decision D-16, using AI review checklist v1 (docs/content_intelligence/HELD_OUT_CHECKS_DESIGN.md).

The reviewer worked from copies of the 100 items with the author's `verify` blocks removed. It also had a list of the course's 242 existing items, for the copy check: lesson exam items, lesson questions and held-out checks. It did not open `content/practice/` or the verifier.

These items take every objective from 5 to 10 graded practice items (plan v1.2 D-14; portfolio review 2026-12-08).

## First pass (`review.json`): 86 approved, 14 rejected

All 100 keys matched the reviewer's own SymPy results, and no item had a second correct option. Thirteen items were rejected as too close to an existing item:

- **Same numbers or the same expression as a lesson exam item:** 1-1-c (scientific-notation quotient), 1-2-d (difference of cubes), 2-1-d (3.50 plus 2.25 per mile), 2-5-a (bases 4 and 8), 3-1-b (√(x−a)/(x−b) domain), 3-5-d (the function (2x+1)/(x−3)) and 4-4-b (C(8,3)).
- **The same task with new numbers, mirroring a lesson item:** 2-2-e (k for a repeated root), 3-6-c (degree-1 horizontal asymptote) and 4-2-d (conjugate of a + bi).
- **Too close to a held-out check:** 1-5-d (log₉27 = 3/2 against log₄8 = 3/2), 4-4-c (ordered officers) and 4-4-d (a term of (x ± 3)⁴).

One item, 1-2-e (polynomial subtraction), was tagged with the wrong concept.

## Second pass (`review2.json`): 14 of 14 approved

Thirteen were replaced with problem types that the course does not use anywhere else, for example:

- (2.5×10⁴)²;
- (a+b)² − (a−b)²;
- e^(ln 5 + 2 ln 3);
- two gym prices;
- which equation has two real solutions;
- 3^(x+2) = 3^x + 72;
- the domain of √(x²−16);
- f⁻¹(13) for 2^x − 3;
- where a graph crosses its horizontal asymptote;
- z + z̄;
- handshakes;
- codes with repeats;
- the number of terms in (a+b)⁹.

Item 1-2-e kept its wording and is now tagged `alg-polynomial-arithmetic`.

## Third pass (`review3.json`): 100 of 100 explanations approved

The course's notation profile (`tool/check_notation.py`) needs math written as `$...$` LaTeX, so every explanation was rewritten with its math in LaTeX. Prompts, options and keys did not change.

The reviewer compared each rewrite with the explanation it had approved. It found the same steps and the same numbers in all 100, and confirmed that the LaTeX is well formed for KaTeX. The one wording change: item 1-2-a now states the identity with $p$ and $q$ rather than $a$ and $b$.

## Non-blocking notes (kept)

- 1-1-d (√75 − √12) is tagged `alg-rational-exponents`, a loose label for radical simplification.
- Several approved items share a skill with a lesson or held-out item but have different numbers and answers: 1-3-c, 1-5-a, 2-3-a, 2-5-d, 3-6-e, 4-1-a, 4-1-c and 4-3-c, plus the system, inverse and asymptote families.
- 4-4-c fits `alg-factorials-permutations` loosely (it uses the multiplication principle).
- 4-2-d and 4-4-d are easy recall items.

## Files

- `review.json` and `review2.json`: one verdict per item with the seven checklist points.
- `review3.json`: one verdict per explanation rewrite.
- `check.py.txt`, `check2.py.txt` and `check3.py.txt`: the reviewer's own scripts, stored as text, with local paths replaced by `<review folder>`.
- `check_output.txt`, `check2_output.txt` and `check3_output.txt`: the output of those scripts.
