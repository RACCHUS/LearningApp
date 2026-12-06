# UI architecture — Learn screen and course outline

Part of the [UI architecture baseline](README.md). Covers §5 intro, §5.1, §5.3 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 5. Screen specifications

### 5.1 LEARN

Content column is **max 720dp wide, centred**. This is a doing screen, not a dashboard; do not let it fill a 27" monitor.

#### A. Zero state (no contexts) — also the first-run experience (F1)

*(Revised in v1.8, 2026-12-06 — see [history/decision-log.md](history/decision-log.md) entry I1. **Planned — not built yet.** Until it is, the app shows the v1.7 layout: one Find button, Create your own, and the reading card below a divider.)*

```
┌──────────────────────────────────────────────────┐
│  Learn                             [?] [Account] │
├──────────────────────────────────────────────────┤
│                                                  │
│              What do you want to learn?          │
│   Pick something, or let us help you find it.    │
│                                                  │
│  [ I know what I want ]  ( Help me figure it out )│
│        filled                  tonal             │
│                                                  │
│   Create your own →    How learning works here → │
│                                                  │
│  ┌────────────────────────────────────────────┐  │
│  │ 📖  Learn to read and write                │  │  ← reading card, own look
│  │     No reading needed. Listen, tap, look.  │  │
│  │     [ Start with pictures ]   🔊 Listen    │  │
│  └────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────┘
```

This **is onboarding**. There is no welcome screen, setup wizard, daily-goal picker, feature tour, reminder prompt or sample-content import before it.

- **I know what I want** (the one filled button) → Library.
- **Help me figure it out** (tonal, same size) → an optional guided start with two branches. The learner always picks the result; the app never decides for them, and either branch can be left at any step.
  - *"I don't know what I want yet."* A few short questions about the goal, job or interest, then suggested exams, courses or subjects to choose from.
  - *"I know the goal, not what I'm missing."* Pick the goal, take its short check (the existing per-goal diagnostic), then see the gaps.
- **Create your own →** (text link) → custom target/goal creation.
- **How learning works here →** (text link) → opens Help at a short explainer: how practice, review and the honest knowledge check work. It is a Help topic, not a tour, and never opens by itself.
- **Reading card** → the path for people learning to read and write (adults first, kids too). It is part of the zero state, not an add-on. Its look is in [visual/colors.md](visual/colors.md#reading-path) and [visual/text.md](visual/text.md):
  - Title "Learn to read and write" in sentence case. No divider label: people who can't read can't read a label, and adults with low literacy avoid words like "accessible track".
  - **Start with pictures** is the card's filled button; **Listen** is secondary. The spoken steps tell people to tap the picture button, so it must be the loudest thing in the card.
  - Icon: an open book or a pencil and page, not a child's ABC block.
- `[?]` opens searchable Help (§5.8). Required on zero-state and active Learn.
- `[Account]` renders `AccountActions` — avatar with Profile/Settings menu when signed in; "Log in" + Settings icon when signed out/guest. Help sits immediately to its left.
- The old `/onboarding` URL redirects to `/learn`; no first-run preference gate remains.
- No top icon, or a plain compass (`Icons.explore_outlined`). `compass_calibration_outlined` reads as a Wi-Fi or "connecting" signal.

**No option may end on an empty screen (C2).**

- Bundled lessons under `assets/lessons/` remain discoverable through the normal catalog provider; they are not imported as a first-run side effect.
- If the catalog is empty — filtered to nothing, offline with no cache, or a future build shipping no seed content — **Create your own** becomes primary and the browse action is demoted with a plain one-line reason. **Help me figure it out** is hidden, because it would have nothing to suggest.
- Library's own empty-catalog state must itself offer create/import. A dead end one level down is still a dead end.

#### B. Active state (the screen 95% of sessions see)

```
┌──────────────────────────────────────────┐
│  Software Engineering  ▾  [?] [Account]  │   ← switcher (plain text if 1 context)
├──────────────────────────────────────────┤
│                                          │
│  Continue                                │   ← section label, muted, small
│                                          │
│  ┌────────────────────────────────────┐  │
│  │  Provider Basics                   │  │   ← headline, largest text on screen
│  │  Flutter Path · State Management   │  │   ← orientation line, muted (§1.2d)
│  │  · Lesson 7 of 12 · ~11 min        │  │
│  │                                    │  │
│  │  You're ready for this lesson.     │  │   ← rationale, only if non-trivial
│  │                                    │  │
│  │  ┌──────────┐                      │  │
│  │  │ Continue │   Course outline     │  │   ← ONE primary, ONE secondary
│  │  └──────────┘                      │  │
│  └────────────────────────────────────┘  │
│                                          │
│  ─────────────────────────────────────   │
│                                          │
│  6 concepts ready for review · ~4 min    │   ← conditional; absent if 0
│  [ Review ]                              │
│                                          │
└──────────────────────────────────────────┘
```

That is the entire viewport. Anything not in that diagram does not appear on Learn, with two exceptions (v1.8, entry I1):

- **Standard / Fast selector** (`LearningApproachSelector`, TEL-04): one quiet line above the Continue card, only for target contexts that support Fast. It stays because Fast must remain available (see `AGENTS.md`).
- **Reading entry**: one compact row below the review prompt — book icon, "Learn to read and write", a Start button. People who can't read must always be able to find it, even after they've started something else. *Planned — today the full reading card renders between the Continue card and the review prompt.*

**The same layout serves non-lesson contexts unchanged** (B2) — only the payload differs, and the orientation line collapses when there are no breadcrumbs:

```
  Continue                              Continue
  Spanish Verbs                         Big-O Notation
  Study set · 40 cards · ~6 min         Lesson · ~8 min
  [ Practice ]   Browse set             [ Start ]   View lesson
```

A `studySet` or `lesson` root renders one line of metadata instead of `Path · Module · Lesson n of m`, because there is no hierarchy to report — not because anything is missing. The secondary action adapts to the activity kind; there is still exactly one primary and one secondary.

**Explicitly absent from Learn, permanently:** XP today, XP this week, XP-to-next-level, level meter, rank/Bronze, daily-minutes ring, streak counter, mastery charts, search field, category/language filter chips, Create button, course catalog, subject cards, empty-state review card, "on track" verdicts, greeting.

#### C. Context switcher

Trigger: app bar title. Opens a menu (mobile: bottom sheet; desktop: dropdown).

```
Your learning
  📱  Software Engineering        · today
  🇪🇸  Spanish                     · 2 days ago
  📐  Calculus II                  · last week
  ☁️  AWS Certification            · 3 weeks ago
─────────────────────────────────
  Browse all learning            → Library
  + Add something                → Library › Discover
```

- **Ordering (B4):** pinned contexts first — those with `sortOrder >= 0`, ascending by `sortOrder` — then all remaining contexts by `lastActiveAt` desc. Pinning is a deliberate act; recency is the fallback, never an override of it.
- **Max 5 rows**; overflow folds into "Browse all learning". Pinned contexts occupy those rows first.
- Selecting a context switches Learn instantly and persists `defaultContextId`.
- Archived contexts never appear here.

### 5.3 Course outline (the single secondary destination)

Reached from **Course outline** on the Continue card, and from Library.

```
Dart Fundamentals                    63% complete
Flutter Path

▾ State Management
    ✓  Ephemeral vs App State
    ▶  Provider Basics              ← current
    ○  Riverpod Overview
    ○  Architecture Patterns
▸ Navigation
▸ Testing
```

- Every unlocked lesson is directly tappable. This is what satisfies the Direct Access Rule.
- Modules are collapsible; the module containing the current lesson is expanded, the rest collapsed.
- Locked lessons (`🔒`) show a one-line reason on tap. **Locking must be rare** — prerequisites only, never as artificial pacing.
- The `63% complete` figure is **structural only** (§6). Retrieval strength does not appear on this screen.
