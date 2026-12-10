# UI architecture — Information architecture and app chrome

Part of the [UI architecture baseline](README.md). Covers §3 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 3. Information architecture

```
┌─ App shell (persistent) ────────────────────────────────────┐
│  Mobile: bottom NavigationBar (3)                           │
│  Desktop/tablet ≥900dp: collapsible NavigationRail (3),     │
│  extended ≥1200dp when expanded; rail search → Library      │
│  expanded rail header: menu toggle + app name               │
│                                                             │
│   ●  Learn        ○  Library        ○  Progress             │
└─────────────────────────────────────────────────────────────┘
```

| Destination | Answers | Contains |
|---|---|---|
| **Learn** | "What do I do next?" | Learning Context switcher, one primary action, conditional review prompt, one line of orientation. Nothing else. |
| **Library** | "What exists? What do I want?" | Your Learning (contexts, paths, courses, lessons, study sets), Discover (trusted catalog by default, search, destination and source filters), Create (goal, study set, lesson, import), Pinned/Recent. |
| **Progress** | "How am I progressing?" | Retention, structural completion, activity, motivation metrics — in that order. Progressively disclosed. |

**Not top-level destinations** (and this is a change from today's `Lessons | Courses | Study Sets` tabs): Lessons, Courses, Study Sets, Careers, Skills, Create, Search. These are *content types and actions*, not *intentions*. They all live inside Library.

**Settings** is reached from the app bar via `AccountActions` (avatar menu when signed in, dedicated settings icon when signed out/guest; desktop: also rail footer; E1). It is not a destination because it is not a learning intention.

**Chrome rules:**
- **No top-level navigation destination control may display a badge, dot, count, animation, or other attention indicator.** (Scoped in B3: this governs the `NavigationBar` / `NavigationRail` items only. Informational counts *inside* Library or Progress are fine — the user opened that screen deliberately. The rule bans summoning, not information.)
- The app bar on Learn contains: context switcher (conditionally, §1.2b) + `HelpAction` (F2, G2) + `AccountActions` (E1), in that order, top right. No `LevelBadge`, no `DailyGoalRing`, no `StreakBadge`, no `ReviewBadge`. Library and Progress use the same trailing pair: `HelpAction` immediately before `AccountActions`.
- `SyncStatusIndicator` and `GlobalVoiceIndicator` render **only when not in the idle/nominal state.** Silent when healthy.

**Moving between screens:**
- Screens opened on top of the shell (`push`) slide in as usual; the shell stays underneath them.
- **The shell, and every screen outside it that the app opens with `go`, appear at once, with no slide** (`instantPage` in `lib/providers/router_provider.dart`; v1.28, M4). `go` replaces the shell, and a slide kept the old shell on screen until it finished: a browser Back in that moment brought Learn back blank, with only the bottom navigation. `test/providers/router_back_during_transition_test.dart` finds every `go` target in `lib/` and checks it.
