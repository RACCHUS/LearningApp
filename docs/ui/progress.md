# UI architecture — Progress

Part of the [UI architecture baseline](README.md). Covers §5.5 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

### 5.5 PROGRESS

Answers **"How am I progressing?"** (A3). Deliberately richer. Also deliberately un-advertised (§1.2a).

Order is not arbitrary — retention first, motivation last, because that is the order of honesty:

1. **Retention** *(default expanded)* — concept counts by §6.1 band for the active context; retention trend; a tappable "needs reinforcement" list that starts a targeted review.
2. **Completion** *(collapsed)* — per course/path structural %, lessons completed.
3. **Activity** *(collapsed)* — study time, sessions, days active.
4. **Motivation** *(collapsed; hidden entirely under the Minimal preset)* — XP, level, streak, achievements.

Progressive disclosure applies *within* Progress too. Sections 2–4 are collapsed accordions on first visit; expansion state persists per user.
