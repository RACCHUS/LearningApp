# Independent AI review: Google Sheets Fundamentals questions (2026-12-04)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Opus 5.5), run as independent subagents under decision D-16 and AI review checklist v1 (docs/content_intelligence/HELD_OUT_CHECKS_DESIGN.md). No person reviewed these items.

One review covered both sets: the 12 practice questions (`content/practice/google_sheets_fundamentals.yaml`, copied into the lesson) and the 16 held-out checks (`content/held_out/google_sheets_fundamentals.yaml`). The reviewers worked from copies without the author's `verify` blocks. Each answered every item **blind**, from a shuffled copy with no keys or explanations, and chose the concept it tests, before opening the keyed copy. The order of those steps is the reviewers' own account. Because the course shares three concepts with Microsoft Excel Fundamentals, they also compared the items with that course's lesson, practice questions and held-out checks.

- `blind_answers.json`, `review.json`: first pass over all 28 items. Blind answers matched the key on 28 of 28. 24 approved, 4 changes required:
  - `gs-ho-1-1-b`, `-c`: they tested ranges and were filed under cell references. Both were replaced by questions about a cell's address.
  - `gs-ho-1-1-n`: a wrong option could be defended, because the lesson itself advises naming a version before a repair. The option was replaced.
  - `gs-ho-1-1-o`: repeated a sentence of the lesson. Replaced by a new question.
- `blind_answers2.json`, `review2.json`: a fresh reviewer on the 8 items changed after the first pass: those four, plus `gs-pr-1-1-b` (a second concept), `gs-ho-1-1-g`, `-k` (from non-blocking notes) and `-m` (its key stood out by its length). Blind answers and concepts matched on 8 of 8. All approved.

So all 28 items are approved as they now stand: 20 in the first pass and unchanged since, 8 in the second.

Facts: the first reviewer read Google's pages on version history, formulas and SUM, the second the one on version history. Other facts rest on the reviewers' knowledge, among them that SUM leaves out text, that a formula must begin with an equals sign and that a range which includes its own cell is circular. Nobody ran Google Sheets.

Non-blocking notes kept: the key of `gs-ho-1-1-m` sounds like a flashcard, one wrong option of `gs-ho-1-1-o` is weak, and the key of `gs-ho-1-1-n` is slightly the longest.

The verifier (`tool/verify_held_out_items.py`) computes the answers of the calculation items (`gs-ho-1-1-e`, `-f`, `-h`; `gs-pr-1-1-b`, `-c`, `-d`) and checks structure, a written key rationale for the others, no 8-word run of a held-out prompt taken from the lesson, key-position spread and at least two servable checks per concept (here four).
