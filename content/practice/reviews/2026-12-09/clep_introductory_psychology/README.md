# Independent AI review: CLEP Introductory Psychology practice items (2026-12-09)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Opus 5.5). It ran as an independent subagent under decision D-16, using AI review checklist v1 (docs/content_intelligence/HELD_OUT_CHECKS_DESIGN.md) and the checklist's notes for conceptual items.

These 105 conceptual items take every objective to 10 graded items (lesson questions plus simulation exam items), adding 2–6 per objective (plan v1.2 D-14; portfolio review 2026-12-08). Conceptual items have no oracle, so each carries a `verify.key_rationale`, and the reviewer answered every item blind before seeing any key.

## Method

1. **Blind answers.** The reviewer answered all items from a copy with no keys, rationales or explanations, and saved those answers (`blind_answers.json`) before opening the keyed copy.
2. **Key check.** For each item it checked that the key is the single best answer by mainstream sources, that no distractor is defensible, that every factual claim in the explanation is right, and that the stem and options give nothing away.
3. **Copy check.** It compared each item with the course's 295 existing items: 95 lesson exam items, 50 lesson questions and 150 held-out checks.

The author's own checks, before review, were:
- no prompt repeats an existing one;
- no prompt shares an 8-word run with a lesson or held-out item;
- the key is the longest option in at most 40% of items;
- key positions are balanced.

`tool/verify_practice_items.py` now runs the held-out half of these checks for every conceptual item.

## First pass (`review.json`): 105 of 105 approved

Blind answers matched the key on 105 of 105. No item was rejected. The reviewer left notes, and the author acted on them as follows.

- **Key positions ran 0, 1, 2, 3 in file order.** They are now a seeded, balanced shuffle (27/26/26/26), with options reordered only.
- **Some explanations defined a distractor that a held-out check asks about.**
  - Where the lesson already teaches the term, the sentence stayed, because the explanation exposes nothing new: absolute threshold, the social-cognitive view of hypnosis, ghrelin, authoritative parenting, diathesis-stress, free association, deindividuation and social facilitation.
  - Where only a held-out check uses the term, the sentence was trimmed: telegraphic speech and overgeneralization (6-2-d), universal expressions (7-2-a) and the biopsychosocial model (10-1-b).
- **Weak or cued items were fixed:**
  - 4-2-d: a hypnosis theory offered as a dream theory became threat-simulation theory.
  - 8-2-d: filler distractors and a long key were replaced.
  - 10-2-b: "A manic episode" became "Rapid cycling".
  - 11-2-e: filler distractors were replaced.
  - 12-1-c: the stem named the other attribution.
  - 8-1-d: the stem now says "at birth".
  - 4-1-e: a loose sentence about naps was reworded.
- **Not changed:**
  - Items that cue each other (3-1-d with 3-1-e, 4-1-a with 4-1-b) are lesson practice, not exam items, so this was left as is.
  - The key is the longest option in 25 of 105 items (24%). The reviewer counted 36, including ties.

## Second pass (`review2.json`): 10 of 10 approved

The reviewer re-answered the 10 changed items blind (`blind_answers_rereview.json`), matched all 10 keys and approved them.

It also checked that the shuffle moved no key (`check_shuffle.py.txt`, output in `check_shuffle_output.txt`):
- for the 95 unchanged items, the keyed option text, the option set and the prompt equal the first pass;
- the 10 changed items match the copy it re-reviewed.

The result was PASS.

## Rights

Every item is original. The College Board outline and OpenStax Psychology 1e (CC BY 4.0) are cited for alignment only, and each item names the 1e section it aligns with.

## Files

- `blind_answers.json`, `blind_answers_rereview.json`: the reviewer's answers before seeing keys.
- `review.json`, `review2.json`: verdicts per item.
- `check_shuffle.py.txt`, `check_shuffle_output.txt`: the shuffle check. Local paths are replaced with `<review folder>` and `<repo>`.
