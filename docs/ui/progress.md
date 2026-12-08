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

   **Groups and organisations** *(v1.16, J4; `people.group_tools` and `people.organisations`, both on since 2026-12-08)*. With group tools on, a group's card offers **Suggest to everyone** (one suggestion to each person the helper can see), **Group suggestions** (each suggestion and where each person stands, in name order, never totals or rankings), owner roles (co-owner, helper), a parent's **Let everyone here see {name}'s progress** (covers the people there now, never later joiners) and **Delete group** (sharing ends; nobody's own progress is touched). A study group ("Learn together") starts the join screen at sharing everything. With organisations on, adults see an **Organisations** section: start one (workplace, volunteer group or other; the owner agrees that what is shared is to help people learn, not for grading, hiring or discipline), invite staff, start teams with a list of courses. A team's card names its organisation and its courses; joining one shows a box per course, all ticked, never "Everything"; its helpers see no questions behind a topic and read that the figures are to help the person learn. The organisation screen shows teams, staff and invitations, never anyone's progress. Under-18s cannot join an organisation's team or its staff.

Progressive disclosure applies *within* Progress too. Sections 2–4 are collapsed accordions on first visit; expansion state persists per user.
