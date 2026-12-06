# UI architecture — Change control

Part of the [UI architecture baseline](README.md). Covers §14 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 14. Change control

*(Amended A5 — v1.0's single-ground rule was too absolute.)*

> **Locked sections may change only on one of four grounds: user evidence, implementation evidence, an accessibility/safety/privacy requirement, or a demonstrated factual error. Never on preference or argument alone.**

| Ground | Means | Example |
|---|---|---|
| **User evidence** | Observed behaviour — a real user, session, or metric | Learners cannot find Library search |
| **Implementation evidence** | The design is infeasible or costs unacceptable performance | Context switcher requires an N+1 query per frame |
| **Accessibility / safety / privacy** | WCAG, screen-reader, contrast, motion, or data-handling defect | Muted orientation line fails contrast at AA |
| **Demonstrated factual error** | A cited claim is misread, or a stated mechanism does not exist | The v1.1 amendments — all six qualified, with zero users |

What is **not** a ground: "I've been thinking about it", a competitor's redesign, a new model's opinion, or a more persuasive argument for the same trade-off we already made deliberately.

To propose a change:
1. State which locked section it violates.
2. Name the ground and give the specific evidence. Not a hypothetical.
3. State which of the five principles in §2 justifies the change.
4. Bump this document's version and record the reason in the changelog.

**Absent all four, the answer is no.**
