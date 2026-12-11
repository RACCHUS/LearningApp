# LearningApp — Help me figure it out: an interview that finds what to learn

## Plan — v1.0 draft (2026-12-09)

**Status:** accepted by the owner 2026-12-09. FIO-0 is built and merged (#607, 2026-12-09). FIO-1 (data) is merged (#613, 2026-12-10). The owner approved the question-map wording on 2026-12-10. FIO-2 (the interview, switch OFF) is built (2026-12-10). FIO-3 (Your plans and the ways in, switch OFF) is built (2026-12-10). FIO-11 (our own checks, switch OFF) is built (2026-12-10). FIO-4 (deep dives and hand-off cards, switch OFF) is built (2026-12-10). FIO-5 (the book picture, the speaker and the pictures path's "What do you want to do?", switch OFF) is built (2026-12-10). FIO-7 (job pages in plain words) is built (2026-12-10); its words were approved 2026-12-11 (§15.6). FIO-12 (Ask an AI chat) is merged (#631, 2026-12-11); the owner approved its words and the turn-on on 2026-12-11 (§15.7, `20261213550000`). FIO-6 (Ask us to add this) is merged (#632, 2026-12-11); the owner approved its words and the turn-on on 2026-12-11 (§15.8, `20261213560000`). FIO-10 wave 2 (life tests and school: 174 topics, `data/directory/`, `tool/verify_topic_directory.py` in CI, the topic page) is built (2026-12-11); its words (§15.9) were approved 2026-12-11. FIO-13 (sources) is merged (#634, 2026-12-11): USCIS civics, CFPB credit and MedlinePlus health are live in production after the owner approved their words (§15.10, "Approve and load"). FIO-10 wave 3 (skills, hobbies and sports: 154 topics) is built (2026-12-11); its words (§15.11) were approved 2026-12-11. It replaces Part 2 ("Choosing: start from the reason") and build step GJ-1 of [docs/product/CHOOSING_GOALS_AND_AFTER_LEARNING.md](docs/product/CHOOSING_GOALS_AND_AFTER_LEARNING.md). The rest of that plan stays as it is: the reason on a goal (GJ-2), finish lines (GJ-3, GJ-5, GJ-6), and pay figures (GJ-4).

**What the owner said (2026-12-09).** The owner tried **Help me figure it out** and was not impressed:
- Learners can be at any point in deciding. Some have no idea at all. Others know the field, the program, the job or a certificate. Some are in a program and don't know what to study. Some just want a skill, a trick or a recipe. "We don't know what part of the decision making process they are in. So we ask questions to help narrow it down."
- "Just sending them to the catalog without any real idea of what to search seems pointless."
- An empty catalog is fine, "because the point is the App should have a way to create or find outside resources to direct them to or ingest". What is made can be linked from the page.
- The help must always be there, "so it can't just disappear when they choose something. They might need help choosing many things."
- Use **fixed questions**, not AI, "so they don't go down an endless rabbit hole".
- Ask where they are **right now** in the thing they want to learn.
- When unsure, they may choose a deeper questionnaire.
- Use good free outside tools where they exist. Link to them, say how to use them and how to come back: "we don't need to be the authority on this".
- Report-back is by tapping or picking only. No photos or screenshots, because we don't store those, and no AI. Pasted links are dropped to keep it simple. Search should find what is close.
- Children and adults who can't read get an interview made for them. It points them first to basic reading, writing and maths. These are prerequisites for most goals, though a few things work without them. Get the non-reader UI session's help with this part.
- Small skills such as recipes, sports and hobbies need a plan too. Keep our own basic tests in case outside sources are missing, inadequate or down. Use more outside sources, but only reliable ones.
- "We can have every obscure thing but we should cover all the well known schooling, jobs, hobbies, skills, sports and so on. So make sure we can lead learners to those."
- For obscure things: give a link to ChatGPT, Gemini or Claude with a prompt saying what to ask. The prompt covers where to learn it, how, and any official certificate, licence or degree (there may be none). The learner can bring the answer back and learn it in the app: through an existing lesson, an outside link we work alongside, or content we ingest or create so it's there for the future.
- "We are not supposed to direct learners straight to our course. We are supposed to give them best quality free courses first and I must stress free! If it's not free it does not count and we work alongside it." Otherwise it may already exist here, or we ingest or create it. "Not all times external will be better though. Something ours is better and that should be first on the rankings."

**Where we are now (live, walked as a guest on 2026-12-09, at phone and desktop width).** Screenshots are in the session notes.
- The screen asks one question, "What would help you most?", with six answers. Each answer opens Library with that kind of goal filtered.
- "Prepare for a job or career" and "Earn a certification" both open **empty lists** ("No career goals yet").
- The trusted catalog behind it holds **9 goals**: 2 CLEP exams and 7 courses.
- Typing "nurse" under "I know my goal" finds **nothing**. Yet the app has a full Registered Nurses page with 3,913 programs and Florida licences, under Library → More → "Career pathways & official classifications", listed by government code.
- That nurse page offers **Start Learning** on an "NCLEX-RN Licensure Exam" goal with **no topics**.
- A field sheet prints "Related fields of study" one letter per line on a phone and shows raw codes.

---

## 1. Summary

1. **An interview, not a filter.** The first question finds where the learner is. One to three fixed questions narrow it down. Then come their starting level and their situation. It ends with a **plan card**: something they can start today, never a bare catalog.
2. **Six taps at most per run.** Every screen has **Show me what you've got so far** and **Back**. If they answer "Not sure" twice, we stop asking and show the best few options.
3. **A deeper look is opt-in.** At any "Not sure" they can choose **Help me dig into this (about 10 minutes)**. That leads to a matched deep dive: our own short question set, or a free official tool, with a **hand-off card**.
4. **Report-back is by tapping only:**
   - tap what you got;
   - pick from our list (search finds what is close);
   - I didn't finish;
   - it didn't help.

   We store no photos, no pasted links and no free text, and we use no AI.
5. **Every result ends somewhere.**
   - **We have it.** Open the goal at the right place.
   - **We don't have it.** Use an outside resource with our practice tools, or Create your own, or **Ask us to add this**.

   Whatever gets made is linked back from the page the learner ended on.
6. **Starting level counts.** Every run asks "Where are you with it now?" The answer decides where the plan starts: from the beginning, a short check, the gaps, or a refresh.
7. **Learners who can't read have a way in that never names the problem.**
   - The interview has a speaker that reads it aloud, and a **book picture** answer that leads into the pictures path.
   - Inside the pictures path, a short picture-only "What do you want to do?" puts the basics (reading, writing, numbers) first, with their own goal next to it (§13).
   - We never ask "Can you read?".
8. **It never goes away.** **Your plans** are saved, and there are several. The way in stays on Learn (in the goal switcher), in Library, on every goal page and on every job page.
9. **Zero cost and private.** Plans and answers stay on the device. Job search runs on the device from data that ships with the app, like the résumé builder's job words. There are no new accounts, keys or paid services.
10. **The best free way first, never straight to our course** (§6).
    - Every goal and every directory entry shows one ranked list, **Best free ways to learn this**. Our lessons compete in it on the same measures as outside courses.
    - Only free options are listed. Paid options are never listed.
    - When nothing good and free exists, the order is: what we already have → ingest an open source → create it fresh.
11. **Everything well known is findable** (§7). A **topic directory** covers well-known school subjects and exams, jobs, credentials, skills, hobbies, sports and life tests. Every entry leads somewhere, even with no content of ours.
12. **Small things get a quick path** (§8). Recipes, sports, hobbies and everyday skills get a quick lesson or a reliable free source. The app says honestly what it can't teach, such as a physical skill.
13. **Rare things go to an AI chat with a ready prompt** (§9). The learner takes a prepared prompt to ChatGPT, Gemini or Claude and can paste the answer back. We never call AI ourselves for this.
14. **Our own checks, so we never depend on an outside site** (§10). These are an interest quiz built from public-domain items, work values, a basics check and level checks.
15. **Only reliable outside sources**, recorded with their reuse terms and checked on a schedule (§11).
16. **Behind a switch** (`learning.goal_finder`, default OFF). With the switch off, today's screen stays. The dead-end fixes (§15, FIO-0) don't wait for the switch.

---

## 2. Who this is for

| Learner | What they need from the interview |
|---|---|
| **Has a job goal** ("I want to be an electrician") | Skip the "what do you like" part. Go straight to what the job takes in their state, what they already have, and what to study first |
| **Curious, or wants a hobby** ("I want to bake bread", "learn guitar theory") | A quick answer. One or two taps to something small they can start now. No career framing |
| **Knows the field, not the job** ("something in health") | Two or three jobs or paths in that field, in plain words, with how long each takes to get into |
| **Knows the program, not where** ("I want an LPN program") | Schools and training near them (College Scorecard, apprenticeships), the licence, and the cost |
| **In a program, doesn't know what to study** ("nursing school, struggling") | What's giving them trouble, a short check where we have one, and practice on those topics, with their exam date |
| **Wants a skill or certificate** ("Excel", "food handler card") | Their level, the official exam or credential, and practice here or with an outside course |
| **Parent choosing for a child** | The child's age, what the child enjoys, the basics first, and no pay figures or outside links on the child's side |
| **An adult who can't read well** | One tap on the book picture (or the Learn card) into the pictures path; a picture-only "What do you want to do?"; the basics first with their goal beside it; nothing that names the problem |
| **Has no idea at all** | What they enjoy, what it's for, and their situation. Then about three directions, with an optional deeper look (the Interest Profiler) |

---

## 3. The interview

### 3.1 Shape

```
Step 1  Where are you?             1 tap
     └─ Step 2  Narrow it down          1–3 taps, depends on the answer
        └─ Step 3  Where are you with it now?   1 tap (+1 optional "what do you already have")
           └─ Step 4  Your situation    0–2 taps, only what changes the answer
              └─ Plan card
```

- **Six taps at most.** A validator in CI checks every path in the question map (§3.8).
- **Show me what you've got so far** is on every screen after Step 1. It ends the run with the best plan card we can make from the answers given.
- **Back** always works. **Skip** is on every question after Step 1.
- **"Not sure" twice → stop.** We show the best two or three options for what they've said so far, plus **Help me dig into this** (§4).
- **Context jump.** When the interview opens from a goal page or a job page, Step 1 is already answered and Step 2 is pre-filled. "Is this right for me?" starts at Step 3. "What does this lead to?" starts at the job or path step.

### 3.2 The door

Set by the non-reader UI session (its note of 2026-12-09, §13.6).
- **No "Listen and tap" / "Read and tap" doors.** A choice labelled in words is itself a reading test. Offering a "listen" door to everyone also puts the "can't read" choice in front of other people.
- **A speaker button** in the app bar, in the same place as everywhere else, reads the question and its options aloud. This serves people who read a little. It never speaks by itself on this screen, because readers share it.
- **The book picture** (the same open book as the Learn card) is one of the Step 1 answers, labelled "Learn to read and write". Tapping it leaves the interview for the pictures path (`/literacy/who`, or `/literacy` if a track is already chosen).
- **The pictures path's own front door** (the Learn card) never leads into this interview. Its own picture-only questions live inside the pictures path (§13.2).
- We never ask "Can you read?" or show a reading level ([research: shame](#13-learners-who-cant-read-yet)).

### 3.3 Step 1: "Which is closest to you?"

| Card | Meaning | Goes to |
|---|---|---|
| 🧭 **I have no idea yet** | Nothing chosen | 3.4 A |
| 🗂️ **I know the area I like** | Field | 3.4 B |
| 💼 **I know the job I want** | Job | 3.4 C |
| 🎓 **I know the course, certificate or program** | Credential or program | 3.4 D |
| 📘 **I'm in a program or class and don't know what to study** | Inside a goal | 3.4 E |
| ✨ **I just want to learn one thing** (a skill, a trick, a recipe) | One small thing | 3.4 F |
| 👪 **I'm choosing for someone else** (my child, a family member) | Helper | 3.4 G |
| 📖 **Learn to read and write** (the book picture) | Basics | The pictures path (`/literacy/who`) |

All cards are the same size and in a fixed order. No card leads by looks (goal-journey decision 7).

### 3.4 Step 2: narrowing, by card

Every question is a tap list, so there is no typing except the optional search box in C, D and F. "Not sure" and "Skip" are always there.

**A. I have no idea yet**
1. **"What do you enjoy?"** Pick up to three from about 12 picture tiles: building and fixing things, computers, caring for people, helping my community, money and business, food and cooking, nature and animals, art, music and making things, science, teaching and kids, driving and machines, sports and fitness, talking and writing.
   - The tile set is ours, modelled on the BLS student page's interest categories.
   - Each tile maps to one or two of the six O*NET interest areas (RIASEC) and to our fields (§12.2).
2. **"What's it for?"** Pick one: earn more or get a job / do better at my job / school or college credit / help my family / just for me (fun, a hobby) / a life test (driving, citizenship).
3. → Step 3 for the top match. Or show **two or three directions** (a field or a job, each in plain words), and they pick one. Then Step 3.
   - If they're "Not sure" here, offer the deep dive (§4: the Interest Profiler).

**B. I know the area I like**
1. **"Which area?"** Pick from the same tiles, or search.
2. **"What do you want from it?"** A job in it / a skill for my current work / a certificate or licence / a degree / just to enjoy it.
3. For a job, show two or three jobs in that area that fit what they chose: plain title, what you'd do in one line, and how long it takes to get in (O*NET Job Zone in plain words: "a few months", "1–2 years", "4 years or more"). They pick one, then go to Step 3. *(FIO-2 walk, 2026-12-10: the best fit for each length of training is shown, quickest first, because the best interest fits alone were all 4+ year jobs. Never sorted by pay.)*
4. For anything else, show the skills, credentials or courses in that area, then Step 3.

**C. I know the job I want**
1. **"Which job?"** Search our 900+ jobs by any name people use for them (§12.1), or pick from the area tiles. When nothing is close, show the nearest areas plus **Ask us to add this** (§5.4).
2. **"What do you need help with?"** Find out what it takes / training or school / the licence or certificate / study for the exam / I'm already in it and want to get better.
3. → Step 3.

**D. I know the course, certificate or program**
1. **"Which one?"** Search goals, credentials, licences and program fields (CIP titles in plain words).
2. **"What do you need?"** Where to take it (schools, training, apprenticeships) / what to study for it / whether it's right for me (what it leads to, how long, what it costs).
3. → Step 3, or Step 4 (state) for "where to take it".

**E. I'm in a program or class and don't know what to study**
1. **"Which program or class?"** Search, or **It's not listed**.
2. **"What's giving you trouble?"** Pick topics from the goal's outline where we have one. For "not listed", the choices are **Add your course outline** (the companion's existing "I'm using this" resource, title only) / **Everything** / **Not sure**.
3. **"Do you have a test date?"** A date, or no.
4. → Step 3 (often "I'm close").

**F. I just want to learn one thing**
1. **"What do you want to learn?"** Search, plus a few picture examples (a recipe, a phone or computer skill, a money skill, a game or sport's rules).
2. If we have a lesson, open it. That's the whole plan, with no level question unless it's a course.
3. If we don't, go to the endings in §5.2. This path never asks about jobs or money.

**G. I'm choosing for someone else**
1. **"Who is it for?"** My child / another adult (a parent, a partner, a friend).
2. For a child: **"How old?"** (age bands: under 6, 6–8, 9–12, 13–17).
   - Under 13 follows the child rules (§13.5): no pay figures, no outside links on the child's side, and the basics first where needed.
   - 13–17 can see everything except pay (next-steps plan rule 9).
3. Then the helper answers A (what does the person enjoy) on their behalf, or hands the phone over. There's a "Now it's their turn" screen (§13.4).
4. Another adult: the same as A, worded for "them". The plan card says it can be passed to them, or they can be invited through Manager mode.

### 3.5 Step 3: "Where are you with it now?"

The same five answers, for whatever they landed on:

| Answer | What the plan does |
|---|---|
| 🌱 **Brand new** | Starts at the beginning. Shows anything that should come first (§13.2, basics, and the goal's own prerequisites) |
| 🙂 **I know a little** | Offers **Take a 5-minute check** where the goal has one (the existing diagnostic). Otherwise it starts at the beginning, with **Skip ahead** on the outline |
| 💪 **I've done some** (classes, work, self-taught) | Short check first where there is one. The plan starts at the gaps |
| 🎯 **I'm close, I just need to pass or finish** | Readiness and gaps view, the exam date if any, practice on weak topics |
| 🔁 **I've done it, I want to refresh or go further** | Refresh means spaced review only. Go further means "What does this lead to?" (the next-steps area and finish lines) |

An optional follow-up asks **"Do you already have any of these?"** It is a multi-tap list, shown only for job, credential and program paths: high-school diploma or GED / some college credit / a degree / a certificate or licence in this area / work experience in this.
- It changes what the plan shows. For example, "some college credit" leads to "You may get credit for what you know: CLEP". "Work experience" points to apprenticeships ahead of degrees.
- Nothing is checked or verified. It's the learner's own word, kept on the device.

The level the learner gives is a **starting point**, never evidence. Readiness still comes only from the app's own independent checks.

### 3.6 Step 4: the learner's situation

We ask **only** what changes the plan:

| Question | Asked when | Used for |
|---|---|---|
| **"Which state?"** | Schools, training, licences | College Scorecard, CareerOneStop lists, licence pathways |
| **"How much time a week?"** (about 1 hour / 3 / 5 / 10+) | Goals with a study estimate | "About N weeks at your pace" |
| **"Is there a date?"** | Exams, programs | Goal date (GJ-2 once built); "I'm close" plans |
| **"A cost limit?"** (free only / under $100 / under $500 / no limit) | Credentials, programs | Hide or flag options above it |

We don't ask about reading comfort. The door they chose already tells us (§3.2).

### 3.7 The plan card

The plan card shows:
- **What you're aiming for**, in plain words. For a job, this includes what you'd do and how long it takes to get in. It shows typical pay only once GJ-4 is built, and never under 18.
- **Why this fits**: "You said you like caring for people and want a job within a year."
- **Your path**, as two to five steps with the first one marked **Start here**. Each step is one of: something in the app (a goal, a course, a lesson, the reading path), a check, a hand-off to an outside site (§4.2), an outside resource with our practice tools, or a next-steps page (schools, training, licence, checklist).
- **Where you're starting**, from Step 3.
- Buttons: **Start here** / **Save this plan** / **Change my answers** / **Help me choose something else**.

The plan card follows [recommendation ethics](docs/ui/recommendation-ethics.md) §14: the app suggests and the learner chooses. Nothing is locked, and an override needs no "are you sure?".

When the plan has no step in the app yet, it says so plainly ("We don't have lessons for this yet") and offers the endings in §5.2. It never shows an empty goal as if it could be studied.

### 3.8 Where the questions live

- All questions, answers and labels live in one reviewed file, `content/figure_it_out/question_map.json`. Each answer carries its picture, its spoken label and where it leads.
- A validator, `tool/verify_figure_it_out.py`, runs in CI. It checks that:
  - every path is six taps or fewer;
  - every answer leads somewhere, so there are no dead ends;
  - every answer has a spoken label and a picture;
  - every goal, job or field the map names exists;
  - the child path has no outside links and no pay.
- Learner-facing text needs the owner's yes before the switch goes on, as with other learner texts. *The owner approved the wording on 2026-12-10; changed words need a new yes.*

---

## 4. Going deeper, and going out and coming back

### 4.1 "Help me dig into this"

At any "Not sure", the learner can pick **Show me the best few options** or **Help me dig into this (about 10 minutes)**. The deep dive matches what they're unsure about:

| Unsure about | Deep dive | Run by | In or out |
|---|---|---|---|
| What field or job suits me | **O*NET Interest Profiler**: 30 work activities rated on a five-face scale, about 10 minutes, no name stored ([onetinterestprofiler.org](https://onetinterestprofiler.org/), [about](https://www.onetcenter.org/IP.html)) | US Department of Labor | Out (link) |
| What matters to me in work | Our own six questions: indoors or outdoors, with people or on my own, set hours or flexible, physical or desk, steady or varied, helping people. Labelled "not a test" | Us | In |
| What a job is really like | The job's page on **My Next Move** ([mynextmove.org](https://www.mynextmove.org/)) or the **Occupational Outlook Handbook** ([bls.gov/ooh](https://www.bls.gov/ooh/)) | Dept. of Labor, BLS | Out |
| Where to study or train | Our Schools & programs (College Scorecard), plus **CareerOneStop** training finder and **Apprenticeship.gov** | Dept. of Education, Dept. of Labor | In, then out |
| Which licence in my state | Our licence pathways where we have them, otherwise the **CareerOneStop** licence finder (already linked on job pages) | Dept. of Labor | In, then out |
| Can I afford it | Our Paying for school page, plus **studentaid.gov** | Dept. of Education | In, then out |
| What my child might like | **BLS career exploration for students**: 17 picture topics, grade 4 and up ([bls.gov/k12](https://www.bls.gov/k12/students/careers/career-exploration.htm)). The helper does this, not the child | BLS | Out (helper only) |
| My level | The goal's short check where there is one, otherwise a "Can you do this?" self-checklist built from its outline | Us | In |

**The official tool, with our own quiz next to it.** "What suits me" always offers both: **Quick (here, about 5 minutes)**, our own quiz (§10.1), and **Official (Department of Labor site, about 10 minutes)**. If the official site is down, or marked broken by the link check, only ours is offered.

**Why we link to the Interest Profiler instead of copying it.** It is tested and free. Its licence allows linking, or embedding an unchanged copy. Changing it needs the O*NET Tools Developer Licence, which asks us to "validate" what we build ([licence](https://www.onetcenter.org/license_tools.html)). The next-steps plan already decided "link only" (§3.2 of that plan). Embedding the unchanged Mini-IP widget is a possible later step, but only if its results can be read without changing it. That is unverified.

### 4.2 The hand-off card

Every outside step uses the same card:
1. **What it is and who runs it.** "Free, from the US Department of Labor. No account needed. LearningApp doesn't run this site."
2. **What to do there**, in at most three short steps. For example: "Answer the 30 questions. On your results, find your top two interest areas."
3. **What to bring back.** "Remember your top two. You'll tap them when you come back."
4. **Go there** opens a new tab. Our tab stays on **I'm back: what did you find?**

Each card carries the freshness label (checked on, checked by, check-by) and joins the monthly official-link check ([CONTENT_FRESHNESS_FOR_LEARNERS.md](docs/product/CONTENT_FRESHNESS_FOR_LEARNERS.md)). The card texts live in the question map and go through the same validator. We aren't the authority on these sites, so the card says what they are and points there.

### 4.3 Coming back: four ways, all by tapping

| Way | Example | Stored |
|---|---|---|
| **Tap what you got** | The Interest Profiler's six areas as picture tiles with spoken names. Tap your top one to three | The tapped areas, on the device |
| **Pick from our list** | After My Next Move: pick the job you liked from our 900+ jobs (search or browse). After the school finder: pick the program field | The picked item's ID, on the device |
| **I didn't finish** | Saves the place. Next visit: "Want to go back to the Interest Profiler?" | "Pending hand-off" marker, on the device |
| **It didn't help** | Back to the quick options at the step they left | Nothing |

Not offered: photos, screenshots, pasted links, typed notes, AI reading anything.

**Remembering the hand-off.** The pending hand-off is kept on the device, so it works for visitors and guests. When they come back, by the open tab or a later visit, Learn and the saved plan show "You went to the Interest Profiler. What did you find?" once. They can dismiss it.

**Learners who can't read** aren't sent out. When a helper goes out for them, the helper brings the answer back the same way.

---

## 5. Endings

### 5.1 There is a good free way to learn it
The plan's **Start here** is the **top of the ranked list** (§6), whether that's an outside course or ours.
- **An outside course comes first:** the companion works alongside it, with steps, notes, our checks where we have them, and reminders. "Studied" stays a self-report.
- **Ours comes first:** it opens at the right point from Step 3: the beginning, the short check, the gaps view, or review.

Only goals with real content can be started (FIO-0).

### 5.2 Nothing good and free exists yet

In this order:
1. **We already have something close.** Show it with an honest line about what it covers.
2. **Ingest it.** An open-licensed source (public domain, CC BY, CC BY-SA) exists, so we bring it in through the existing import pipeline and its rights audit. The learner sees **Ask us to add this**, with "we found a free source we can bring in" (§5.4).
3. **Create it fresh.** The learner can **Make your own** (existing Create flows; any AI there keeps its own switch and rules) or **Ask us to add this**.
4. **Add what you're using.** If they already have a source, the companion's learner resource (title only, private) lets us work alongside it.

The interview itself never calls AI.

### 5.3 Linking what gets made
When something is made or brought in for a need, three things follow:
- an imported course;
- a lesson from the contribution pipeline;
- a catalog outside resource.

Each one is **linked from the place the need came from**: the job page, the field sheet, or the question map's answer. The next person with the same answers finds it. A job page lists only goals with content. Others show **Not built yet: ask for it** instead of **Start Learning**.

### 5.4 "Ask us to add this"

- It keeps **only the words they searched for** (at most 120 characters) and the path they came from (for example "job → Registered Nurses → study for the exam"). It keeps no account link for visitors, no device ID and no IP.
- It is rate-limited like freshness reports (FR-5): per account per day, plus a shared daily cap for visitors.
- Requests land on the owner's review list. Repeated requests are counted, which feeds the demand-driven ingestion plan's priority score.
- It is a **server write**, so it gets its own server gate (§16). Until that is built and on, the button does not show at all (decided 2026-12-11: `learning.goal_finder` is already on, so a greyed-out "Not available yet" would show every learner a dead control); Make your own stays.
- Signed-in learners can also see "Things you asked for" and the answer, reusing the FR-6 report-back pattern.

---

## 6. Ranking: the best free way first

### 6.1 How it works today (checked on the live site, 2026-12-09)
- From **Help me figure it out** the learner lands in Library. From Library they open a goal page whose big first button is **Start Learning**, which means **our** content.
- On CLEP College Algebra, the outside options appear as **Other ways to study this**, far down the page below the readiness cards. That card ranks outside resources only (free first, by how much of the goal they cover, then practice). It shows the OpenStax textbook ("Best free route … covers about 100% of this goal").
  - The card never compares them with our own lessons.
  - It lists paid resources after free ones.
- Only CLEP College Algebra has any outside resource in the catalog: OpenStax, plus a Modern States course that isn't mapped yet.
- So today the app sends learners **straight to our content**, and nobody can see how our lessons compare.
- The companion plan already says our lessons should compete in the same list (§3.5 of that plan). The code doesn't do it yet.

### 6.2 The rule from now on
- Every goal page, and every directory entry (§7), shows **Best free ways to learn this** near the top, above the readiness cards, as one ranked list.
- **Only free options count.**
  - Free means everything needed to learn it costs nothing. A free sign-up is allowed and labelled.
  - "Free to audit, pay for the certificate" counts only if every lesson is free, and is labelled "certificate costs money".
  - Official exam or licence fees are separate facts, shown with their source.
  - **Paid resources are never listed.** This changes the companion plan's rule that listed paid options after free ones.
- **Our lessons are in the same list, scored on the same measures.** Ours is first only when it scores better.
- **Measures:**
  - how much of the goal it covers (the goal's outline or official blueprint);
  - who made it and how it was checked (a university or government body, or reviewed by a person, beats AI-written and AI-reviewed; we say which);
  - real practice;
  - time;
  - works on a phone, captions and transcript, reading level;
  - how current it is (freshness).

  - **whether it pays the official exam or credential fee.** This counts above every other measure, because it saves the learner real money. Today that's Modern States for CLEP (§6.4).
  Pay, partnerships and popularity are not measures. The existing test that forbids a "boost" field stays, and covers our own content too.
- **Every entry says why:** "covers about 100% · free · no sign-in · has practice · checked 26 Nov 2026 by AI".
- **Working alongside.** Choosing an outside course starts the companion for that goal: our checks, spaced review and readiness, all honest about what we can't see.
- **When the list is empty or weak** (nothing covers at least half the goal), the order is the §5.2 order: what we have, ingest, create. The learner can always **Add what you're using**.

### 6.4 CLEP: Modern States first, for every CLEP exam

Checked on Modern States' own FAQ, 2026-12-09 ([faq](https://modernstates.org/faq/)):
- Modern States is a nonprofit. It offers **32 free courses, one for each CLEP exam**, taught by college professors, with free digital textbooks and materials.
- A learner who **passes the course** (a 75% quiz average and at least 75% on the course's final exam, with retakes allowed) gets a **voucher that pays the CLEP exam fee**. The fee is $97 per College Board ([register](https://clep.collegeboard.org/register-for-an-exam)). The voucher is single-use and for that exam only.
- **Not covered:** the test centre's or remote proctor's own administration fee, which the learner pays separately. We say so plainly.
- It needs a free account, and the learner must be 13 or older.

**In the app:**
- Every CLEP goal and directory entry lists **Modern States: free course, and it pays your exam fee** first.
  - The why line: "free course · pays the $97 CLEP fee when you pass it · test centre fee not covered · free sign-up, 13+ · checked …".
  - Our own lessons and practice come next, scored as usual.
- **Working alongside:** choosing Modern States starts the companion for that CLEP goal. Our checks and readiness tell the learner when they're ready, and the voucher pays when they book. This is the CLEP finish line in goal-journey GJ-3: book it, with the voucher step shown.
- **Catalog work:** add a reviewed Modern States record and an approved coverage map for each CLEP goal we carry. Today only College Algebra has a Modern States record, and it isn't mapped, so it doesn't show. The fee, the 75% rule and the age go into the record with their source, a checked-on date and a check-by date, and join the link check.
- **Teenagers 13–17** can see it. The child path (under 13) doesn't show it.

### 6.3 Where it shows
- The interview's plan card: **Start here** is the top of the list (§5.1).
- The goal page: the list replaces the single **Start Learning** button as the first thing. **Start Learning** stays as the action on our own entry.
- Directory entries (§7) and job pages, for the "what to study" step.

---

## 7. Covering what people commonly want to learn: the topic directory

The interview can only lead people to things it knows about. The **topic directory** is a list of everything well known that people learn, whether or not we have content for it. Each entry has:
- a plain name;
- other names people use, for search;
- a picture and a spoken name;
- a kind;
- what it leads to;
- any official credential (with its issuer), or "no official credential";
- its **Best free ways** list (§6);
- our content, if any.

| Area | Where the list comes from | Size to start |
|---|---|---|
| School subjects and exams | K-12 core subjects by level; high-school equivalency (GED, HiSET); every CLEP exam; AP subject names; common college first-year courses | ~150 |
| College programs | CIP 2020 program titles (already imported), in plain words | ~400 common fields first |
| Jobs | O*NET occupations (already imported) | All ~900 |
| Credentials and licences | Our licence pathways, plus the CareerOneStop certification and licence lists already linked on job pages (bulk reuse terms to confirm, next-steps plan §3.3) | Top ~200 by job demand |
| Everyday and digital skills | Our list, using LearnFree's (GCFGlobal) topics and CFPB money topics as a checklist | ~150 |
| Hobbies, arts, sports and games | Our own reviewed list (there is no official list) | ~250 |
| Life tests | Citizenship (USCIS), driver's permit (each state), food handler, CPR and first aid | ~60 (one per state for driving) |

- **An entry exists even when we have nothing for it.** It still shows its free ways to learn, its official credential, and **Ask us to add this**. That is how "the catalog is empty" stops being a dead end.
- **Gaps are visible.** The owner's review list shows directory entries with no free way and no content of ours, ordered by how often learners pick them. That feeds the ingestion plan's priority score.
- **Things not in the directory** count as "rare" and go to the AI-chat hand-off (§9).
- The directory lives in reviewed files under `data/directory/` with a validator. Each entry's free sources follow §11.
- It is built in waves: jobs and programs first (already imported), then life tests and school, then skills, hobbies and sports.
- **Wave 2, built 2026-12-11:** `data/directory/life_tests.json` (58: citizenship, CPR, first aid, food handler card, OSHA 10, boater education, hunter education and one driver's permit test per state and DC, each with its handbook and practice test) and `school.json` (116: GED and its four tests, HiSET, SAT, PSAT/NMSQT, ACT, ASVAB, ACCUPLACER, TOEFL, all 34 CLEP exams with Modern States, all 42 AP exams with Khan Academy where it has a course, and 28 school and first-year college subjects with Khan Academy, OpenStax and CK-12). `sources.json` names each publisher, its kind, the URL prefixes we link under and the page where its reuse terms were read. All checked 2026-12-11 by an AI assistant; check again by 2027-06-11 (life tests) or 2027-12-11 (school). TOEFL (ETS) and HiSET (PSI) forbid linking without permission, so they show their credential only. Gaps at build: hunter education, HiSET, TOEFL, CLEP Spanish with Writing.
- **Wave 3, built 2026-12-11:** `data/directory/skills.json` (63: 21 phone and computer skills, 15 money, 11 health and safety, 6 everyday, 10 languages; checklist: LearnFree's and the CFPB's topics), `hobbies.json` (50: 24 hobbies, 18 arts and music, 8 games; our own list) and `sports.json` (41 sports, with US national governing bodies' learn-to-play pages, rules and safety courses, government health pages and open textbooks). 100 new publishers in `sources.json`, every one linked only. Ours: Word, Excel, PowerPoint and Google Sheets; credit reports and scores and food safety at home point at FIO-13's courses (published 2026-12-11). Whether a goal counts as ours is read from the live catalog (`goalBySlugProvider`, the public targets list), never from the files: a goal not in it counts as nothing of ours. Checked 2026-12-11 by an AI assistant; check again by 2027-06-11 (money and health) or 2027-12-11 (the rest). USTA's terms forbid linking without consent and Apple's name deep links, so neither is linked; the Craft Yarn Council (a trade association) and Geocaching HQ (a company) don't count under §11. Gaps at build: American Sign Language; baking, sewing, knitting, crochet, quilting, woodworking, pottery, calligraphy, piano, singing, ukulele, drums, dance, checkers, Scrabble, crosswords, sudoku; gymnastics, lifeguarding (its credential only).

---

## 8. Small skills, hobbies, sports and everyday things

- **What the app can teach:** knowledge, steps, rules, safety, words, plays, recipes, with practice from memory.
- **What it can't teach:** a physical skill (a swing, a knife cut, a chord change). It says so plainly. For those it offers a **practice log**, a short checklist of steps, and links to good free guides and videos (§11).
- **The "I just want to learn one thing" path** (card F, §3.4):
  1. "What kind of thing?" Tiles: cook something / a phone or computer skill / money / health and safety / a sport or game / music or art / fix something at home or on a car / a life test.
  2. Pick or search the directory.
  3. Show that entry's **Best free ways** list. If ours is best, it opens as a **quick lesson**: one screen of how-to plus three to five questions to remember it.
  4. No level, job or money questions, unless the entry turns out to be a whole course.
- **Sources checked on 2026-12-09:**

  | Topic | Source | Reuse |
  |---|---|---|
  | Citizenship test | USCIS civics questions and study materials ([study page](https://www.uscis.gov/citizenship/find-study-materials-and-resources/study-for-the-test), [policy](https://www.uscis.gov/website-policies)) | May be copied, with credit (not their images). Can become practice here |
  | Money | Consumer Financial Protection Bureau ([tools](https://www.consumerfinance.gov/consumer-tools/), [policy](https://www.consumerfinance.gov/privacy/website-privacy-policy/)) | Public domain, cite the Bureau |
  | Health basics, healthy recipes | MedlinePlus, National Library of Medicine ([reuse](https://medlineplus.gov/about/using/usingcontent/)) | Summaries and healthy recipes are public domain. The encyclopedia and drug pages are licensed: link only |
  | Exercise | CDC Physical Activity Basics ([page](https://www.cdc.gov/physical-activity-basics/), [reuse](https://www.cdc.gov/other/agencymaterials.html)) | Mostly not copyrighted, but the CDC asks sites to link: link |
  | Computer, phone, Office, job-search and money basics | LearnFree, formerly GCFGlobal, run by Goodwill Community Foundation ([site](https://www.learnfree.org/)) | Free, nonprofit: link only |
  | Sports and game rules | Each sport's official governing body | Link only (rules are copyrighted) |
  | Driving | Each state's driver handbook | Link |

- **Not yet confirmed** (their sites blocked automated reading): MyPlate Kitchen recipes, FoodSafety.gov, Northstar Digital Literacy, and Khan Academy's content licence. They're link-only until someone checks.
- Copyable sources (civics questions, money basics, health summaries) can become real lessons with practice through the import pipeline and its rights audit. That's GJ-7 of the goal-journey plan.

---

## 9. Rare things: ask an AI chat, then bring it back

For anything not in the directory, or anything the learner wants more on, we offer **Ask an AI chat about this**.
- Three buttons: **ChatGPT**, **Gemini**, **Claude**. Each opens the service's own site in a new tab.
- We never call AI ourselves, and we send nothing to those services. The learner copies a ready prompt and pastes it there.
- **Adults only** (the learner confirms they are 18 or older, as the free-AI feature already does). It's never shown in the pictures path or on the child path.

**The prompt** is fixed text with the learner's topic and their own answers (level, time, state if given) filled in. It asks the chat to answer under fixed headings:
1. **What it is**, in two sentences.
2. **Is there an official certificate, licence or degree?** Who issues it, and the official website. Or "none, it's an informal skill".
3. **Best free ways to learn it**, up to five, each with its name, who runs it, and its web address. Free only; say if a sign-up is needed.
4. **Steps from where I am** (their level) to being good at it, with rough time.
5. **Safety, rules or costs** to know.
6. **How to check you've learned it.**

**Bringing it back** (optional):
- The learner pastes the chat's answer into **Bring back what you found**. This reuses the existing copy-prompt and paste-reply pattern from *Create with your AI chat*.
- We read only the fixed headings. Nothing runs, and links are shown with their website name, never opened by themselves.
- The result is a **plan card from your AI chat**, clearly labelled **"From your AI chat — not checked by LearningApp"**. AI-written facts about licences and rules are often wrong: in our own FAQ check, 22 of 24 regulated answers were wrong or incomplete. So every credential line says **"Confirm with the official issuer"**, with the issuer's link if the answer gave one.
- From that card, the learner can:
  - **Study it alongside a link**: the companion, as a private learner resource.
  - **Make it into a lesson**: the existing Create flows.
  - **Suggest these sources to us**: the existing resource nominations, moderated. Approved ones join the directory, so the next learner finds them without an AI chat.
- The pasted answer is kept **on the device only**, inside the plan. The learner can delete it, and it never goes to our server unless they suggest a source.

---

## 10. Our own checks, so no outside site is needed

Every step of the interview works with no outside site. Outside tools are optional extras next to ours.

### 10.1 Interest quiz ("What do you like doing?")
- **Source:** the **Oregon Vocational Interest Scales (ORVIS)**, 92 "would you like to…" items in 8 areas: leadership, organisation, helping others, creativity, analysis, hands-on production, adventure, and learning and ideas. They're published on the IPIP site ([items](https://ipip.ori.org/newORVISKey.htm)), whose items are public domain and may be copied, edited or used "for any purpose" without permission ([permission](https://ipip.ori.org/newPermission.htm)).
- **Our version:**
  - About 24 items, three per area, reworded plainly, each with a picture and a spoken label.
  - The same five-face scale.
  - The 8 areas are mapped to O*NET's six interest areas, then to jobs through O*NET's interest scores for each job (§12.2).
- **Labelled "a quick guide, not a test".** A shortened, reworded version isn't validated, and we say so. We don't adapt the O*NET Interest Profiler's own items: its licence treats reformatting as a change, and changes require a validation study.
- **Reuse terms, checked 2026-12-10 (FIO-11).** The IPIP permission page says the pool "has been placed in the public domain" and may be used "for any purpose, commercial or non-commercial", with no need to ask. The ORVIS key page says all 92 items are +keyed and points to Pozzebon, Visser, Ashton, Lee and Goldberg (2010), *Journal of Personality Assessment* 92, 168–174. Recorded in `data/content_sources.json` as `ipip-orvis` (new licence `public_domain`, adapt allowed, no ai_transform). Credit shown with the quiz: "Based on the Oregon Vocational Interest Scales (ORVIS), public-domain items from the International Personality Item Pool (ipip.ori.org). LearningApp chose 24 of the 92 items and reworded them, so this is a quick guide, not a test."
- **Our mapping (FIO-11):** leadership → Enterprising, organisation → Conventional, helping → Social, creativity → Artistic, analysis → Investigative, production → Realistic, adventure → half Realistic, words and ideas → half Artistic and half Investigative. Each area also names its closest interest tiles, so the result can pick tiles on "What do you enjoy?".

### 10.2 The rest
| Check | What it is |
|---|---|
| What matters to me in work | Our six questions (§4.1) |
| The basics: reading, writing, numbers | A short picture-and-sound check inside the pictures path, made from the reading path's adult and youth tracks, plus the Prealgebra short check for numbers. Never called a test, never shows a reading level |
| My level in a goal | The existing short check (diagnostic), or a "Can you do this?" list built from the goal's outline |

**When an outside site fails:**
- If the monthly link check marks it broken, its hand-off card is hidden and ours is offered.
- "It didn't help" offers ours.
- Offline, ours still works.

---

## 11. Which outside sources count

- **Reliable sources:**
  - federal and state government;
  - public universities and community colleges;
  - the official body behind an exam, licence, credential or sport;
  - established nonprofits with named editors (for example LearnFree);
  - open-textbook publishers (for example OpenStax).
- **Not counted:**
  - ad-driven or content-farm sites;
  - paid-only courses;
  - anything that needs payment to learn;
  - affiliate or sponsored placements (`marketing.affiliate_links` stays off and out of ranking).
- **Recording:** each source is recorded in the existing source registry (`data/content_sources.json` and the rights audits) with who runs it and its reuse terms. **Public domain or CC BY / CC BY-SA:** we may copy and ingest. **Anything else:** link only.
- **Checking:** each source carries the freshness label (checked on, checked by: person, AI or automatic, check-by) and is in the monthly official-link check.
- **High-stakes topics** (licensing, health, safety, legal) keep the ingestion plan's T3 rule: link only, and no recommendation claim beyond what was checked.
- **Who adds them:** adding sources is ongoing content work run by the AI sessions. The owner says yes per production run, as with the textbook imports.

---

## 12. Data

### 12.1 Finding jobs by any name
- O*NET 31.0 publishes **Alternate Titles** and **Sample of Reported Titles** for each occupation: "RN" and "staff nurse" both lead to *Registered Nurses*. The licence is CC BY 4.0, already credited in the app.
- Extend `tool/onet_job_words.py` (or a sibling script) to add them to the device asset `assets/onet/…`. It stays pinned, has a `--check` mode in CI, and is read on the device, so **what a learner types never leaves the device**.
- Matching is forgiving: it ignores case and punctuation, matches word starts, and allows one typo in longer words. When nothing matches, show the nearest areas (the tiles) and **Ask us to add this**. We never show "No results".
- **Size budget.** The current job-words asset is 583 KB. Load the alternate titles only when the search opens, and keep the asset under about 1.5 MB, gzipped by hosting. Measure in FIO-1, and trim to the top titles per job if needed.
  - *Measured in FIO-1 (2026-12-10):* O*NET 31.0 renamed the files. Alternate titles are now `job_titles.csv` and interests are `career_interest_types.csv`. Every name for the 923 rated occupations fits in `assets/onet/onet_31_0_job_finder.json` at 1.32 MB (327 KB gzipped), so nothing is trimmed. The "All Other" groups have no interest scores or Job Zone and are left out, as in the job list.

### 12.2 Matching interests to jobs
- O*NET's **Interests** file gives every occupation a score on the six interest areas (RIASEC). It is CC BY 4.0 data, not the Interest Profiler tool, so it can be imported and used. Add the top two areas per job to the same device asset.
- Our ~12 tiles map to interest areas and to our 13 fields in the question map. This lets the interview, and the "tap what you got" report-back, turn picked areas into two or three jobs, sorted by how well they match, then by Job Zone, then by name. The list is **never ranked by pay**.

### 12.3 Already in the app (reused, nothing new to import)
- O*NET occupations, descriptions and Job Zones.
- The SOC↔CIP crosswalk.
- College Scorecard programs.
- CareerOneStop lists (via O*NET OnLine links).
- Licence pathways.
- Readiness checklists.
- The diagnostic ("short check") on the goals that have one.
- The companion and its resource records.
- The pre-reader adult and youth tracks.
- Next steps: Schools & programs, Paying for school, Training & apprenticeships.

### 12.4 What a goal needs first
- Add an optional `needs_first` field to catalog manifests, with values from `{reading, writing, numbers}` plus other goal IDs. For example, CLEP College Algebra needs reading, numbers and Prealgebra.
- The plan card and the goal page show it ("This needs basic reading and maths first"), with **Take a short check** or **Start with the basics**.
- It is never a lock. Learners can always go ahead.

---

## 13. Learners who can't read yet

This section follows the non-reader UI research in the session notes, "Interfaces for non readers", 2026-12-09, by the non-reader UI session. Rule numbers below refer to that report. Final screen design is that session's call. Its answers (§13.6) are folded in below.

### 13.1 Rules we follow
- **Never name the problem.** Not "can't read", "illiterate", "beginner" or a reading level. In one US hospital study, almost half of patients at or below third-grade reading said they felt ashamed. The door is neutral (rules 2, 31).
- **Speech out, taps in.** After the first tap, each screen speaks one short instruction once, with the action last ("To choose, tap the picture"). One **hear-it-again** speaker stays in the same place on every screen. No speech recognition and no typing (rules 15, 16).
- **At most three big picture choices per page plus More, all visible without scrolling.** Never menus inside menus. Targets are at least 64 px tall and nearly full width, and about 2 cm on the child path (rules 10, 28).
- **Few words, all hearable.** Every picture and every visible word speaks when touched. Numbers are fine (rules 17, 25).
- **Every tap gets a sound and a visible change.** Nothing can break, and every step can be undone (rules 18, 36).
- **Browser speech needs a first tap.** The tap into the pictures path unlocks it. After a reload, show a big "tap to hear" speaker (rule 22).

### 13.2 "The basics first, then your goal" (inside the pictures path)

The non-reader UI session's design, which reuses what it built (`WhoIsLearningScreen` at `/literacy/who`, `FoundationalLiteracyScreen` at `/literacy`, `LiteracyHubTile`, `GrownUpGate`, `preReaderProvider.speak`):
- **Who is it for** is already answered by `/literacy/who` (grown-up or child). Never ask again; read `preReaderProvider.track`.
- **"What do you want to do?"** is a page in the pictures path, reached from the start screen's More page or as a tile. Never a separate door.
  - At most **three pictures per page plus More**. It's spoken once on arrival: "What do you want to do? Tap a picture."
  - Every tile has a corner speaker that names it without opening it.
  - Adult examples, page 1: drive (car), money (cash), health (medicine). More: cook (pan), care for people (hands and heart), help my child (adult and child), read letters and forms (envelope), work safety (vest).
  - **The child path skips this question** and goes straight to the basics.
- **The basics first, then your goal.** After a goal picture, one page shows two pictures side by side, the basics (book, "Aa") and the goal, joined by a big arrow. It's spoken: "First letters and sounds, then driving. To start, tap the book."
  - The book is the primary tile, but the goal tile stays tappable. The goal is never locked (Direct Access Rule).
  - Where a goal works without reading, the voice says so and the goal tile is primary instead.
- **The result is the start screen**, not a text plan card. The chosen goal shows as **Carry on**, with the basics first. Numbers are fine ("1 of 3").
- **Pictures and sizes:** Material icons (no emoji, which pull about 430 KB of fonts on web), in the reading path's paper colours, in big rounded tiles. One short label under each picture for helpers. Main tiles at least 64 px tall, child tiles at least 120 px (about 2 cm). No scrolling on a 375×667 phone.

### 13.3 Never in the pictures path
- No search box, no free text, no typing. Choose from pictures only.
- No outside links on the child path at all. On the adult path, only through the helper menu, with a spoken "This opens another website. Ask your helper."
- No "can you read?", no reading level, no "beginner", anywhere.
- No more than three choices per page; no scrolling, swiping, long-press or double-tap.
- No speech on open on any screen readers share. Speech on open only inside the pictures path, after a tap.
- No text-only result, and no "didn't help" form with words. Feedback is by picture taps (thumbs up or down, with speech), if at all.
- No AI-chat hand-off, no pay figures.
- **Not a gate:** the pictures path stays one tap from Learn without answering anything.

### 13.4 Helpers
- The helper line "Helping someone? Let them choose." sits on `/literacy/who` (rule 32).
- A **Now it's your turn** hand-over moment after any helper part (rule 33).

### 13.5 Children
- The child path never leaves the app and never shows pay.
- Anything outside sits behind `GrownUpGate` (spoken "Ask a grown-up to help", then typing a number written in words). This matches the next-steps rule that children's profiles get none of the job material.
- Progress is shown with things, not bars (rule 30).

### 13.6 Source of these rules
- The non-reader UI session's note of 2026-12-09 (session notes, `figure-it-out/NON-READER-INPUT.md`).
- Its research, `docs/ui/accessibility/non-reader-research.md`, with 37 rules. That branch merged (#608, #611, #619), and FIO-5 is built on its widgets (2026-12-10).

---

## 14. Always there: entry points and saved plans

**Your plans**
- Kept **on the device** (like the résumé), for visitors, guests and signed-in learners.
- Each plan holds the answers, the plan card, any pending hand-off and its progress (which step is done). A learner can have several, and can rename or delete each one.
- Shown in Library → Your learning as a **Your plans** row, next to Résumé.
- Account sync is a possible later step. It needs its own privacy review and isn't in v1.

**Ways in (the switch on)**

| Where | What | UI rule to update |
|---|---|---|
| Learn, empty | **Help me figure it out** (as today, the tonal button) | `docs/ui/learn.md` §5.1A |
| Learn, with goals | Goal switcher: **+ Help me choose something** | `docs/ui/learn.md` (switcher), `navigation.md` (Learn stays "one primary action") |
| Library | A **Help me choose** card at the top of Discover | `docs/ui/library.md` |
| Goal page | **Is this right for me?** (starts at Step 3) and **What does this lead to?** | Goal page rules |
| Job page, field sheet | **Help me choose** (starts at 3.4 C or B, pre-filled) | Career explorer rules |
| Help (?) | Topic "Choosing what to learn" | `lib/data/help_topics.dart` |
| Pictures path | A **What do you want to do?** tile or More page inside it (never a door into the text interview) | Non-reader rules |

The UI rules change in the same PR as the code (docs/ui are the current design, not locked).

---

## 15. Build steps

| Step | What | Size | Switch |
|---|---|---|---|
| **FIO-0** ✅ 2026-12-09 | **Dead-end fixes, now.** 1. Today's screen hides answers whose Library list would be empty. 2. No **Start Learning** or **Outline** on goals with no topics; show "Not built yet" instead, on job pages and everywhere else. 3. "I know my goal" search also finds jobs (exact and word-start on titles we have) and opens the job page. 4. Fix the field sheet's one-letter-per-line text and hide raw codes | S | None (bug fixes) |
| **FIO-1** ✅ 2026-12-10 | Data: alternate titles and interest scores in the device asset (§12.1, §12.2), with credit line and `--check`; the tile→interest→field map; `needs_first` in manifests (§12.4); the question map file and validator (§3.8). *Built:* `tool/onet_job_finder.py` and its asset, with today's job search using the other names; tiles in `content/figure_it_out/question_map.json`, checked by `tool/verify_figure_it_out.py` in CI; `needs_first` in the schema and nine manifests, copied into version metadata at the next ingest. The two OpenStax book manifests are generated by `tool/import_open_textbook.py`, so they wait for its next run | M | — |
| **FIO-2** ✅ 2026-12-10 | The read-and-tap interview: Steps 1–4, the plan card, endings 5.1 and 5.2. Replaces today's screen when the switch is on. *Built:* `lib/screens/learn/figure_it_out_interview.dart` follows the question map; the engine and plan card are plain Dart (`lib/models/goal_finder/interview.dart`, `plan_card.dart`); the switch key, seed row (`20261213400000`, OFF) and a pgTAP check that nothing about it is on the server. Until FIO-4, "Not sure" at the directions ends on the plan card's best options; until FIO-9, **Start here** is our goal or the job page; until FIO-3, plans aren't saved; until FIO-6, the no-lessons ending offers Library and **Make your own**. *Browser walk fixes:* job ideas mix lengths of training; "Why this fits" quotes only what it's for or what they need (questions marked `purpose` in the map), never "My child" or an age | M–L | `learning.goal_finder` OFF |
| **FIO-3** ✅ 2026-12-10 | Your plans on the device, and all the ways in (§14), with the UI rule updates. *Built:* **Save this plan** on the plan card keeps the answers, the plan as shown and the ticked steps in **Your plans** (`/your-plans`: open, rename, delete; at most 20; SharedPreferences per account, removed by Delete my account; no server, sync or analytics). Changing an answer updates the saved plan. Ways in, all behind the switch: Library row and Discover card, the goal switcher's **+ Help me choose something**, a goal page's **Is this right for me?** (Step 3) and **What does this lead to?** (new map question `d_leads_jobs`, the goal's linked jobs, then `d_fit_level`), a job page's and a field sheet's **Help me choose** (pre-filled, §3.1), and the Help topic **Choosing what to learn**. Back from a run opened part-way returns to that page. The pictures-path way in moves to FIO-5 (picture-only, never this interview). New words below need the owner's yes before switch-on (§18.3). *Browser walk 2026-12-10 (guest and signed in, switch on in a throwaway stack):* the goal's linked jobs now show each linked job's own O*NET entry (its specialties only when it has none), Back on a plan opened from Your plans goes back there, and Your plans opened by link has Back to Library | M | same |
| **FIO-4** ✅ 2026-12-10 | Deep dives and hand-off cards, the four ways back, the pending hand-off (§4). *Built:* the question map has three new parts, checked by `tool/verify_figure_it_out.py`: `area_tiles` (the six areas, for tapping back), `deep_dives` (the §4.1 table, each with the questions whose **Not sure** offers it) and `hand_offs` (eight cards: Interest Profiler, My Next Move, the Occupational Outlook Handbook, CareerOneStop's Local Training Finder and License Finder, Apprenticeship Finder, Federal Student Aid, and BLS career exploration for the helper), each with who runs it, one to three steps, what to bring back, its way back and its freshness dates; every link was opened in a browser on 2026-12-10, and they join the weekly `tool/check_external_links.py`. Where there is something to dig into, **Not sure** first offers the best few options, **Help me dig into this** or **Keep going without it**; a run that ended on a Not sure offers it above the plan. The model is plain Dart (`lib/models/goal_finder/deep_dive.dart`: what can be offered, areas to tiles, putting what they bring back into the run); the screens are in `lib/widgets/goal_finder/`. The pending hand-off is one SharedPreferences entry per account (or guest), removed by Delete my account; Learn and the saved plan ask "What did you find?" on one visit. A child's run offers only the helper's card. Our own checks (FIO-11) plug in by id (`ownCheckRoutes` in the interview): **What field or job suits me** offers the quick quiz next to the official site, and its tiles answer "What do you enjoy?"; **My level** offers "Can you do this?" once a goal is picked. **What matters to me in work** stays hidden until we have a check of our own for it. Not yet: "If the link check marks it broken, the card is hidden" is a `broken: true` field set by hand after a failed check (no server status); no analytics counts (§16 allows them later) | M | same |
| **FIO-5** ✅ 2026-12-10 | The book picture answer and speaker on the interview; the picture-only "What do you want to do?" and "basics first, then your goal" inside the pictures path (§13), on the non-reader redesign's widgets once its branch is merged. *Built:* the Step 1 book answer is the Learn card's open book (`BookPictureAnswer`, a Material icon in the reading path's paper colours, same size and place as the other answers, the path's tap sound); the app bar's speaker (`InterviewSpeaker`, the pictures path's own `PicturePathSpeaker`) reads the screen when tapped: the question as shown, each answer by its spoken label from the map, then the lines and buttons under it, leaving out the states list and emoji; it never speaks by itself, turns into Stop while talking, and stops when the screen closes. Inside the pictures path, grown-ups only: **My goal** first on the start screen's More page opens `/literacy/want` (three pictures a page and More: drive, money, health / cook, care for people, help my child / letters and forms, work safety), spoken on arrival with corner speakers, highlight, tap sounds and the calm re-prompt. A picture leads to "the basics first, then your goal": the book ("Aa") and the goal side by side, an arrow between, numbered 1 and 2, the first step filled; money and work safety work without reading and come first. Either tap keeps the goal on the device (`pre_reader_goal`; no server, cleared by Delete my account) and opens it from the start screen underneath (or `/literacy?open=basics` / `open=goal` when the question was opened by link; the first try comes before that step, not before My goal), which then shows the basics and the goal as steps 1 and 2 with a spoken line naming both; the helper menu can remove it. The child path never sees the question. Both tracks get **The basics** on the More page, opening FIO-11's basics check. New words in §15.4 | M–L | same |
| **FIO-6** ✅ 2026-12-10 | **Ask us to add this** (§5.4): gated RPC, rate limits, owner review list, priority-score feed, report-back for signed-in learners; linking made content back (§5.3). *Built:* migration `20261213540000` seeds `content.goal_finder_requests` OFF and adds three private tables: needs (the owner's list: a job by O*NET or SOC code, a field by CIP code, a public goal, the picked tiles, or the search words; repeats counted), requests (only the words, at most 120 characters with no links, and the path, at most 200; no account for visitors, no device id or IP; guests' and signed-in learners' accounts for the limits, deleted with the account) and links (what was made). `ask_us_to_add_this` checks the switch first, then 10 a day per account, 50 a day from all visitors together, and thanks without counting when the same account asks for the same open need again. `get_my_goal_finder_requests` (signed-in learners only) and `get_goal_finder_made_for` return nothing while off. Admin only, with the switch on or off: `get_goal_finder_request_review` (most asked first; requests, accounts, visitor requests, last 30 days, the paths people came from; never who), `decide_goal_finder_need` (planned, not for now, reopen) and `link_goal_finder_need` / `unlink_goal_finder_need` (a public goal, a public lesson or a catalog record id; linking marks it made). pgTAP `goal_finder_requests_test.sql` (70 checks: bypass attempts with the switch off, the gate before any table, limits, review list without ids, linking, report-back, account deletion); `goal_finder_flag_test.sql` allows exactly these objects. App: `lib/widgets/goal_finder/ask_us_to_add_this.dart` on the plan card's no-lessons ending (nothing at all while off), a job page with nothing to study, a goal page with no lessons and a field sheet (only while on); "Added since someone asked" shows what was linked for that need, the next person included. Settings › **Things you asked for** (`/settings/asked-for`, signed-in only) and a one-time message when a request is added (`GoalRequestReportBack`, the FR-6 pattern). The owner's list is `/admin/goal-requests`; **Copy for a research file** gives an `internal_demand` observation for `data/research/opportunities/`, which is how repeats feed the ingestion plan's priority score (v1.2 §4.1, §4.3). This browser remembers which needs it asked for (one SharedPreferences entry per account or guest, removed by Delete my account). No analytics. New words in §15.8 | M | new `content.goal_finder_requests`, on in `20261213560000` (owner's yes 2026-12-11) |
| **FIO-7** ✅ 2026-12-10 | Friendlier job pages: plain words in place of SOC, CIP and "Job Zone" on the occupation page and explorer list, with codes kept in a details line. Pay appears when GJ-4 lands. *Built:* the words are in `lib/models/goal_finder/job_page_words.dart`; the occupation page (`occupation_detail_screen.dart`) and the explorer (`taxonomy_explorer_screen.dart`: job list, filters, fields of study and search) switch to them only while the switch is on. Job Zone becomes **How much preparation it needs**: how much, the plan card's "Usually takes … to get into." and what people in the job usually have, from O*NET's Job Zone notes; a job with no Job Zone says so (it used to say "Standard Preparation Level") and is not listed under "A year or less". The SOC code, Job Zone number and CIP codes stay in small details lines. No pay (GJ-4). No migration. Also fixed for everyone: the page's level label ran past the edge on a phone. New words in §15.6 | M | `learning.goal_finder` |
| **FIO-9** ✅ 2026-12-10 | **Best free ways** (§6), starting with Modern States first on every CLEP goal (§6.4): one ranked list on the goal page and plan card, with our lessons scored alongside outside courses, near the top; paid resources removed from the list; the "why" line; "no boost field" test extended to our own content. *Built:* `lib/models/companion/best_free_ways.dart` ranks free ways only: exam fee paid, then coverage of the outline, then who made and checked it, then practice, then captions; on a full tie the outside course first. Ours is scored from the goal's public Coverage Matrix (objectives taught; practice or checks; how it was made). `BestFreeWaysCard` replaces Start Learning (kept as our entry's button) and hides Other ways to study this; the plan card's **Start here** is the top entry, and a child's plan leaves out 13+ courses. New catalog fields `publisher_kind`, `min_age`, `pays_exam_fee` (checked, sourced). Modern States records and maps for CLEP College Algebra (19 of 20 objectives; rational functions not in its module list) and Introductory Psychology (all 25), read from the course pages and FAQ in a browser on 2026-12-10, $97 from College Board; **approved 2026-12-10** by an independent AI review (claude-sonnet-5-5, two passes: the not-covered fee wording now says "any test centre or remote proctoring administration fee", and five map matches were added or lowered; evidence `data/external_resources/reviews/2026-12-10_modern-states-clep.json`). Approved, they also show in **Other ways to study this**, which is on. Seed `20261213430000` (OFF) and a pgTAP check that no ranking lives on the server. **Turned on 2026-12-10** in `20261213480000` (owner: "Yes, turn on") | M | new `content.free_first_ranking`, **ON** since 2026-12-10 (the current card stays when off) |
| **FIO-10** | **Topic directory** (§7), in waves: jobs and programs (already imported), then life tests and school (built 2026-12-11), then skills, hobbies and sports (built 2026-12-11). Files under `data/directory/`, validator in CI, gaps on the owner's review list | L (content, ongoing) | `learning.goal_finder` |
| **FIO-11** ✅ 2026-12-10 | **Our own checks** (§10): the ORVIS-based quick interest quiz, the basics check, the self-check list from an outline; fallback when an outside site is down. *Built:* the quiz `/figure-it-out/quiz` (`interest_quiz.dart`: 24 reworded ORVIS items, three per scale, five faces, scored on the device into areas, interest tiles and jobs by O*NET interest scores, one per length of training, quickest first, none for a child), offered under "What do you enjoy?" as **Not sure? Try a quick quiz**, whose **Use these** picks the tiles; "Can you do this?" `/figure-it-out/self-check/<goal>` (`self_check.dart`: the outline's parts, or one tick per topic past 30, then **Start with** the first "Not yet"), added to the plan card at "I know a little", "I've done some" and "I'm close", with the goal's short check offered first where it has one; the basics check `/literacy/basics-check` (`basics_check.dart`: three sounds from the learner's track, three letters, three numbers; ends on the book or "Carry on", never a score or level; grown-ups who miss only numbers get a helper line to Prealgebra); the fallback rule `our_checks.dart` (`outsideOrOurs`: an outside card shows only when not marked broken, online, not "It didn't help" and not a child's plan; ours is always offered) for FIO-4's hand-off cards to follow. ORVIS recorded in the source registry (§10.1). Nothing is stored or sent. The pictures path links to the basics check from its More page (**The basics**, added with FIO-5). New words in §15.5 | M | `learning.goal_finder` |
| **FIO-12** ✅ 2026-12-11 | **Ask an AI chat** (§9): the fixed prompt, three links, the paste-back reader for the fixed headings, the "not checked" plan card, routes to the companion, Create and nominations. Adults only. *Built:* **Ask an AI chat about this** under every adult plan card opens `/figure-it-out/ai-chat` with the topic (the picked job or goal, else what they searched for), their level and state in the URL fragment. The page asks "I'm 18 or older" once per account on this device, then: the topic (editable), **Copy the words** (the fixed prompt, `AiChatPrompt` in `lib/models/goal_finder/ai_chat_answer.dart`), **ChatGPT** / **Gemini** / **Claude** (each opens its own site in a new tab), and **Bring back what you found**. `AiChatAnswer.read` reads only the six fixed headings, however the chat marks them (`#`, bold, numbered or a trailing colon); text before the first heading is left out; at most 12 lines a part, 400 characters a line, five free ways, 20,000 characters in all; only `https` links survive, cleaned of tracking, shown by their website's name and opened only when tapped. The card says **From your AI chat — not checked by LearningApp**, which parts were missing, and **Confirm with the official issuer** on the licence part unless it says there is none and names nobody. Each free way with a link has **Open *site*** and **Study it alongside** (the companion's add-from-a-link form, behind its own switch); **Suggest one to us** is a note pointing to the companion's existing **Suggest this for other learners** (a nomination needs a saved resource, and keeps its own gate); **Make it into a lesson** opens Create (with the topic when *Create with your AI chat* is on). The pasted answer is kept per topic in SharedPreferences (at most 10, removed by **Delete what I pasted** and by Delete my account). Not on a child's run, never on a child's profile, never in the pictures path. Seed `20261213530000` (OFF) and a pgTAP check that nothing about it is on the server. New words in §15.7, approved 2026-12-11 | M | new `learning.ai_chat_handoff`, seeded OFF; on in `20261213550000` (owner's yes 2026-12-11) |
| **FIO-13** ✅ first wave live 2026-12-11 (#634) | **Sources** (§8, §11): record each source with its reuse terms, add the first copyable ones (USCIS civics, CFPB money, MedlinePlus health) through ingestion (GJ-7). *Built:* `data/content_sources.json` records USCIS, CFPB and MedlinePlus with the terms page quoted, the date checked, `may_copy`, `link_only` and the credit line; MedlinePlus's copyrighted encyclopedia, drug pages and images are separate link-only entries. The full terms, each page used, its date and its third-party check are in `data/rights_audits/2026-12-11_fio13_public_domain_sources.json`; `tool/ci/verify_content_sources.py` now checks the reuse fields and `metadata.also_uses`. Three manifests: `content/uscis_civics_2025.yaml` (the official 128 questions word for word, pinned to `data/source_texts/uscis-civics-2025-m1778.json` and checked by `tool/tests/test_uscis_civics_manifest.py`; answers that change with elections are taught, never graded), `content/credit_reports_and_scores.yaml` (CFPB, graded) and `content/everyday_health_and_safety.yaml` (MedlinePlus, teaching only, tier T3). Independent AI review: `data/external_resources/reviews/2026-12-11_fio13-sources.json`. New words in §15.10, approved 2026-12-11 ("Approve and load"); the three courses are published in production and get their subjects in `20261213570000` (civics under Civic and Community Literacy, credit and health under Practical Life Skills, the subjects the Library's Life Milestones page lists). | L (content, ongoing) | per-goal publishing as today |
| **FIO-8** ⏭ 2026-12-11 | Walk with real people before switch-on: two or three family members including someone who can't read well, a parent with a child, and a guest and signed-in walk of every Step 1 card at phone and desktop width. **Replaced as the gate by the owner's yes** ("I approve switch on", 2026-12-11, confirmed as "Turn on after FIO-4 merges"); `learning.goal_finder` turned on in `20261213510000` after the web release carrying FIO-4. The walk is still worth doing with the switch on | — | Owner's yes to turn on (given) |

#### 15.1 New words in FIO-3 (approved 2026-12-11, switch on)

Approved by the owner as built ("I approve switch on", 2026-12-11, confirmed as "Turn on after FIO-4 merges"); `learning.goal_finder` goes on in `20261213510000`.

- Plan card: **Save this plan**; "Saved in Your plans, on this device. Tick each step when you do it."; snackbar "Saved in Your plans, on this device only. Find it in Library."
- Your plans: title **Your plans**; "Kept on this device only. Anyone who uses this browser can see them."; "No plans yet. Answer a few questions and save the plan."; "*n* of *m* steps done · Last changed *date*"; **Rename** / **Delete**; "Rename this plan"; "Delete this plan?" / "*name* will be removed from this device." / **Keep it** / **Delete**; "Your plans are not available right now."
- Library: row **Your plans** ("Plans you save from Help me figure it out" / "*n* plans, on this device"); card **Help me choose**, "Not sure what to learn? Answer a few taps and get a plan."
- Learn's goal switcher: **Help me choose something**. Goal page: **Is this right for me?**, **What does this lead to?**. Job page and field sheet: **Help me choose**.
- Question `d_leads_jobs`: "What can it lead to?" (spoken: "Here are jobs this can lead to. Pick one to see what it takes, or skip."); when none: "We don't know which jobs this leads to yet. Skip, and the plan shows what you can do with it." `d_fit_level` uses the approved level wording.
- Help topic **Choosing what to learn** (summary and body in `lib/data/help_topics.dart`).

#### 15.2 New words in FIO-9 (approved 2026-12-10, switch on)

The owner approved these words on 2026-12-10 ("approve FIO-9 wording") and then said to turn the switch on ("Yes, turn on"); `content.free_first_ranking` goes on in `20261213480000`. It is a goal-page feature and does not wait for FIO-8, which gates `learning.goal_finder`.


- Goal page card: **Best free ways to learn this**; "Free ways only. Ours are listed on the same measures as the rest, and nobody pays to be here."; **Best free way** (over the first entry); **LearningApp lessons**; **Open (leaves LearningApp)**, **Use this**, "In your list", **Start Learning**.
- Why lines, joined with " · ": "free course", "pays the $*fee* *exam* fee when you *condition*", "*what* not covered", "covers about *n*% of this goal", "free", "free sign-up" or "free sign-up, *age*+", "no sign-in", "has practice for most of it" / "has practice for some of it", "captions".
- Who checked it: "Checked *date* by AI." or "by a person.", then "Not affiliated with *publisher*."; ours: "LearningApp's own lessons." or "…, written with AI." / "…, written with AI, some not reviewed yet." / "…, some not reviewed yet."
- When weak or empty: "Nothing free covers most of this yet."; "We haven't found a free way to learn this yet."; ours unscored: "free · no sign-in · how much they cover isn't known right now".
- Plan card: **Start with *title* from *publisher***, with the first three why items (the first letter a capital) and "It's first on the *goal* page, with the other free ways."
- Catalog values: Modern States `condition` "pass the course" and `not_covered` "any test centre or remote proctoring administration fee".

#### 15.3 New words in FIO-4 (approved 2026-12-11, switch on)

Approved by the owner as built ("I approve switch on", 2026-12-11, confirmed as "Turn on after FIO-4 merges"); `learning.goal_finder` goes on in `20261213510000`.

- At **Not sure**: "Not sure? That's fine." / "Pick what would help."; **Show me the best few options**; **Help me dig into this** ("About 10 minutes"); **Keep going without it**. Above a plan that ended on a Not sure: **Not sure? Help me dig into this (about 10 minutes)**.
- Deep dive: "What are you unsure about?"; **Other ways to dig in**. The topic and option labels are in `content/figure_it_out/question_map.json` under `deep_dives` (for example "What field or job suits me", "Quick (here, about 5 minutes)", "Official (Department of Labor site, about 10 minutes)", "Schools and programs (here)", "The short check for *goal* (here)").
- Hand-off cards: each card's `name`, `about`, `steps`, `bring_back` and `spoken` under `hand_offs` in the question map; the headings "What to do there" and "What to bring back"; **Go there** and "Opens in a new tab. This page waits for you here."
- The six areas under `area_tiles` (the official names, each with a plain line such as "Helping, teaching and caring for people").
- Coming back: "I'm back: what did you find?" / "From *site*."; "Tap your top areas: one to three." (or ": one."); "Tap what they liked: one to three."; "Pick the job you liked from our list." / "Pick what you found from our list."; "Type a job" / "Type its name"; **Continue**; **Carry on**; **I didn't finish**; **It didn't help**; **Open *site* again**; 'Nothing matches "*words*" here yet. Try other words, or tap It didn't help.'; snackbar "Saved on this device. We'll ask about *site* next time."
- On Learn and Your plans: "You went to *site*. What did you find?"; **Pick what I found**; the cross's tooltip "Dismiss".

#### 15.4 New words in FIO-5 (approved 2026-12-11, switch on)

Approved by the owner as built ("I approve switch on", 2026-12-11, confirmed as "Turn on after FIO-4 merges"); `learning.goal_finder` goes on in `20261213510000`.

- Interview: the speaker's tooltip **Read this aloud** (and **Stop** while it talks, as in the pictures path). It reads only words already on the screen or already approved in the question map.
- Pictures path, More page: **My goal**, spoken "Something you want to do, like driving or money."
- "What do you want to do?", spoken on each page: "What do you want to do? Tap a picture." Labels and corner speakers:
  - **Drive** "Driving: road signs and the driving test."; **Money** "Money: coins, bills and the cash machine."; **Health** "Health: medicine labels and first aid.";
  - **Cook** "Cooking: keeping food safe."; **Care for people** "Caring for people: first aid and medicine."; **Help my child** "Helping your child: read stories together.";
  - **Letters and forms** "Letters and forms: write your name and address."; **Work safety** "Safety at work: safety gear and warning signs."
- "The basics first, then your goal": the book's label **Letters**, spoken "Letters and sounds."; spoken as it opens, for a goal that needs reading: "First letters and sounds, then *driving*. To start, tap the book."; for money and work safety: "You can start *money* now, with pictures and numbers. Letters and sounds can come next. To start, tap *the money*." (*the safety picture* for work safety).
- Start screen with a goal: "First letters and sounds, then *driving*. To carry on, tap the big picture." or "First *money*, then letters and sounds. To carry on, tap the big picture."; the numbers 1 and 2 on the two pictures.
- Helper menu: **Remove the goal picture**.
- More page, both tracks: **The basics**, spoken "Pictures and sound: letters, sounds and numbers." (FIO-11's line for its card), opening FIO-11's basics check.
- Which goals count as working without reading (money, work safety) is also the owner's call.

#### 15.5 New words in FIO-11 (approved 2026-12-11, switch on)

Approved by the owner as built ("I approve switch on", 2026-12-11, confirmed as "Turn on after FIO-4 merges"); `learning.goal_finder` goes on in `20261213510000`.

- Interview, under the interest tiles: **Not sure? Try a quick quiz (about 5 minutes)**.
- Quiz page **What do you like doing?**: "A quick guide, not a test"; "24 short questions, about 5 minutes. For each one, pick how much you would like it." (or "they would like it") "There are no right answers."; "The answers stay on this device and are gone when you leave."; **Start**; "*n* of 24"; "Would you like to" / "Would they like to"; **Hear it**; **Skip this one**.
- The 24 items: Lead a group of people · Plan a budget · Look after people who are sick · Paint or draw · Solve hard puzzles · Fix cars or machines · Play sports and compete · Read lots of books · Win people over to an idea · Keep careful records · Help people learn new things · Write songs or stories · Do science experiments · Build things out of wood · Camp and find your way in the wild · Learn other languages · Make decisions that affect many people · Make schedules and keep to them · Comfort and support people going through a hard time · Design how a website looks · Write a computer program · Grow plants or flowers · Keep people safe, like a police officer · Translate for people who speak another language. Spoken: "Would you like to *item*?"
- The five faces: Not at all · Not really · Not sure · I'd like it · I'd love it.
- Result: "What you seem to like" / "What they seem to like"; "A quick guide from the answers, not a test. You choose what to do with it."; the eight areas: Leading and persuading people · Organising, planning and keeping records · Helping and caring for people · Making art, music and designs · Working things out: science, numbers and computers · Making, fixing and growing things · Action, sport and the outdoors · Words, books and languages; **Jobs that fit these** (with the approved "Takes … to get into."); **Use these: *tiles***; "Nothing stood out this time. That is fine: pick from the pictures yourself instead." (or "yourselves"); **Pick from the pictures**; **Answer again**; the credit line in §10.1.
- Switch off on these pages: "This is not available right now."
- "Can you do this?": plan step **Can you do this? Tick what you know in *goal*** ("A quick list from its outline, to see where to start. Your own word, kept on this device."); page "For each one, tap Yes if you can do it now. Your own answer is enough: this is not a test, and it stays on this device."; card "This goal has a short check" / "It asks a few questions and finds your gaps for you."; **Yes** / **Not yet** / **Not sure**; **See where to start**; "Start with" *topic* or "You said you can do all of it"; "You said you can do *n* of *m*."; "Review keeps it fresh, and the goal page shows what it can lead to."; "You can skip ahead past"; "This is your own word, not a test: the lessons and checks show how it's really going."; **Open *goal*** / **Open the goal**; "This goal has no outline to tick yet. Its page shows what there is."
- Basics check (spoken): "Which picture starts with mmm? Tap the picture." (also "sss", "fff"); "Tap the letter B." (M, E); "Tap the number 7." / "Tap the number 12."; "How many? Tap the number."; choices say their picture's name from the reading path, "Letter *X*" or the number; "Letters and sounds first. To start, tap the book."; "Well done. To carry on, tap the arrow."; tiles **Letters and sounds**, **Carry on**; helper lines "For a helper: this only finds where to start. It is not a test." and "For a helper: Prealgebra has a short check that goes further with numbers."
- For FIO-4's hand-off cards: **Quick (here, about 5 minutes)** ("Our own short quiz. A quick guide, not a test."), **Can you do this? (here)** ("Tick what you can already do in the goal's outline."), **The basics (here)** ("Pictures and sound: letters, sounds and numbers.").

#### 15.6 New words in FIO-7 (approved 2026-12-11, switch on)

The owner approved these words as written on 2026-12-11 ("Yes, approve them", typed in the figure-it-out session). `learning.goal_finder` has been on since 2026-12-11, so they go live when FIO-7 merges.

- Occupation page: title **About this job**; details line "Job code (SOC) *code* · O*NET Job Zone *n*" (the Job Zone part only when known); **What you'd do** (in place of "Official Description").
- **How much preparation it needs**, then by Job Zone 1–5: "Needs little or no preparation" · "Needs some preparation" · "Needs a fair amount of preparation" · "Needs a lot of preparation" · "Needs a great deal of preparation"; the approved line "Usually takes *a few months or less* / *a few months to a year* / *1 to 2 years* / *about 4 years* / *more than 4 years* to get into."; and what people usually have: "Some ask for a high school diploma or GED. You learn on the job." · "Usually a high school diploma or GED, then training on the job." · "Usually a training course, an apprenticeship, work experience or a two-year (associate) degree." · "Most need a four-year (bachelor's) degree, but some don't." · "Most need more study after a four-year degree, such as a master's, a doctorate, or a law or medical degree."; no Job Zone: "We don't know yet how much preparation this job needs."
- **Fields of study for this job**; "Federal data links these fields of study to this job:"; "Field code (CIP) *code*"; "No field of study is linked to this job yet."; the note "These links come from federal data (NCES and BLS). Studying a field does not guarantee the job."
- Explorer: tabs **Jobs** and **Fields of study**; filters **Any preparation**, **A year or less**, **1 to 2 years**, **About 4 years**, **More than 4 years**; "No jobs need that much preparation here."; "No fields of study to show."

#### 15.7 New words in FIO-12 (approved 2026-12-11, switch on)

The owner approved these words as written, and the turn-on, on 2026-12-11 ("Approve and turn on", answering "Approve FIO-12's 'Ask an AI chat' words?" in the LearningApp session). `learning.ai_chat_handoff` is turned on in `20261213550000`, deployed only after the web release that carries #631 is live.

- Plan card (adults only): **Ask an AI chat about this**.
- Page title **Ask an AI chat**. "For anything we don't cover yet, or to find out more. Copy these words into an AI chat, then bring back what it says if you like. We never send anything to the AI chat: you copy and paste it yourself."
- Age: "AI chats are for grown-ups" / "ChatGPT, Gemini and Claude are for people 18 or older." / **I'm 18 or older** / **Go back**.
- **1. Copy these words**; field "What do you want to learn about?"; **Copy the words**; "Copied. Paste them into the AI chat." / "Couldn't copy. Open "See the words" and copy them yourself."; **See the words**.
- **2. Open an AI chat and paste them in**; **ChatGPT**, **Gemini**, **Claude**; "Opens in a new tab. This page waits for you here. Or use any other AI chat you like. Each has its own rules, including age limits. Never paste passwords or ID numbers into it."
- **3. Bring back what you found (if you like)**; "Paste the chat's whole answer here"; **Read the answer**; "Paste the chat's answer first."; "We couldn't find the six headings in this. Copy the words again, ask the chat to keep the headings, then paste its whole answer."; "What you paste is kept on this device only, until you delete it. Nothing is sent unless you suggest a source to us."
- **The prompt** (fixed; *topic*, *level* and *state* filled in, lines left out when not given):

  > I want to learn: *topic*. / Where I am with it now: *level*. / I live in *state*, in the United States.
  >
  > Please answer under exactly these six headings, in this order, with nothing before the first heading:
  > ## 1. What it is — In two sentences.
  > ## 2. Official certificate, licence or degree — Is there an official certificate, licence or degree for this? If there is, who issues it and their official website. If there is none, write "None, it's an informal skill".
  > ## 3. Best free ways to learn it — Up to five, one per line, like this: - Name | Who runs it | https://web.address | Sign-up: yes or no. Free only: leave out anything that costs money. Say if a sign-up is needed.
  > ## 4. Steps from where I am — Numbered steps from where I am now to being good at it, each with a rough time.
  > ## 5. Safety, rules or costs — What to know about safety, rules or costs.
  > ## 6. How to check I've learned it — How I can check that I've really learned it.
  >
  > Use plain words and keep it short. Only give web addresses you are sure are real.

  (With no topic: "I want to learn: something new.")
- The card: **From your AI chat — not checked by LearningApp**; "AI chats often get licences, rules and costs wrong. Check anything important with the people who run it."; "We found *n* of the 6 parts. Not in the answer: *parts*."; "The answer was very long, so we read only the start."; the six part names as shown: What it is · Official certificate, licence or degree · Best free ways to learn it · Steps from where you are · Safety, rules or costs · How to check you've learned it; **Confirm with the official issuer.**; **Open *site***; "Run by *who* · *site* · sign-up needed / no sign-up" or "no web address given"; "The answer named no free ways."; **Study it alongside**; "Suggest one to us: use Study it alongside, then tap "Suggest this for other learners" on it. If the maintainers approve it, the next learner finds it without an AI chat."; **Make it into a lesson**; **Delete what I pasted**; "Deleted from this device."; "Couldn't open it, so the link was copied."
- Switch off or a child's profile: "This is not available right now." (FIO-11's line) and **Browse Library →**.

#### 15.8 New words in FIO-6 (approved 2026-12-11, switch on)

The owner approved these words as written, and the turn-on, on 2026-12-11 ("Approve FIO-6 words and build its turn-on", in the figure-it-out session). `content.goal_finder_requests` is turned on in `20261213560000`, deployed only after the web release that carries #632 is live.

- Button **Ask us to add this**. While `content.goal_finder_requests` is off nothing about it shows anywhere (no greyed-out button: `learning.goal_finder` is already on, so a dead control would reach every learner).
- Before sending: **Ask us to add this?**; 'We keep only these words: "*words*"'; "And where you asked from: *path*" (the path is built from words already on screen, for example "job page → Registered Nurses" or "Help me figure it out → job → Registered Nurses → *purpose answer*"); "Nothing else about you."; signed in: "We'll tell you here when it's added, in Things you asked for."; **Cancel** / **Send**.
- After: "Thanks. It's on our list."; "You already asked for this. It's on our list."; "Too many requests today. Try again tomorrow."; "Not available yet."; "Couldn't send it. Try again."; "You asked us to add this." (signed in: "You asked us to add this. We'll tell you when it's here." with **Things you asked for**).
- Job page, goal page, field sheet: "Nothing to study for this here yet? Tell us, and we'll look for a good free way or make one."
- What was made: "Added since someone asked"; an outside resource shows "*title* from *publisher*" and "Open (leaves LearningApp)" (approved FIO-9 words).
- Settings: **Things you asked for**, "What happened to things you asked us to add"; page "You asked on *date*."; the outcomes "Waiting. We have it on our list.", "Planned. We plan to add it.", "Added. It's here now.", "Not for now. We can't add it for now."; "Nothing yet. When we don't have something, tap Ask us to add this."; "Sign in to see what happened to things you asked us to add."; "Couldn't load them. Try again"; "This is not available right now."
- Once, on opening the app: 'You asked us to add "*words*". It's here now.' or "*n* things you asked for are here now.", with **See**.
- Decision §18.4 (visitors and guests too, or signed-in only) is built as visitors and guests too, words only and rate-limited; switching on is the owner's call.

#### 15.9 New words in FIO-10 wave 2 (approved 2026-12-11)

The owner approved these words on 2026-12-11. Asked "Approve the FIO-10 wave 2 topic-directory words?", they answered "Approve the words". The no-link choices for TOEFL and HiSET stay, and nothing is sent to ACT.

Wave 2 of the topic directory (life tests and school) shows in the interview's searches "Which one?" (card D) and "What do you want to learn?" (card F), on the plan card and on a new topic page. Entry names, other names, credential names, issuers and page titles come from the files in `data/directory/` and are shown as-is (official names and titles); the words below are new.

- Search results: the kind of thing under each name: **Life test** · **Driving test** · **Safety training** · **High-school equivalency test** · **Exam** · **AP exam** · **CLEP exam** · **School subject** · **College course**; "*kind* · Also called *other name*" when another name matched (the job search's pattern). Every state's permit test shares one row, **Driver's permit test**, with "Pick your state"; it opens to the states' tests.
- Plan card for a topic: the aim is its name, with its kind under it. Steps:
  - "Practise in LearningApp: *our page's title*" (a page of ours, e.g. US Citizenship (2025)); or our goal's step as today;
  - with nothing of ours: "Start with *page* from *who runs it*" and "It's first on the *topic* page, with the other free ways." (FIO-9's approved words);
  - after something of ours: **Other free ways to learn it**;
  - nothing at all to learn from: today's "We don't have lessons for this yet." ending, with **About *topic*** first.
- The topic page (`/figure-it-out/topic/…`): its name and kind; "Also called *a, b*"; **Official credential**: "*credential*, from *issuer*" with **Official page (leaves LearningApp)**, or "No official credential."; **In LearningApp**: our goal's or page's title; **Best free ways to learn this**: "*page* · *who runs it*", "Free." or "Free, with a free account.", "Not affiliated with *who runs it*." and **Open (leaves LearningApp)** (the goal page's words), or "We don't know a good free way to learn this yet."; **What usually comes next**; the freshness label (its own words); **Ask us to add this** (FIO-6's words, only while its switch is on) when nothing of ours exists.
- The page's title while it loads: "Topic". A link that won't open: "Couldn't open the link." (the companion's words). The freshness label names who checked: "AI assistant" (as the FAQ labels), "Person" or "Automatic check".
- Not found: "We couldn't find this topic." and **Help me figure it out**. Switch off: "This page is not available right now." and **Browse Library →**.
- The owner's review list (admin only, `/admin/goal-requests`): **Topics with nothing to learn from yet**; "From the topic directory (data/directory). Add a free way there, or make something and link it on its request." or "None: every topic in the directory has a free way or a page of ours."; each row "*kind* · *n* requests".
- Reuse points for the owner (no words): Modern States' terms limit deep links, and its course pages are linked as they already are app-wide (#622); ACT welcomes links but asks to be told of the linking page (nothing was sent); TOEFL and HiSET are listed without links; TABE and the Army's March2Success were left out.

#### 15.10 New words in FIO-13 (approved 2026-12-11, courses live)

Approved by the owner on 2026-12-11. Asked "Approve the FIO-13 course words and load the three courses?", they answered "Approve and load". The three courses were published in production the same day by the controlled curriculum ingestion workflow (runs 48836874704, 48837295862 and 48837598196), and `20261213570000` gives them their subjects.

Imported source text (the USCIS questions and answers, and what the lessons say the CFPB and MedlinePlus pages say) is not listed here. These are the words LearningApp wrote around it.

- Course titles and the line under each: **U.S. Citizenship Civics Test (2025 version)**, "The 128 civics questions", "Study the 128 questions of the 2025 naturalization civics test: the official USCIS questions and answers word for word, plain explanations, and a practice question for every question with a fixed answer. Not affiliated with USCIS and not legal advice." · **Credit Reports and Credit Scores**, "Credit reports and scores, from the CFPB", "What credit reports and credit scores are, how to build good credit, how to get your free reports, and how to fix a mistake on one. Written in plain words from the Consumer Financial Protection Bureau's guides (public domain). Not affiliated with the CFPB; not financial or legal advice." · **Everyday Health and Safety**, "Food safety, first aid and sun safety", "Short lessons on keeping food safe, first aid basics and sun safety, written in plain words from MedlinePlus (National Library of Medicine) summaries. Teaching only, with no graded questions. Not medical advice; in an emergency, call 911."
- Lesson titles: civics "How the civics test works, and the founding ideas", "Congress", "The President and the executive branch", "The courts, the states, and answers that change", "Rights and responsibilities", "The colonies, independence and the founders", "The 1800s", "Recent American history", "Symbols and holidays" (each "Questions *a*-*b* of the 2025 civics test, explained, with practice."); credit "Credit reports", "Credit scores, and how to build a good one", "Getting your free credit reports", "Fixing an error on your credit report" ("From the CFPB's guidance, in plain words, with practice."); health "Keeping food safe", "First aid: the first few minutes", "Staying safe in the sun" ("A short, plain-words lesson from MedlinePlus, with questions to think through. Teaching only: no graded questions.").
- Civics callout **Answers that change**: "Some answers depend on who holds office on the day of your interview, or on where you live. USCIS says to answer with the name of the official serving at the time of your interview. LearningApp does not list these names, because they change: check them at *USCIS test updates*, which also links to the official lists of senators, representatives and governors." Flashcards on those questions point there too, and starred questions say "(65/20: one of the 20 starred questions.)".
- Health callout **Not medical advice**: "This is general information to help you learn. It is not medical advice and does not replace a doctor, nurse or pharmacist. In an emergency, call 911."
- Credit lines at the end of each lesson: "**Source:** *publisher*, *title*, *address*. *Public-domain statement.* Changes: rewritten in plain words and shortened, with practice added." followed by who wrote and checked it ("written for LearningApp with AI, checked … by a second AI, and not yet reviewed by a person"; health: "has not been reviewed by a person, so it has no graded questions"), "LearningApp is not part of *USCIS / the CFPB / NLM* or endorsed by it." and "not legal advice" / "not financial or legal advice".

#### 15.11 New words in FIO-10 wave 3 (approved 2026-12-11)

The owner approved these words on 2026-12-11, after seeing the nine kinds and the linking decisions below. They answered "Yes, approve them".

Wave 3 adds 154 topics (skills, hobbies and sports) to the same searches, plan card and topic page as wave 2 (§15.9), with no new sentences. Page titles, credential names and issuers are shown as-is. Topic names and other names are our plain names for common things ("Budgeting", "Using AI chatbots safely", "Caring for an older relative", "Making music on a computer"), all in `data/directory/skills.json`, `hobbies.json` and `sports.json`. The new words:

- The kinds shown under each name: **Everyday skill** · **Phone and computer skill** · **Money skill** · **Health and safety** · **Hobby** · **Art and music** · **Sport** · **Game** · **Language**.
- No words, a behaviour: a topic whose goal of ours is not in the live catalog (not imported, or not public) counts as nothing of ours, so its free ways come first and **Ask us to add this** shows (FIO-6's switch). FIO-13's credit and health courses are published, so those two topics show **In LearningApp**.
- Reuse points for the owner (no words):
  - USTA's terms forbid linking without consent, so tennis links only to the University of Georgia's open textbook.
  - Apple's site terms list "deep-link" among banned automated access, so Apple's iPhone guide is not linked; LearnFree's smartphone guide stays.
  - The Craft Yarn Council (a trade association) and Geocaching HQ (a company) don't count under §11; knitting and crochet are gaps, and geocaching links Pennsylvania's DCNR.
  - LearnFree (formerly GCFGlobal, 29 links) has been run since early 2026 by Setser Group Community, a US 501(c)(3) nonprofit.
  - The Red Cross's terms restrict automated access; its pages are linked as in wave 2.
  - Code.org asks that links stop if it requests it. freeCodeCamp forbids linking its images (we link pages). The CDC asks users not to imply its endorsement, which "Not affiliated with …" covers. Purdue OWL wants links straight to its site, as they are.
  - No reuse terms could be read for the University of Maryland Extension, AmeriCorps and Volunteer.gov (no terms pages) or the American Go Association (its terms would not load). Each is linked only, and recorded as such.
- Also fixed: College Board moved CLEP US History I and II (wave 2's links now open `history-of-the-us-1` and `-2`); the monthly link check now retries a failed HEAD with GET, and counts a 405 on a directory link as unsure, as it already did 403.

Order:
1. FIO-0 first, on its own.
2. Then FIO-1 → FIO-2 → FIO-3 → FIO-9 as one usable release, with the first wave of FIO-10 (jobs and programs).
3. FIO-4, FIO-5 and FIO-11 can run side by side.
4. Then FIO-6, FIO-12 and FIO-7.
5. FIO-10 and FIO-13 keep going as content work.
6. FIO-8 comes before any switch goes on, except `content.free_first_ranking`, which the owner turned on on 2026-12-10 (a goal-page feature, independent of the interview). On 2026-12-11 the owner's yes replaced FIO-8 for `learning.goal_finder` too (`20261213510000`).

---

## 16. Feature controls, privacy, analytics

- **`learning.goal_finder`** (FLAG-010):
  - Key and seed row: default OFF, release-ready after FIO-8. **Turned on 2026-12-11** in `20261213510000` on the owner's yes, in place of the FIO-8 walk.
  - Owner: the app owner.
  - Safe OFF fallback: today's screen, plus the FIO-0 fixes.
  - Privacy: answers and plans stay on the device. Cost: zero.
  - Release evidence: the owner's yes and the merge walks of FIO-2 to FIO-5 and FIO-11 (guest and signed in, phone and desktop); the FIO-8 walk with real people is still to do.
- **There are no server writes in FIO-1 to FIO-5.** The interview reads public catalog data and the device asset. The switch is read through the site-feature snapshot. With the switch off, the code never builds the new screen, so there is no server call to gate.
- **`content.goal_finder_requests`** (FIO-6) gates the only new server write. It gets a server gate inside the RPC, tests for bypass attempts with the switch off, and visitor and account rate limits. *Built (2026-12-10):* seeded OFF in `20261213540000`. **Turned on 2026-12-11** in `20261213560000` on the owner's yes ("Approve FIO-6 words and build its turn-on", §15.8). Safe OFF fallback: nothing about it shows anywhere (plan card, job, goal and field pages, Settings), and the app makes no call. Privacy: words and path only; visitors leave nothing that identifies them; accounts are deleted with their requests. Cost: zero (three small tables, no new service). Owner: the app owner. Release evidence: the owner's yes, the pgTAP checks, and the #632 and turn-on walks (visitor, guest and signed in; rate limit; the owner's review list).
- **`content.free_first_ranking`** (FIO-9) is a client feature reading public catalog data. When it's off, today's "Other ways to study this" card stays. On since 2026-12-10 (`20261213480000`, owner-approved words and turn-on).
- **`learning.ai_chat_handoff`** (FIO-12) makes no server call and stores the pasted answer only on the device. Its only server write is the existing, already-gated resource nomination.
  - Key and seed row: default OFF (`20261213530000`). **Turned on 2026-12-11** in `20261213550000` on the owner's yes ("Approve and turn on", §15.7).
  - Owner: the app owner.
  - Safe OFF fallback: the plan card has no AI chat button and the page says "This is not available right now."
  - Adults only: the learner confirms 18 or older; never on a child's run or a child's profile; it also needs `learning.goal_finder`.
  - Privacy: the prompt is copied by the learner and the answer stays on the device. Cost: zero.
  - Release evidence: the owner's yes and the #631 walk (guest at phone and desktop width, signed in with a saved resource and a nomination).
- **Analytics.** Optional counts only, for opted-in learners, under the notice's existing kinds:
  - which Step 1 card;
  - finished, or stopped at which step;
  - which ending;
  - hand-off went or came back.

  Never the search words, never answers about age, state or money. The notice and its version stay unchanged (`AGENTS.md`).
- **Minors.** Pay is hidden under 18, and the child path follows §13.5.
- **Freshness.** Every hand-off card and every outside fact carries the freshness label and joins the link check.

---

## 17. Risks

| Risk | Answer |
|---|---|
| Endless questions | Six-tap cap checked in CI, **Show me what you've got so far** on every screen, "Not sure" twice stops |
| Weak matches shown as good ones | Only goals with content can be started; "Not built yet" is said plainly; "Why this fits" uses only the learner's own answers |
| Sending people away for good | Hand-off cards say what to bring back; the pending hand-off is remembered; outside steps are one step in a plan, not the end |
| Shaming learners who can't read | Neutral doors, no reading level anywhere, picture path designed with the non-reader research |
| Outside sites change or vanish | Freshness label, monthly link check, owner review list |
| Interests taken as a verdict | "Not a test" wording; we suggest directions and the learner picks; the Interest Profiler is the official tool, not ours |
| Steering towards money | Answers in fixed order and equal size; jobs never sorted by pay; pay hidden under 18 |
| Our lessons pushed ahead of better free ones | One ranked list with the same measures for everyone; ours first only when it scores better; the "why" line shows the reason |
| Paid courses sneaking in | Free-only rule; paid never listed; affiliate links off and barred from ranking by a test |
| Wrong facts from an AI chat | Labelled "not checked"; credential lines say "confirm with the official issuer"; sources reach the directory only through moderation |
| The directory never feels complete | Built in waves; every entry leads somewhere; rare things go to the AI-chat hand-off; gaps are ranked for the owner |
| Big asset slows the first load | Alternate titles loaded only when search opens; size budget in FIO-1 |

---

## 18. Decisions for the owner

1. **Approve the direction** in this plan: fixed interview, deep dives via official free tools, report-back by tapping only, endings, always-there plans.
2. **Approve the question texts** before switch-on. They live in `content/figure_it_out/question_map.json` (FIO-1). *Approved by the owner 2026-12-10.*
3. **Saved plans on the device only** in v1, with no account sync. Recommended.
4. **"Ask us to add this" for visitors and guests too** (words only, rate-limited), or for signed-in learners only.
5. **FIO-0 now**, before the rest. Recommended: these are bugs every learner can hit today.
6. **Pay figures** wait for GJ-4 (BLS wage import with dates). Is GJ-4 next after this?
7. **What counts as free** (§6.2): everything needed to learn costs nothing; a free sign-up is allowed and labelled; "free to audit, pay for the certificate" counts only if every lesson is free. Paid resources are never listed, which changes the companion plan's rule.
8. **The AI-chat hand-off** (§9): three services (ChatGPT, Gemini, Claude), adults only, the answer kept on the device.
9. **The topic directory's first wave** (§7): jobs and programs (already in the app), then life tests and school.
10. **FIO-13 course words** (§15.10): the titles, descriptions, callouts and credit lines of the USCIS civics, CFPB credit and MedlinePlus health courses. *Approved by the owner 2026-12-11 ("Approve and load"); the three courses were published in production the same day.*
