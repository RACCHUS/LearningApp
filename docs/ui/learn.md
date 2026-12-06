# UI architecture — Learn screen and course outline

Part of the [UI architecture baseline](README.md). Covers §5 intro, §5.1, §5.3 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 5. Locked screen specifications

### 5.1 LEARN

Content column is **max 720dp wide, centred**. This is a doing screen, not a dashboard; do not let it fill a 27" monitor.

#### A. Zero state (no contexts) — also the first-run experience (F1)

```
┌──────────────────────────────────────────┐
│  Learn                     [?] [Account] │
├──────────────────────────────────────────┤
│                                          │
│           What do you want to learn?     │
│                                          │
│  Find an exam, certification, course,    │
│  or subject and start from there.        │
│                                          │
│       [ Find something to learn ]        │
│                                          │
│              Create your own →           │
│                                          │
└──────────────────────────────────────────┘
```

This **is onboarding**. There is no preceding welcome screen, setup wizard, daily-goal picker, feature tour, reminder prompt, or sample-content import.

- Primary: **Find something to learn** → Library.
- Secondary: **Create your own →** → custom target/goal creation.
- `[?]` opens searchable Help (§5.8). Required on zero-state and active Learn.
- `[Account]` renders `AccountActions` — avatar with Profile/Settings menu when signed in; "Log in" + Settings icon when signed out/guest. Help sits immediately to its left.
- The old `/onboarding` URL redirects to `/learn`; no first-run preference gate remains.

**Neither option may terminate in an empty screen (C2 — locked).**

- Bundled lessons under `assets/lessons/` remain discoverable through the normal catalog provider; they are not imported as a first-run side effect.
- If the catalog is empty — filtered to nothing, offline with no cache, or a future build shipping no seed content — **Create your own** becomes primary and the browse action is demoted with a plain one-line reason.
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

That is the entire viewport. Anything not in that diagram does not appear on Learn.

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

- **Ordering (B4, locked):** pinned contexts first — those with `sortOrder >= 0`, ascending by `sortOrder` — then all remaining contexts by `lastActiveAt` desc. Pinning is a deliberate act; recency is the fallback, never an override of it.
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
