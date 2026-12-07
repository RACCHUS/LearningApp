# UI architecture — Study / lesson screen

Part of the [UI architecture baseline](README.md). Covers §5.6 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

### 5.6 Study / lesson screen

The lesson does not get busier than the screen that launched it.

- One objective per lesson, stated once at the top.
- Retrieval before reveal. Immediate, informative feedback. Hints that degrade rather than reveal.
- Chrome during study: progress-within-lesson indicator + exit. That is all. No XP tickers, no streak, no timer ring.
- XP/celebration, if enabled, appears **only** on the session summary — never mid-item, where it competes with feedback the learner should be reading.
- *Clarification (2026-11-15, owner-approved):* a learner-chosen working aid inside the item content, such as the collapsed **Scratchpad** below a question (`learning.scratchpad`, Settings opt-in, default off), is not chrome. It never appears unless the learner turned it on, starts collapsed, and stores nothing.
- *Clarification (2026-12-07, Phase 6):* a **Show a hint** text button under a lesson practice question (`learning.hints`, default off) is item content too. It appears only on questions with a reviewed hint, opens a reminder and then a worked example from a Bridge, never shows the answer, and never appears on checks, diagnostics or practice exams.
