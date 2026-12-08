# Independent AI review: practice hint pairings (Phase 6, help when stuck)

Reviewer: Claude Sonnet 5.5 (`claude-sonnet-5-5`), a separate model from the author (Claude Opus 5.5). It ran as an independent subagent on 2026-12-07 under decision D-16 and had not seen any earlier review of these pairings. No person reviewed this.

**What it reviewed.** It reviewed all 17 entries of `content/hints/practice_hints.json`. For each entry it saw:
- the practice question as published, with its scoring spec;
- the reminder block (step 1) and the worked-example block (step 2) the entry points at;
- the full Bridge lessons, so it could see which other blocks were available.

**What it checked.** For every entry it checked four things:
- whether the reminder explains the idea the question needs;
- whether the worked example uses the same method with different numbers;
- that neither block contains the question's answer in any equivalent form;
- whether a clearly better block exists.

It solved every question with its own code (`check.py.txt`, output in `check_output.txt`).

**Result.** 17 approved, 0 rejected (`review.json`). It noted these weaker fits, all approved:
- **`pa1e-pr-6-3-b`, `pa1e-pr-6-3-d`:** `fd-teach-3` covers only the last step of finding a rate. `fd-teach-1` (a fraction is a division) would cover the divide step.
- **`ca1e-pr-1-6-b`, `ca1e-pr-1-6-i`:** no Bridge block teaches factor-and-cancel, so `fra-teach-1` is the closest fit. A factor-and-cancel block could be added to the fraction Bridge later.
- **`ca1e-pr-1-2-a`:** the reminder covers negative exponents but not the same-base product rule, for which no block exists.
- **`pa1e-pr-6-3-e`, `pa1e-pr-6-3-f`, `pa1e-pr-6-4-a`, `pa1e-pr-6-4-b`:** the reminder covers the percent-of-amount step. The later steps are left to the learner, which is what a hint should do.

These are possible improvements to the Bridge library, not mismatches. `learning.hints` was switched on after this review (migration `20261213190000`).
