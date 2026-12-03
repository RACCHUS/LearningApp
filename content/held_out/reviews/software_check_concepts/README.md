# Independent AI review: which concept each Word and Excel check tests (2026-12-03)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Opus 5.5), run as an independent subagent under decision D-16 and AI review checklist v1 (docs/content_intelligence/HELD_OUT_CHECKS_DESIGN.md). No person reviewed this.

Until now every check was linked to all three concepts of its objective, so the diagnostic gave all three the same score. Each check now names the concept it tests. One pass covered:

1. **The link of all 27 checks** (12 Word, 15 Excel). The reviewer got the concept definitions and the checks in shuffled order, with no links and no keys, and chose the concept whose misunderstanding would most likely cause a wrong answer. It saved its choices before opening the author's links. The order of those steps is the reviewer's own account.
2. **Three new Excel checks**, `xl-ho-1-1-m`, `-n` and `-o`, answered blind and then checked like any other new item. They were added because only one Excel check that the diagnostic can serve tested cell references, and only one tested range summation.

Results (`blind_answers.json`, `review.json`):

- **Links:** 25 of 27 matched. After comparing, the reviewer wanted none changed. The two differences:
  - `wd-ho-1-1-d` (what a screen-reader user can do when section names have heading styles): author navigation, reviewer styles. The right answer is jumping from one section name to the next, which is navigation. Styles is defensible.
  - `xl-ho-1-1-d` (how many cells are in A1:B3): author range summation, reviewer cell references. It tests reading a range and adds nothing up, so the fit is weak either way. It is a typed-number check, which the diagnostic does not serve.
- **New checks:** blind answers matched the key on 3 of 3. All approved, no blocking problems. One note kept: in `-o` the answer, 75, is the largest option and equals two of the others added together.

Checks per concept that the diagnostic can serve: Word styles 3, hierarchy 4, navigation 5; Excel cell references 3, range summation 2, recalculation 6.

Limits the reviewer stated: it worked only from the files it was given, read no Microsoft page, did not run Word or Excel, and did not re-check the keys of the 24 existing checks (reviewed before; evidence in the neighbouring folders).
