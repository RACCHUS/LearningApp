# UI architecture — Decision log: reviews, amendments and corrections v1.0–v1.7

Part of the [UI architecture baseline](../README.md). Covers Header changelog, §1 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

# UI Architecture — LOCKED BASELINE

**Status:** Locked. **Version 1.6** — implementation baseline. **Architecture frozen; P0 may begin.**
**Supersedes:** the IA sections of `LEARNING_UI_PLAN.md` and `LEARNING_UI_RESEARCH.md`. Those documents remain valid for *study-mechanics* sprints (emoji, focus mode, batch size, recall-before-reveal); this document overrides them wherever they disagree about navigation, screen composition, or what appears on the home screen.
**Change control:** see [§14](../change-control.md).
**v1.1 changelog:** six amendments — recommendation policy de-escalated, retrieval bands renamed and re-scoped, Progress question broadened, gamification defaults split into presets, change control widened to four grounds, exclamation-mark rule scoped to urgency framing. See §1.4.
**v1.2 changelog:** five corrections — four internal contradictions resolved (lesson-rooted contexts, content-neutral Next-Action engine, nav-badge wording, context ordering) plus a verified correction to §6 after reading the actual algorithm. See §1.5.
**v1.3 changelog:** two corrections — the `ReviewOnly` dead end (a real defect, mirror of B2) and unspecified empty-catalog behaviour in the zero state. See §1.6. Plus five spec-hygiene fixes at freeze: §1.6.1.
**v1.4 changelog:** one user-evidence amendment — replace opaque three-dot overflow with state-aware account actions (avatar when signed in; Log in + Settings when signed out/guest), with locked local-only device preferences. See §1.7.
**v1.5 changelog:** first-run simplification under direct user evidence — remove the separate onboarding wizard, make Learn's zero state the onboarding experience, and add persistent searchable Help as quiet utility chrome. See §1.8 and §5.8.
**v1.6 changelog:** collapsible searchable desktop rail, required Help placement beside account actions, goal-creation suggestions with custom input preserved, and trusted-catalog provenance filters. See §1.9, §3, §5.4, and §5.8.
**v1.7 changelog:** Library subtraction under user evidence — one Create chooser, Create from the empty-search state, a single Source control instead of four chips, and banners folded into existing chips/lists. See §1.10 and §5.4.

## 1. Where I agree and disagree

You asked me to say where I agree, disagree, and what the evidence actually supports. Doing that first, because the rest of the document is downstream of it.

### 1.1 Agree — and the evidence is solid

| Your position | My assessment | Evidence quality |
|---|---|---|
| "Co-regulated learning" is the wrong label | **Agree, strongly.** In the Hadwin/Järvelä/Winne tradition, *co-regulation* is an interpersonal transitional process — another agent temporarily shares regulation and then fades. *Socially shared regulation* is the group case. Neither describes a solo learner with a scheduling engine. Some recent HCI work does stretch "co-regulation" to human–AI pairs, but it is contested and not settled. Do not build the product's public justification on it. | High confidence on the definitional point |
| Correct label is **guided self-regulated learning with adaptive scaffolding** | **Agree.** This is defensible, boring, and accurate. Use it in the spec; use plain English in the product. | High |
| Gemini overstated "learners require a high locus of control" | **Agree.** The learner-control literature (Karich, Burns & Maki 2014 meta-analysis and related reviews) finds small effects, generally larger on motivation/satisfaction than on learning; effects vary by *what* is controlled (pacing and content-order control fare better than control over instructional method). Also relevant: the **expertise-reversal effect** (Kalyuga) — scaffolding that helps novices actively hurts more advanced learners. So the design principle is not "give control," it is **"give agency plus structure, and fade the structure as evidence accumulates."** | High for direction, medium for magnitude |
| Goal must **not** be mandatory | **Agree, and this is the single most important correction in your message.** A mandatory Goal→Path→Course→Module→Lesson chain is a data-model decision masquerading as a UX decision, and it breaks "I'm taking BIO 101" and "I imported 40 flashcards" on day one. §4 solves this with an optional hierarchy plus a `LearningContext` pointer. | N/A — product judgment, and correct |
| Rename "Goal Switcher" → **Learning Context Switcher** | **Agree.** This is the mechanism that resolves clutter-vs-agency. It is also the only new persistent chrome I will accept on Learn. | N/A |
| Progressive disclosure over Gemini's always-visible lesson rows | **Agree, with one mitigation** — see §1.2(c). Progressive disclosure is a 30-year-old, well-validated application-design guideline (Nielsen): show the few important options, defer the rest, and make the path to the deferred set obvious and well-labelled. | High |
| Split **structural progress** from **knowledge state** | **Agree, emphatically.** "100% complete / 55% retained" is not a contradiction and the UI must never launder one into the other. This is §6. | High |
| Library is **not** "manual override" | **Agree.** Choosing your own content is a first-class behaviour. Naming it "override" would encode a paternalism we do not actually want. | N/A |
| "Two-Tap Override Guarantee" is a heuristic, not a law | **Agree.** Keep it, label it honestly, and make it *testable* — I've turned it into an automated test in §7.3 rather than a slogan. | N/A |
| Retrieval practice, spacing, immediate feedback, one objective per lesson | **Agree.** Practice testing and distributed practice are the two highest-utility techniques in Dunlosky et al. (2013); the testing effect (Roediger & Karpicke) and spacing effect (Cepeda et al.) are among the most replicated findings in learning science. This part of the ChatGPT list is the best-supported part. | Very high |
| Gamification stays but one layer down; no punitive FOMO | **Agree.** Meta-analytic evidence (e.g. Sailer & Homner 2020) shows small positive effects, highly moderated by design. Meanwhile Deci, Koestner & Ryan (1999) shows performance-contingent extrinsic rewards can undermine intrinsic motivation. A learner who is already intrinsically motivated is exactly the population where XP pressure is most likely to be counterproductive — hence **off-able** (§9). | Medium-high |

### 1.2 Disagree, or would change before locking

**(a) "Progress" as a permanent top-level tab is in mild tension with the whole thesis.**
The design's core claim is that metric-inspection is a distraction from learning. Giving metrics a permanent, always-visible tab invites exactly the checking behaviour we're removing from Learn.
**I am not overruling you** — a hidden Progress page is undiscoverable and people legitimately want it. **The compromise I am locking:** Progress stays as the third destination, but **the Progress tab may never display a badge, dot, count, or animation.** Nothing may pull the user into Progress. It is a room you walk into, never one you are summoned to. Same rule for Library.

**(b) The Learning Context switcher should not always render as a switcher.**
For a user with exactly one context — which is *most users for their first weeks* — a dropdown with one item is pure noise and implies the user has failed to add more.
**Locked rule:** `contexts.length <= 1` → render the context name as **plain, non-interactive title text**. `>= 2` → render as the switcher control. The switcher earns its place by being needed.

**(c) Collapse `Choose lesson` + `View course` into ONE secondary action.**
Your Continue card has one primary and *two* secondary actions. That is three decisions on the screen whose entire purpose is to reduce decisions, and the two secondaries overlap conceptually — "choose a lesson" and "view the course" are the same destination with different framing.
**Locked:** primary **Continue**, single secondary **Course outline**. The outline screen shows the module/lesson list *and* the course metadata, with any lesson directly tappable. One target, no ambiguity, and the Direct Access Rule is still satisfied in two actions.

**(d) Gemini's always-visible lesson rows had one real virtue we should not lose.**
Seeing `Lesson 6 ✓ / Lesson 7 ▶ / Lesson 8 ○` gives *sense of place* — a cheap, durable motivator ("I am 7 of 12 through this"). Pure progressive disclosure discards it.
**Mitigation, locked:** a single muted line of path orientation directly under the lesson title — `Flutter Path · State Management · Lesson 7 of 12`. One line of text, no rows, no widgets, no controls. It buys back the orientation at ~2% of the pixel cost.

**(e) Cut `Progress: On track`.**
"On track" implies a schedule and a deadline the app does not have. It is false precision dressed as reassurance, and it is the exact failure mode you correctly rejected in "87.3% mastery."
**Locked:** the Learn screen shows either a factual, actionable line (`4 concepts need reinforcement` — tappable, goes to a review) or **nothing at all**. No verdicts about the learner's trajectory.

**(f) Cut the `Good morning` greeting.**
Apply your own Rule 20: does it help the learner choose or perform the next action? No. It occupies the highest-value pixels on the screen. Warmth is delivered by the app being fast and by not nagging, not by a salutation.
**Locked:** no greeting. The first thing below the app bar is the primary action.

**(g) Both proposals under-specify the zero state, which is where learning apps actually fail.**
A first-run user has no context, no history, no recommendation, and every "Continue"-shaped design collapses into an empty box. §5.1.A specifies it explicitly and treats it as a first-class screen, not an edge case.

**(h) Do not ship a "Why?" explainer in v1.**
It is a good idea (rule 15) but it requires the recommendation engine to have real, trustworthy reasons. Shipping "Recommended because it's next in the course" behind a **Why?** button teaches users the explanations are worthless. **Locked:** the one-line rationale ships as static text only when a *non-trivial* reason exists (see §5.2 rationale table); the expandable **Why?** is deferred until the engine has multi-factor reasoning worth reading.

### 1.3 What I'm explicitly declaring "heuristic, not science"

Say these internally, never in marketing: the Direct Access Rule, "one primary CTA per state," the three-destination split, the precedence ordering in §5.2, and **every numeric cutoff in §6.1**. They are reasonable engineering judgments. They are not research findings, and no study produced those exact numbers.

### 1.4 Amendments accepted in v1.1

Six corrections were raised against v1.0. **All six are accepted**, and each fixed a real defect rather than a matter of taste. Recorded here so the reasoning survives.

| # | Amendment | Why it was right |
|---|---|---|
| **A1** | **Reviews no longer supersede the learner's current lesson.** The `dueCount >= 20` / `oldestDueAge > 7 days` promotion is deleted. | The sharpest catch. v1.0 wrote a paternalism ban in §8 and then violated it in §5.2: a learner who deliberately switches to Calculus II to study integration was answered with a Review button. "Not trapped" is not the same as "not countermanded" — spending the loudest affordance on contradicting an intent the user expressed two seconds ago is exactly the failure §8 forbids. The `20` and `7` were invented, not measured. |
| **A2** | **Retrieval bands renamed and re-scoped.** `needsWork/developing/strong/secure` → `needsReinforcement/developing/wellRetained/wellEstablished`; the model is explicitly labelled *retrieval-history classification, not validated mastery*, and its cutoffs are listed as heuristics in the appendix. | Correct and slightly embarrassing: v1.0 spent a section attacking "87.3% mastery" as false precision, then called someone's knowledge **secure** on the strength of an SM-2 scheduling counter. Repetition level records *when we plan to ask again*, not evidence of durable understanding. Bands were the right idea; the labels overclaimed. |
| **A3** | **Progress answers "How am I progressing?"** not "What do I actually know?" | The old question was narrower than the screen it described — Progress also holds completion, activity and XP. Knowledge stays section 1; the question now matches the contents. |
| **A4** | **Gamification defaults split into Minimal / Standard presets**, with streaks and daily goals opt-in. | v1.0 argued that extrinsic mechanics carry mixed evidence and may backfire for intrinsically motivated learners, then defaulted all five to on. Genuine internal inconsistency. See §9.1 for the resolution, and for why a default is still not a contradiction. |
| **A5** | **Change control widened from one ground to four:** user evidence, implementation evidence, accessibility/safety, or demonstrated factual error. | v1.0's rule would have required a real user to be harmed before we could fix an accessibility violation, an impossible data-model assumption, or a misread citation. The intent — stop argument-driven churn — is preserved; the loophole against obvious defects is closed. A2 is itself proof the "factual error" ground is necessary: it corrected a locked section with zero users. |
| **A6** | **Exclamation marks banned in urgency/debt/loss framing only**, not globally. | `"6 OVERDUE!!!"` is the harm. `"Course complete!"` after a finished certification is not. v1.0 wrote a lint rule where it meant a tone rule. |

One v1.0 rule flagged as worth protecting from future drift, now restated explicitly in §7.2: **wider displays get more whitespace, not more widgets.** Desktop layouts habitually fill space because the pixels exist; that habit would dismantle this design.

### 1.5 Corrections in v1.2

Four **internal contradictions** — places where two parts of v1.1 could not both be true — plus one correction forced by reading the code. None are new design opinions. All accepted.

| # | Contradiction | Resolution |
|---|---|---|
| **B1** | §4.2 omitted `lesson` from `ContextRootType`, but §5.4 promised "any item can be turned into a Learning Context." Library lists individual lessons. | **`lesson` added to the enum** (§4.2). Manufacturing a synthetic course so that a standalone lesson has a legal parent is precisely the fake-hierarchy problem §4 exists to prevent. **Concepts remain excluded** — they are measurement atoms, not destinations. |
| **B2** | §4.1 and the §12 ship gate both guarantee a bare StudySet works, but every `NextAction` in §5.2 was lesson-shaped. A new 40-card set has no lesson, no next lesson, and no due reviews — it would have fallen through to `ContextComplete` on first open. | **Engine made content-neutral** (§5.2): `ResumeActivity` / `StartActivity` carry a `LearningActivity` payload that names its own kind. `ResumePointer` restructured to match. This was the most serious defect — a ship-gate item that could not pass. |
| **B3** | §3 said "no destination may show a badge, dot, or count," while §5.4 renders `Courses 7 · Lessons 48 · Study sets 12` inside Library. | **Wording corrected** to scope the ban to *top-level navigation destination controls*. The rule was always about nagging chrome, never about informational counts on a screen the user deliberately opened. §12 uses the same wording. |
| **B4** | `LearningContext.sortOrder` ("manual override") vs §5.1C "ordered by `lastActiveAt` desc." Undefined behaviour after a user pins Spanish. | **Explicit composite rule** (§5.1C): pinned contexts (`sortOrder >= 0`) first, ascending; the rest by `lastActiveAt` desc. `sortOrder` is kept — Settings already promises course priority ordering, so deliberate priority will be needed. |

**B5 — correction under the implementation-evidence ground (§14).** v1.1 §6 claimed retrieval strength draws on "SM-2 repetition level, ease, recency, retrieval accuracy, hint independence," and called P4 a pure display layer. I read the code. Both halves were wrong, and in opposite directions:

- `computeMastery()` in `lib/providers/lesson_progress_provider.dart` uses **`repetitionLevel` alone** — `min(level, 6) / 6`, averaged. Ease, recency and accuracy are never consulted.
- `ReviewableItem` (`lib/models/spaced_repetition.dart`) **does** persist `easeFactor`, `lastReviewedAt`, `totalReviews` and `correctReviews` (with an `accuracy` getter). So three of the five inputs are available but unused — cheap to add.
- **Hint independence is not collected anywhere in the codebase.** Every `hint` match in `lib/` is a `hintText` on a `TextField`. It was aspirational, and is now removed from §6 rather than described as an input.
- **Second defect GPT's review did not catch:** §6.1's confidence tiers require retrievals "across ≥2 sessions" / "≥3 sessions," but `ReviewableItem` stores only a single `lastReviewedAt` timestamp. There is no review log and no session grouping, so **session count is not computable from the current schema.** The tiers are restated in terms of data that exists.
- Also noted for P4: `DifficultyCategory.mastered` exists in `spaced_repetition.dart` and violates the A2 language ban. It must not reach the UI.

This is exactly what the implementation-evidence ground was added for in A5, used once, on its second day.

### 1.6 Corrections in v1.3

A third review raised two "areas to monitor." One is a real defect and is fixed; the other was aimed at the wrong target but exposed a genuine gap next to it.

| # | Finding | Resolution |
|---|---|---|
| **C1** | **The `ReviewOnly` dead end.** A learner who finishes a course keeps hitting case 5 (`ReviewOnly`) and never reaches case 6 (`ContextComplete`), so the "what's next" offer stays hidden. | **Accepted — a real defect, and structurally the same bug as B2.** Worse than the review stated: in a spaced-repetition system `dueCount > 0` is the *steady state*, not a transient one. Reviews regenerate forever, so for a completed course case 6 is not merely delayed — it is **effectively unreachable**, and the exit from a finished context would never appear at all. Fixed by decoupling the forward-progress offer from `dueCount` (§5.2). |
| **C2** | **Zero-state friction** — the two-option first run leans entirely on Library discoverability, and a sparse catalog would feel like a dead end. | **Partly accepted.** The two-option zero state is correct and stays (§1.2g). But the review found the edge of a real gap: v1.2 never specified what `Browse courses` does when the catalog is **empty**. That is an unhandled dead end, not a friction concern. Fixed in §5.1A. |

**The general principle both C1 and B2 are instances of, now stated once so it stops recurring:**

> **No screen state may be reachable-but-terminal.** Every state the engine can produce must offer at least one forward action that is not "do the same thing again." A state that is technically correct but from which the learner cannot progress is a defect, whether it arises from a missing enum case (B2), a precedence order that starves a branch (C1), or an empty data set (C2).

The review also stated that P0 and P1 "require zero visual changes until fully wired." That is true of P0 only; P1 deletes `HomeScreen` and replaces the entire home surface. See §11 for the corrected framing of which phase carries the real risk.

#### 1.6.1 Freeze cleanup

Five items found in a final read-through. Three were editorial drift; two were real decisions that had been left implicit.

| # | Item | Fix |
|---|---|---|
| **D1** | Header still read v1.2 while the document carried a v1.3 changelog | Header corrected |
| **D2** | Appendix still cited the "2–3 sessions" confidence cutoffs that B5 had already removed as uncomputable | Appendix row restated in the terms §6.1 actually uses |
| **D3** | §6's summary table said the v1 source is "`repetitionLevel` only," which describes `computeMastery()` but not the displayed `RetrievalState` — whose confidence draws on four fields | Row split into **Band** and **Confidence**. `computeMastery()` remains single-input; the table now describes the rendered state |
| **D4** | `goal` was a runtime `ContextRootType` while §4.3 defers the Goal entity and P1 requires a test per `rootType` — an untestable enum case | **`goal` removed from the enum.** Goal stays in the conceptual hierarchy (§4.1) and returns as a root type when the entity exists. Shipping infrastructure for a model that does not exist is the kind of speculative generality §2 rejects |
| **D5** | `ResumePointer.activityId` could hold a `reviewBatchId`, but no `ReviewBatch` was ever defined | **Review sessions are not resumable in v1.** `ActivityKind` narrowed to `ResumableKind { lesson, studySet }`. Justified on semantics, not convenience — see §4.2 |

**With these applied the architecture was frozen.** Further change requires one of the four §14 grounds. "A different design is also defensible" is not one of them.

### 1.7 Amendment in v1.4 (User Evidence)

Raised directly from learner testing and discoverability friction. Accepted under the **User evidence** ground (§14).

| # | Finding | Resolution |
|---|---|---|
| **E1** | **Opaque overflow (`⋯`) hides login status & settings discoverability.** The three-dot menu required tapping blindly just to see whether the user was authenticated. Furthermore, signed-out users lacked a visible route to log in, and settings access was tied up in an ambiguous menu. | **State-aware `AccountActions`** (§3, §5.1): Replaces `⋯` across Learn, Library, and Progress.<br>• **Signed in (non-anonymous):** Displays the account avatar/initial with tooltip; tapping opens Profile and Settings.<br>• **Signed out / guest:** Directly renders a clear "Log in" button and a separate "Settings" icon button.<br>• **Settings persistence:** Locked as **device-local only** (`SharedPreferences` / browser `localStorage`). Preferences (theme, daily goal, notifications, batch size) remain independent per device/browser and must not be overwritten by remote profile synchronization. |

### 1.8 Amendment in v1.5 (Direct User Evidence)

Raised directly by the product owner after using the implemented first-run flow. Accepted under the **User evidence** ground (§14).

| # | Finding | Resolution |
|---|---|---|
| **F1** | **The separate first-run wizard asks for commitment before the learner has received value.** Daily-goal setup, feature marketing, and sample-content import happen before the learner reaches the actual product. | **Delete the onboarding gate.** Fresh launch goes directly to Learn. When there is no active learning context, `LearnZeroState` is the onboarding experience: one primary action to find something to learn and one secondary action to create their own. No timer, daily goal, reminders, streaks, sample import, or questionnaire is required before learning. |
| **F2** | **Optional capabilities still need durable discoverability after onboarding is removed.** Settings alone is too indirect for a learner asking "how do I use the timer?" or "what does retention mean?" | **Searchable Help utility.** A visible `?` Help action appears in Learn, Library, and Progress app bars immediately before account actions. It opens a local/offline searchable Help surface. Help is utility chrome, not a fourth destination, and may never carry a badge or attention treatment. |

The implementation-ready interaction and content contract lives in `docs/ui/specs/first-run-zero-state-help.md`.

### 1.9 Amendment in v1.6 (Direct User Evidence)

Raised by the product owner against the shipped Learn home, Create Goal flow, and Library catalog. Accepted under the **User evidence** ground (§14).

| # | Finding | Resolution |
|---|---|---|
| **G1** | **Desktop/tablet home needs a collapsible, searchable sidebar.** The learning rail at ≥900dp was not specified as collapsible, and search lived only inside Library. | **Collapsible `NavigationRail`** on desktop/tablet (§3, §7.2). A rail search field routes to Library with the entered query. Phone layouts keep the bottom `NavigationBar` and do not gain a rail. |
| **G2** | **Help disappeared from the top-right account row.** Learners expect `?` immediately before Settings and Log in on Learn, Library, and Progress. | **Required `HelpAction` then `AccountActions`** in those app bars (§5.1, §5.8). Help is not optional chrome and must remain when the context switcher is present. |
| **G3** | **Create your own goal needed database suggestions without blocking custom input, plus a way to hide nonsense user content while still promoting useful community goals later.** | **Four-section Create Goal form** with catalog (and SOC/CIP) suggestions, always-editable fields, trusted-catalog default in Library, source labels, and database-enforced provenance (§5.4). Owners may request review; they cannot self-approve or forge official flags. |

### 1.10 Amendment in v1.7 (Direct User Evidence)

Raised from learner feedback and verified in code ([`docs/history/LEARNER_EXPERIENCE_IMPROVEMENT_PLAN_V2.md`](../../history/LEARNER_EXPERIENCE_IMPROVEMENT_PLAN_V2.md) §3.1, A1, A2, A8). Accepted under the **User evidence** ground (§14). Destination-level IA is unchanged.

| # | Finding | Resolution |
|---|---|---|
| **H1** | **Create appeared four or more times in Library under three names** (Create Goal ×2+, Create Lesson, a bottom Create row), and the main row sat below nearly everything else. | **One Create button** near the top of Library opens a single "What would you like to make?" chooser (goal, study set, lesson, import). All other Library Create buttons are removed (A1). |
| **H2** | **An empty search was a dead end.** | The empty-search state offers **Create "query"**, which opens the same chooser and carries the query into the goal title (A2). |
| **H3** | **Three filter rows and two banners came before content.** | The four source chips collapse into one **Source** control (default Trusted catalog). The taxonomy banner moves to the More list; the Life Milestones banner appears only under its own chip. The hard-coded domain count is replaced by the real count (A8). |

### 1.11 Changes in v1.8 (2026-12-06)

Raised by the product owner while reviewing the Learn landing page in the running app. The owner also set a standing direction: the UI is not locked and should change whenever a real concern or improvement turns up, so §14 was rewritten.

| # | Finding | Resolution |
|---|---|---|
| **I1** | **The landing page reads as "a catalog with a search box" and hides the app's strengths.** There was no way for a learner to say "help me work out what to learn" or "show me what I'm missing". In the dark theme, the main button looked like a disabled chip. The reading card had a jargon label in capitals, used the same cyan as everything else, had its loudest button in the wrong place, and used a child's ABC icon although adults are the first pilot group. The card and the Standard/Fast selector were already on Learn without being written down here. | §5.1A redesigned: **I know what I want** (filled) and **Help me figure it out** (tonal, optional, two branches: suggestions from a few questions, or a goal's short check and its gaps), plus **Create your own →** and **How learning works here →** (a Help topic, not a tour). The reading card becomes "Learn to read and write" with its own paper look, **Start with pictures** filled and **Listen** secondary. §5.1B now lists the Standard/Fast selector, the outside-resource and Fast cards, and a compact reading card. The dark theme's grey filled buttons are fixed. Built the same day. |
| **I2** | **§14 said "absent all four grounds, the answer is no",** so agents treated the docs as a gate and pushed back on owner requests. | §14 rewritten: the docs describe the current design; change them and the code together when there's a real reason, and log why. "Locked" labels removed from rule headings. Rule text is otherwise unchanged. |
| **I3** | **No visual-design rules** (drift item 8). | [`../visual/colors.md`](../visual/colors.md) gains button, section-colour and reading-path rules. [`../visual/text.md`](../visual/text.md) is new: sentence case, no all-caps, no jargon labels. The dark-theme filled buttons now use the accent; the reading card has its own light and dark colours (`ReadingPathColors`). |
| **I4** | **Docs that disagreed with the app** (drift items 4–6). | The motivation question is a Settings choice, never asked up front (§5.7, §9.1). The dead `/memories/repo/...` reference in §4.3 is replaced with `lib/core/hive_type_ids.dart`. The old onboarding-redirect risk in the implementation phases is marked as no longer applying. |
| **I5** | **The built page, seen in Chrome:** the reading card's bright cream Start button (60dp) was the first thing the eye found, ahead of the main choices; the subtitle didn't say what the app offers; on desktop everything sat in the top third with an empty screen below. | The card's Start button is 52dp like the main choices, and in the dark theme a muted tan (`#CFB78C`, label 8.9:1) instead of cream. The subtitle names exams, certifications, courses and careers. On ≥600dp the zero state sits a little above the middle of the visible area; phones keep it at the top. |
| **I6** | **Light theme, seen in the Playwright walk:** the dark-brown Start button (`#5B3A12`, 8.5:1 against the cream card) still pulled the eye about as much as the main button, which stands out 4.8:1 from the page. | Light Start button is a mid brown `#82603A`: 4.7:1 against the card, white label 5.7:1 (AA, like every filled button's label). A theme test now checks, in both themes, that the Start button stands out from the card no more than the main button does from the page. |
| **I7** | **Owner review of the landing page, "is anything missing?":** it never said what is different about learning here, never told guests they don't need an account, and showed nothing concrete; the app name appeared nowhere. | A value line under the title (true for every goal, so no promise of a short check). Up to four example goals as small buttons, one per kind, from trusted goals with content. A guest note that says progress stays on this device; it does not promise that logging in keeps it, because guest progress isn't copied to an account at sign-in. The app name in the expanded side rail, and above the title on screens without the rail. On phones the new lines pushed the reading card below the fold, so there the card now comes straight after the main choices and the offer line gives way to the examples; the guest note is a footer under the card everywhere. Not added on purpose: a tour, a sign-up prompt, a daily-goal picker, user counts or testimonials, a hero image. |
| **I8** | **Guest progress now carries to an account** (§5.1D): after logging in, a guest is asked whether to keep what they did. The guest note said progress stays on this device only, which undersold that. | Owner approved new wording: "No account needed. If you log in later, you can keep what you did." It says *can*, because nothing moves without the learner's yes. |

### 1.12 Changes in v1.9 (2026-12-06)

Manager mode, Phase 2 of [`docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md`](../../product/LEARNING_TOGETHER_AND_MANAGER_MODE.md), built behind two switches that start OFF.

| # | Finding | Resolution |
|---|---|---|
| **J1** | **The owner decided (decisions 1, 2 and 11, 2026-12-06) that people can share their learning with family and friends, suggest what to study and leave notes; that for adults a suggestion is only a suggestion; and that a parent's suggestion leads for their under-18 child.** | §5.2 gains case 2a (`AssignedActivity`) and §5.2.0: adults see one quiet suggestion line under the Continue card; a parent's suggestion is primary for their teen after any half-done activity. §8.2 records the one exception. §5.1B lists the suggestion line. §5.5 gains a People card opening `/progress/people`, where the manager's side is called Manager mode and the learner's side names the person ("Shared with Mum"). All of it is hidden while `people.manager_mode` and `people.assignments_in_learn` are off. |

### 1.13 Changes in v1.10 (2026-12-07)

Content freshness labels, FR-3 of [`docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md`](../../product/CONTENT_FRESHNESS_FOR_LEARNERS.md), built behind `content.freshness_labels` (default off).

| # | Finding | Resolution |
|---|---|---|
| **K1** | **The owner decided (2026-12-06) that facts carry dates learners can see, that overdue facts stay visible with a note, and that the label always says who checked it (AI, person, automatic).** The first real check of the regulated FAQ answers (#557) found 22 of 24 wrong, which shows why learners need to see when and how a fact was checked. | New rule file [`../visual/freshness-labels.md`](../visual/freshness-labels.md): one shared quiet line, only on fact-bearing items, `info`/`warning` with icons (never red) for overdue and could-not-confirm, honest checker wording, calendar dates shown as stored, a details sheet that ends with "a check is not a guarantee". |

### 1.14 Changes in v1.11 (2026-12-07)

"This looks out of date" reports, FR-5 of [`docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md`](../../product/CONTENT_FRESHNESS_FOR_LEARNERS.md), built behind `content.freshness_reports` (default off).

| # | Finding | Resolution |
|---|---|---|
| **K2** | **Guests may report an out-of-date fact (owner decision 3, 2026-12-06, delegated): reasons only, no free text, a daily limit.** Learners are often the first to see that an exam page or a menu changed. | [`../visual/freshness-labels.md`](../visual/freshness-labels.md) gains the report button at the end of the details sheet and its dialog: four reasons; a note and an https link for signed-in learners only; the sheet closes and a snackbar thanks them. |

### 1.15 Changes in v1.12 (2026-12-07)

Replies to notes with report and block, Manager mode Phase 4 ([`LEARNINGAPP_MANAGER_MODE_PHASE_4_REPLIES_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_MANAGER_MODE_PHASE_4_REPLIES_PLAN_V1_0_2026-12-07.md)), built behind `people.note_replies` (off).

| # | Finding | Resolution |
|---|---|---|
| **J2** | **Short replies to notes, with report and block (Manager mode Phase 4, owner decision 6, 2026-12-06: "short learner replies later, once moderation is ready").** The app's moderation queue already runs, so replies reuse it. | §5.5 People: a learner can answer a note (up to three short replies, never chat); anyone can report or block from a note, suggestion or reply they received; "New reply" shows only on that person's line inside People, never as a badge. Hidden while `people.note_replies` is off. |
| **L1** | **The owner asked (2026-12-07) to start Manager mode Phase 8, study partners for adults who don't know each other** (doc §2.5, decision 8: adults only, opt-in per course, no private messages, report and block from the first day). | People gains a Study partners section near its end, hidden while `people.study_partners` is off and for anyone not a stated adult; Report and Block on every suggestion and partnership (Phase 4's queue and blocks). Nothing on Learn, no badge. The README version is bumped when the switch goes on. Plan: `LEARNINGAPP_MANAGER_MODE_STUDY_PARTNERS_PLAN_V1_0_2026-12-07.md`. |

### 1.16 Changes in v1.13 (2026-12-07)

Help when stuck, Phase 6 of [`docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md`](../../product/LEARNING_TOGETHER_AND_MANAGER_MODE.md), built behind `learning.hints` and `learning.return_catch_up` (both default off). Plan: `docs/history/LEARNINGAPP_HELP_WHEN_STUCK_PLAN_V1_0_2026-12-07.md`.

| # | Finding | Resolution |
|---|---|---|
| **K3** | **A struggling learner had no help on a question short of the answer, and a learner back from a break faced the whole pile of reviews and "Review backlog needs attention."** Step-by-step help is among the best-supported ways to learn (VanLehn 2011); missing days does not harm a habit (Lally et al. 2010), but a large backlog is a common reason to quit spaced review (practitioner experience, weak). | §5.6 gains a clarification: **Show a hint** under lesson practice questions, from reviewed Bridge blocks, never the answer, never on checks, diagnostics or practice exams; an answer after a hint is never a first try. §5.2 gains §5.2.2: after a week away and with more than 10 due, review offers at most 10 at a time for a week, with a plain welcome back; precedence is unchanged. Two checklist lines. |

### 1.17 Changes in v1.14 (2026-12-07)

Four switches go on (migration `20261213190000`, owner: "Approve all four", 2026-12-07). No rule changes: the screens are the ones J2, L1 and K3 describe.

| # | Finding | Resolution |
|---|---|---|
| **J3** | **The owner approved the wording of #567, #566 and #569 and asked for the four switches to go on.** The live web release carries all three, and the independent AI review of every hint pairing (D-16) is recorded in `content/hints/reviews/2026-12-07/`. | `people.note_replies` (J2), `people.study_partners` (L1), `learning.hints` and `learning.return_catch_up` (K3) are on, still labelled Experimental. Turning any off in the admin UI hides it again and deletes nothing. |

### 1.18 Changes in v1.15 (2026-12-07)

Reporting back to whoever reported, FR-6 of [`docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md`](../../product/CONTENT_FRESHNESS_FOR_LEARNERS.md), behind `content.freshness_reports` (on since 2026-12-07).

| # | Finding | Resolution |
|---|---|---|
| **K4** | **People who said a fact looked out of date never heard what happened** (plan Part 4 step 6). Without an answer, reporting feels like shouting into a void, and nobody reports twice. | [`../visual/freshness-labels.md`](../visual/freshness-labels.md) gains "Hearing back": six plain answers with when and who; one snackbar on the next app open on the reporting device, Settings → Things you reported, and a line in the item's details sheet; no badge, nothing on Learn. Visitors with no account hear back through report ids kept in their browser. [`../settings.md`](../settings.md) lists the new entry. |

### 1.19 Changes in v1.16 (2026-12-07)

Groups and organisations, Manager mode Phase 3 ([`LEARNINGAPP_MANAGER_MODE_PHASE_3_GROUPS_ORGS_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_MANAGER_MODE_PHASE_3_GROUPS_ORGS_PLAN_V1_0_2026-12-07.md)), built behind `people.group_tools` and `people.organisations` (both off).

| # | Finding | Resolution |
|---|---|---|
| **J4** | **Families, friends and small workplaces asked to help a whole group at once and to run more than one group (product doc Part 3 row 3, §2.6, §2.7).** A workplace must never use what people share for grading, hiring or discipline, and joining must stay each adult's own choice. | §5.5 People gains group tools (suggest to everyone, the group view in name order, co-owners and helpers, a parent's one-step approval for the people there now, delete group) and organisations (staff, teams with a course list, workplace limits shown at joining and to helpers). Limits are enforced on the server whatever the switches say. |

### 1.20 Changes in v1.17 (2026-12-07)

Schools, Manager mode Phase 7 ([`LEARNINGAPP_MANAGER_MODE_SCHOOLS_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_MANAGER_MODE_SCHOOLS_PLAN_V1_0_2026-12-07.md)), built behind `people.schools` (off, latched until a lawyer's review is recorded).

| # | Finding | Resolution |
|---|---|---|
| **J5** | **Teachers asked to help a class (product doc Part 3 row 7).** School records fall under FERPA and COPPA and a school contract; what teachers see must never become a grade book or a discipline tool, and students must not see each other. | §5.5 People gains **Schools** (owners and teachers) and **Your classes** (students), a join screen that lists what teachers see, a class screen in name order without scores and a student screen for the class's courses only, both carrying the purpose line; Admin gains **Schools** for the legal review and each school's signed agreement. Leaving a class, leaving a school's staff and ending a school always work. |

### 1.21 Changes in v1.18 (2026-12-08)

Readiness checklists, step NS-1 of [`LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md) §7, behind `learning.readiness_checklists`. The owner approved the texts and turned it on on 2026-12-08 ("Texts approved", "Turn them on"; migration `20261213280000`), still labelled Experimental.

| # | Finding | Resolution |
|---|---|---|
| **J6** | **Learners who reach their goal still don't know what to bring to the next step:** the papers for a first job, what a college application asks for, the FAFSA, a scholarship, an apprenticeship (plan §1). Generic advice online is often wrong, out of date or a scam. | [`../library.md`](../library.md) §5.4 gains **Checklists for your next step** on the target detail screen: six lists checked against official pages, each with a freshness label and per-item sources (or **General advice**), suggested by goal type, add or remove any. Ticks stay on the device and never count toward readiness (the P2h rule); nothing on Learn, no reminders, hidden on a child's profile. |

### 1.22 Changes in v1.19 (2026-12-08)

The *Getting the job* lesson, step NS-2 of [`LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md) §6, behind `learning.job_search_guide`. The owner approved the texts and it was turned on on 2026-12-08 ("Approve both"; migration `20261213290000`), still labelled Experimental.

| # | Finding | Resolution |
|---|---|---|
| **J7** | **Learners ready for work get no help getting through the door**, and most job-search advice online is unsourced or wrong (plan §6). | [`../library.md`](../library.md) §5.4 Discover gains **Next steps**, shown only while one of its entries' switches is on, with **Getting the job**: a lesson whose every tip carries an evidence label and its sources, read in full or from the publisher's abstract and checked by an independent AI review (D-16). Practice goes through normal spaced review. The lesson lives only in the database so the switch is enforced by the server. |

### 1.23 Changes in v1.20 (2026-12-08)

Résumé builder, step NS-3 of [`LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md) §5, behind `learning.resume_builder`. The owner approved the texts and the privacy-policy sentence (§2.3) and it was turned on on 2026-12-08 ("Approve both"; migration `20261213290000`), still labelled Experimental.

| # | Finding | Resolution |
|---|---|---|
| **J8** | **Learners who finish a goal often need a résumé next, and most free builders want an account, a fee or the learner's data** (plan §5.3). A résumé also holds contact details that must not leave the device for a feature this small. | [`../library.md`](../library.md) §5.4 gains **Résumé** as the last row of **Your Learning**: one single-column template that hiring software reads, kept in this browser only (no server copy, no analytics), with PDF, Word, plain-text and JSON Resume export, JSON Resume import, **Delete my résumé**, and the shared-browser line on the screen and at sign-out. **Delete my account** removes it. No photo, birth date or SSN fields; hidden on a child's profile. |

### 1.24 Changes in v1.21 (2026-12-08)

Résumé help from the app, step NS-4 of [`LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md) §5.2, behind `learning.resume_from_app`. The owner approved the texts and it was turned on on 2026-12-08 ("Yes for learner texts"; migration `20261213340000`).

| # | Finding | Resolution |
|---|---|---|
| **J9** | **A blank résumé is hard to start, and learners don't know how to name what they studied here or what a job asks for** (plan §5.1, §5.2). Lines written for them would claim too much, and AI writing is off. | [`../library.md`](../library.md) §5.4: the résumé builder gains three folded cards that only suggest. A line per goal with practiced topics in the app's own counts, added to Education on a tap; O*NET 31.0 skills and core tasks for a job, searched on the device with the credit line; and a pasted job ad's words split by whether the résumé uses them, never saved. Nothing says passed, certified or mastered; exams and licences stay typed by the learner. |

### 1.25 Changes in v1.22 (2026-12-08)

Schools & programs, step NS-5 of [`LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md) §4.2, behind `content.schools_and_programs`. The owner approved the texts and it was turned on on 2026-12-08 ("Yes for learner texts"; migration `20261213340000`).

| # | Finding | Resolution |
|---|---|---|
| **J10** | **After a goal, learners don't know which schools teach the field, what they cost or how students do after** (plan §4.2). Ranking lists would claim more than the data shows, and pay figures are not for teenagers (plan §1 rule 9). | [`../library.md`](../library.md) §5.4: College Scorecard programs, imported nationally (about 17 MB of database, under the plan's 40 MB limit), searchable from Next steps and listed under **Programs that lead here** on an occupation page through the federal crosswalk, with its caveat. Sorted by name, never ranked; suppressed values say "not published"; the server leaves pay out for a stated age under 18; every card carries the release and the credit line. |

### 1.26 Changes in v1.23 (2026-12-08)

Paying for school, step NS-6 of [`LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md) §4.3, behind `content.pathway_directory`. The owner approved the texts and it was turned on on 2026-12-08 ("Yes for learner texts"; migration `20261213340000`).

| # | Finding | Resolution |
|---|---|---|
| **J11** | **Learners who find a program don't know how to pay for it, and aid scams target exactly them** (plan §4.3). Private scholarship lists are licensed third-party data and change without notice; "you qualify" would be a promise the app can't check. | [`../library.md`](../library.md) §5.4: a short directory of public aid (federal, then Florida first per plan decision 4) and free finders, each section a dated V3 fact set with official links, a freshness label and the report button; the FTC scam rules always shown, last and set apart. Published from `content/pathways/pathway_directory.json` by migration `20261213320000`; the same directory will hold NS-7's training sections. |

### 1.27 Changes in v1.24 (2026-12-08)

Training & apprenticeships, step NS-7 of [`LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md) §4.4–§4.5, behind `content.pathway_directory`. The owner approved the texts and it was turned on on 2026-12-08 ("Yes for learner texts"; migration `20261213340000`).

| # | Finding | Resolution |
|---|---|---|
| **J12** | **A learner who picks a job doesn't know where to train for it, whether apprenticeships exist, or which licenses their state lists** (plan §4.4–§4.5). CareerOneStop's lists can't be downloaded automatically (HTTP 403), and a copied license list would go stale and read like a requirement check. | [`../library.md`](../library.md) §5.4: two `training` directory sections (national finders, then Florida) and, on the occupation page, links built on the device to O*NET OnLine's training, license and certification lists for the job and the learner's state, with the note that the issuer decides what each needs. Nothing is copied or ranked. |

### 1.28 Changes in v1.25 (2026-12-09)

The owner saw the reading card on 2026-12-09: "wordy UI for illiterate people makes no sense". Outside research came first ([`../accessibility/non-reader-research.md`](../accessibility/non-reader-research.md)); the owner saw the research and a mockup and said "Yes, build it".

| # | Finding | Resolution |
|---|---|---|
| **M1** | **The guest note didn't recommend an account,** and people who can't read couldn't read it. | "No account needed, but we suggest you log in so you can keep your work." It keeps "log in" (the button beside it) and "can keep" (guest work moves only on the learner's yes, I8). A speaker button before it speaks it and says where the Log in button is. |
| **M2** | **The pictures path was built from words:** a card with five lines of text, a pop-up with title-case text and a separate Start button, and a start screen with seven text chips, an A–Z strip running off the side, five small app-bar icons and no Help (?). The research: people who can't read listen instead of reading; labels that name the problem shame adults; two or three big choices with nothing hidden work; browsers block sound until the first tap; young children need targets of about 2 cm. | [`../learn.md`](../learn.md) §5.1A. **Card:** one big book picture (Start), a speaker, one label "Learn with pictures and sound"; never speaks by itself. The Start picture is now 88dp tall (the I5 rule "no taller than the main choices" gives way to the research's big-target rule); its colour rule from I6 is unchanged. **Who is learning** (`/literacy/who`): a full screen, two big pictures, spoken question, one tap goes in, one helper line. **Start screen** (`/literacy`): three big pictures ("Carry on" first when coming back) and More; one spoken prompt per page; app bar Home/Back, "hear it again", Help, helper menu (grown-up number check on the child path); letters step with big arrows. The "hear it again" speaker turns into Stop while speech plays, and the floating narration controls are hidden on the two picture screens (they covered the pictures). A line spoken while another was still playing was dropped on the web (flutter_tts ignores speak() until the browser reports the cancel); `AudioService` now waits for that report. Every old activity is still on one of the two picture pages. No feature switch: it replaces existing screens with nothing new to turn off, cost or data. |

### 1.29 Changes in v1.26 (2026-12-09)

Put it to use and What I've learned, steps NS-9 and NS-10 of [`LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md`](../../../LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md) §14, behind `learning.put_it_to_use` and `learning.learned_items` (both on since 2026-12-10, migration `20261213380000`, after the owner approved the words and the privacy sentence). The owner chose this layout ("A plus B, no C") and the sections on 2026-12-09; the words and turning the switches on still need the owner's yes.

| # | Finding | Resolution |
|---|---|---|
| **J13** | **People who already finished a course, certificate or degree can't get to the "what now" tools** (walk of 2026-12-09). Next steps sat about eleven phone screens down Library; searching Library for "resume", "school" or "apprenticeship" found nothing; Help's search for "resume" opened audio playback; checklists showed only on a goal page; nothing covered licences after the exam, starting a business or hobbies. | [`../library.md`](../library.md) §5.4: one page, **Put it to use** / **Use what you learned**, reached from a Library row under Résumé, a small Learn link ([`../learn.md`](../learn.md) §5.1A), a Library search result and a Help topic. Six sections with official links, each with a line for when the link doesn't open, and a copyable prompt for any AI. No fourth destination. |
| **J14** | **The app can't know what someone learned elsewhere**, so it can't point them anywhere useful or fill in their résumé. | **What I've learned**: a private list (account when signed in, browser for guests, never for children), self-reported and never readiness evidence, which orders the sections and feeds the AI prompt and the résumé. One line on Progress ([`../progress.md`](../progress.md)). |

### 1.30 Changes in v1.27 (2026-12-10)

The last wordy part of the pictures path's first screen, found after M2 shipped.

| # | Finding | Resolution |
|---|---|---|
| **M3** | **On a fresh visit, Learn greeted people on the pictures path with a wall of words:** a dark blue banner, "Tap to Turn On Voice Guidance", a sentence about unlocking sound in the web browser, and a "Listen ➔" button. It is needed, because browsers block sound until the first tap, but people who can't read skip all of it, the sentence names a problem, and it came back every time Learn was rebuilt, even when sound already worked. | [`../learn.md`](../learn.md) §5.1E. On active Learn, one pill in the reading card's colours: a round 64dp speaker picture and "Tap to hear", the whole pill one target. A tap turns sound on and says "Sound is on. To listen, tap a speaker."; then it stays away for the visit. On the zero state there is no pill: the reading card's own 64dp speaker pulses instead, because a pill pushed the card's label below a 375×667 phone's bottom bar. Both pulse three times (not with reduced motion) and show only in a browser page that has had no tap yet (`navigator.userActivation`). No feature switch: it replaces the old banner. |

### 1.31 Changes in v1.28 (2026-12-10)

A blank Learn screen found while testing M3.

| # | Finding | Resolution |
|---|---|---|
| **M4** | **Browser Back straight after opening the pictures path left Learn blank**: only the bottom navigation and the floating speech controls, until a reload. Learn opens the path with `go`, which replaces the app shell; the old shell stayed mounted while the new screen slid in, and a Back in that moment (about 300 ms) mounted a second shell whose navigator had the same GlobalKey, so Flutter dropped Learn's page. It happened in about half of quick Back presses in the browser smoke tests, on builds before and after M3, and the same could happen after any `go` from a screen above the shell (a lesson opening `/study-set`, Settings, Log in and others). | [`../navigation.md`](../navigation.md), "Moving between screens": the shell and every screen opened with `go` appear at once, with no slide; screens opened with `push` keep their slide. A test finds every `go` target in `lib/` and checks it, a widget test presses Back at 0–250 ms, and the browser smoke test presses Back at once three times. |

### 1.32 Changes in v1.29 (2026-12-10)

Saved plans and the ways into Help me figure it out (figure-it-out plan FIO-3), behind `learning.goal_finder`, seeded OFF; turned on 2026-12-11 (`20261213510000`).

| # | Finding | Resolution |
|---|---|---|
| **F3** | **A plan from Help me figure it out was lost as soon as the learner left the screen**, and the interview could only be reached from Learn's zero state, so a learner with goals, or one looking at a goal or a job, had no way back to it (plan §1 point 8, §14). | [`../learn.md`](../learn.md) §5.1A and §C, [`../library.md`](../library.md) §5.4. **Save this plan** keeps it in **Your plans** on this device only, with ticks for done steps; a row in Library's Your Learning and in Learn's goal switcher (not a button on Learn, which keeps one primary action), a **Help me choose** card at the top of Discover, two text buttons on a goal page, one on a job page and one on a field-of-study sheet, each opening part-way, and a Help topic. The pictures path gets its own picture-only way in with FIO-5, never this text interview. New words need the owner's yes before the switch goes on. |

### 1.33 Changes in v1.30 (2026-12-10)

The next rules from the pictures-path research, inside the path itself: rule 35, left for later when M2 shipped, and rules 17–19, 33 and 36.

| # | Finding | Resolution |
|---|---|---|
| **M5** | **Nothing showed a first-time learner how the pictures path works.** In the research, a short "watch how" demonstration before first use made the biggest difference of anything (18 of 18 finished a task with it, 1 of 17 without), and the benefit faded within hours, so it must be easy to watch again ([`../accessibility/non-reader-research.md`](../accessibility/non-reader-research.md), "A short 'watch how' demo changed first use the most", rule 35). The study used a 5-minute live-action video; whether a short animation works is open question 8. | [`../learn.md`](../learn.md) §5.1A, **Watch how**: a 40-second animation in the app itself (no video, hosting or paid tools), a hand tapping the real card, who pictures, hand-over (M6) and start page drawn small, with the screens' own spoken lines, then "Now it's your turn." with My turn and Watch again. Offered from `/literacy/who` and the start screen's helper menu (a child on the child path, behind the grown-up check); never on Learn home, never played by itself, waits for a tap after a reload, always skippable, sound can be turned off. Its length and form still need trying with real family members (open question 8). No feature switch: it adds a button to existing screens, with no cost or data. |
| **M6** | **The pictures path answered taps the way a reading app does.** Nothing lit up while it spoke, so people had to take in voice and picture at once (the research's main problem with voice), and children ignore audio without a visual cue. Taps made no sound; a wrong answer only repeated the question, and a grown-up got "Yes! … Great job!" and confetti. Nothing re-prompted a learner who stopped. A helper who picked "grown-ups" went straight on with the learner's first tap, and the first activity was a letter quiz, the kind of test that the research says triggers school-style anxiety. The letter game and tracing also spoke as they opened even with "Speak each screen by itself" off, and the letter game's picture speakers were 28dp. | [`../learn.md`](../learn.md) §5.1F (rules 17–19, 33, 36). Whatever is spoken lights up; letters, instruction lines and helper lines speak when touched (48dp). Three wordless Web Audio tones (tap, right, try again), made on the spot. Three steps of help for wrong answers in the letter and sign games (try again; goal and hint; the right one lit until chosen), plain words and no confetti for grown-ups. Re-prompts after 7 seconds of quiet for children in an activity (up to three), 20 seconds and once otherwise. A hand-over page ("Now it's your turn", one big hand) after "who is learning", and a first try per track (tap the apple; "Nothing here can break, and you can always go back") before the first picture opens. The signs game no longer reshuffles its choices on every tap, and the name form's title no longer overflows a phone. No feature switch: nothing new to turn off, cost or data. |

### 1.34 Changes in v1.31 (2026-12-10)

Best free ways to learn a goal (figure-it-out plan FIO-9, §6), behind `content.free_first_ranking`, seeded OFF; the owner approved the words and turned it on on 2026-12-10 (`20261213480000`).

| # | Finding | Resolution |
|---|---|---|
| **F4** | **A goal page always led with our own Start Learning button**, and the free outside courses sat lower down in "Other ways to study this", even where one is better for the learner: Modern States' CLEP courses are free and pay the $97 exam fee (plan §6, §6.4). | [`../library.md`](../library.md) §5.4. One ranked list, **Best free ways to learn this**, first on the goal page and behind **Start here** on the plan card. Our lessons are an entry scored on the same measures (exam fee paid, coverage, who made and checked it, practice, captions), and lead only when they score better; paid resources are never listed; each entry says why. A test reads the ranking code, card and provider for placement words, and the catalog checker rejects any ranking field. New words need the owner's yes before the switch goes on. |

### 1.35 Changes in v1.32 (2026-12-10)

Help me dig into this, the hand-off cards and the four ways back (figure-it-out plan FIO-4, §4), behind `learning.goal_finder`, seeded OFF; turned on 2026-12-11 (`20261213510000`).

| # | Finding | Resolution |
|---|---|---|
| **F5** | **"Not sure" only ever skipped the question or ended on the best options**, so a learner who didn't know what suits them had nowhere to go next, and the good free official tools (the Interest Profiler, My Next Move, CareerOneStop's finders) were never offered, or were offered with no way to bring the answer back (plan §4). | [`../learn.md`](../learn.md) §5.1A. Where a question has something to dig into, **Not sure** first asks: **Show me the best few options**, **Help me dig into this** (about 10 minutes) or **Keep going without it** (left out when it would only end the run). The deep dive lists what the learner may be unsure about at that question, then a page here, one of our own checks (from FIO-11), or a **hand-off card**: what it is and who runs it, up to three steps, what to bring back, its freshness label and **Go there** (a new tab). Our tab waits on **I'm back: what did you find?** with one way back by tapping or picking (the six interest areas, a job or goal from our lists, our tiles for a child, or **Carry on**), plus **I didn't finish** and **It didn't help**. The trip is remembered on the device (also for guests) and Learn and the saved plan ask "What did you find?" on one visit. A child's run offers only the helper's card. The cards live in the question map, are checked in CI and join the weekly link check. New words need the owner's yes before the switch goes on. |

### 1.36 Changes in v1.33 (2026-12-10)

Help me figure it out for people learning to read (figure-it-out plan FIO-5, §3.2 and §13.2), behind `learning.goal_finder`, seeded OFF; turned on 2026-12-11 (`20261213510000`).

| # | Finding | Resolution |
|---|---|---|
| **F6** | **The interview's way into the pictures path was an emoji card like the others, the interview had no way to hear it, and the pictures path had no way to ask what a grown-up wants to learn for**, so a goal such as driving never showed next to the basics it needs (plan §13.2; non-reader research rules 2, 10, 15, 17, 25, 31). | [`../learn.md`](../learn.md) §5.1A and §5.1G. The book card is the reading card's open book in the path's colours, same size and place. A speaker left of Help reads the screen only when tapped. Inside the path, grown-ups get **My goal** on the More page: picture-only pages, three a page, spoken, then "the basics first, then your goal" (book and goal numbered 1 and 2, the first filled; goals that work without reading first). The goal stays on the device and the start screen shows both steps. The child path never gets the question. New words wait for the owner's yes (plan §15.4). |

### 1.37 Changes in v1.34 (2026-12-10)

Job pages in plain words (figure-it-out plan FIO-7, §15), behind `learning.goal_finder` (on since 2026-12-11).

| # | Finding | Resolution |
|---|---|---|
| **F7** | **The job pages led with federal codes and labels** ("15-1252", "DETAILED OCCUPATION", "Job Zone 4: Considerable Preparation Needed", "CIP 11.0701", "Careers & SOC", "Zone 4 (B.S./B.A.)"), which mean nothing to most learners, while the interview already says how long a job takes to get into in plain words (plan §3.4 B). A job with no Job Zone showed "Standard Preparation Level", which says nothing, and the explorer's "Zone 1–2" filter listed jobs with no Job Zone. | [`../library.md`](../library.md) §5.4, **Job pages in plain words**. The occupation page and the explorer say how much preparation a job needs, how long it usually takes to get into (the plan card's approved line) and what people in it usually have; the codes stay in a small details line for anyone who needs them. Unknown is said plainly and never filtered as quick. Pay waits for GJ-4. The owner approved the new words on 2026-12-11 (plan §15.6). Also, with the switch on or off: the page's level label no longer runs past the edge on a phone. |

### 1.38 Changes in v1.35 (2026-12-11)

Ask an AI chat about this (figure-it-out plan FIO-12, §9), behind `learning.ai_chat_handoff`, seeded OFF; turned on 2026-12-11 (`20261213550000`, owner's yes to the words in figure-it-out plan §15.7).

| # | Finding | Resolution |
|---|---|---|
| **F8** | **Rare things had nowhere to go**: when nothing in the directory or catalog fits, the plan could only say "We don't have lessons for this yet", though an AI chat can name the certificate, free courses and steps for almost anything. But AI-written facts about licences and rules are often wrong (22 of 24 regulated FAQ answers in our own check), and LearningApp must not call an AI or store photos or chats on its server (plan §9, §16). | [`../learn.md`](../learn.md) §5.1A. Every adult plan card has **Ask an AI chat about this**: a fixed prompt the learner copies into ChatGPT, Gemini or Claude, asking for six fixed headings, and an optional paste box that reads only those headings into a card marked **not checked by LearningApp**, with **Confirm with the official issuer** on licences. Links are shown by website and opened only when tapped. From the card: study a free way alongside (the companion), make a lesson (Create), or suggest it through the existing moderated nominations. Adults only ("I'm 18 or older"), never on a child's run or profile. The paste stays on the device. New words wait for the owner's yes (plan §15.7). |

### 1.39 Changes in v1.36 (2026-12-11)

Ask us to add this (figure-it-out plan FIO-6, §5.3 and §5.4), behind the new `content.goal_finder_requests`, seeded OFF; turned on 2026-12-11 (`20261213560000`, owner's yes to the words in figure-it-out plan §15.8).

| # | Finding | Resolution |
|---|---|---|
| **F9** | **When nothing good and free existed, the plan card could only point to Library and Make your own**, job pages said "No lessons here yet." with nowhere to go, and nothing told the owner what people wanted, so the next person with the same answers hit the same dead end (plan §5.2–§5.4). | [`../learn.md`](../learn.md) §5.1A. **Ask us to add this** on the plan card's no-lessons ending, a job page with nothing to study, a goal page with no lessons and a field sheet. It keeps only the words and the path, says so before sending, and is rate-limited on the server. The owner's review list (`/admin/goal-requests`) counts repeats and copies them as internal demand for the ingestion plan's research files. What gets made is linked back and shows as "Added since someone asked" wherever the need came from; signed-in learners see Things you asked for and hear once when it is added. Off: nothing about it shows anywhere (no greyed-out button, since `learning.goal_finder` is already on). |

### 1.40 Changes in v1.37 (2026-12-11)

Topic directory, wave 2: life tests and school (figure-it-out plan FIO-10, §7), behind `learning.goal_finder` (on).

| # | Finding | Resolution |
|---|---|---|
| **F10** | **Things people actually ask about were missing from the interview's search**: a driver's permit test, CPR, the citizenship test, the GED, a CLEP or AP exam or a school subject found nothing unless we had a goal for it, and when we didn't, nothing said where the official test lives or where to learn it free (plan §7). | [`../learn.md`](../learn.md) §5.1A. A reviewed topic directory in `data/directory/` (one file per area, sources with their reuse terms in `sources.json`), checked in CI by `tool/verify_topic_directory.py`: every link is https and under its source's reviewed prefixes, every entry has a check date, every state's permit test is listed once. The interview's searches find its topics; a topic makes the plan (ours first, then its free ways) and has its own page with the official credential and **Ask us to add this** when nothing of ours exists. Topics with nothing to learn from yet show on the owner's review list with how often they were asked for. Publishers whose terms forbid linking (ETS for TOEFL, PSI for HiSET) are listed by name only. The owner approved the new words on 2026-12-11 (plan §15.9). |

### 1.41 Changes in v1.38 (2026-12-11)

Topic directory, wave 3: skills, hobbies and sports (figure-it-out plan FIO-10, §7), behind `learning.goal_finder` (on).

| # | Finding | Resolution |
|---|---|---|
| **F11** | **Everyday things people want to learn were still missing from the search**: budgeting, a smartphone, Excel, a language, guitar, gardening, pickleball or coaching kids found nothing unless we had a goal for it. And a topic pointing at a goal of ours that is not in the catalog yet would have shown "In LearningApp" with nothing behind it (plan §7). | [`../learn.md`](../learn.md) §5.1A. `data/directory/skills.json`, `hobbies.json` and `sports.json` (154 topics; 100 new publishers in `sources.json`, every one linked only, each with the page where its terms were read) and a **Language** kind. A topic's goal counts as ours only once it is really in the catalog; until then the page offers the free ways and **Ask us to add this**. Publishers whose terms forbid linking (USTA) or name deep links (Apple) are not linked; trade associations and companies are left out (plan §11). The owner approved the new words on 2026-12-11 (plan §15.11). |

### 1.42 Changes in v1.39 (2026-12-11)

Who wrote a lesson made with AI (content builder plan P1c, `docs/product/CLAUDE_CONTENT_BUILDER_PLAN.md` §8). No new switch: it records what free AI (`ai.managed`) already returns.

| # | Finding | Resolution |
|---|---|---|
| **F12** | **A saved AI lesson did not say which AI wrote it, or when**, and every one said "made with your own AI chat", even when LearningApp's free AI wrote it. A learner could not tell Claude from Gemini, or an AI draft from a checked lesson. | [`../study-screen.md`](../study-screen.md) §5.6, "Who wrote it". One quiet line under the lesson's top bar on lessons tagged `ai-generated`: "Written by AI (Claude Haiku 5.5) on 11 Dec 2026. Not checked by a person." The provider, exact model, prompt version and date come from the server's receipt for each free-AI reply (`public.lesson_ai_provenance`, owner-only); a learner's own key is named as such. Lessons saved before this say "Made with AI (details not recorded)"; anyone but the owner sees "Made with AI. Not checked by a person." The draft description now reads "Private draft written with AI. Not checked by a person." |
