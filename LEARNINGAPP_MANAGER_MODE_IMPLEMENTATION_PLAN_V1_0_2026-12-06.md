# LearningApp — Manager mode

## Implementation Plan — v1.0 (2026-12-06)

**Status:** accepted under the owner's standing delegation ("all your calls"). Phase 1 closes with this plan. Phase 2 is built: server #555, app #556, both in production. Both switches are **ON** in production since 2026-12-07 (owner: "Yes, after release"; migration `20261213100000`).
**Baseline:** `origin/main` at `1ff3bc33`, 231 migrations, newest `20261213060000`.
**Source:** [docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md](docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md) (the brainstorm; its Part 4 holds the owner's twelve decisions of 2026-12-06). This plan changes none of them. It turns Phase 2 of that document into tables, server functions, tests, screens and pull requests, and fixes the shape Phase 3 (groups and organisations) will build on.
**Binding constraints, unchanged:** one owner, AI builds and reviews, zero spend; append-only migrations through the guarded deploy path; default-OFF switches with real server gates (AGENTS.md FLAG-010); three navigation destinations, nothing new on Learn except through its single next action; no badges on destinations; honest progress words (no "mastery", no "on track").

---

## 1. What Phase 2 delivers

A person with an account can, from **Progress → People**:

1. Start a group ("Learn together", "Help someone", or "Get help") and invite someone they know with a link.
2. Accept an invitation, choosing whether to share their progress with that group: everything, chosen courses, or not yet.
3. See, for each person who shares with them, three things only (decision 10): **activity** (last studied, days studied in the last 7 days), **assignments** and where each stands, and **concepts they keep missing**, with the questions behind each concept on tap.
4. Suggest a goal, course or lesson with a short note and an optional date, and leave a short note.
5. As the learner: see exactly who sees their progress and what, stop sharing at any time (adults), see "Mum's suggestions" and notes, and find a suggestion in Learn's next action.

Teenagers (13–17) take part on their own accounts with a parent in the group. Nobody under 13 can use it. Replies, study groups where everyone shares by default for teens, organisation screens and child profiles are later phases (§12).

## 2. Data model

All tables live in the `private` schema with row-level security on and every privilege revoked from `anon` and `authenticated`. The browser never reads or writes them directly: every read and write goes through a `SECURITY DEFINER` function that checks the caller on the server (§4). This is the analytics-eligibility pattern (`20261213060000`): server check on every call, guests refused, ids logged, never emails.

| Table | Holds | Notes |
|---|---|---|
| `manager_organisations` | `id`, `name`, `kind` (`school` · `workplace` · `volunteer` · `other`), `created_at`, `ended_at` | **Designed in, unused in Phase 2.** No function writes it yet. Phase 3 adds its owners and screens |
| `manager_groups` | `id`, `name` (1–60), `style` (`together` · `helping` · `helped`), `organisation_id` (nullable → organisation), `created_at` | A family, a pair of friends, a study circle, later a class or team. One model for every size (doc §2.7) |
| `manager_group_members` | `group_id`, `user_id`, `display_name` (1–40, chosen by the member for this group), `is_owner`, `manages`, `learns`, `joined_at` | `manages`: may see and support members who learn and share. `learns`: may share their own progress. "Together" groups set both for everyone (mutual by default, decision 12). Leaving deletes the row |
| `manager_shares` | `group_id`, `learner_id`, `scope` (`all` · `courses`), `updated_at` | The learner's yes. No row means nothing is shared. Only the learner creates, changes or deletes it |
| `manager_share_courses` | `group_id`, `learner_id`, `root_type` (`target` · `course` · `lesson`), `root_id` | Which courses a `courses` share covers. Per group and per course from the start (doc §2.7) |
| `manager_age_statements` | `user_id`, `birth_year`, `birth_month`, `stated_at` | Stated, not verified (§3). Year and month only |
| `manager_guardians` | `guardian_id`, `minor_id`, `confirmed_at` | A parent or guardian link, made only when both sides said so (§3) |
| `manager_minor_approvals` | `group_id`, `minor_id`, `viewer_id`, `approved_by`, `approved_at` | A parent's approval for one other member to see and support their teenager in one group |
| `manager_invites` | `id`, `group_id`, `created_by`, `code_hash` (SHA-256, unique), `offers_manages`, `offers_learns`, `from_guardian`, `created_at`, `expires_at` (7 days), `used_by`, `used_at`, `revoked_at` | One use each. The code is shown once and never stored |
| `manager_assignments` | `id`, `group_id`, `learner_id`, `assigned_by`, `item_kind` (`target` · `course` · `lesson`), `item_id`, `note` (≤ 280), `due_on` (nullable), `created_at`, `done_at` | A suggestion with a "why" (Latham et al. 1988) |
| `manager_notes` | `id`, `group_id`, `learner_id`, `author_id`, `assignment_id` (nullable), `body` (1–500), `created_at`, `seen_at` | One-way in Phase 2 (decision 6) |
| `manager_events` | `id`, `group_id`, `actor_id`, `subject_id`, `event`, `at` | Audit of joins, leaves, removals, shares started or stopped, guardian links, approvals. Ids only |

Every column that names a person has a foreign key to `auth.users` **ON DELETE CASCADE** (§9), so the account-erasure standing guards in `ana_007_account_erasure_test.sql` pass without new exceptions.

**Limits (free tier, no abuse):** 20 groups per person, 30 members per group, 20 open invites per group, 50 open assignments per learner per group, 100 notes per learner per group per 30 days.

**Why `private` tables and functions rather than RLS policies on public tables:** every read crosses two people, needs the switch, the age rule, the guardian rule and the per-course scope. One checked function per action is easier to test exhaustively than policies spread over joins, and it keeps PostgREST from exposing any of these tables at all.

## 3. Age

- **How it is stated.** The first time someone opens People, one question: the month and year they were born. The server stores year and month only. Under 13: nothing is stored and People explains that LearningApp accounts are for people 13 and over (decision 3, terms §3). 13–17: a teenager. 18 or over: an adult. Age is computed on every call, so a teenager becomes an adult on the month they turn 18 without anyone doing anything.
- **Stated, not verified** (doc §2.4). The app cannot check ages for free.
- **Correcting it.** Allowed while the person is in no group. Once they are in one, it is fixed, so a teenager cannot "become 18" to step around their parent. (The owner can correct it in the database on request; Phase 3 can add an admin tool.)
- **Parent or guardian.** A guardian link needs both sides: the adult invites with "I'm their parent or guardian", and the teenager confirms "This is my parent or guardian" when accepting. Only adults can be guardians. A teenager can have more than one (two parents).
- **The rule (decision 12):** an adult manages someone under 18 only alongside that teenager's parent and with the parent's approval. Enforced as:
  1. A teenager joins a group only (a) through a guardian's invitation, confirming the link, or (b) when one of their guardians is already a member of that group.
  2. A teenager's progress, assignments and notes reach another member only if that member is one of their guardians, or one of their guardians approved that member for that teenager in that group (`manager_minor_approvals`). This covers adults and other teenagers alike.
  3. A teenager's name is hidden from members who cannot see them, except their guardians and approved members.
  4. Teenagers cannot create invitations.
  5. A teenager can stop sharing with, and leave, anything except a group that holds their guardian; there People says to ask their parent (doc §2.2 "a way to ask a parent").
- **Turning 18:** the guardian rule stops applying on its own; the parent's suggestions stop leading Learn; the new adult can stop sharing or leave as any adult can (doc §2.4).

## 4. Server functions

Every function: `SECURITY DEFINER`, `SET search_path = ''`, `EXECUTE` revoked from `PUBLIC` and `anon` and granted to `authenticated`, and starts with `private.manager_require_caller()`, which refuses when the switch `people.manager_mode` is off, when there is no session, and when the caller is a guest (`auth.users.is_anonymous`), all with SQLSTATE `42501`. Errors the app shows have their own codes (`22023` bad input, `P0001` with a short machine message such as `needs_parent`).

**The central check** is `private.manager_can_see(viewer, learner, group)`: both are current members of the group; the viewer `manages`; the learner `learns` and has a share in that group; the viewer is not the learner; and, if the learner is under 18, the viewer is one of their guardians or an approved member. Reads of a person's progress then filter by the share's scope (§4.3). Nothing about a person the caller cannot see is returned, and "no such person" and "not allowed" return the same error, so ids cannot be probed.

### 4.1 Account and groups

| Function | Does |
|---|---|
| `state_my_birth_month(year, month)` | Store or correct the statement (§3). Returns `adult`, `teen` or `too_young` |
| `create_manager_group(name, style, display_name)` | Caller becomes owner. Teenagers cannot create groups in Phase 2 |
| `get_my_people()` | Everything People shows: my age status, my groups with the members I may see and their roles, who can see my progress in each, my share and its courses, my assignments and notes, my pending parent approvals |
| `leave_manager_group(group)` | Ends my membership (§9). Refused for a teenager when the group holds their guardian |
| `remove_manager_group_member(group, member)` | Owner only. Same clean-up |

### 4.2 Invitations and sharing

| Function | Does |
|---|---|
| `create_manager_invite(group, offers_manages, offers_learns, from_guardian)` | Owner or manager; adults only; returns the code once |
| `preview_manager_invite(code)` | Group name, inviter's display name, what joining means. Signed-in accounts only |
| `accept_manager_invite(code, display_name, share_scope, courses, confirm_guardian)` | The invitee's yes. Applies §3 rules, creates the membership, the share if chosen, the guardian link if both sides said so |
| `revoke_manager_invite(invite)` | Creator or owner |
| `set_my_manager_share(group, scope, courses)` | Start, change or stop (`none`) my sharing in one group. Teenagers cannot stop sharing in a group that holds their guardian |
| `approve_manager_member_for_minor(group, minor, member, approve)` | A guardian approves or withdraws another member for their teenager |

### 4.3 Manager summary

| Function | Does |
|---|---|
| `get_manager_learner_summary(group, learner)` | Decision 10: activity (last studied, distinct days studied in the last 7 days), this group's assignments for them with status, and up to 8 concepts in the "needs reinforcement" band, most recent first, with how many times each was missed in the last 30 days |
| `get_manager_concept_questions(group, learner, concept)` | Up to 5 questions behind that concept that the learner recently got wrong: the question text only. Never the learner's answer, never anything live (decision 5) |

**Scope.** With a `courses` share, a concept counts only if it belongs to a shared course: a goal through its published versions' curriculum nodes (`curriculum_node_concepts`), a course through its lessons (`course_lessons` → `lesson_concepts`), a lesson through `lesson_concepts`. Activity counts only evidence on those concepts and those lessons. Anything else returns nothing.

**Sources** (all existing): `public.user_concept_state` (bands), `public.learning_events` (`concept_evidence` rows carry the concept, the item and the score), `public.learner_activity_progress` (lesson completion), `public.knowledge_concepts` (names), `public.questions`, `public.flashcards` and `public.terms` (question text). Exam bank items (`assessment_items`) are left out in Phase 2: they include held-out readiness checks, and showing them to someone coaching would weaken those checks.

### 4.4 Assignments and notes

| Function | Does |
|---|---|
| `create_manager_assignment(group, learner, item_kind, item_id, note, due_on)` | Needs `manager_can_see`. The item must be published and public (official goals, public courses, public lessons), so the learner can open it |
| `withdraw_manager_assignment(assignment)` | The person who made it |
| `mark_my_assignment_done(assignment, done)` | The learner |
| `get_my_assignments()` | The learner's open assignments, with the assigner's display name in that group and `leads` = the learner is under 18 and the assigner is their guardian |
| `add_manager_note(group, learner, body, assignment)` | Needs `manager_can_see` |
| `mark_my_manager_notes_seen(ids)` | The learner |

**Status of an assignment** (shown to the manager only when the item is inside the learner's share): `done` when the learner marked it or, for a lesson, finished it; `started` when the learner has the goal, course or lesson among their learning contexts or any activity on it; otherwise `not started`. A passed date is shown as a plain date, never "overdue" and never red.

## 5. Tests (pgTAP)

One file per slice, every fixture synthetic and rolled back, in the style of `analytics_eligibility_admin_test.sql`. Each way round the checks gets its own assertion:

- **Switch off:** every function refuses (`42501`), including for members.
- **Signed out and guests:** every function refuses; a guest holding a valid code cannot join.
- **Non-member:** cannot read a summary, the questions, the members, or add an assignment or note; the error is the same as for a made-up id.
- **Removed or departed member:** loses every read at once; their assignments and notes are gone; a reused code fails.
- **Manager reading an unshared course:** with a `courses` share, concepts, questions and activity from other courses return nothing; changing the share to `none` empties everything.
- **Adult reaching a minor:** an adult who is not the teenager's guardian, in the same group, sees nothing and cannot assign or note until a guardian approves; the approval is per group; withdrawing it ends access; a teenager cannot join without a guardian; teenagers cannot invite; a teenager cannot stop sharing with their guardian's group; a teenager cannot restate their age while in a group.
- **Learner without a share** and **a learner who stopped sharing:** nothing reaches managers.
- **Invitations:** expired, revoked and used codes fail; codes are stored hashed; the inviter cannot accept their own code.
- **Leading:** `leads` is true only for a guardian's assignment to a teenager.
- **Erasure:** deleting either account removes memberships, shares, links, approvals, invitations, assignments and notes; a group left without an owner passes to its longest-standing adult member, and an empty group is deleted.
- **Privileges:** no table is readable by `anon` or `authenticated`; no function is callable by `anon`.

## 6. Feature switches (FLAG-010)

| Key | Controls | Server gate | Default |
|---|---|---|---|
| `people.manager_mode` | Every function in §4 and the People section | `private.manager_require_caller()` in every function | **ON** since 2026-12-07 (`20261213100000`) |
| `people.assignments_in_learn` | Whether assignments appear in Learn's next action | UI gate; reads come from `get_my_assignments`, itself behind `people.manager_mode` | **ON** since 2026-12-07 (`20261213100000`) |

Classification for both: owner = the owner; dependencies = accounts, the switch table, the progress tables above; safe OFF fallback = People hidden, Learn unchanged, all data kept untouched; privacy = shares one person's progress summary with people they chose, no analytics, nothing public; cost = database rows only, no email, no push, no AI; release evidence = the pgTAP files, widget tests, and a local walk with two accounts and a guest (§11).

## 7. Screens

**Where:** a **People** section in Progress (decision 11). Progress gets a fifth section, *People*, collapsed like the others, listing who you share with and who shares with you, and opening `/progress/people`. Nothing badges the Progress tab. Nothing new appears on Learn except through the next action (§8).

| Route | Screen |
|---|---|
| `/progress/people` | People: the age question on first visit; "People you help" (learners who share with me); "Who sees your progress" per group, with what they see and **Stop sharing**; suggestions and notes for me; pending approvals for parents; **Start a group** and **Invite** |
| `/progress/people/join?code=…` | Join: who invites you, what joining means, the share choice (everything / chosen courses / not yet), "This is my parent or guardian" when it applies. Guests are asked to create an account first |
| `/progress/people/:group/:learner` | Manager mode for one person: activity, assignments, concepts they keep missing (tap for the questions), **Suggest something**, **Leave a note** |

**Words.** The manager's side is called **Manager mode**. The learner's side names the person: "Shared with Mum", "Mum's suggestions", "From Mum" (decision 1). The learner never sees the word "manager". A short line coaches managers: "Notice effort and help with what's hard. Checking every answer tends to backfire." (Pomerantz et al. 2007.) New wording is listed in each PR for the owner's yes.

## 8. Assignments in Learn's next action

Decision 2: adults choose, children follow.

- **Adult learner:** an open assignment is a suggestion beside the primary action, never in its place. Learn shows one quiet line under the primary action, styled like the secondary review prompt: `Mum suggests: Fractions — for your test on Friday` with **Open**. At most one line (the oldest open assignment with a date, else the oldest). The §8.2 rule stands: the learner's most recent choice outranks it.
- **Learner under 18, with an open assignment from a guardian:** the assignment leads. New precedence case **2a**, after Resume (finishing a half-done activity still comes first) and before Reinforce: `AssignedActivity` — primary button opens the assignment; rationale line "From Mum." The teenager can still choose something else from the context switcher; the assignment stays primary until it is done or withdrawn.
- **Change control (`docs/ui/change-control.md` §14):** the PR that builds this updates `docs/ui/next-action-engine.md` (§5.2 table, case 2a, the adult suggestion line), `docs/ui/recommendation-ethics.md` (§8.2 exception: a parent's assignment for their under-18 child), `docs/ui/history/decision-log.md`, `docs/ui/acceptance-checklist.md` and the version in `docs/ui/README.md`. Reason: owner decision 2, 2026-12-06.
- **Engine:** `NextActionEngine.resolve` gains `List<AssignedItem> assignments` (pure input, tested exhaustively). `NextAction` gains `AssignedActivity` and an optional `suggestion` on every other action. `next_action_provider.dart` loads assignments only when both switches are on.

## 9. Leaving and erasure

- **Account deletion** (`delete_my_account`, ANA-007): every row in §2 that names the person is deleted by cascade in the same transaction — memberships, shares, share courses, age statement, guardian links both ways, approvals given or received, invitations made or used, assignments made or received, notes written or received, audit rows. A trigger after a membership is removed passes ownership to the longest-standing adult member, or deletes the group when nobody is left. `docs/analytics/ANA_007_ELIGIBILITY_AND_ERASURE.md` lists Manager mode under *Deleted*.
- **A relationship ends** (leave, removal, or stop sharing): leaving or removal deletes the membership, the share and its courses, approvals involving that person in that group, and every assignment and note between that person and the group's members in that group. The manager keeps nothing (doc §2.6). Stopping sharing keeps the membership but returns nothing to anyone from that moment; assignments stay so the learner keeps them as suggestions.
- **Guardian link** ends when either account is deleted or when the teenager turns 18 (it stops applying; the row is cleared the next time it is read).
- **Device:** nothing from Manager mode is cached on the device beyond the current screen.

## 10. Pull requests

Each one: full local CI (every `jobs.verify` step, `flutter test`, the pgTAP suite) before pushing; migrations tested on a throwaway Supabase stack with its own project id and ports; self-host bundle and security matrix regenerated; removed strings grepped against `tool/tests/test_browser_smoke.py`; auto-merge; after merge, the guarded deploy from a fresh worktree at `origin/main`, dry run first.

| PR | Contents |
|---|---|
| **MM-0** | This plan |
| **MM-1** | Server: the migration for §2, §3, §4 and §6, with pgTAP for §5; switch keys in Dart; ANA-007 and the codebase map updated |
| **MM-2** | Invitations and sharing: People screen, the age question, start a group, invite link, join screen, share choices, guardian confirmation and approvals, leave and remove; the Progress section |
| **MM-3** | Manager summary: the per-person screen with activity, assignments, concepts and questions on tap |
| **MM-4** | Assignments and notes, and the next-action change with its §14 entries |
| **MM-5** | Learner side: "Shared with Mum", "Mum's suggestions", notes, stop sharing, polished from the MM-2 skeleton |

Then the walk (§11) and the report to the owner.

## 11. Walk-through before asking to switch it on

On a local stack, with two signed-in accounts (and a third, a stated teenager) plus a guest, in a browser: start a group, invite, accept, share chosen courses, study, and check in the database that rows land (memberships, shares, evidence) and that the manager screen shows the activity and missed concepts. Then: a non-member sees nothing; a guest is refused; stopping sharing empties the manager's view; an adult who is not the parent sees nothing of the teenager until the parent approves.

## 12. Later phases (from the doc, unchanged)

- **Phase 3 — groups and organisations:** group-wide assignments; co-manager tools; teen study groups approved by each teen's parent; organisation owners and screens on `manager_organisations`; workplace limits (assigned courses only, terms wording); an admin tool to correct a stated age.
- **Phase 4 — replies**, once the moderation queue runs. **Phase 5 — child profiles** after a lawyer (plan: [LEARNINGAPP_CHILD_PROFILES_IMPLEMENTATION_PLAN_V1_0_2026-12-07.md](LEARNINGAPP_CHILD_PROFILES_IMPLEMENTATION_PLAN_V1_0_2026-12-07.md); built behind a switch that stays off until a legal review is recorded). **Phase 6 — hints** (separate). **Phase 7 — schools** after a lawyer (plan: [LEARNINGAPP_MANAGER_MODE_SCHOOLS_PLAN_V1_0_2026-12-07.md](LEARNINGAPP_MANAGER_MODE_SCHOOLS_PLAN_V1_0_2026-12-07.md); built behind a switch that stays off until a legal review is recorded). **Phase 8 — connecting adults.**
