# LearningApp — Schools (Manager mode Phase 7)

## Implementation Plan — v1.0 (2026-12-07)

**Status:** accepted under the owner's standing delegation for engineering calls; built in SC-1 (see §15 for what differs). **Built behind a switch that cannot be turned on until a lawyer's review is recorded** (§9), and each school also needs its own signed agreement recorded before any of its classes work (§5). Nothing here is a legal conclusion: §2 lists questions for a lawyer.
**Baseline:** `origin/main` at `13989c67`, newest migration `20261213160000`.
**Source:** [docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md](docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md) §2.2 (the Teacher row), §2.4, §2.7 ("A school can consent for its students only under a contract and student-privacy law"), Part 3 row 7 ("Student-privacy contracts (FERPA, COPPA) on top of the organisation model"; before it starts: "Legal review; Phase 3") and Part 4 decision 9 ("A lawyer … before school contracts (FERPA)"). Phase 2 plan: [LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md](LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md). The latch copies Phase 5: [LEARNINGAPP_CHILD_PROFILES_IMPLEMENTATION_PLAN_V1_0_2026-12-07.md](LEARNINGAPP_CHILD_PROFILES_IMPLEMENTATION_PLAN_V1_0_2026-12-07.md) §10. This plan changes none of the owner's decisions.
**Builds on Phase 3** (groups and organisations, built in parallel): schools are organisations of kind `school` in Phase 3's organisation model, and classes are groups that a school holds. Phase 7 adds no organisation model of its own. Names below are from the Phase 3 plan (`LEARNINGAPP_MANAGER_MODE_PHASE_3_GROUPS_ORGS_PLAN_V1_0_2026-12-07.md`, #570) and its session; SC-1 checks them against Phase 3's merged migration (§12).
**Binding constraints, unchanged:** one owner, AI builds and reviews, zero spend; append-only migrations through the guarded deploy path; default-OFF switches with real server gates (AGENTS.md FLAG-010); three navigation destinations, nothing new on Learn except through its single next action; no badges; no analytics notice change; new learner-facing words, terms and privacy text need the owner's yes.

---

## 1. What Phase 7 delivers

With the switch on, a lawyer's review recorded, and a school's signed agreement recorded:

1. **A school** is an organisation of kind `school`. A staff member with authority asks to set it up in **Progress → People**; it does nothing until the app's administrator records the school's signed agreement (§5).
2. **The school's owner** adds teachers and can end the agreement, which deletes every class and everything the school holds (§10).
3. **A teacher** makes a class, chooses the class's courses, and gives students a class code. For each student the teacher sees the Phase 2 summary **for the class's courses only**: when they last studied, days studied in the last 7 days, how the class's suggestions are going, and the concepts they keep missing, with the questions behind a concept on tap. The teacher can suggest something to the class or to one student and leave a short note.
4. **A student aged 13 or over**, on their own account, joins with the class code after reading exactly what the teacher will see. In the class they see the class, the school and their teachers, the teachers' suggestions (in Learn's next action, as Phase 2) and notes, and **Leave class**. They never see other students.

**Not in Phase 7:** students under 13 (§3.1); children's profiles in any school; replies from students in a class; a parent view of a teen's classes; any export or download of class data; grades, scores, rankings or time spent; schools paying for anything. These are listed in §14.

## 2. Legal questions for the lawyer

Decision 9 asks for a lawyer before school contracts. The switch stays OFF in production until the owner records the review (§9). The reviewer's answers may change §3–§11 before release.

**Context the reviewer needs.** LearningApp is a free web app (PWA) run by one person in Florida, used by family and friends but reachable by anyone. No ads, no sale of data, no paid services. Data is stored by Supabase (database, sign-in) and the app is served from Firebase Hosting. Learners may use an AI provider to make lessons; optional product analytics exists for adults who opt in. Terms §3 already say under-18s may use the app "pursuant to an authorized school contract under applicable student privacy laws (FERPA / COPPA)", and Privacy Policy §4.2–§4.3 describe a school-official framework; neither has had legal review. Phase 7 plans: students 13 and over only, on their own accounts (Google or email); each school signs an agreement with the operator; teachers see a learning summary for the class's courses only (§6).

### 2.1 FERPA: the school-official exception

1. **Does the exception fit?** Can the operator be a "school official" with a "legitimate educational interest" under 34 CFR 99.31(a)(1)(i)(B)? The three conditions: (a) the service performs a function the school would otherwise use employees for, (b) it is under the school's direct control regarding the use and maintenance of education records, (c) it uses the records only for the authorised purpose and does not redisclose them. What must the agreement and the app do to meet each?
2. **Which records are education records?** A student joins with their own account and may also learn on their own outside the class. Are only the class records (membership, the teacher's suggestions and notes, the summary a teacher sees) education records, or also the student's own learning history on the class's courses, or all of it? Does that change if the school tells students to make an account?
3. **The school's annual notice.** Must the school's FERPA annual notification name criteria for school officials that cover the operator? Is that the school's job alone, and should the agreement say so?
4. **Directory information.** The class shows teachers each student's chosen name in the class. Is that directory information, or should the agreement treat it as part of the education record?

### 2.2 The school agreement (contract terms)

5. **What must it contain?** A short data-processing agreement between the school and the operator: purpose (the class's learning only), data covered, no sale, no advertising, no redisclosure except hosting providers, security, breach notice and its timing, retention and deletion (§10), parents' and eligible students' access (§2.4), what happens when it ends, governing law. What is missing, and which state student-privacy laws add terms (for example, state laws modelled on California's SOPIPA, New York Education Law §2-d, Illinois SOPPA)? Can one template serve all states, or does the agreement need a state rider?
6. **Who may sign for a school?** The app records a signatory's name and title and a reference. What must the operator check (authority to sign, that it is a real school), and is a scanned signed PDF sent by email enough?
7. **Service providers.** Are Supabase and Firebase Hosting acceptable subprocessors to name in the agreement, on their free-tier terms? Must their data processing terms be on file?
8. **Liability and indemnity.** Schools' standard agreements often ask the vendor for insurance and indemnity. What should a free, one-person service refuse or limit, and can it decline a school's own paper?

### 2.3 Retention and deletion

9. Is §10 acceptable: class data deleted when the agreement ends (at once, in one transaction), when a student leaves, and after 12 months with no activity; backups no older than 30 days? Must deletion be certified to the school in writing?
10. When the agreement ends, should the **student's own learning history** on the class's courses be deleted too, or does it stay with the student's own account (the doc's rule: "deleting a group … never deletes a learner's own progress")? Does the answer differ for students under 18?
11. How long should the operator keep the agreement record itself (who signed, when, the reference; no student data) after it ends?

### 2.4 Parents' and eligible students' rights

12. **Parent access.** FERPA gives parents of students under 18 the right to inspect education records, through the school. Is it enough that the school's owner can open any student's class record (the same view a teacher has) to answer a parent, and that the operator helps on the school's request? Must the app give parents a direct view?
13. **Amendment and deletion requests** from a parent or an eligible student (18+): must they go through the school, or may the operator act on them directly? Today any account holder can delete their own account in Settings.
14. **A student who leaves a class.** The plan lets any student leave at any time, which deletes their class records. Is that compatible with a school's obligations, or must the school be able to keep a student enrolled?

### 2.5 COPPA: school consent for under-13s

15. Phase 7 refuses students under 13. If schools ask for younger students later: may the school consent in place of parents under the FTC's school-authorisation guidance when the service is used solely for the school's educational purpose? Our understanding is that the 2025 COPPA Rule amendments did not codify a school-authorisation exception; please confirm. What does the FTC currently expect, and what must the operator give the school (direct notice, a way for the school to review and delete)?
16. What would "solely for the educational benefit of the school, and no other commercial purpose" exclude in this app: optional analytics, AI lesson generation through an outside provider, the operator's own product improvement?

### 2.6 What teachers may see and do

17. Is §6's list right for both FERPA and the doc's rule that nothing is usable for grading or discipline beyond what helps learning? In particular: may teachers see a list of concepts a student keeps missing and the question texts behind them; should they see nothing about students aged 13–17 that they would not see for adults?
18. The app shows a line saying the summary is "For helping students learn. Not for grades or discipline", and the agreement says the same. Is a contractual promise from the school enough, given that the app cannot enforce it?
19. **Teenagers and Phase 2's parent rule.** Outside schools, an adult can see a teenager's progress only alongside the teen's parent and with the parent's approval. Phase 7 lets the school's agreement stand in for the parent's approval inside a class. Is that right for students aged 13–17, and must the school confirm parental notice or consent?
20. **AI and analytics for students.** Should students in an active class be refused optional analytics, or AI lesson generation through an outside provider, while they are in it? Today an adult may opt in to analytics, and anyone signed in may use the managed AI provider within limits.

### 2.7 Free routes to an answer

The same as Phase 5 (§2.3 of its plan): a law school clinic (technology, privacy or education law), bar-association pro bono programmes, and the free guidance from the US Department of Education's Student Privacy Policy Office (studentprivacy.ed.gov, including its model terms of service guidance) and the FTC. Staff guidance is not legal advice and does not by itself meet decision 9. Phase 5's reviewer can be asked about both phases at once.

### 2.8 What "recorded" means

The owner records the review in **Admin → Schools** (§8): who reviewed it, a short summary of the answers, and a reference (date of the letter or email). If the answers require changes, those ship and are walked before the owner records the review. The school agreement template (`docs/legal/SCHOOL_AGREEMENT.md`) is written from the reviewer's answers; none exists until then.

## 3. Who can be in a school

| Person | How | Rules |
|---|---|---|
| **School owner** | Asks to set up the school (§5); Phase 3's organisation owner | A registered account (not a guest, not a child's profile) who stated an adult age. Can hand ownership on (Phase 3) |
| **Teacher** | Added by the school owner with a one-use teacher code; Phase 3's organisation manager | Registered adult. Makes classes; sees only students in classes they teach |
| **Student** | Joins a class with the class code | Registered account, stated age 13 or over (Phase 2's `manager_age_statements`). Not a guest, not a child's profile |
| **Anyone else** | — | Sees nothing; codes refuse them |

### 3.1 Under 13

Refused. The class code refuses anyone whose stated age is under 13 (Phase 2 never stores such a statement, so they cannot reach the join step), every guest (so every child's profile, which is a locked guest), and `private.is_child_profile` as well. Under-13 students need the answers to §2.5 and their own latched build later (§14).

### 3.2 Students aged 13 to 17

Inside a class, the school's recorded agreement stands in for Phase 2's parent approval (§2 q19): a teen joins without a guardian in the class, and their teachers see the class summary. Everywhere else Phase 2's rules are unchanged: other students in the class cannot see the teen at all, and the teen's own groups keep their parent rule.

## 4. Data model

Phase 3 supplies the organisation (`manager_organisations`, kind `school`), its staff (`manager_organisation_members`, role `owner` = school owner, `manager` = teacher), classes as groups the organisation holds (`manager_groups.organisation_id`, memberships in `manager_group_members`), and each class's courses (`manager_group_courses`). Phase 3's course-limit triggers (`manager_org_share_guard`, `manager_org_share_course_guard`, `manager_org_assignment_guard`, `manager_group_course_removed`) apply to schools unchanged, so a teacher's suggestion must be one of the class's courses. Phase 7 adds these tables in `private`, row-level security on, every privilege revoked from `anon` and `authenticated`, reached only through checked functions:

| Table | Holds | Notes |
|---|---|---|
| `school_legal_reviews` | `id`, `recorded_by`, `reviewer`, `summary`, `reference`, `recorded_at` | The latch (§9). Same shape and checks as `child_profile_legal_reviews` |
| `school_agreements` | `id`, `organisation_id` (unique, → organisation, **set null** on delete so the record outlives the school), `school_name`, `requested_by`, `school_legal_name`, `requested_at`, `signatory_name`, `signatory_title`, `agreement_version`, `reference`, `recorded_by`, `recorded_at`, `ends_on` (nullable), `ended_at`, `ended_by` | One per school. `recorded_at` null = waiting for the signed agreement. A school works only while `recorded_at` is set and `ended_at` is null |
| `school_classes` | `group_id` (PK → group, cascade), `organisation_id`, `created_by`, `created_at` | Marks a group as a class of a school |
| `school_codes` | `id`, `organisation_id`, `group_id` (null for a teacher code), `kind` (`student` · `teacher`), `code_hash` (SHA-256, unique), `created_by`, `created_at`, `expires_at`, `revoked_at` | A class code is reusable by many students for 30 days; a teacher code is one use for 7 days. Codes are shown once and stored hashed |

**Why a student's class share is not a Phase 2 `manager_shares` row.** Phase 2's central check `manager_can_see` needs a share row and, for teens, a guardian's approval. Keeping school classes out of `manager_shares` means no Phase 2 or Phase 3 read function can return anything about a student in a class: teachers read only through Phase 7's functions, which check the school's agreement and the class's courses. Joining a class is the student's consent to the class share; leaving ends it.

**Assignments and notes** reuse Phase 2's `manager_assignments` and `manager_notes`, so a student sees a teacher's suggestion in Learn's next action and in People with no new learner path. A teacher's suggestion never **leads** Learn (only a guardian's does, Phase 2 §8).

**Limits:** 50 classes per school; 40 students and 5 teachers per class; the Phase 2 limits on assignments and notes.

## 5. A school's lifecycle

1. **Ask.** A registered adult opens People → **Set up a school**, types the school's name and its legal name, and states they have authority to set it up. The server creates the organisation (kind `school`) through Phase 3's model with the person as owner, and a `school_agreements` row waiting for the agreement. Nothing else works yet.
2. **Agreement.** Outside the app, the owner of LearningApp sends the school the agreement (§2.2) and receives it signed. The administrator then records it in **Admin → Schools**: signatory, title, version, reference and an optional end date. Only then can the school add teachers, make classes or give codes.
3. **Teaching.** Teachers make classes, choose courses, give class codes; students join (§7).
4. **Ending.** The school owner (People) or the administrator (Admin → Schools) ends the agreement, or its end date passes. The server deletes every class of the school and everything in them (§10), marks the organisation ended, and keeps only the agreement record.

Phase 3's `create_organisation` refuses kind `school` (`schools_later`, P0001) and no function changes an organisation's kind, so a school can only be made through `request_school`, which inserts the organisation and its owner directly.

## 6. What a teacher sees and does

**Sees, for each student in a class they teach, for the class's courses only:**

- the name the student chose for the class;
- when they last studied, and the number of days they studied in the last 7 days;
- the class's suggestions to them and where each stands (not started, started, done), with any date as a plain date;
- up to 8 concepts in the "needs reinforcement" band, most recent first, with how many times each was missed in the last 30 days, and up to 5 question texts behind a concept on tap (Phase 2's sources and rules; exam bank items left out as in Phase 2).

**Never:** the student's answers, scratchpad or anything they wrote; scores, percentages, readiness, practice exam results or time spent; anything outside the class's courses; the student's other groups, email, age or account; anything live. No export, download, print view or class ranking: the class list is sorted by name and shows last studied and suggestions done, never a "behind" or "at risk" label.

**Does:** suggest a goal, course or lesson to the class or one student, with a note of up to 280 characters and an optional date; leave a note of up to 500 characters; remove a student from the class.

The class screen and the agreement both carry the line: *For helping students learn. Not for grades or discipline.* The app cannot enforce it; it enforces what is shown.

## 7. What a student sees and does

- **Joining.** The code opens a screen naming the class, the school and the teachers, and listing exactly what the teachers will see (§6), then **Join class**. Guests are asked to create an account first; under-13s are refused (§3.1).
- **In People**, a **Your classes** card: each class with its school and teachers, "Your teachers see: …" in the same words, and **Leave class**, which works whether or not the switch is on.
- **In Learn**, a teacher's suggestion appears as the quiet suggestion line (Phase 2 §8), never as the lead action.
- **Notes** from teachers appear with other notes. Students cannot reply in a class (Phase 4 replies are refused for school classes).
- **Never:** other students' names or anything about them; a class roster.

## 8. Server functions

Every function: `SECURITY DEFINER`, `SET search_path = ''`, `EXECUTE` revoked from `PUBLIC` and `anon`, granted to `authenticated`; guests refused. Errors: `42501` refused, `22023` bad input, `P0001` with a short machine message the app explains.

- `private.schools_require_on()` refuses unless `people.schools` is on **and** a legal review is recorded.
- `private.school_require_active(org)` refuses unless the school's agreement is recorded and not ended.

| Function | Who | Switch + active school | Does |
|---|---|---|---|
| `request_school(name, legal_name, display_name, has_authority)` | Registered adult | Switch only | §5 step 1 |
| `get_my_schools()` | Anyone signed in | **Not** required | Schools I own or teach in, their state, classes, teachers; my classes as a student, with what teachers see. Works with the switch off so people can always leave or end |
| `create_school_teacher_code(org)` | School owner | Required | One-use teacher code |
| `join_school_as_teacher(code, display_name)` | Registered adult | Required | |
| `remove_school_teacher(org, teacher)` | School owner | Not required | Removing always works |
| `create_school_class(org, name, courses)` | Teacher | Required | |
| `set_school_class_courses(class, courses)` (writes `manager_group_courses`) | Teacher of the class | Required | |
| `create_school_class_code(class)` / `revoke_school_code(code)` | Teacher of the class | Required / not required | |
| `preview_school_class(code)` | Registered account | Required | §7 joining screen |
| `join_school_class(code, display_name)` | Registered, 13+ | Required | §3 rules |
| `leave_school_class(class)` | Student | Not required | Deletes my class rows |
| `remove_school_student(class, student)` | Teacher of the class | Not required | Same clean-up |
| `get_school_class(class)` | Teacher of the class | Required | Class list (§6) |
| `get_school_student_summary(class, student)` | Teacher of the class | Required | §6 |
| `get_school_student_concept_questions(class, student, concept)` | Teacher of the class | Required | §6 |
| `suggest_to_school_class(class, student or null, kind, item, note, due_on)` | Teacher of the class | Required | Writes `manager_assignments` rows |
| `add_school_note(class, student, body)` | Teacher of the class | Required | Writes `manager_notes` |
| `get_school_student_record(org, student)` | School owner | Not required | The teacher view across the school's classes, to answer a parent's FERPA request (§2 q12) |
| `end_school_agreement(org, confirmation)` | School owner or administrator | Not required | §10; the owner types `END` |
| `record_school_agreement(org, signatory, title, version, reference, ends_on)` | Administrator | Legal review recorded | §5 step 2 |
| `get_school_requests()` | Administrator | Not required | Admin → Schools |
| `record_schools_legal_review(reviewer, summary, reference)` | Administrator | — | §9 |

"Not your class", "no such student" and "no such class" return the same error, so ids cannot be probed.

**Guards on shared tables.** So nothing reaches a school except through these functions, `BEFORE INSERT OR UPDATE` triggers on `manager_groups`, `manager_group_courses`, `manager_organisation_members`, `manager_organisation_invites`, `manager_invites`, `manager_shares`, `manager_group_members`, `manager_assignments`, `manager_notes` and `manager_note_replies` refuse a row belonging to a school organisation unless it is written by a Phase 7 function (a transaction-local marker that only those functions set). So Phase 3's `create_organisation_group`, `add_organisation_member_to_group`, `create_organisation_invite` and the rest cannot reach a school, while deleting and leaving through any path still work. The guards act only on direct writes (`pg_trigger_depth() = 1`), so the clean-up Phase 2 and 3 triggers do after a removal still runs: `manager_organisation_after_member_removed` handing a school to another owner (or deleting it when no staff remain) and the group trigger passing a class to a staff member. A Phase 2 summary read returns nothing for a class because no share row exists (§4).

**Hooks replaced.** Phase 3 left two helpers for schools to replace, and Phase 7 replaces only these: `private.manager_organisation_allows_minors(org)` returns true for a school with the switch on, a review recorded and an active agreement (so Phase 3's member trigger admits students aged 13–17); `private.manager_group_shows_questions(group)` returns true for a class of such a school (questions on tap, §6; §2 q17). Both stay false for every other kind. No other Phase 2, 3 or 4 function is redefined.

## 9. Switch and legal latch (FLAG-010)

| Key | Controls | Server gate | Default |
|---|---|---|---|
| `people.schools` | Setting up schools, teachers, classes, codes, joining, the teacher's views, suggestions and notes; the school cards in People and Admin → Schools | `private.schools_require_on()` and, per school, `private.school_require_active(org)` in each function marked "Required" | **OFF**, `release_ready = false` |

**The latch**, as Phase 5's: a trigger on `private.site_feature_controls` refuses to set `enabled` or `release_ready` to true for `people.schools` unless a row exists in `school_legal_reviews`; that row is written only by `record_schools_legal_review` (a signed-in administrator, with reviewer, summary and reference), which then marks the switch release-ready; the gate checks the row on every call; and `tool/verify_feature_registry.py` gains a `LATCHED` entry so CI fails if any later migration writes to `school_legal_reviews` or turns on `people.schools` or its `release_ready`. Recording a school's agreement also requires the legal review. So no migration, CI run, generic switch screen or school can turn schools on before the owner records the lawyer's review.

**Classification.** Owner: the owner. Dependencies: Phase 3's organisations and groups, Phase 2's age statements, assignments, notes and progress sources. Safe OFF fallback: no school, teacher, class or code can be made or used and teachers see nothing; students can still see their classes and leave; owners can still end an agreement and delete everything. Privacy: students' learning summaries for the class's courses, visible only to their teachers and the school owner; no analytics change; nothing public; no third party beyond hosting. Cost: database rows only; no email, push or AI; agreements are exchanged by the owner by ordinary email. Release evidence: **legal review recorded** (§2.8), the pgTAP file (§11), widget tests, and the walk (§11.3).

## 10. Retention and erasure

- **A student leaves or is removed:** their membership, their class-scoped rows, and every suggestion and note between them and the class's teachers in that class are deleted at once (Phase 2's clean-up).
- **A teacher is removed:** their class memberships and the suggestions and notes they wrote in the school's classes are deleted.
- **The agreement ends** (owner, administrator, or end date reached by the daily job): every class of the school is deleted with every row in it, every code revoked and deleted, the organisation marked ended. The agreement row stays (no student data) for the period the lawyer advises (§2 q11). Each student's own learning history stays in their own account unless the lawyer advises otherwise (§2 q10).
- **Inactivity:** the daily job (05:50 UTC, pg_cron) deletes a class when no student studied its courses and no teacher acted in it for 12 months, and a school request with no recorded agreement after 90 days. It runs whether or not the switch is on.
- **Account deletion** (ANA-007): every Phase 7 row naming the person goes by cascade; a school whose last owner deletes their account passes to its longest-standing teacher, or ends as above when none remains.
- **Backups:** the ANA-007 rule (no dump older than 30 days).
- `docs/analytics/ANA_007_ELIGIBILITY_AND_ERASURE.md` lists school records under *Deleted*.

## 11. Tests

### 11.1 pgTAP (`supabase/tests/schools_test.sql`)

Synthetic fixtures, rolled back. Each bypass gets its own assertion:

- **Switch and latch:** with the switch off, or on without a review, every "Required" function refuses; the trigger refuses `enabled` and `release_ready` without a review, including a direct `UPDATE`; `record_schools_legal_review` and `record_school_agreement` refuse non-administrators and guests; `record_school_agreement` refuses before a review; with a review the switch can go on.
- **Per-school gate:** before the agreement is recorded and after it ends, teacher codes, classes, class codes, joining, summaries, suggestions and notes refuse.
- **Generic paths cannot reach a school:** Phase 3's `create_organisation` refuses kind `school`; `create_organisation_group`, `set_organisation_group_courses`, `add_organisation_member_to_group`, `create_organisation_invite` and `accept_organisation_invite` refuse a school; `create_manager_invite`, `accept_manager_invite`, `set_my_manager_share`, `create_manager_assignment`, `add_manager_note`, `reply_to_manager_note`, `get_manager_learner_summary` and direct inserts all refuse or return nothing for a school class.
- **Who joins:** signed out, guests, child profiles, under-13 statements, no age statement: refused. Teens 13–17 join without a guardian; adults join. Expired, revoked and made-up codes fail; a teacher code works once; codes are stored hashed.
- **Who sees:** a teacher of another class in the same school, another school's teacher, another student, the student's Phase 2 manager or guardian (through any Phase 2 function), an outsider and a guest all get the same refusal. A teacher's summary includes nothing outside the class's courses, no answers and no scores.
- **Students never see each other:** `get_my_schools` and every Phase 2/3 read return no other student of the class to a student.
- **Hand-over on removal:** deleting a school owner's account, and a school owner leaving, pass the school to another staff member (or delete it when none remain) with the switch on and off, while a direct role change by a Phase 3 function is refused.
- **OFF path:** with the switch off, students can still list and leave classes; owners can still end; teachers see nothing.
- **Erasure:** leaving, removal, ending the agreement, the retention job and account deletion leave 0 class rows naming the student (the ANA-007 search); the student's own learning history remains.
- **Privileges:** no Phase 7 table is readable by `anon` or `authenticated`; no function is callable by `anon`.

### 11.2 App tests

Widget tests for the Your classes card, the join screen (what teachers see; refusal for under-13 and guests), the teacher's class list and student summary (no score widgets, sorted by name, the line in §6), the school owner's card and end confirmation, Admin → Schools; unit tests for the school service's error mapping.

### 11.3 Walk (throwaway stack, latch and switch forced on there only)

Playwright on a separate local stack: a **school owner** asks; the **administrator** records the review and the agreement; the owner adds a **teacher**; the teacher makes a class and a code; a **student aged 13+** and an adult student join and study a lesson; rows land; the teacher sees the summary for the class's courses only and suggests a lesson, which appears in the student's Learn line; a **parent** (the teen's Phase 2 guardian) sees nothing of the class through People; an **outsider** and a **guest** are refused; a student leaves and their class rows are gone; the owner ends the agreement and a search finds 0 class rows, while the students' own progress remains.

## 12. Coordination with Phase 3

Agreed or asked of the Phase 3 session (2026-12-07):

- `create_organisation` refuses kind `school` with `schools_later` (P0001); there is no function that changes an organisation's kind.
- School owners and teachers are Phase 3's organisation staff (`manager_organisation_members`, roles `owner` and `manager`); a class's courses are `manager_group_courses`. Helpers `private.manager_group_org(group)` and `private.manager_org_role(org, user)` are reused.
- Phase 7 replaces only the two hooks Phase 3 left for it (§8) and adds triggers and its own functions.
- Phase 3's migration takes `20261213200000` or later (`190000` went to a switch-on migration); Phase 7's takes the next free version after Phase 3's, per AGENTS.md, fetched from `origin/main` when SC-1 is written. SC-1 starts once Phase 3's server PR is on `main`.

## 13. Screens and words (drafts for the owner's yes)

**Where.** People (Progress → People) gains a **Schools** card for owners and teachers and a **Your classes** card for students, each shown while the switch is on or while the person has a school role or class (so they can always leave or end). The teacher's class and student screens open from the Schools card. Admin gains **Schools**. Nothing new on Learn; nothing badges Progress. `docs/ui/` gains the class screens' rules in the PR that builds them.

| Screen | Words (draft) |
|---|---|
| People card (owner/teacher) | Schools · Set up a school |
| Set up a school | School name · The school's legal name · I am authorised to set this up for the school |
| Waiting | Waiting for the school's agreement. The school signs an agreement with LearningApp before any class can start. We'll be in touch by email. |
| School owner | Teachers · Add a teacher · Classes · End the school's agreement |
| End | This deletes every class at {school} and everything teachers can see. Students keep their own progress. It can't be undone. Type END to confirm. |
| Teacher | Make a class · Class courses · Class code · Students |
| Teacher line | For helping students learn. Not for grades or discipline. |
| Student summary | Last studied · Days studied this week · Suggestions · Topics to revisit |
| Join | Join {class} at {school}? · Your teachers ({names}) will see when you last studied, how many days you studied this week, how their suggestions are going, and the topics you keep missing in this class's courses. They won't see your answers, your scores or anything else you learn. · Join class |
| Too young | Classes are for students 13 and over. |
| Your classes | Your classes · Your teachers see: when you last studied, days this week, their suggestions, topics to revisit in this class's courses · Leave class |
| Leave | Leave {class}? Your teachers will no longer see your progress, and their suggestions and notes go. Your own progress stays. |
| Admin → Schools | Legal review · Record the review · Requests · Record the signed agreement · End agreement |

Terms §3, Privacy Policy §4.3 and the school agreement change only after the review, with the reviewer's wording, and with the owner's yes. The analytics notice and its version do not change.

## 14. Pull requests

Each: full local CI (every `jobs.verify` step, `flutter test`, the pgTAP suite on a throwaway stack with its own `project_id` and ports), self-host bundle and security matrix regenerated, removed strings grepped against `tool/tests/test_browser_smoke.py`, auto-merge, `main` merged in (never rebased). After a migration merges: the guarded deploy, dry run first, from a fresh worktree at `origin/main`.

| PR | Contents |
|---|---|
| **SC-0** | This plan; the doc's Part 3 row 7 and the Phase 2 plan's §12 point here |
| **SC-1** | After Phase 3's server part merges. Server and app together: the migration (§4, §5, §8–§10), `schools_test.sql`, the switch key in Dart and the seed, the CI latch entry, ANA-007, the codebase map; the People cards, join screen, teacher screens, Admin → Schools; widget tests; the walk |

Then the report to the owner: the questions in §2 and the words in §13. The switch stays OFF in production.

**Later (not in Phase 7):** students under 13 with school consent (after §2.5, its own latch); a parent's read-only view of a teen's classes (after §2 q12); student replies in a class (after moderation for schools is decided); an export for a school's records request; schools paying for anything (always optional and switch-gated, never a cost for families).

## 15. As built (SC-1, 2026-12-07)

Migration `20261213220000_manager_mode_schools.sql`, tests `supabase/tests/manager_mode_schools_test.sql` (146 checks) and `test/screens/people/schools_test.dart`. Where the build differs from §4, §8 and §13, the build is current:

- **Function names.** One `join_school(code, display_name)` and one `preview_school_code(code)` serve both teacher and class codes. `remove_school_staff(org, member)` replaces `remove_school_teacher` and also lets a teacher leave; the last staff member leaving ends the school. Added: `hand_over_school(org, member)`, `add_school_class_teacher(class, member)`, `delete_school_class(class)`, `private.run_school_retention()`.
- **No `get_school_student_record`.** The school's owner can open every class (`get_school_class`) and every student's screen (`get_school_student_summary`), which is the same view across the school, so a parent's request (§2 q12) is answered from there. An export stays in "Later".
- **No `school_class_courses`.** A class's courses are Phase 3's `manager_group_courses`.
- **`school_agreements`** also records `end_reason` (`owner`, `administrator`, `end_date`, `no_agreement`, `no_staff`); `school_classes` has `last_active_at` for the 12-month clean-up.
- **Guards.** `BEFORE INSERT OR UPDATE` on `manager_groups`, `manager_group_courses`, `manager_organisation_members`, `manager_organisation_invites`, `manager_group_members`; `BEFORE INSERT` only on `manager_assignments`, `manager_notes` and `manager_group_suggestions`, so a student can still mark a suggestion done or a note seen; never in a class at all: `manager_shares`, `manager_share_courses`, `manager_invites`, `manager_minor_approvals`, `manager_note_replies`. A write passes when a Phase 7 function set the marker or when a trigger made it (`pg_trigger_depth() > 1`).
- **Four functions redefined, not two.** Besides the two hooks, `private.manager_person_reachable` (a student is never shown classmates; staff stay reachable) and `private.manager_after_member_removed` (a student leaving a class does not remove the 13–17-year-olds there, who have no guardian in it).
- **Cron** `school-retention` daily at 05:50 UTC.
- **App.** People: **Schools** (owners and teachers) and **Your classes** (students); class groups are left out of Your groups, Who sees your progress and Organisations. Routes `/progress/people/school-join?code=…` (the code stays in the fragment), `/progress/people/class/:classId`, `/progress/people/class/:classId/:studentId`, `/admin/schools`. Words beyond §13 are listed in the SC-1 pull request for the owner's yes.
