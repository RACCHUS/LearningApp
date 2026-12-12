# Choosing what to learn, and putting it to use

**Status:** Plan, 2026-12-06. On 2026-12-06 the owner asked for this to go into our plans and delegated the calls ("decide, don't offer menus"). The [decisions](#decisions) below are Claude's under that delegation, and the owner can change any of them. GJ-4 (pay and openings) is built behind `content.pay_and_demand`; the owner approved its words and the turn-on on 2026-12-12 ([Part 4A](#part-4a-gj-4-as-built-2026-12-11)); nothing else is built yet.
**Why:** The app is strong in the middle: practice from memory, spaced review and an honest knowledge check. The start and the finish are thin. People rarely want "a certification" for its own sake. They want more money, a better job, to help their kids, a hobby, to perform or compete, or to pass a life test such as a driving or citizenship test. The app should help them **choose** with that reason in mind, and **use** what they learned once they reach the goal.

---

## Part 1. Where we are

### Choosing
- On Learn, **Help me figure it out** (`lib/screens/learn/figure_it_out_screen.dart`, rules in `docs/ui/learn.md` §5.1A) asks one question: "What would help you most?" The answers are an exam, a certification for work, a job or career, a course, learning to read and write, or something else. Each answer opens Library filtered by **type of goal** (`/library?type=…`).
- It never asks **why** someone wants to learn: money, fun, family, friends, a hobby, their current job or school.
- It doesn't ask about **circumstances**: hours a week, a deadline, a limit on exam fees, reading comfort.
- **Built but buried:** Library has a career explorer (BLS SOC / O*NET 31.0 occupations and job zones) and course-to-career links. Each goal page has **Career & Labor Market Pathways** and a reviewed official issuer or regulator link. **No wage or job-demand numbers exist in the app.**

### After learning
- A goal has no reason, no target date and no "done" state (`lib/models/learning_context.dart`).
- Progress shows retention, completion, activity and motivation (`docs/ui/progress.md`). Nothing says "you're ready — here's the next step".
- Nothing helps with what the goal was for: booking the exam, showing the credential, renewing a licence, finding a job, playing the show.
- Hobby, sport, performance and life-skills goals have almost no catalog content. "Something else" opens the whole Library.

## Part 2. Choosing: start from the reason

> **Replaced on 2026-12-09** by [LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09.md](../../LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09.md). That plan is a fixed-question interview that first finds where the learner is in deciding, then asks about their starting level, and is always reachable. "What's it for?" survives as one of its questions. The text below is kept for history.

Inside **Help me figure it out**, the "I don't know what I want yet" branch asks **"What's it for?"** first, with big picture cards that also work on the reading path (pictures plus spoken labels):

| Card | Follow-up (at most two) | What the shortlist leans on |
|---|---|---|
| 💰 Earn more or get a job | hours a week; a cost limit | careers, certifications and licences, with pay and demand ([Part 4](#part-4-honest-numbers)) |
| 💼 Do better at my current job | what kind of work (search or job family) | software courses, certifications in that field |
| 🎓 School or college credit | a deadline? | CLEP and standardized exams, courses |
| 👨‍👩‍👧 Help my family | helping a child, an adult, or caring for someone | courses, the reading path, Manager mode |
| 🤝 Learn with friends | — | anything; leads to inviting someone (Manager mode doc §2.3) |
| 🎨 A hobby, or just for fun | what interests you | courses; no exam framing |
| 🎭 Perform or compete | music, sport, stage, other | theory, rules and knowledge courses; honest about what the app can't teach |
| 🧭 Life tests and life skills | which one (driving, citizenship, money basics…) | matching exams and courses |
| Something else | — | browse everything (as today) |

- **Shortlist, not a ruling.** The result is about three goals, each on an honest card: what you'll be able to do, roughly how long it takes, the official cost if any, what it leads to, and a "checked" line for any facts on the card ([CONTENT_FRESHNESS_FOR_LEARNERS.md](CONTENT_FRESHNESS_FOR_LEARNERS.md)). The learner picks, as today. Back always works, and **Skip and browse** stays.
- **No dead ends.** When a reason has nothing good behind it, say so plainly and offer **Create your own** or adding an outside resource (the companion). Never show a weak match as if it were a good one.
- **Nothing is written before the learner picks**, as today.

## Part 3. The reason shapes the experience

- **Remember the reason and an optional date** on the goal. These are private and belong to the learner, and they can edit or clear them. Show them back gently on the goal page and in the context switcher ("For the warehouse lead job — test on 3 Mar"), not as a new prompt on Learn.
- **Money / job:** pay and demand numbers are shown on goal and career cards (Part 4).
- **Hobby / fun:** readiness and exam framing are played down, and streaks stay off unless the learner turns them on.
- **Family / friends:** the path leads into Manager mode and inviting someone, following the decided order (adults and teenagers first).
- **School:** CLEP and credit exams come first, with the official credit-policy link.

## Part 4. Honest numbers

Pay and demand numbers come from public sources we can reuse: BLS wage data, which is public domain, and O*NET, credited as its licence requires. Each figure shows:
- what it is (national median, US, a named year)
- its source and "as of" release, plus a check-by date tied to the next yearly release (the freshness plan's "yearly data" class)
- the sentence "What employers list and what the job usually pays. Not a promise of a job or a wage."

This is public information, not personal financial advice. The wording must never say what a learner *will* earn.

## Part 4A. GJ-4 as built (2026-12-11)

**Switch:** `content.pay_and_demand`, seeded OFF (migration `20261213630000_pay_and_demand.sql`), turned on by `20261213640000_activate_pay_and_demand.sql` after the owner's yes on 2026-12-12 ("Approve and turn on"; "Approve both"). Production holds the data (import run 48971540029, 2026-12-12).

**Data.**
- **Pay:** the national median annual wage per detailed SOC 2018 occupation from the BLS Occupational Employment and Wage Statistics (OEWS), **May 2025** estimates, published 15 May 2026. BLS work is a federal work in the public domain; every figure cites BLS. The file `data/pay/bls_oews_national_may_2025.json` is fetched from the BLS public data API (series `OEUN0000000000000<soc>13`) for the 867 SOC 2018 detailed codes (Census copy of the SOC list, pinned by SHA-256), reviewed in the PR and pinned by SHA-256 in `tool/catalog_bls_pay.py`. CI runs `tool/catalog_bls_pay.py --check` offline. No OOH text or photographs are used.
- **Jobs BLS reports only in a group** (for example home health and personal care aides, 31-1120): the job shows the group's figure and says so. Jobs with no figure at all show "BLS publishes no national pay figure for this job." The May 2025 file (fetched 12 Dec 2026): 813 jobs with their own median, 30 shown by their group (14 groups), 24 with no annual figure (the military, legislators, some entertainment jobs and fishers, which BLS reports hourly or not at all).
- **Check-by:** the day BLS publishes the next yearly release, **8 April 2027** (May 2026 estimates), the freshness plan's yearly data class. Each import is recorded as an automatic content check (`labor_data_release`), so the release shows a freshness label, comes up on the review list when due and can be reported out of date.
- **Openings (demand):** the BLS Employment Projections 2025–35 (published 27 Aug 2026), already imported privately in October 2026 (`tool/catalog_official_demand.py`). **Decision:** one occupation's projected openings a year may be shown next to that occupation, as a projection with its source and period. The observations table stays private; nothing lists, sorts or ranks jobs, fields, certifications or licences by it, and IPEDS awards stay private. The five BLS combined reporting codes are not shown for their component jobs (no allocation). Check-by 1 Sep 2027 (BLS publishes projections each late summer; the date is not announced yet).

**Where it shows** (only while the switch is on, never on a child's profile):
- the job page (`/taxonomy/occupation/<code>`): a **Pay and job openings** card after "How much preparation it needs", with each figure's description, source, "as of", freshness label and the fixed sentence;
- one-line figures on job cards: the Library job list, the goal page's **Career & Labor Market Pathways** list, and the plan card's "What you're aiming for" for a job (Help me figure it out; never on the child path).

**Never under 18.** The server read `get_pay_and_demand` leaves pay out (and says `pay_hidden`) for a signed-in learner whose stated age is under 18 (Manager mode teen accounts and too-young statements, `private.manager_age_band`), so no pay figure reaches the device; openings stay. A child's profile shows neither. A learner with no stated age is treated as an adult, as the app cannot know.

**Never sorted by pay.** The read returns jobs in code order and no list is ordered by pay or openings (FIO plan §3, recommendation ethics).

**Cost:** zero. One read per screen (job lists batch up to 50 jobs per call); the read returns at once without touching any table while the switch is off.

### GJ-4 words: approved by the owner 2026-12-12

Approved as written below: "Approve and turn on" (GJ-4 session) and "Approve both" (figure-it-out session, after seeing this table and the plan), both 2026-12-12.

Every new learner-facing text, in `lib/models/pathways/pay_and_demand.dart` (`PayTexts`):

| Where | Text |
|---|---|
| Card heading | Pay and job openings |
| Pay label | Typical pay |
| Pay value | $135,980 a year |
| What the pay is | National median wage, United States, May 2025. |
| Pay source | Source: U.S. Bureau of Labor Statistics, Occupational Employment and Wage Statistics. As of May 2025, published 15 May 2026. |
| A job in a group | BLS reports this job together with similar jobs (group 31-1120). The figure is for the group. |
| No pay figure | BLS publishes no national pay figure for this job. |
| Openings label | Job openings |
| Openings value | About 10,500 a year / Fewer than 50 a year |
| What the openings are | Projected average openings a year, United States, 2025–35. |
| Openings source | Source: U.S. Bureau of Labor Statistics, Employment Projections 2025–35. Published 27 Aug 2026. |
| The fixed sentence (under every card and every set of job-card lines) | What employers list and what the job usually pays. Not a promise of a job or a wage. |
| Job card, pay line | Typical pay: $135,980 a year (US median, May 2025, BLS) |
| Job card, openings line | Job openings: about 10,500 a year (US projection, 2025–35, BLS) |
| Freshness label | the existing FR-3 wording; the review list names the item "BLS pay and openings" |

### Production import (done 2026-12-12, run 48971540029; the yearly refresh repeats it with the owner's yes)

After the PR is merged and the guarded deploy has applied `20261213630000`:

1. Run the **BLS pay import (owner-approved)** workflow from `main` with `confirm_project_ref = xzvkdwebtbxlrxagtzlv` (`gh workflow run catalog-bls-pay-import.yml --ref main -f confirm_project_ref=xzvkdwebtbxlrxagtzlv`), and approve its `supabase-production-deployment` run. It runs `python tool/catalog_bls_pay.py --check`, then `python tool/catalog_bls_pay.py --import --confirm-project xzvkdwebtbxlrxagtzlv`: the wage release goes in, and the projections release already stored is published for the read.
2. Check with the publishable key, switch still OFF: `get_pay_and_demand(['15-1252'])` returns no items (the zero-cost OFF path).
3. Turning the switch on is a separate migration after the owner's yes to the words above, and after a web release that carries the screens (done: `20261213640000`).

## Part 5. After learning: a finish line for every goal

A **"You're ready — what's next?"** screen appears when the existing readiness reaches its bar, or when the learner says they're done. Its content depends on the goal type (`TargetType`):

| Goal type | What's next |
|---|---|
| Exam (standardized, licensure) | Book it (official link, already stored) → exam-day checklist → "How did it go?" (passed / not yet / skip) → light review keeps it fresh. "Not yet" leads back to the topics to strengthen |
| Certification, professional licence | How to show it (a résumé line, a profile entry); renewal and continuing-education dates where the source gives them, each dated and checked |
| Career | A job-ready kit: what the job involves (O*NET tasks); résumé lines drawn from what was mastered; interview practice from the same concepts; links to free official job and apprenticeship sites |
| Course (software, open textbook) | "Use it this week", a small real project. For Excel, the workbook check gives something real to show |
| Hobby, performance, sport (when the catalog has them) | A practice log and a "show day" plan. The app teaches rules, theory and plays, not physical skill, and says so |
| Every goal | **Teach someone** (Manager mode, Q&A), which also helps memory. **What's next?** loops back to Part 2 |

- **Self-reports stay self-reports.** "I passed" is private and is never readiness evidence (the same rule as "Studied").
- **Analytics:** if outcomes are ever counted, each event uses one of the analytics notice's existing kinds of information. The notice and its version stay unchanged (`AGENTS.md`, Analytics Notice).

### Decisions

| # | Decision |
|---|---|
| 1 | "What's it for?" lives inside Help me figure it out. It is not a new screen on Learn, which keeps the zero state as it is |
| 2 | At most two follow-up questions per reason; always skippable |
| 3 | The result is a shortlist of about three goals, never one automatic pick |
| 4 | The reason and date are optional, private and editable; never used to nag |
| 5 | Every number or fact shown carries a source, "as of" and checked label (freshness plan) |
| 6 | Pay figures are hidden where the app knows the learner is under 18 (Manager mode teen accounts) |
| 7 | All reasons are shown as equals: same size, and "earn more" doesn't lead the list on looks |
| 8 | Zero cost: only data we already host or free public sources |

## Part 6. Build steps

| Step | What | Size | Status |
|---|---|---|---|
| **GJ-1** | Replaced by the Help me figure it out plan (FIO-0 to FIO-8), [LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09.md](../../LEARNINGAPP_FIGURE_IT_OUT_PLAN_V1_0_2026-12-09.md) | — | Replaced 2026-12-09 |
| **GJ-2** | Reason and optional date on the goal (learning context), shown on the goal page and in the switcher | S–M | Not started |
| **GJ-3** | Exam finish line: book, checklist, "how did it go?", keep fresh. Mostly joins readiness and the stored official links | M | Not started |
| **GJ-4** | Pay and demand data: import the yearly release with dates and checks, and show it on career and goal cards | M | **Built 2026-12-11**, words approved and turned on 2026-12-12 ([Part 4A](#part-4a-gj-4-as-built-2026-12-11)) |
| **GJ-5** | Certification and licence finish line: how to show it, renewal dates | S–M | Not started |
| **GJ-6** | Career job-ready kit. Worked out in detail, with schools and programs, aid, the résumé builder, job-search guidance and readiness checklists, in [LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md](../../LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md) | L | Planned (2026-12-07) |
| **GJ-7** | Hobby, performance and life-skills content, plus their finish lines | L (curriculum) | Not started |

**Feature controls (FLAG-010):** `learning.goal_reasons` (GJ-1, GJ-2), `learning.finish_lines` (GJ-3, GJ-5, GJ-6) and `content.pay_and_demand` (GJ-4) each get a key. Each defaults OFF until walked as a guest and signed in. With a switch off, today's screens stay as they are.

## Part 7. Risks

| Risk | Answer |
|---|---|
| Steering people toward money | Every reason is equal in look and order; fun and family get their own finish lines |
| Overpromising jobs or pay | Fixed honest wording, a named source and "as of" on every figure, and no "you will earn" |
| Too many questions | At most two follow-ups, every step skippable, Back always works |
| Reasons with no content behind them | Said plainly, with Create your own and outside resources offered (no empty screens, C2) |
| Remembered reasons feel like surveillance | Private, optional, editable, never sent to analytics as free text |

