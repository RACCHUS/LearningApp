# Independent AI review: Microsoft Word Fundamentals questions (2026-12-02)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Fable 5.2), run as independent subagents under decision D-16 and AI review checklist v1 (docs/content_intelligence/HELD_OUT_CHECKS_DESIGN.md). No person reviewed these items.

One review covered both sets: the 10 practice questions (`content/practice/word_fundamentals.yaml`, copied into the lesson) and the 6 held-out checks (`content/held_out/word_fundamentals.yaml`). The reviewers worked from copies with the author's `verify` blocks removed and did not open either file or the verifier. Word has no answer oracle, so each reviewer answered every item **blind**, from a copy with no keys or explanations, before opening the keyed copy. Then they checked the seven checklist points and read the lesson for copies.

- `blind_answers.json`, `review.json`: first pass over all 16 items. Blind answers matched the key on 16 of 16. 13 approved, 3 changes required, 0 rejected:
  - `wd-pr-1-1-h`: the key was the longest option and two distractors were implausible.
  - `wd-ho-1-1-d`: the key was much longer than the distractors, which were features that plainly work without headings.
  - `wd-ho-1-1-e`: a near-copy of practice item g and of the task's restyle check.
  The reviewer recorded that its blind answers were decided before the keyed file was opened, but the file was written afterwards because its first write was refused.
- `blind_answers2.json`, `review2.json`: a fresh reviewer re-reviewed the 8 items changed after the first pass: the three above (`wd-ho-1-1-e` was replaced by a new question about fixing a heading's level), plus `wd-pr-1-1-a`, `wd-pr-1-1-g`, `wd-pr-1-1-j`, `wd-ho-1-1-a` and `wd-ho-1-1-f`, changed in response to non-blocking notes (stronger distractors, shorter keys, sorted numbers). Blind answers matched the key on 8 of 8. All 8 approved.

So all 16 items are approved: 8 in the first pass and unchanged since, 8 in the second.

Limits the reviewers stated:
- Not every Microsoft page was fetched in each pass. Across both passes the Navigation pane, keyboard shortcuts and accessibility pages were read. The keys of `wd-pr-1-1-g` (a style change updates every paragraph that uses it) and `wd-pr-1-1-j` (a table of contents is built from headings) rest on the reviewers' own knowledge. The author had read both statements on Microsoft's pages.
- Microsoft's Navigation pane page does not mention the Title style. That Title is not listed (`wd-pr-1-1-f`, `wd-ho-1-1-f`) rests on the reviewers' knowledge and on the author's check in desktop Word 16, where Title has no heading level.

Non-blocking notes kept: the "largest text on the page" distractor in `wd-pr-1-1-a` is a little contrived; `wd-ho-1-1-f` uses the same kinds of style as the lesson's document, in a different sequence and with a different answer.

The verifier (`tool/verify_held_out_items.py`, conceptual mode) checks structure, a written key rationale, no combined options, no 8-word run of a held-out prompt taken from the lesson, and key-position spread.
