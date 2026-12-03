# Independent AI review: third-concept checks for Word and Excel (2026-12-02)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Fable 5.2), run as independent subagents under decision D-16 and AI review checklist v1 (docs/content_intelligence/HELD_OUT_CHECKS_DESIGN.md). No person reviewed these items.

The review covers the twelve held-out checks added so that each course has six single-choice checks on three concepts, which is what the diagnostic needs before it is offered: `wd-ho-1-1-g` to `-l` (`content/held_out/word_fundamentals.yaml`) and `xl-ho-1-1-g` to `-l` (`content/held_out/excel_fundamentals.yaml`).

Each reviewer worked from three files only: the items with no keys or explanations, the keyed items, and the lesson with its practice questions, flashcards and the other held-out items. Each answered every item blind before reading the keys, then checked keys, distractors, giveaways in the wording, facts, fairness to someone who studied only the lesson, and independence from the lesson's own questions.

- `blind_answers.json`, `review.json`: first pass over all 12 items. Blind answers matched the key on 12 of 12. 12 approved, no blocking problems. The reviewer could not show that its blind file was written before the keyed file was read: both were sent in one batch, with the write listed first. Its non-blocking notes were acted on: three Excel items written as typed-number answers became single choice (the diagnostic does not serve typed-number items), and four other items were reworded.
- `blind_answers2.json`, `review2.json`: a fresh reviewer re-reviewed the 6 items changed after the first pass (`wd-ho-1-1-g`, `-i`; `xl-ho-1-1-g`, `-h`, `-j`, `-l`). It wrote its blind answers before opening the keys. Blind answers matched on 6 of 6. 3 approved, 3 changes required:
  - `wd-ho-1-1-i`: three of four options began with the same order, so the key was the odd one out.
  - `xl-ho-1-1-l`: the key was the only option built differently, and the question restated the lesson.
  - `xl-ho-1-1-j`: a near-copy of practice question `xl-pr-1-1-c` and held-out `xl-ho-1-1-e` with other numbers.
- `blind_answers3.json`, `review3.json`: a third fresh reviewer reviewed the same 6 after the three were rewritten (`wd-ho-1-1-i` now has two options for each order, each with a reason; `xl-ho-1-1-j` is a new question about a number typed inside a formula; `xl-ho-1-1-l` is a new question comparing `=B2` with a typed number) and the other three had explanation wording changed. It wrote its blind answers as a separate step before opening the keys. Blind answers matched on 6 of 6. All 6 approved, no blocking problems.

So all 12 are approved in the wording that is in the files: 6 in the first pass and unchanged since (`wd-ho-1-1-h`, `-j`, `-k`, `-l`; `xl-ho-1-1-i`, `-k`), 6 in the third.

Limits the reviewers stated:
- No Microsoft Support page was read in any pass, and neither Word nor Excel was run. Every fact rests on the reviewers' own knowledge (stated confidence 90 to 99 per item). The arithmetic of the numeric items is also checked by the verifier.
- The weakest fact: a line in the Navigation pane's list of headings "most likely" has a heading style. A paragraph with an outline level set directly can also appear there. `wd-ho-1-1-g` says "most likely" for that reason.
- Judgments about distractors and giveaways are the reviewers' own and were not tested on learners.

Non-blocking notes kept:
- `wd-ho-1-1-g`: only the key mentions a heading style, in a course about heading styles. It is also the reverse of practice question `wd-pr-1-1-i`.
- `wd-ho-1-1-i`: the "most recently moved heading first" option is contrived. The lesson implies, and does not state outright, that the list follows document order.
- `wd-ho-1-1-l` and `wd-ho-1-1-i` both rest on the pane showing the document as it is now.
- `xl-ho-1-1-h`: "intermediate" and "analysis" are generous labels, and the key is the number already shown in the prompt.
- `xl-ho-1-1-j`: the explanation does not say which mistake gives 90 (applying only the change to F4).
- `xl-ho-1-1-l`: close in idea to the flashcard on why to use a formula and to practice question `excel-typed-total-goes-stale`; the structure differs.
- The Word navigation concept is thin for six checks: they are all about one list.

The verifier (`tool/verify_held_out_items.py`) checks structure, the keyed value of the numeric items, a written key rationale for conceptual items, no 8-word run of a held-out prompt taken from the lesson, key-position spread, and, new with this change, that each target has enough single-choice or multi-select items on enough concepts for the diagnostic to be offered.
