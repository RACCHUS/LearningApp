# UI architecture — Summary and philosophy

Part of the [UI architecture baseline](README.md). Covers §0, §2 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 0. Executive summary

One sentence:

> **You choose what you're learning. The app remembers where you are, makes continuing effortless, can recommend and schedule useful work, and never blocks direct choice. Complexity appears when you ask for it, not because the system possesses it.**

Three destinations: **Learn · Library · Progress**.
One switcher: **Learning Context**.
Two measurements, never merged: **structural completion** and **retrieval strength**.
One rule that overrides feature requests: **Direct Access Rule** (§7.3).

## 2. Philosophy

Five statements. Everything below is derived from these. If a feature contradicts one, change the feature or revisit the principle on purpose ([change-control.md](change-control.md)); don't let it slip in quietly.

1. **The learner sets intent and destination. The system reduces friction in sequencing and execution.**
2. **Complex intelligence, simple experience.** The system may model 50 variables and show 3.
3. **Every screen answers one question first.** Learn: *what should I do next?* Library: *what exists and what do I want?* Progress: *how am I progressing?*
4. **No recommendation may trap the learner** (§7.3).
5. **Complexity appears when requested, not because the system possesses it.**

**The one test for every future UI feature:**

> Does seeing this *right now* help the learner choose or perform the next learning action?
> **Yes** → it may appear on Learn. **Useful but not now** → Library or Progress. **Makes the product look feature-rich** → it does not ship.
