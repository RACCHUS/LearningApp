# UI architecture — Progress

Part of the [UI architecture baseline](README.md). Covers §5.5 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

### 5.5 PROGRESS

Answers **"How am I progressing?"** (A3). Deliberately richer. Also deliberately un-advertised (§1.2a).

Order is not arbitrary — retention first, motivation last, because that is the order of honesty:

1. **Retention** *(default expanded)* — concept counts by §6.1 band for the active context; retention trend; a tappable "needs reinforcement" list that starts a targeted review.
2. **Completion** *(collapsed)* — per course/path structural %, lessons completed.
3. **Activity** *(collapsed)* — study time, sessions, days active.
4. **Motivation** *(collapsed; hidden entirely under the Minimal preset)* — XP, level, streak, achievements.

5. **People** *(v1.9, J1; only while `people.manager_mode` is on)* — one card near the top: who sees your progress ("Shared with Mum") and whom you help, opening `/progress/people`. It is a single line that opens its own screen, so it takes no room when it doesn't apply, and it never badges the Progress tab. The manager's side of that screen is called **Manager mode**; the learner's side never uses the word "manager". With `people.note_replies` on, a learner can answer a note with a short reply, and anyone can report or block from a note, suggestion or reply they received; "New reply" shows on the person's line inside People only (v1.12, J2). The screen ends with **Study partners** *(L1; only while `people.study_partners` is on, and only for a stated adult)*: another adult learning the same goal or course, suggested by the server after both asked; partners see a first name, the course and how many of the last 7 days the other studied it, and can send one of four fixed cheers. **Report** and **Block** sit on every suggestion and partnership and end it at once. No messages, no list of who is looking.

Progressive disclosure applies *within* Progress too. Sections 2–4 are collapsed accordions on first visit; expansion state persists per user.
