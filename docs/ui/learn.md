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
  - *"I know my goal, not what I'm missing."* Search for the goal (trusted catalog, only goals with something to study), open it, and take its short check (the existing per-goal diagnostic, "Take Diagnostic") where it has one. The same search finds jobs from the O*NET job list that ships with the app, by title or by any other name O*NET lists for them ("RN", "staff nurse"; one typo allowed in words of five letters or more), searched on the device, with the O*NET credit line. A job found by another name says "Also called …". The other names (`assets/onet/onet_31_0_job_finder.json`, 1.3 MB) load only when a search first opens; if they can't be read, titles are still searched. A job opens its page (`/taxonomy/occupation/<code>`). The same searches (and "What do you want to learn?") also find the **topic directory** (v1.37, FIO-10, `data/directory/`): life tests (citizenship, CPR, first aid, food handler, OSHA 10, boating, hunting, every state's driver's permit test) and school (GED and HiSET, SAT, PSAT, ACT, ASVAB, ACCUPLACER, TOEFL, every CLEP and AP exam, common school and first-year college subjects) and, since v1.38, skills, hobbies and sports (phone and computer, money, health and everyday skills, languages, hobbies, arts and music, games and sports, with their governing bodies' rules and safety pages). Each row shows its kind ("Driving test", "CLEP exam" …) and "Also called …" when another name matched; every state's permit test shares one row, **Driver's permit test**, which opens to "Pick your state". A topic with a goal of ours is shown once, as the goal; a goal of ours that is not in the catalog yet counts as nothing of ours (v1.38). Picking a topic makes the plan: ours first ("Practise in LearningApp: …" or the goal), then its free ways; with nothing of ours, "Start with *page* from *who runs it*"; with nothing at all, the no-lessons ending with **About *topic*** first. The topic page (`/figure-it-out/topic/<id>`) shows the official credential and its page, what we have, the best free ways ("Free." or "Free, with a free account.", "Not affiliated with …", **Open (leaves LearningApp)**), what usually comes next, the freshness label and, with nothing of ours, **Ask us to add this** (FIO-6's switch). No match says so and links to Library search.
  - Job pages offer **Start Learning** only on linked goals with something to study. A linked goal with no lessons says "No lessons here yet." and opens the goal's page, where it can still be tracked (2026-12-09, figure-it-out plan FIO-0).
  - **With `learning.goal_finder` on (FIO-2, on since 2026-12-11)** the same route is a short interview instead (figure-it-out plan §3), and the two branches above are its safe OFF fallback. The questions, answers and pictures come from `content/figure_it_out/question_map.json` (wording approved by the owner 2026-12-10); the screen only follows it.
    - Step 1, "Which is closest to you?", has eight equal cards in a fixed order, each with a picture. The book card ("Learn to read and write") opens the pictures path (`/literacy/who`, or `/literacy` if a track is chosen). It is the reading card's open book (v1.33, FIO-5): a Material icon in the reading path's paper colours, the same size and place as the other cards, with the path's soft tap sound; it never says why it is there.
    - **Speaker** (v1.33, FIO-5): a speaker in the app bar, just left of Help, where the pictures path has its "hear it again" speaker. A tap reads the screen aloud for people who read a little: the question as shown, each answer by its spoken label from the question map, then the lines and buttons under it (the states list and emoji are left out). It never speaks by itself, because readers share this screen; it turns into Stop while talking, and leaving the screen stops it. Its tooltip is "Read this aloud".
    - Every later question has **Skip**, **Back** (app bar) and **Show me what you've got so far**; questions that aren't the level, "have", state or date questions also have **Not sure**. "Not sure" twice stops asking. No path is longer than six questions (checked in CI).
    - Interest tiles: pick up to the number the question says; the selected tile is outlined and filled. Job ideas are jobs in the picked areas: the best interest fit for each length of training, quickest first (never sorted by pay), each with one line of what you'd do and how long it takes to get into, in plain words.
    - The run ends on **Your plan**: what you're aiming for, why this fits (the learner's own answers only: what it's for or what they need, never "My child" or an age), where you're starting, and two to five steps with the first marked **Start here**. Buttons: **Start here**, **Save this plan**, **Change my answers**, **Help me choose something else**. With nothing to study yet it says "We don't have lessons for this yet." and offers Library search and **Make your own**. Under the steps, **Ask us to add this** (v1.36, FIO-6, `content.goal_finder_requests`, on since 2026-12-11): a dialog says exactly what is kept ("We keep only these words: …", "And where you asked from: …", "Nothing else about you.") before **Send**; once sent it reads "You asked us to add this." While the switch is off nothing about it shows (no greyed-out button). Anything made since someone asked for the same job, goal, tiles or words shows above it as "Added since someone asked" (§5.3), and then the page no longer offers to ask. A job page with nothing to study, a goal page with no lessons and a field sheet show the same section, only while that switch is on; signed-in learners find their requests in Settings › **Things you asked for** and hear once when one is added.
    - Choosing for a child under 13 never shows a job page, the O*NET credit, **Make your own** or any outside link.
    - **Save this plan** (v1.29, FIO-3) keeps it in **Your plans** on this device only (one SharedPreferences list per account, or one with no account; at most 20; no server table, RPC, sync or analytics; Delete my account removes it). A saved plan says so under the card, its step numbers become ticks the learner taps when a step is done, and changing an answer updates the same saved plan. Nothing else is written or sent. **Your plans** (`/your-plans`) lists them newest first with "*n* of *m* steps done" and when each last changed; tap one to open it at its plan card; its menu has **Rename** and **Delete** (which asks first). The page says "Kept on this device only. Anyone who uses this browser can see them."
    - **Help me dig into this** (v1.32, FIO-4, plan §4). Where the question map offers a deep dive at a question, **Not sure** first shows "Not sure? That's fine." with **Show me the best few options** (the plan with what we have, the "Not sure" kept), **Help me dig into this** ("About 10 minutes") and **Keep going without it** (the usual Not sure; left out when that would only end the run, as at the directions or on a second Not sure). A question with nothing to dig into moves on as before. A plan that ended on a "Not sure" has **Not sure? Help me dig into this (about 10 minutes)** above it.
      - **What are you unsure about?** lists only what has something to offer now: what field or job suits me, what matters to me in work (only once we have our own questions for it), what a job is really like, where to study or train, which licence, whether I can afford it, my level (with a goal picked), and on a child's run only "What my child might like". Each opens its one way, or a short list of ways: a page here (Schools and programs, Training and apprenticeships and Paying for school while their switches are on; the job's page; the goal's short check), one of our own checks (the quick quiz, "Can you do this?"), or an outside site.
      - **The hand-off card**: the site's name, what it is and who runs it ("…LearningApp doesn't run this site."), **What to do there** in one to three numbered steps, **What to bring back** in bold, the freshness label (checked on, by whom, check-by; while labels are on), **Go there** (opens a new tab; "This page waits for you here.") and **Other ways to dig in**. The cards live in the question map, are checked in CI, and join the weekly link check; one marked broken is hidden.
      - **I'm back: what did you find?** One way back per card, by tapping or picking only: the Interest Profiler's six areas as picture tiles (tap one to three, first is top; they become our interest tiles and the question is asked again), a job or a program from our lists (search), our interest tiles for a child, or **Carry on**. Always **I didn't finish** (keeps the trip and goes back to the question), **It didn't help** (forgets it and goes back to the quick options) and **Open … again**.
      - **The trip is remembered** on this device (one per account, or one with no account; Delete my account removes it). Learn and the saved plan it came from say "You went to … What did you find?" with **Pick what I found** and a cross, on one visit only. Nothing is sent.
      - Choosing for a child under 13 offers only the helper's card (BLS career exploration, "for you, the grown-up"), never a page or site for the child.
    - **Opened part-way** (plan §3.1 context jumps, v1.29): from a goal page, **Is this right for me?** starts at Step 3 with "I know the course, certificate or program", the goal and "Whether it's right for me" already answered, and **What does this lead to?** starts at the jobs the goal leads to (from the catalog's goal–job links, quickest to get into first). From a job page, **Help me choose** starts at "What do you need help with?" with the job picked; from a field-of-study sheet, at "What do you want from it?" with the area its jobs fall in most. Back from where it opened goes back to that page.
    - **Our own checks** (FIO-11, figure-it-out plan §10; switch on only; no server reads or writes beyond the goal's public outline): every step works with no outside site.
      - Under the interest tiles of "What do you enjoy?" (questions that take more than one tile), **Not sure? Try a quick quiz (about 5 minutes)** opens `/figure-it-out/quiz` ("What do you like doing?"): 24 "Would you like to …?" questions from the public-domain ORVIS items, on five faces (Not at all … I'd love it), one per page with **Hear it**, **Skip this one** and Back. Labelled "A quick guide, not a test", with the ORVIS credit. The result lists up to three areas the answers lean towards (never a score), jobs that fit from O*NET's interest scores (one per length of training, quickest first, never by pay; none for a child), and **Use these: …**, which picks the matching tiles back on the question; the learner still presses Continue. Nothing above "Not sure" says so and offers the pictures instead. For someone else it reads "Would they like to …".
      - A plan for a goal with lessons, at "I know a little", "I've done some" or "I'm close", adds **Can you do this? Tick what you know in *goal*** (`/figure-it-out/self-check/<goal>`): the goal's outline as Yes / Not yet / Not sure, a short check card first where the goal has one, then **Start with *topic*** (the first "Not yet", else the first "Not sure"), "You said you can do *n* of *m*" and what can be skipped. The learner's own word, never readiness; kept in memory only.
      - The pictures path's basics check (`/literacy/basics-check`): nine spoken picture questions (three sounds from the learner's track, three letters, three numbers), three big choices with nothing to scroll, stars for progress, a tap sound on every tap and no right/wrong feedback. It ends on one big picture: the book ("Letters and sounds first") or the arrow ("Carry on"); never a score, level or "test" except the helper line "It is not a test.". Grown-ups who miss only numbers get a helper line to the Prealgebra short check. Linked from the pictures path's More page as **The basics** (both tracks, FIO-5).
    - **Ask an AI chat about this** (v1.35, FIO-12, figure-it-out plan §9; behind `learning.ai_chat_handoff`, on since 2026-12-11, and `learning.goal_finder`). An outlined button under every adult plan card, never on a child's run or a child's profile, never in the pictures path. It opens `/figure-it-out/ai-chat` with the topic, level and state in the URL fragment. The page asks "I'm 18 or older" once (per account, on this device), then three numbered steps: the topic and **Copy the words** (the fixed prompt, with **See the words**), **ChatGPT** / **Gemini** / **Claude** (each its own site in a new tab; we send nothing), and **Bring back what you found (if you like)**, a paste box and **Read the answer**. Only the prompt's six headings are read; nothing runs, and links show their website's name and open only when tapped. The result is a card marked **From your AI chat — not checked by LearningApp**, with the parts found, what was missing, **Confirm with the official issuer** on the licence part, **Study it alongside** on each free way with a link (the companion's add-from-a-link form), a note on suggesting it through the companion's existing **Suggest this for other learners**, **Make it into a lesson** (Create) and **Delete what I pasted**. The pasted answer stays on this device only (per topic; Delete my account removes it). No AI call, no new server call.
- **Already learned something? Put it to use →** (v1.26, NS-9; a small text link straight under the two main choices, only while `learning.put_it_to_use` is on and never on a child's profile) → `/put-it-to-use` (see [library.md](library.md)). For people who finished a course, certificate or degree, here or anywhere else. It is small and compact so that on phones the reading card still ends above the bottom bar.
- **Create your own →** (text link) → custom target/goal creation.
- **How learning works here →** (text link) → opens Help at a short explainer: how practice, review and the honest knowledge check work. It is a Help topic, not a tour, and never opens by itself.
- **Reading card** → the pictures path, for people learning to read and write (adults first, kids too). It is part of the zero state, not an add-on. Its rules come from [accessibility/non-reader-research.md](accessibility/non-reader-research.md) (rules 1–5); its look is in [visual/colors.md](visual/colors.md#reading-path) and [visual/text.md](visual/text.md):
  - **Three things only:** a big picture button (open book and arrow, 88dp tall; its accessible name is "Start with pictures", or "Continue with pictures" once a path is chosen), a speaker button (at least 48dp) and one short label, "Learn with pictures and sound". No cue labels and no "No reading needed" line: people who can't read listen rather than read, and words that name the problem embarrass adults in front of others.
  - The speaker says what the card is and what to tap, action last ("…To start, tap the big picture of the book."). **The card never speaks by itself:** readers share this screen, and browsers block sound before the first tap.
  - Only the picture button opens the path; the card background and the speaker never do.
  - The picture is big, but its colour stands out from the card no more than the main button stands out from the page ([visual/colors.md](visual/colors.md#reading-path)), so readers still see the main choices first.
  - Icon: an open book, not a child's ABC block.
- **The pictures path** behind the card ([accessibility/non-reader-research.md](accessibility/non-reader-research.md), "What we propose to build first"): `/literacy/who` asks who is learning (two big pictures, grown-ups and children, spoken question, one tap chooses, one helper line), then hands over: "Now it's your turn" and one big hand for the learner to tap (§5.1F); `/literacy` is the start screen (three big pictures, "Carry on" first when coming back, then "More"; one spoken prompt as it opens; app bar: Home or Back, one "hear it again" speaker (it turns into Stop while speech plays; the floating narration controls are hidden on these two screens because they would cover the pictures), Help, and a helper menu that asks a grown-up to type a number first on the child path). Every activity the old chips offered is on one of the two picture pages. How the path answers taps, re-prompts and starts a first-time learner is §5.1F.
- **Watch how** (`/literacy/watch`, v1.30; rule 35): a short demonstration of the pictures path, about 40 seconds. A hand taps the book on Learn, the grown-ups (or the children), the big hand of "Now it's your turn" (§5.1F), Letters, and the picture that starts with A, and the screen praises it ("Yes!" for a child, "That's right." for a grown-up). Each step speaks the same line the real screen speaks, and the screens are the app's own widgets drawn small inside a phone outline, so the demo changes when they do (Learn's other buttons and the letter activity are simplified copies). Nothing in the picture can be tapped.
  - **Where:** a "Watch how" button (a video picture and the two words, 56dp, like More) under the two pictures on `/literacy/who`, and the first item of the start screen's helper menu, which shows a child on the child path and so sits behind the grown-up check. It is never on Learn home and never plays by itself.
  - **Always skippable:** Skip (top left, 48dp) stops the speech and goes back; a sound button turns the voice off while the pictures carry on; Help stays top right. A bar under the phone shows how far it has got.
  - **Speaks only after a tap:** the tap that opens it lets the browser speak. After a reload straight onto it, it waits behind a big play button and says nothing until that is tapped (§5.1E).
  - **Ends with the hand-over** (rule 33): "Now it's your turn." with the learner's figure, **My turn** (72dp, goes back) and **Watch again** (64dp), because the study's benefit faded within hours.
  - With reduced motion the hand jumps to each thing instead of gliding.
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

#### F. Feedback and first use on the pictures path

*(v1.30, 2026-12-10, [history/decision-log.md](history/decision-log.md) M6. Rules 17–19, 33 and 36 of [accessibility/non-reader-research.md](accessibility/non-reader-research.md). Built in `lib/widgets/literacy/picture_path_feedback.dart`, `lib/services/picture_path_sounds/`, `lib/widgets/literacy/first_try_page.dart`, `lib/screens/literacy/who_is_learning_screen.dart` and `lib/screens/literacy/foundational_literacy_screen.dart`.)*

- **What is spoken lights up** (rule 17). A bright ring around the thing being talked about, for as long as the speech lasts: the pictures while the start screen says "Tap a picture", the "Carry on" picture while it says to carry on, a tile while its speaker says what it is, a letter while its sound plays, a sign while it is read. If the browser blocks speech or never says it ended, the ring goes out after about as long as the words would take. The ring is drawn outside the thing, so see-through cards keep their colour; it doesn't move or loop, so big tiles never overlap.
- **Every picture and every visible word speaks when touched** (rule 17): the pictures and signs already did; now the letter on the letter page ("Letter A."), the instruction line in the letter game, "Find: STOP" in the signs game, the helper lines on "who is learning" and the first try's promise do too. Each such target is at least 48dp.
- **Every tap makes a small sound and a visible change** (rule 18). Three wordless sounds, made on the spot with Web Audio (no sound files, no paid service, nothing outside a browser): a soft tick on a tap, two rising notes for "right", one low, soft note that slides down for "try again". They are quiet and short, so they don't hide speech. The visible change is the button's ripple, a ring, or a colour.
- **A wrong answer gets three steps of help, never a "failed" screen** (rule 18). In the letter game and in "find the sign": the first wrong tap says what was tapped and "Not that one. Try again."; the second says the goal again with a hint (the letter's sound to listen for; what the sign means); the third adds "Tap the picture that is lit up", and the right one glows until it is chosen. The question stays until it is answered. The quick check (diagnostic) is a placement check and keeps its own flow.
- **Grown-ups get plain words** (rule 21): "That's right. Apple starts with A." and no confetti; children get "Yes! Apple starts with A!" and confetti. "Great job!" is gone.
- **After a quiet spell, the page says its instruction again** (rule 19), with the speaker pulsing and the thing to tap lit up. Children in an activity: after 7 seconds of no tap and no speech, up to three times. Grown-ups, and children choosing from the pictures or on "who is learning": after 20 seconds, once. No study gives an adult figure; test it with people. The wait starts when speech stops, any touch starts it again, it waits while a dialog or sheet is open, and it stays out of the name-and-address form, where people type. With "Speak each screen by itself" off, the re-prompt only lights things up and pulses the speaker.
- **Activities respect "Speak each screen by itself".** The letter game and finger tracing spoke their prompt as they opened even when it was off; now they wait for a tap on a speaker, like the rest of the path.
- **The hand-over** (rule 33). After a helper picks grown-ups or children, "who is learning" shows "Now it's your turn" in big words and one big hand (at least 2 cm, accessible name "Start"), and says "Now it's your turn. Tap the hand." The learner's tap opens the start screen. A small helper line under it says "Helping someone? Give them the phone now." Back returns to the choice. It shows after every choice, including "Change who is learning" from the helper menu.
- **The first try** (rule 36). The first time a learner on a track opens any picture (but My goal, which only asks a question: the first try waits for the step it leads to), one page comes first: the letter A and the track's apple, one big picture to tap, a shield and an undo arrow with "Nothing here can break, and you can always go back.", spoken with "Tap the apple." at the end. There is no question count, score or form. The tap can't go wrong: it plays the "right" sound, turns the picture green with a tick and says so; then a 64dp "Go on" arrow appears and opens the picture they chose. It is stored per track on the device (`pre_reader_first_try_done_adult` / `_youth`), so a child after a grown-up gets it too. Back leaves it undone. Deep links into a section (`?section=`) skip it.
- Nothing here scrolls on a 375×667 phone: the hand-over and first-try pages are one big target, one line and (on the first try) one 64dp button.
- No feature switch: these change how existing screens answer taps, with nothing to turn off, cost or data. Sounds play only after a tap, which is when browsers allow them.

#### G. "What do you want to do?" on the pictures path

*(v1.33, 2026-12-10, [history/decision-log.md](history/decision-log.md) F6. Figure-it-out plan §13.2, FIO-5; behind `learning.goal_finder`, on since 2026-12-11. Built in `lib/screens/literacy/what_do_you_want_screen.dart`, `lib/models/literacy/picture_goal.dart` and `lib/screens/literacy/foundational_literacy_screen.dart`.)*

- **Grown-ups only, never a door.** **My goal** (a compass picture) is the first picture on the start screen's More page. It is not on Learn and never leads into the text interview; the child path doesn't have it and goes straight to the basics. The path stays one tap from Learn without answering anything.
- **`/literacy/want`**: at most three pictures a page and **More**, laid out like the start screen, nothing to scroll on a 375×667 phone. Page 1: drive, money, health; page 2: cook, care for people, help my child; page 3: letters and forms, work safety. Each page says "What do you want to do? Tap a picture." as it opens (with "Speak each screen by itself" on), the pictures light up while it does, each has a corner speaker that names it without opening it, every tap ticks, and after 20 quiet seconds the line comes again once. Back goes back a page, then to the start screen. App bar: Back, the "hear it again" speaker, Help.
- **The basics first, then your goal.** A picture opens one page with two big pictures side by side, the basics (the book and "Aa", labelled Letters) and the goal, joined by a big arrow and numbered 1 and 2. The first step is filled. It says "First letters and sounds, then driving. To start, tap the book." The goal stays tappable: it is never locked. Money and work safety can be learned from pictures and numbers, so they come first and are the filled one, and the voice says so ("You can start money now, with pictures and numbers. Letters and sounds can come next. To start, tap the money.").
- **The result is the start screen**, not a text plan. Either tap keeps the goal on this device (`pre_reader_goal`; nothing is sent; Delete my account clears it) and opens that step from the start screen, with the first try first if it isn't done. From then on the start screen's first two pictures are the basics ("Carry on" when that is one of the basics, otherwise Letters) and the goal, numbered 1 and 2 in the same order, then one more picture, and it says "First letters and sounds, then driving. To carry on, tap the big picture." The goal opens its pages (the driving test, money, health, food safety, work safety) or a section of the path (Stories for "help my child", My name for "letters and forms"). It is never "Carry on" itself. The helper menu's **Remove the goal picture** takes it away; picking another goal replaces it.
- **The basics** (a stars picture) comes next on the More page, on both tracks while the switch is on, and opens the basics check (§5.1A). Eight pictures still fit four rows with nothing to scroll.
- Off (the switch, or a child learning): no My goal, no goal pictures, the start screen as in §5.1F, and `/literacy/want` goes back to the start screen.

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
