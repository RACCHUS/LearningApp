# UI architecture — Gamification policy

Part of the [UI architecture baseline](README.md). Covers §9 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 9. Gamification policy

- **Location:** Progress §4 and the session summary. Never on Learn, never in the app bar, never mid-lesson.
- **Permitted:** XP, levels, streaks, milestone celebrations, optional daily goal.
- **Forbidden:** red overdue counters, "you'll lose your streak", expiring rewards, multiple simultaneous currencies, quest/task stacks, notification badges on nav destinations, guilt copy.
- **Never** may a motivation metric be positioned so as to imply knowledge. 5,000 XP does not mean you know more than someone with 3,000.
- Time goals are a habit tool, not the definition of success. Someone who learns efficiently in 8 minutes has not failed a 15-minute ring — so the ring does not exist on Learn.

### 9.1 Defaults (amended A4)

One question, not five toggles. It lives in Settings → Motivation (`/settings/motivation`) and Help links to it. Since F1 removed onboarding it is never asked up front; Standard applies until the learner changes it.

```
Would you like motivational features?

  ( ) Minimal    Quiet. Completion confirmation only.
  (•) Standard   XP, levels and celebrations in Progress.
```

| Mechanic | Minimal | Standard | Notes |
|---|---|---|---|
| Completion confirmation (subtle) | **on** | **on** | Not removable — this is feedback, not a reward |
| XP | off | **on** | Progress §4 and session summary only |
| Levels | off | **on** | Progress §4 only; never "prominent" anywhere |
| Streaks | off | **off — opt-in** | Loss framing; must be chosen deliberately |
| Daily goal | off | **off — opt-in** | Loss framing; must be chosen deliberately |

Skipping the question yields **Standard**. Per-mechanic toggles remain in Settings; the preset just sets them in one action.

**Why a default is still consistent with §2** — the objection A4 raised, answered: the calm guarantee is enforced *structurally* by §5.1, not by the preset. **No motivation mechanic renders on Learn, in the app bar, or mid-lesson under any preset.** A preset only decides what appears in Progress §4 and on the session summary — two places the learner has already chosen to look. So Standard-by-default costs nothing on the surfaces this philosophy is about, whereas off-by-default XP would simply be dead code for most users.

Streaks and daily goals are the exception because they are the two mechanics that manufacture **debt** — something you can lose by not showing up. Debt framing must be opted into, never assigned.

### 9.2 Exclamation marks (amended A6)

The rule is about **tone**, not punctuation.

| Context | Rule | Example |
|---|---|---|
| Urgency, debt, loss, nagging, overdue | **Forbidden** | "6 overdue!" · "Don't lose your 12-day streak!" |
| Neutral state and counts | **Forbidden** | "6 ready!" → `6 ready` |
| Genuine milestone, celebrations enabled | **Permitted, sparingly** | `Course complete!` · `Path finished!` |

At most one exclamation mark per screen, only on a real achievement, and never on a recurring event — a daily completion is not a milestone.
