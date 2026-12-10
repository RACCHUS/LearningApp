# UI architecture — Learn screen and course outline

Part of the [UI architecture baseline](README.md). Covers §5 intro, §5.1, §5.3 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 5. Screen specifications

### 5.1 LEARN

Content column is **max 720dp wide, centred**. This is a doing screen, not a dashboard; do not let it fill a 27" monitor.

#### A. Zero state (no contexts) — also the first-run experience (F1)

*(Revised in v1.8, 2026-12-06 — see [history/decision-log.md](history/decision-log.md) entries I1, I5 and I7; reading card and guest note revised in v1.25, M1 and M2. Built in `lib/widgets/learn/zero_state.dart`, `lib/screens/learn/figure_it_out_screen.dart` and `lib/widgets/literacy/pre_reader_entry_banner.dart`.)*

```
┌──────────────────────────────────────────────────┐
│  Learn                             [?] [Account] │
├──────────────────────────────────────────────────┤
│              (app name — phones only)            │
│              What do you want to learn?          │
│  Practice by answering from memory, see what's   │
│     sticking, and review before you forget.      │
│  Exams, certifications, courses and careers.     │
│     Pick one, or let us help you find it.        │
│                                                  │
│  [ I know what I want ]  ( Help me figure it out )│
│        filled                  tonal             │
│   Already learned something? Put it to use →     │  ← only while learning.put_it_to_use is on
│                   For example:                   │
│  (CLEP College Algebra) (…) (Excel …) (…)        │  ← small buttons
│                                                  │
│   Create your own →    How learning works here → │
│                                                  │
│  ┌────────────────────────────────────────────┐  │
│  │ ┌──────────────────────────────┐ ┌──────┐  │  │  ← reading card, own look
│  │ │        📖  →   (Start)        │ │  🔊  │  │  │
│  │ └──────────────────────────────┘ └──────┘  │  │
│  │ Learn with pictures and sound              │  │
│  └────────────────────────────────────────────┘  │
│ 🔊 No account needed, but we suggest you log in  │  ← guests only
│          so you can keep your work.              │
└──────────────────────────────────────────────────┘
```

In five seconds a first-time visitor should know what is different here, what is on offer, and whether they need an account:

- **Value line** (body large): how learning works here, in one line. Every part must be true for every goal; don't promise a short check, because not every goal has one.
- **Offer line**: names what the app offers, so "something" means something. On phones (<600dp) it gives way to the examples when there are any: they say the same thing in less room.
- **For example:** up to four real goals as small outlined buttons (not `ActionChip`, which Flutter web announces as a checkbox), one each for an exam, a certification, a course and a career. They come from trusted goals that have something to study, first by title (`lib/widgets/learn/example_goals.dart`). They are examples to pick, not recommendations: no ranking or personalisation. A button opens the goal's page, and nothing starts until the learner chooses there. The row is hidden while loading, on error, or when there are none.
- **Guest note** (guests only, a footer under the reading card so it never pushes the card down): "No account needed, but we suggest you log in so you can keep your work." It recommends logging in (owner, 2026-12-09, M1) and uses "log in" because that is what the button at the top right says. It says *can*: a guest's progress reaches an account only if the learner says yes when they log in (§5.1D), so the note must not say logging in keeps it by itself. A speaker button before it speaks it, and says where the Log in button is, for people who can't read it.
- **App name**: in the expanded side rail; on screens without the rail (<900dp), as a small line above the title.
- **Phones (<600dp): the reading card comes straight after the two main choices**, then the examples and links. People who can't read can't read "scroll down", so the card's book picture (**Start with pictures** to screen readers) must be on screen without scrolling; the Playwright walk checks it ends above the bottom bar at 375×812 and 375×667. Wider screens keep the order shown above.

 On tablets and desktops (≥600dp) the whole block sits a little above the middle of the visible area instead of at the top with an empty screen below; phones keep it at the top.

This **is onboarding**. There is no welcome screen, setup wizard, daily-goal picker, feature tour, reminder prompt or sample-content import before it.

- **I know what I want** (the one filled button) → Library.
- **Help me figure it out** (tonal, same size) → `/figure-it-out`, an optional guided start with two branches. The learner always picks the result; the app never decides for them, Back leaves either branch at any step, and nothing is written or started.
  - *"I don't know what I want yet."* One question, "What would help you most?": pass an exam, earn a certification, prepare for a job or career, take a course, learn to read and write, or something else. Exam, certification and course open Library filtered to match (`/library?type=…`), and each is left out when that list would be empty (shown while it can't be checked). "Prepare for a job or career" opens a job search (below, jobs first). The reading answer opens the reading path. More questions can come later if one isn't enough.
  - *"I know my goal, not what I'm missing."* Search for the goal (trusted catalog, only goals with something to study), open it, and take its short check (the existing per-goal diagnostic, "Take Diagnostic") where it has one. The same search finds jobs from the O*NET job list that ships with the app, by title or by any other name O*NET lists for them ("RN", "staff nurse"; one typo allowed in words of five letters or more), searched on the device, with the O*NET credit line. A job found by another name says "Also called …". The other names (`assets/onet/onet_31_0_job_finder.json`, 1.3 MB) load only when a search first opens; if they can't be read, titles are still searched. A job opens its page (`/taxonomy/occupation/<code>`). No match says so and links to Library search.
  - Job pages offer **Start Learning** only on linked goals with something to study. A linked goal with no lessons says "No lessons here yet." and opens the goal's page, where it can still be tracked (2026-12-09, figure-it-out plan FIO-0).
  - **With `learning.goal_finder` on (FIO-2, default OFF)** the same route is a short interview instead (figure-it-out plan §3), and the two branches above are its safe OFF fallback. The questions, answers and pictures come from `content/figure_it_out/question_map.json` (wording approved by the owner 2026-12-10); the screen only follows it.
    - Step 1, "Which is closest to you?", has eight equal cards in a fixed order, each with a picture. The book card ("Learn to read and write") opens the pictures path (`/literacy/who`, or `/literacy` if a track is chosen).
    - Every later question has **Skip**, **Back** (app bar) and **Show me what you've got so far**; questions that aren't the level, "have", state or date questions also have **Not sure**. "Not sure" twice stops asking. No path is longer than six questions (checked in CI).
    - Interest tiles: pick up to the number the question says; the selected tile is outlined and filled. Job ideas are jobs in the picked areas: the best interest fit for each length of training, quickest first (never sorted by pay), each with one line of what you'd do and how long it takes to get into, in plain words.
    - The run ends on **Your plan**: what you're aiming for, why this fits (the learner's own answers only: what it's for or what they need, never "My child" or an age), where you're starting, and two to five steps with the first marked **Start here**. Buttons: **Start here**, **Save this plan**, **Change my answers**, **Help me choose something else**. With nothing to study yet it says "We don't have lessons for this yet." and offers Library search and **Make your own**.
    - Choosing for a child under 13 never shows a job page, the O*NET credit, **Make your own** or any outside link.
    - **Save this plan** (v1.29, FIO-3) keeps it in **Your plans** on this device only (one SharedPreferences list per account, or one with no account; at most 20; no server table, RPC, sync or analytics; Delete my account removes it). A saved plan says so under the card, its step numbers become ticks the learner taps when a step is done, and changing an answer updates the same saved plan. Nothing else is written or sent. **Your plans** (`/your-plans`) lists them newest first with "*n* of *m* steps done" and when each last changed; tap one to open it at its plan card; its menu has **Rename** and **Delete** (which asks first). The page says "Kept on this device only. Anyone who uses this browser can see them."
    - **Opened part-way** (plan §3.1 context jumps, v1.29): from a goal page, **Is this right for me?** starts at Step 3 with "I know the course, certificate or program", the goal and "Whether it's right for me" already answered, and **What does this lead to?** starts at the jobs the goal leads to (from the catalog's goal–job links, quickest to get into first). From a job page, **Help me choose** starts at "What do you need help with?" with the job picked; from a field-of-study sheet, at "What do you want from it?" with the area its jobs fall in most. Back from where it opened goes back to that page.
- **Already learned something? Put it to use →** (v1.26, NS-9; a small text link straight under the two main choices, only while `learning.put_it_to_use` is on and never on a child's profile) → `/put-it-to-use` (see [library.md](library.md)). For people who finished a course, certificate or degree, here or anywhere else. It is small and compact so that on phones the reading card still ends above the bottom bar.
- **Create your own →** (text link) → custom target/goal creation.
- **How learning works here →** (text link) → opens Help at a short explainer: how practice, review and the honest knowledge check work. It is a Help topic, not a tour, and never opens by itself.
- **Reading card** → the pictures path, for people learning to read and write (adults first, kids too). It is part of the zero state, not an add-on. Its rules come from [accessibility/non-reader-research.md](accessibility/non-reader-research.md) (rules 1–5); its look is in [visual/colors.md](visual/colors.md#reading-path) and [visual/text.md](visual/text.md):
  - **Three things only:** a big picture button (open book and arrow, 88dp tall; its accessible name is "Start with pictures", or "Continue with pictures" once a path is chosen), a speaker button (at least 48dp) and one short label, "Learn with pictures and sound". No cue labels and no "No reading needed" line: people who can't read listen rather than read, and words that name the problem embarrass adults in front of others.
  - The speaker says what the card is and what to tap, action last ("…To start, tap the big picture of the book."). **The card never speaks by itself:** readers share this screen, and browsers block sound before the first tap.
  - Only the picture button opens the path; the card background and the speaker never do.
  - The picture is big, but its colour stands out from the card no more than the main button stands out from the page ([visual/colors.md](visual/colors.md#reading-path)), so readers still see the main choices first.
  - Icon: an open book, not a child's ABC block.
- **The pictures path** behind the card ([accessibility/non-reader-research.md](accessibility/non-reader-research.md), "What we propose to build first"): `/literacy/who` asks who is learning (two big pictures, grown-ups and children, spoken question, one tap goes in, one helper line); `/literacy` is the start screen (three big pictures, "Carry on" first when coming back, then "More"; one spoken prompt as it opens; app bar: Home or Back, one "hear it again" speaker (it turns into Stop while speech plays; the floating narration controls are hidden on these two screens because they would cover the pictures), Help, and a helper menu that asks a grown-up to type a number first on the child path). Every activity the old chips offered is on one of the two picture pages.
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

That is the entire viewport. Anything not in that diagram does not appear on Learn, except these (v1.8, entry I1; v1.9, J1). The middle ones take no space unless they apply:

- **Standard / Fast selector** (`LearningApproachSelector`, TEL-04): one quiet line above the Continue card, only for target contexts that support Fast. It stays because Fast must remain available (see `AGENTS.md`).
- **Outside resource step** (`OutsideStepCard`, companion EX-4): under the Continue card, the next part of an outside book or course the learner added to this goal. An offer beside the app's own next step, never instead of it.
- **Fast recommendation** (`SecondaryFastRecommendationCard`, RESUME-01): when Fast mode would pick a different lesson than the one being resumed.
- **A suggestion from People** (`SuggestionLine`, v1.9, J1): one quiet line under the Continue card, "Mum suggests: Fractions" with **Open**, only while `people.assignments_in_learn` is on. Never more than one; see §5.2.0.
- **Tap to hear** (§5.1E): one pill at the top, only for people on the pictures path while the browser still blocks sound.
- **Reading entry**: the compact reading card, last on the screen — the same book picture button (56dp, outlined, not filled), speaker and label as on the zero state. It is outlined so the Continue card's button stays the most noticeable control. People who can't read must always be able to find it, even after they've started something else.

**The same layout serves non-lesson contexts unchanged** (B2) — only the payload differs, and the orientation line collapses when there are no breadcrumbs:

```
  Continue                              Continue
  Spanish Verbs                         Big-O Notation
  Study set · 40 cards · ~6 min         Lesson · ~8 min
  [ Practice ]   Browse set             [ Start ]   View lesson
```

A `studySet` or `lesson` root renders one line of metadata instead of `Path · Module · Lesson n of m`, because there is no hierarchy to report — not because anything is missing. The secondary action adapts to the activity kind; there is still exactly one primary and one secondary.

**Explicitly absent from Learn, permanently:** XP today, XP this week, XP-to-next-level, level meter, rank/Bronze, daily-minutes ring, streak counter, mastery charts, search field, category/language filter chips, Create button, course catalog, subject cards (the zero state's up to four example goals are not a catalog: they are fixed examples, §5.1A), empty-state review card, "on track" verdicts, greeting.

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
- **+ Help me choose something** (v1.29, FIO-3; only while `learning.goal_finder` is on) is the last row, under **Add something** (and under **Browse all learning** in the one-goal sheet). It opens Help me figure it out. It is a row in the switcher, not a button on Learn: Learn keeps its one primary action.

#### D. Keeping guest progress at sign-in

A guest's goals, places and lesson records are saved on the device under a "no account" id, and syncing only uploads what the signed-in account owns. So when a real account (not an anonymous guest session) logs in on a device with guest work, the app asks once:

```
Keep what you did as a guest?
Before you logged in, you started CLEP College Algebra on this
device as a guest. Add it to your account to pick up where you
left off.
                                   [No thanks]  [Keep it]
```

- It names up to two goals, then "and N more". With only lesson records and no goals, it says the learner studied on this device as a guest.
- It is asked only after this device has the account's own goals, so nothing is merged against an account it hasn't seen; offline, it waits for a later sign-in or launch.
- **Keep it** makes the guest work the account's own (`lib/services/account/guest_progress_adoption.dart`), and the usual syncs upload it. A goal the account already has keeps the account's settings; it takes the guest's place only if the guest was there more recently, and its last-active time only moves forward. Another account's records are never touched.
- **No thanks** changes nothing: the work stays the guest's on this device. The same work isn't asked about again for that account; new guest work is.
- Tapping outside doesn't decide. No analytics event is recorded for the choice.
- An anonymous guest session that links Google keeps its id, so it is not asked.

#### E. Tap to hear on a fresh visit (pictures path only)

Browsers keep a page silent until the person taps it ([accessibility/non-reader-research.md](accessibility/non-reader-research.md), "Browsers stay silent until the first tap"). So after a reload or on a fresh visit, Learn can't speak for someone on the pictures path until they tap. Learn asks for that tap with one big speaker:

```
┌──────────────────────────────────────────┐
│ ( 🔊 )  Tap to hear                      │   ← one pill, 72dp tall, reading-path colours
└──────────────────────────────────────────┘
  Continue
  Foundational Literacy (Adult) …
```

- **Active Learn:** one pill at the top, above the Continue card (`lib/widgets/literacy/pwa_audio_unlock_banner.dart`). A round speaker picture, 64dp, in the reading card's paper colours, and "Tap to hear". The whole pill is one target, and its accessible name is the same three words. Nothing explains the browser or names the person's problem: the picture asks for the tap, and the tap answers it (rules 1, 22, 28). It replaced a dark blue banner with a title, a sentence about the browser and a "Listen" button (v1.27, M3).
- **Zero state:** no pill. The reading card is already there with a 64dp speaker, so that speaker pulses instead; tapping it reads the card as usual and turns sound on. A pill there pushed the reading card's label below a 375×667 phone's bottom bar.
- **A tap on the pill** turns sound on, sets the pictures path's sound settings, says one short line, "Sound is on. To listen, tap a speaker.", and the pill goes away for the rest of the visit.
- **It pulses three times** as Learn opens, a visual pointer that works while the page is silent (rule 23), then stays still so readers' eyes go to the Continue card. With reduced motion it doesn't pulse.
- **It shows only when it is needed:** the pictures path is on for this device, the page is in a browser, and the page has had no tap yet (`navigator.userActivation.hasBeenActive`; a browser without it counts as not yet tapped). It never shows for readers, outside a browser, or after a tap on it or the reading card's speaker.
- **It never pushes the main thing off a phone's screen:** at 375×667 the Continue card's button and the reading card's book picture still end above the bottom bar with the pill showing. `tool/tests/test_browser_smoke.py` checks this.
- It has no feature switch: it replaces the old banner, with nothing new to turn off, cost or data.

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
