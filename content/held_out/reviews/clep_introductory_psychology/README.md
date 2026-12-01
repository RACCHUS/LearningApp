# Independent AI review: CLEP Introductory Psychology held-out checks

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Opus 5.5), run as independent subagents on 2026-12-01 under decision D-16 and AI review checklist v1 (docs/content_intelligence/HELD_OUT_CHECKS_DESIGN.md). No person reviewed these items.

The reviewers worked from a copy of the items with the author's `verify` blocks (including each key rationale) removed, and they did not open the held-out file or the verifier. Psychology has no answer oracle, so each reviewer first answered every item **blind**, from a copy with no keys and no explanations, and saved those answers before opening the keyed copy. Then they checked all seven checklist points against mainstream introductory psychology, and read each objective's lesson, formative questions and protected simulation items for copies.

- `blind_answers.json`, `review.json`: first pass over all 150 items, split between two reviewers (objectives 1.1-6.2 and 7.1-13.1). 150 approved, 0 rejected. Blind answers matched the key on 149 of 150. The exception, 4-1-d (how sleep changes across the night), was the reviewer's own slip, and the reviewer confirmed the key on the merits. Most per-item `reasons` are one shared sentence, because nothing was rejected. Item-specific notes are recorded for the items listed below.
- `blind_answers2.json`, `review2.json`: a fresh reviewer re-reviewed 4 items, revised in response to non-blocking first-pass notes. All 4 were approved, and the blind answers matched the key on all 4:
  - `cleppsy-ho-1-2-a`: the prompt now asks what the researcher created (an operational definition), not "what is this count".
  - `cleppsy-ho-9-2-f`: every option now states a share, so the key is no longer the only hedged option.
  - `cleppsy-ho-10-1-a`: the cue word "purely" was removed from the distractors.
  - `cleppsy-ho-12-1-a`: a deadline scenario replaces lateness, moving the item further from the course's fundamental-attribution-error items.
- `check.py.txt`, `check_output.txt`: the reviewer's own SymPy check of the one numeric item, `cleppsy-ho-13-1-b` (z = 2).

Non-blocking concerns noted and kept:
- 3-2-d: two distractors are both kinds of conductive loss.
- 4-2-e: stimulant identification is easy recall (labelled beginner).
- 3-2-b: some sources link red-green confusion to opponent channels; textbooks credit it to trichromatic theory, so the key stands.
- 12-2-e: the key reads as the most constructive option.
- 13-1-b: reuses the familiar IQ scale (mean 100, SD 15), but asks for a z-score, not the course's 68% question.
- 9-1-e: names unconditional positive regard as a distractor, the term a course item asks for.
- 12-1-a and 9-2-f: test slightly beyond the lesson text (actor-observer bias, Big Five heritability) but stay within their objectives.

The verifier (`tool/verify_held_out_items.py`, conceptual mode) checks what it can without an oracle:
- structure;
- a written key rationale;
- no "all/none of the above" options;
- no 8-word run of a prompt taken from the lessons;
- key positions spread 38/38/37/37;
- the key being the longest option in at most 40% of items (36 of 150 here).
