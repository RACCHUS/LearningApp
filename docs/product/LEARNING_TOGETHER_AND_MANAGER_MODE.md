# Learning together: engagement findings and Manager mode

**Status:** Brainstorm, 2026-12-06. The owner answered twelve questions the same day ([Part 4](#part-4-owner-decisions-2026-12-06)). Phase 2 is built and on in production since 2026-12-07: plan `LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md`, server #555, app #556, switch-on migration `20261213100000`. Phases 4 (replies, report and block), 6 (help when stuck) and 8 (study partners) are built and on since 2026-12-07 (migration `20261213190000`); Phase 5 (children's profiles) is built and off behind a legal-review latch; Phases 3 and 7 are being built.
**Why:** LearningApp was made to help the owner's family and friends learn, not only the owner. This document records what the research says about keeping learners going without intimidating them, where the app stands, and ideas for learning with other people: a **Manager mode** for parents, teachers, family, friends and organisations, inviting a friend or mentor, and, last and most carefully, connecting adults who don't know each other.

Evidence labels used below: **strong** (repeated meta-analyses), **moderate** (meta-analyses with mixed results, or one large well-run study), **weak** (single studies, failed replications, or practitioner experience). Citations are for orientation, not legal or clinical advice.

---

## Part 1. Findings: engagement and intimidation

### 1.1 What the app already does well

The locked design (`UI_ARCHITECTURE_LOCKED.md` §1, §8, §9) follows the best-supported research:

| Practice | Evidence | In the app |
|---|---|---|
| Retrieval practice and spaced review | **Strong** (Dunlosky et al. 2013; Roediger & Karpicke 2006; Cepeda et al. 2006) | The centre of the app |
| No guilt mechanics; rewards are optional | **Moderate** (rewards felt as control can undermine motivation: Deci, Koestner & Ryan 1999; gamification has small, design-dependent effects: Sailer & Homner 2020) | Streaks and daily goals opt-in; no red counters, no "you'll lose your streak", no badges on the Progress tab |
| Learner choice over system choice | **Moderate** (learner-control effects are small, larger on motivation than on learning: Karich, Burns & Maki 2014) | The learner's latest choice outranks any recommendation; no scolding for skipping |
| Honest progress | Product judgement | "Complete" and "remembered" never merged; no "on track" verdicts |
| More help for beginners, less for experts | **Strong** (expertise reversal: Tetzlaff et al. 2025) | Worked examples that fade |

Switched on in production on 2026-12-06: XP and achievements, study reminders, reinforcement suggestions, the scratchpad.

### 1.2 Where a struggling learner still feels judged

1. **The results screen** (`lib/screens/study/session_results_screen.dart`). Under 50% the score ring turns red and the headline says "Room to Improve"; above that come "Keep Practicing!" and "Good Effort!". Feedback aimed at the person rather than the task often lowers performance: in one large review about a third of feedback interventions made things worse (Kluger & DeNisi 1996, **moderate**). Praise carries little information about what to do next (Hattie & Timperley 2007). The screen also breaks the locked rule on exclamation marks (§9.2).
2. **"Incorrect" in red** after a wrong answer (`lib/widgets/answer_feedback.dart`) and a **"Wrong"** self-grading button in review. A wrong guess followed by the right answer helps learning (Kornell, Hays & Bjork 2009, **moderate**), and confident mistakes are corrected best of all (hypercorrection: Butterfield & Metcalfe 2001, **moderate**). The words should say "this is part of learning".
3. **Nobody says hard practice is meant to feel hard.** People rate rereading and cramming as more effective than spaced, mixed practice, even when they learned more from the second (Kornell & Bjork 2008, **moderate**). Without being told, a learner reads effort as failure.
4. **The optional diagnostic tests people before they are taught.** Questions before a lesson help people remember that material (g ≈ .54, `docs/learning_science/05_LEARNER_ADAPTATION.md` §1.1), but a beginner can get most of it wrong and leave. No question screen offers "I don't know yet".

Phase 0 (2026-12-07) made items 1 to 4 in one PR:
- **The results screen** keeps one calm colour at any score. Its headline says "All correct" or "N to practice again". Below a miss it adds that getting some wrong is part of learning.
- **Answer feedback** says "Correct" or "Not quite", in the muted text colour for a miss, with no exclamation mark. The review button "Wrong" is now "Mixed up".
- **The diagnostic** says on its first question that hard questions are expected. Every question offers "I don't know yet", which scores zero for that question without a guess.

### 1.3 What is missing

| Gap | Evidence | Idea |
|---|---|---|
| **Help when stuck.** The main question screens have no hints | **Strong** for step-by-step tutoring (VanLehn 2011, d ≈ 0.76, close to human tutoring) | Step hints on practice items, from reviewed content first, AI later |
| **A gentle way back after a break.** A returning learner can face a large pile and "Review backlog needs attention." | Missing a day does not harm habit formation (Lally et al. 2010, **moderate**); people restart at fresh starts such as a new week (Dai, Milkman & Riis 2014, **moderate**); review backlogs as a reason to quit is practitioner experience from spaced-review apps (**weak**) | A capped "short catch-up" and a plain welcome back; spread the rest over the following days |
| **Other people.** Motivation research names three needs: choosing for yourself, seeing yourself improve, and connection to others (self-determination theory, Ryan & Deci 2000) | The app serves the first two; Community Q&A and educator profiles are switched off | **Part 2 of this document** |
| **Why this matters to me** | Writing briefly about how the material relates to your own life raised interest and grades, mostly for students who expected to do poorly (Hulleman & Harackiewicz 2009, **moderate**) | One optional line, "What's this for?", when setting a goal, shown back when struggling |
| **A when-and-where plan** | If-then plans ("after dinner, one review") raise follow-through (Gollwitzer & Sheeran 2006, d ≈ 0.65, **strong**) | One question in the reminder setup |

### 1.4 What not to chase

- **Growth-mindset slogans.** Very small average effects (Sisk et al. 2018); the largest national study found modest effects, mostly for lower-achieving students (Yeager et al. 2019). One well-placed line about struggle is enough.
- **Anxiety exercises** (writing about worries before a test, treating nerves as helpful): promising originals, mixed replications (**weak**). Low-stakes practice and hints do more.
- **Leaderboards.** They reward people already ahead and discourage whoever is at the bottom.

### 1.5 How other apps compare

| App | Approach | Trade-off |
|---|---|---|
| Duolingo | Streaks, leagues, notifications, penalties for mistakes | Strong at bringing people back; widely criticised for streak anxiety and favouring the daily habit over learning |
| Khan Academy | Mastery levels, hints, a video beside each problem, teacher and parent accounts | Strong help when stuck; classroom tools are a big part of its reach |
| Anki | Spaced review only, no motivation layer | Effective; backlogs drive people away |
| Brilliant | Problem first, short and interactive, explanations after mistakes | Low intimidation; less depth for exams |
| Google Classroom and similar | Assignments, due dates, grades | Manages work well; says little about what was learned |

LearningApp is closest to Khan Academy in spirit, with stricter honesty rules. The calm path means it must earn return visits through good support when people struggle, and through people.

---

## Part 2. Learning with other people

### 2.1 What the research says about learning with others

| Finding | Evidence | What it means here |
|---|---|---|
| Recording progress and **reporting it to someone** raises goal attainment; the effect is larger when progress is shared with others | Harkin et al. 2016 meta-analysis, d ≈ 0.40 overall (**strong**) | A person who sees your progress helps you keep going. The core case for Manager mode |
| **Teaching helps the teacher**: preparing to teach and explaining improve the explainer's own learning | Fiorella & Mayer 2013 (**moderate**); peer tutoring helps both tutor and tutee (Cohen, Kulik & Kulik 1982, **moderate**) | "Bring a student" is as valuable as "bring a mentor". A manager does not need to be the expert |
| **Parent involvement helps when it supports, and hurts when it controls**: help with process, encouragement and choice works; pressure, checking every answer and doing the work for the child do not | Pomerantz, Moorman & Litwack 2007; Patall, Cooper & Robinson 2008 (**moderate**) | Managers see summaries and give direction, not a live feed of every answer. The app should coach managers on how to encourage |
| **Being watched helps simple, well-learned tasks and hurts new, hard ones** | Social facilitation, Bond & Titus 1983 meta-analysis (**strong**) | No live view of someone answering. Show what happened after the session |
| **Goals set by someone else work about as well as self-set goals if the reason is explained** | Latham, Erez & Locke 1988 (**moderate**) | An assignment carries a short "why" |
| **Feedback during learning, used to adjust teaching**, has large effects | Formative assessment, Black & Wiliam 1998 (**moderate**; the size is debated) | Show managers what a person keeps missing, so they can help with that |
| **Mentoring** has real but modest effects; it depends heavily on the quality and length of the relationship | DuBois et al. 2011 (**moderate**) | Mentoring is worth supporting between people who already know each other; matching strangers is a much bigger undertaking |
| **Feeling you belong** helps people persist | Walton & Cohen 2011 (**moderate**) | Learning in a group of people you know is the cheapest way to provide it |

Not always: some people learn best alone, and for some, being watched is pressure. Everything in this part is **optional, and the learner can see who sees their progress**.

### 2.2 Manager mode

A **manager** organises someone else's learning. They need not know the subject: a parent managing a child's algebra, a friend keeping a group on track for CLEP, a supervisor running Excel training. The word is about organising, not expertise.

**Manager mode is for everyone** (owner, 2026-12-06). It is the place where people help each other learn, not a tool reserved for teachers or parents:

- Any registered account can start a group and manage, with no special role, approval or payment. (Guests can't: sharing needs an account the person can come back to.)
- Managing is **mutual by default among friends**: in a study group everyone can see everyone's progress, suggest a lesson and leave a note. A friend can be your manager in one course while you are theirs in another.
- The same person is often a learner and a manager at once, and the People section in Progress shows both sides.
- The one-way, parent-to-child shape is the special case, not the norm.
- **The one limit is age.** An adult can manage someone under 18 only if that teenager's parent manages them too and approves the adult (a tutor, a relative). Teenagers can form study groups with friends their own age if their parents approve. This follows the existing terms: no contact between adults who don't know a minor and that minor.

**Who it is for**

| Case | Manager | Learners | Notes |
|---|---|---|---|
| Family | Parent, grandparent, older sibling | Children, other adults in the family | The owner's own starting case |
| Friends | Everyone | Everyone | The main case: friends help each other, each a learner and a manager at once |
| Tutor or mentor | A tutor, mentor or caseworker | A few people | The literacy area already has a tutor setup for shared devices |
| Teacher | Teacher | A class | School use brings student-privacy law (FERPA, COPPA) |
| Organisation | Trainer, manager, volunteer coordinator | Staff, volunteers | Risk of workplace surveillance; stricter limits (2.6) |

**Organisations are planned from the start** (owner, 2026-12-06): groups, roles and limits are designed so a school or workplace fits without a rebuild, even though family and friends are built first. See 2.7.

**What a manager can do (ideas, in rough order of value)**

1. **See a summary per person**: last studied, lessons finished, reviews done, concepts that keep coming back as missed, readiness where the app already computes it. Same honesty rules as the learner's own Progress: no "mastery" percentages the app cannot back.
2. **Suggest or assign**: a course, a lesson, a review set or a practice exam, with a short note on why and an optional date. The learner sees it as "From Mum: Fractions, lesson 3 — for your test on Friday".
3. **See what someone is stuck on**: the concepts they keep missing come first; the manager can open the actual questions behind a concept to help with them. Never answers live. This is the formative-assessment case.
4. **Encourage**: a short note on an assignment, or a "well done", that the learner sees after their next session. Learners cannot reply at first; short replies come in a later phase, once moderation is ready, because replies are the start of messaging. Never a push notification from a manager to an adult learner unless that learner turns it on.
5. **Manage a group**: one assignment for everyone, a group view, co-managers (two parents; two teachers). A learner can have **several managers** (a parent and a tutor); every manager can see who else manages that learner, and so can the learner.
6. **For a child's profile** (see 2.4): choose what they can open, set study time, and do what the child cannot do alone, such as delete their data.

**What a manager cannot do**

- See answers live, read the scratchpad, or see anything the learner wrote that is not part of progress.
- See an adult learner's progress without that adult's agreement, or after the adult stops sharing.
- Change an adult learner's settings, reminders or analytics choice.
- Mark someone "eligible" for analytics, or give consent for an adult.
- Use the app's progress figures to grade, hire or discipline (stated in the terms for organisations; the app cannot enforce it, so it shows only what helps learning).

**What the learner sees**

- Exactly who can see their progress, what they see, and a button to stop sharing (adults) or a way to ask a parent (children).
- Assignments in Learn's next action. **Decided:** for an adult, an assignment is a suggestion beside their own choice, and the locked rule stands: the learner's most recent choice outranks any recommendation (§8). For a learner under 18 whose parent manages them, the parent's assignment leads. This needs a change-control entry in `UI_ARCHITECTURE_LOCKED.md` (§14) before it is built.
- A gentle line, never a red overdue counter, when an assignment's date passes.

**Learner-facing words (decided).** The manager's side is called **Manager mode**. The learner's side names the person instead: "Shared with Mum", "Mum's suggestions".

### 2.3 Inviting someone you know

Make "learn with someone" an obvious, optional step:

- **Bring a friend**: invite by link to learn the same course; both see each other's progress if both agree.
- **Bring a mentor**: someone who will look at your progress and help. They become your manager, at your invitation.
- **Bring a student**: someone you will help. You become their manager, at their invitation (or their parent's).
- Where to ask: after finishing a first lesson or setting a goal, once, and in Progress. **Not on Learn** (the locked rules keep Learn free of extra prompts). No rewards for inviting: the reason to invite is learning, and a paid incentive would conflict with the zero-cost, no-pressure model.

Invites go only to people the inviter already knows (by link or email they enter). The app does not suggest people.

### 2.4 Children and age

The current terms already say: under 18, **Private Study Mode** only, with a parent's, guardian's or school's consent; no public listing, no public posting, no contact from adult strangers (`docs/legal/TERMS_OF_SERVICE.md` §3; `docs/product/ECO_00B_TRUST_SAFETY_MODERATION_SPEC.md`).

**Decided order:** adults and teenagers on their own accounts come first, with a parent as manager for anyone under 18. Parent-created profiles for younger children come in a later phase, after a legal review. Until then nobody under 13 gets an account.

Ideas that fit those rules:

- **Child profiles created and managed by a parent** (later phase). The child may have no email. A parent account owns the profile; the child signs in on a family device (with a PIN, as the literacy caseworker setup already does on shared devices) or through a code the parent creates.
- **Under 13** needs verifiable parental consent under US law (COPPA) before collecting personal information. The parent-created profile is how that consent is given. This needs legal review before launch.
- **School use** brings FERPA and contracts with schools. Leave it until family and friends work.
- **No analytics for children.** ANA-007 already rules this out; Manager mode does not change it.
- **When a child turns 18**, the profile becomes theirs: the parent loses access unless the new adult shares again.

How old someone is will be **stated, not verified**, for adults: the app cannot check ages for free. Children's profiles exist only under a parent, so the parent's statement stands for them.

### 2.5 Connecting people who don't know each other (later, adults only)

The most powerful idea and the riskiest. Examples: study partners for the same CLEP exam; a retired accountant mentoring someone learning Excel; a learner asking a question of someone who passed the exam last year.

**Rules if it is ever built**

- Adults only, both sides. No child profile can be seen, found or contacted, ever.
- Opt-in to be findable, per course or goal. Off by default.
- Start without private messages: matched people see each other's first name and course, and can share progress or meet through the existing (switched-off) Community Q&A. Private messages, if ever, come last.
- Report and block from the first day, through the existing moderation queue (`moderation_reports`, `ECO_00B`).
- No location, school, workplace or photo unless the person adds it.
- Mentors who are strangers are a different product (vetting, safeguarding). Do not attempt it without a real plan for that.

This waits until Manager mode and invitations have worked for people who already know each other. **Decided:** wanted, and kept as the last phase.

### 2.6 Risks

| Risk | Example | Guard |
|---|---|---|
| **Control instead of support** | An adult partner or employer uses "manager" to watch someone | Adults must agree and can stop sharing at any time, without the manager's agreement; the learner always sees who sees what; summaries only |
| **Pressure on children** | A parent checks every answer and scolds | No live view, no answer-level feed by default; short coaching for managers on encouraging rather than checking (Pomerantz et al. 2007) |
| **Children's privacy** | Collecting a child's data without valid consent | Parent-created profiles; legal review before launch; no analytics, no public anything |
| **Strangers reaching children** | Through a group invite or a matching feature | Children only in groups their parent manages; no discovery features for children, ever |
| **Leaking someone's progress** | A bug lets a manager read people they don't manage | Server-side checks on every read, pgTAP tests for each bypass, as for analytics |
| **Relationship ends** | Divorce, a class ends, someone leaves a job | Sharing ends cleanly; the manager keeps nothing; assignments from them disappear |
| **Cost** | Messages, notifications, storage | Free-tier only: no email sending at first, no AI cost |
| **Breaking the calm design** | Manager tools flood Learn with prompts | Assignments appear only through Learn's single next action; manager tools live outside Learn |

### 2.7 Designing for organisations from the start

The owner wants schools, workplaces and volunteer groups planned now. Family and friends are still built first, but the shape below lets an organisation fit without a rebuild.

- **One model for every size.** A *group* has an owner, managers and learners. A family is a group; so is a study circle, a class or a team. An *organisation* is a group that holds other groups (a school holds classes; a company holds teams), with owners who can add managers.
- **One person, many groups.** Someone can be in their family, a CLEP study circle and their workplace at once, as a learner in one and a manager in another.
- **Sharing is per group and per course.** A workplace sees progress only on the courses it assigned (the Excel training), never the person's CLEP study or family group. The learner sees, per group, exactly what is shared.
- **Joining needs the person's yes.** An organisation invites; an adult accepts. Nobody is added silently, and an adult can leave a group at any time. (Whether an employer requires the training is between them and the employer, outside the app.)
- **Workplace limits.** Summaries and missed concepts only, for assigned courses only; the terms say the figures are not for grading, hiring or discipline.
- **Schools.** A school can consent for its students only under a contract and student-privacy law (FERPA; COPPA for under-13s). Needs legal review, so schools come after families even though the model supports them.
- **Ownership.** An organisation's owner can hand ownership to someone else. Deleting a group ends its sharing; it never deletes a learner's own progress.
- **Cost.** Groups of any size run on the free tier. If organisations ever pay for something, it is an optional extra behind its own switch, never a cost for families.

---

## Part 3. Phases

Each phase gets its own switch, off by default, under `lib/models/governance/site_feature_keys.dart` (AGENTS.md, FLAG-010).

| Phase | Scope | Before it starts |
|---|---|---|
| **0. Quick fixes** | The wording fixes in 1.2. **Done 2026-12-07** | — |
| **1. Decide** | Open questions answered (Part 4, done 2026-12-06); the owner's reading of the terms for teenagers with a parent as manager, and for organisations; a change-control entry in `UI_ARCHITECTURE_LOCKED.md` for parent assignments leading | — |
| **2. Sharing between adults and teens** | The group model from 2.7; invite by link; learner chooses to share; several managers, visible to each other; manager sees summaries and missed concepts, with questions on tap; assign with a note | Phase 1 |
| **3. Groups and organisations** | Group assignments; co-managers; study groups where everyone shares; organisations holding groups; per-course sharing; workplace limits. Plan: `LEARNINGAPP_MANAGER_MODE_PHASE_3_GROUPS_ORGS_PLAN_V1_0_2026-12-07.md`; built behind `people.group_tools` and `people.organisations`, migration `20261213210000`; both on since 2026-12-08 (`20261213220000`) | Phase 2 used by the family |
| **4. Replies** | Short learner replies to a manager's note, with report and block. **Built 2026-12-07, switch `people.note_replies` OFF** (plan `LEARNINGAPP_MANAGER_MODE_PHASE_4_REPLIES_PLAN_V1_0_2026-12-07.md`) | Moderation queue running (it is: ECO-00B, reused) |
| **5. Children's profiles** | Parent-created profiles for under-13s, family-device sign-in, parent controls | Legal review; Phase 2 |
| **6. Help when stuck** | Hints on practice items; a gentle catch-up after a break. Plan: `docs/history/LEARNINGAPP_HELP_WHEN_STUCK_PLAN_V1_0_2026-12-07.md`; built behind `learning.hints` and `learning.return_catch_up` (off) | Independent of 2–5; can start any time |
| **7. Schools** | Student-privacy contracts (FERPA, COPPA) on top of the organisation model. Plan: `LEARNINGAPP_MANAGER_MODE_SCHOOLS_PLAN_V1_0_2026-12-07.md`; **built 2026-12-07 (SC-1) behind `people.schools`, OFF and latched until a lawyer's review is recorded**; each school also needs its signed agreement recorded; students 13+ only | Legal review; Phase 3 |
| **8. Connecting adults** | Opt-in study partners per course | Phases 2–4 proven; moderation running |

Success, once analytics has opted-in adults: do people who share with someone study on more days and come back after breaks more often than those who don't? (The First steps and Gaps reports already exist.) The family's own experience counts as much as the numbers at this size.

## Part 4. Owner decisions, 2026-12-06

| # | Question | Decision |
|---|---|---|
| 1 | Does the learner see the word "Manager"? | No. The manager's side is **Manager mode**; the learner's side names the person: "Shared with Mum", "Mum's suggestions" |
| 2 | Does an assignment lead Learn's next action? | **Adults choose, children follow.** For an adult it is a suggestion and their own latest choice still wins; for a learner under 18 managed by a parent, the parent's assignment leads (needs a §14 change-control entry) |
| 3 | How do children start? | **Adults and teenagers first**, on their own accounts, with a parent as manager for under-18s. Parent-created profiles for younger children later, after legal review. No accounts for under-13s until then |
| 4 | Several managers? Can they see each other? | **Yes, several, visible to each other** and to the learner |
| 5 | Missed questions or concepts? | **Concepts first, questions on tap**; never answers live |
| 6 | Notes and replies? | **Notes from managers now; short learner replies later**, once moderation is ready |
| 7 | Organisations? | **Planned from the start** (2.7): the group model, per-course sharing and workplace limits are designed in now; schools follow a legal review |
| 8 | Connecting strangers? | **Wanted, kept last**: adults only, opt-in per course, no private messages at first, report and block from the first day |

| 9 | What legal review is enough? | **The owner's own reading** of the terms for adults, teenagers with a parent as manager, and organisations. **A lawyer** before parent-created profiles for under-13s (COPPA) and before school contracts (FERPA) |
| 10 | What does a manager's first screen for one learner show? | Three things only: **activity** (last studied, days active this week), **their assignments** and where each stands, and **concepts they keep missing**, with the questions on tap |
| 11 | Where does Manager mode live? | A **People** section in **Progress**. The three locked destinations stay; nothing new appears on Learn, and, as with the rest of Progress, nothing badges the tab |
| 12 | Who can be a manager? | **Everyone with an account**, with no special role or approval. Among friends, managing is mutual by default: a place where people help each other learn. The only limit: an adult can manage someone under 18 only alongside that teenager's parent and with the parent's approval |

## Part 5. What already exists to build on

- **Accounts and roles:** registered accounts, guests, `moderation_roles`, `private.require_administrator()`; no account-to-account relationship exists yet.
- **Learning contexts and targets:** courses, exam targets and goals a manager could assign (`UI_ARCHITECTURE_LOCKED.md` §4).
- **The next-action engine:** where assignments would appear (`lib/services/next_action_engine.dart`).
- **Progress summaries and readiness**, already honest about what they measure.
- **Literacy caseworker/tutor setup** with a PIN for shared devices (`lib/widgets/literacy/caseworker_setup_dialog.dart`), and on-device pre-reader profiles: a precedent for profiles under another person on one device.
- **Moderation queue and terms** with age rules (`ECO_00B`, `docs/legal/`).
- **Community Q&A and educator profiles**, built but switched off (`docs/product/COMMUNITY_EDUCATOR_KNOWLEDGE_ROADMAP.md`, `ECO_04_EDUCATOR_PROFILE_SPEC.md`).
- **Server-side patterns** for "only this person may see this": analytics eligibility and consent, account deletion.

## References

- Black, P., & Wiliam, D. (1998). Assessment and classroom learning. *Assessment in Education*, 5(1).
- Bond, C. F., & Titus, L. J. (1983). Social facilitation: A meta-analysis of 241 studies. *Psychological Bulletin*, 94(2).
- Butterfield, B., & Metcalfe, J. (2001). Errors committed with high confidence are hypercorrected. *JEP: Learning, Memory, and Cognition*, 27(6).
- Cohen, P. A., Kulik, J. A., & Kulik, C.-L. C. (1982). Educational outcomes of tutoring: A meta-analysis. *American Educational Research Journal*, 19(2).
- Dai, H., Milkman, K. L., & Riis, J. (2014). The fresh start effect. *Management Science*, 60(10).
- Deci, E. L., Koestner, R., & Ryan, R. M. (1999). A meta-analytic review of experiments examining the effects of extrinsic rewards on intrinsic motivation. *Psychological Bulletin*, 125(6).
- DuBois, D. L., et al. (2011). How effective are mentoring programs for youth? *Psychological Science in the Public Interest*, 12(2).
- Dunlosky, J., et al. (2013). Improving students' learning with effective learning techniques. *Psychological Science in the Public Interest*, 14(1).
- Fiorella, L., & Mayer, R. E. (2013). The relative benefits of learning by teaching and teaching expectancy. *Contemporary Educational Psychology*, 38(4).
- Gollwitzer, P. M., & Sheeran, P. (2006). Implementation intentions and goal achievement: A meta-analysis. *Advances in Experimental Social Psychology*, 38.
- Harkin, B., et al. (2016). Does monitoring goal progress promote goal attainment? A meta-analysis. *Psychological Bulletin*, 142(2).
- Hattie, J., & Timperley, H. (2007). The power of feedback. *Review of Educational Research*, 77(1).
- Hulleman, C. S., & Harackiewicz, J. M. (2009). Promoting interest and performance in high school science classes. *Science*, 326(5958).
- Kluger, A. N., & DeNisi, A. (1996). The effects of feedback interventions on performance. *Psychological Bulletin*, 119(2).
- Kornell, N., & Bjork, R. A. (2008). Learning concepts and categories: Is spacing the "enemy of induction"? *Psychological Science*, 19(6).
- Kornell, N., Hays, M. J., & Bjork, R. A. (2009). Unsuccessful retrieval attempts enhance subsequent learning. *JEP: Learning, Memory, and Cognition*, 35(4).
- Lally, P., et al. (2010). How are habits formed? *European Journal of Social Psychology*, 40(6).
- Latham, G. P., Erez, M., & Locke, E. A. (1988). Resolving scientific disputes by the joint design of crucial experiments. *Journal of Applied Psychology*, 73(4).
- Patall, E. A., Cooper, H., & Robinson, J. C. (2008). Parent involvement in homework: A research synthesis. *Review of Educational Research*, 78(4).
- Pomerantz, E. M., Moorman, E. A., & Litwack, S. D. (2007). The how, whom, and why of parents' involvement in children's academic lives. *Review of Educational Research*, 77(3).
- Ryan, R. M., & Deci, E. L. (2000). Self-determination theory and the facilitation of intrinsic motivation. *American Psychologist*, 55(1).
- Sailer, M., & Homner, L. (2020). The gamification of learning: A meta-analysis. *Educational Psychology Review*, 32.
- Sisk, V. F., et al. (2018). To what extent and under which circumstances are growth mind-sets important to academic achievement? *Psychological Science*, 29(4).
- VanLehn, K. (2011). The relative effectiveness of human tutoring, intelligent tutoring systems, and other tutoring systems. *Educational Psychologist*, 46(4).
- Walton, G. M., & Cohen, G. L. (2011). A brief social-belonging intervention improves academic and health outcomes of minority students. *Science*, 331(6023).
- Yeager, D. S., et al. (2019). A national experiment reveals where a growth mindset improves achievement. *Nature*, 573.

The other studies cited in Part 1 (Roediger & Karpicke 2006, Cepeda et al. 2006, Karich et al. 2014, Tetzlaff et al. 2025, St. Hilaire et al. 2023/2024) are listed in `docs/learning_science/01_EVIDENCE_REGISTER.md` and `UI_ARCHITECTURE_LOCKED.md`.
