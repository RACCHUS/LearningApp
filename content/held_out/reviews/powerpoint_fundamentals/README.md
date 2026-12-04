# Independent AI review: Microsoft PowerPoint Fundamentals questions (2026-12-04)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Opus 5.5), run as independent subagents under decision D-16 and AI review checklist v1 (docs/content_intelligence/HELD_OUT_CHECKS_DESIGN.md). No person reviewed these items.

One review covered both sets: the 10 practice questions (`content/practice/powerpoint_fundamentals.yaml`, copied into the lesson) and the 12 held-out checks (`content/held_out/powerpoint_fundamentals.yaml`). The reviewers worked from copies without the author's `verify` blocks. PowerPoint has no answer oracle, so each reviewer answered every item **blind**, from a shuffled copy with no keys or explanations, and chose the concept it tests, before opening the keyed copy. The order of those steps is the reviewers' own account.

- `blind_answers.json`, `review.json`: first pass over all 22 items. Blind answers matched the key on 22 of 22. 17 approved, 5 changes required:
  - `pp-pr-1-1-g`: silly distractors, and a key that stood out by its length.
  - `pp-ho-1-1-b`, `-f`, `-g`, `-i`: too close to the lesson, or to practice item d. All four were replaced by new questions.
- `blind_answers2.json`, `review2.json`: a fresh reviewer on the 12 items changed after the first pass: those five, plus `pp-pr-1-1-a`, `-h`, `-i`, `-j` and `pp-ho-1-1-j`, `-k`, `-l`, changed in response to non-blocking notes. Blind answers matched on 12 of 12. 11 approved. `pp-ho-1-1-f` was still the lesson's off-slide title told backwards, and was replaced again.
- `blind_answers3.json`, `review3.json`: a third reviewer on `pp-ho-1-1-f` and on two approved items whose wording was improved (`pp-ho-1-1-i`, `pp-pr-1-1-j`). Blind answers matched on 3 of 3. All approved.

So all 22 items are approved as they now stand: 10 in the first pass and unchanged since, 9 in the second and 3 in the third.

**Concepts.** The reviewers' blind choice of concept matched the author's on every item but `pp-ho-1-1-i` in the first two passes, where they chose layouts and then judged the author's choice, the outline, to be right or slightly better. The third reviewer chose the outline.

Limits the reviewers stated: no Microsoft page was read in the first and third passes, and two in the second ("Title a slide" and the Outline view page). Other facts rest on the reviewers' knowledge. No reviewer ran PowerPoint. The author did, by automation in desktop PowerPoint 16 for Windows; the item rationales say where.

Non-blocking note kept: one of the four slides in `pp-ho-1-1-f` (a title typed in a text box) is like practice item e. The reviewer judged the question as a whole to test something else.

The verifier (`tool/verify_held_out_items.py`, conceptual mode) checks structure, a written key rationale, no combined options, no 8-word run of a held-out prompt taken from the lesson, key-position spread and at least two servable checks per concept (here four).
