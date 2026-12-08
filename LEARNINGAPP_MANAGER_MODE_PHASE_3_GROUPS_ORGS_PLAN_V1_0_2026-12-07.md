# LearningApp — Manager mode, Phase 3: groups and organisations

## Implementation Plan — v1.0 (2026-12-07)

**Status:** accepted under the owner's standing delegation ("all your calls"); the owner asked on 2026-12-07 to proceed with Phases 3 and 7. MM-G0 #570 merged. MM-G1 built behind two new switches, `people.group_tools` and `people.organisations`, both **OFF** in production until the owner says yes to the wording and to switching each on. MM-G1 #574 deployed 2026-12-07; the owner said yes to the wording, the terms paragraph and both switches on 2026-12-08 ("Phase 3 is a yes so go and you can turn them on"): both **ON** by migration `20261213220000`, and the paragraph is in `docs/legal/TERMS_OF_SERVICE.md` §4.
**Baseline:** `origin/main` at `13989c67`, newest migration `20261213160000`; Phase 8 (#569) holds `20261213170000`.
**Source:** [docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md](docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md) Part 3 row 3 ("group assignments; co-managers; study groups where everyone shares; organisations holding groups; per-course sharing; workplace limits"), §2.2 items 5 and "what a manager cannot do", §2.6 and §2.7. Builds on the Phase 2 plan, [LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md](LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md); all of its rules stand, as do Phase 4's blocks and Phase 5's child profiles.
**Binding constraints, unchanged:** one owner, AI builds and reviews, zero spend; append-only migrations through the guarded deploy; default-OFF switches with real server gates (AGENTS.md FLAG-010); three destinations, nothing new on Learn, no badges; the learner never sees the word "manager"; summaries only, never answers live.

---

## 1. What Phase 3 delivers

**Group tools** (`people.group_tools`), for every group:

1. **Suggest to everyone.** A member who helps in a group suggests one goal, course or lesson, with a note and an optional date, to every person there whose progress they can see. Each person gets it as an ordinary suggestion ("From Mum"), so Learn and the learner's list are unchanged. The helper sees one line per group suggestion with where each person stands, and can withdraw it for everyone at once.
2. **Co-managers.** A group's owner can make another adult member a co-owner (same powers: invite, remove, change roles, delete the group) or let them help (see and support the people who share). Every member and every learner still sees who helps (Phase 2 decision 4).
3. **Study groups where everyone shares.** "Learn together" groups are the study groups. Joining one now starts with "Share everything" chosen (the person can change it or choose "Not yet"), and the group card says that everyone there shares. For teenagers: a parent can, in one step, let every other current member of a study group see their teenager ("Let everyone here see Sam's progress"), after a confirmation that names them. Later joiners still need the parent's yes. This is how teenagers form study groups with friends their own age with each parent's approval (doc §2.2).
4. **Delete a group.** An owner can delete a group. Its memberships, sharing, suggestions and notes go; nobody's own progress is touched.

**Organisations** (`people.organisations`):

5. **An organisation is a group that holds other groups** (doc §2.7): a workplace holds teams, a volunteer group holds rotas. It has **owners** and **managers** (its staff). An adult starts one, agreeing that progress figures are not for grading, hiring or discipline. Owners invite managers by a one-use link (the person's yes), make another member an owner, **hand over ownership**, remove staff, and delete the organisation.
6. **Teams inside it.** Owners and managers create groups inside the organisation, each with the **courses it covers** (1–20 published goals, courses or lessons). Owners can add a manager to a team and change its courses.
7. **Workplace limits, on the server, whatever the switches** (§5): only adults in an organisation's groups; a person joins only by accepting an invitation and can always leave; they share **only courses the team covers, chosen by them**, never "everything"; helpers there must be the organisation's staff; suggestions there must be one of those courses; the per-person screen shows the summary and the concepts they keep missing, **not the questions behind them**; nothing else about the person (other groups, other courses, family) is visible.
8. **Ending.** Deleting a team or the organisation ends its sharing at once; a person's own progress, everywhere, is never deleted.

**Per-course sharing** already exists for every group (Phase 2, `manager_share_courses`). Phase 3 adds the team's course list and makes it the ceiling for an organisation's groups.

**Not in Phase 3:** schools (Phase 7 builds them on this model, after a lawyer: no school consent, no FERPA pieces here); an admin tool to correct a stated age (deferred: Phase 8's age-statement trigger must be reconciled first); per-course helpers inside one group (two groups do the same job).

## 2. Data model

All new tables live in `private` with row-level security on and every privilege revoked from `anon` and `authenticated`. Every column naming a person has a foreign key to `auth.users` **ON DELETE CASCADE**, so the ANA-007 standing guards pass with no new exception.

| Table | Holds | Notes |
|---|---|---|
| `manager_organisations` (Phase 2, unused until now) | gains `limits_agreed_at` | `kind` stays `school` · `workplace` · `volunteer` · `other`; Phase 3 functions refuse `school` (`P0001 schools_later`) |
| `manager_organisation_members` | `organisation_id`, `user_id`, `display_name` (1–40), `role` (`owner` · `manager`), `joined_at` | The staff. Learners are not organisation members; they are members of its groups |
| `manager_organisation_invites` | `id`, `organisation_id`, `created_by`, `code_hash` (SHA-256, unique), `created_at`, `expires_at` (7 days), `used_by`, `used_at`, `revoked_at` | One use each; the code is shown once and never stored, as in Phase 2 |
| `manager_organisation_events` | `id`, `organisation_id`, `actor_id`, `subject_id`, `event`, `at` | Created, joined, left, removed, role changed, handed over, group created or deleted, courses changed. Ids only |
| `manager_group_courses` | `group_id`, `root_type` (`target` · `course` · `lesson`), `root_id` | The courses an organisation's group covers |
| `manager_group_suggestions` | `id`, `group_id`, `assigned_by`, `item_kind`, `item_id`, `note`, `due_on`, `created_at` | One row per "suggest to everyone"; `manager_assignments` gains `group_suggestion_id` (→ here, ON DELETE CASCADE), so withdrawing it withdraws every copy |

`manager_events.event` gains `roles_changed`, `group_deleted` and `minor_approved_all` (the constraint is dropped and re-added with every Phase 2 value kept).

**Limits (free tier, no abuse):** 10 organisations per person (as staff); 50 staff per organisation; 100 groups per organisation; 20 open staff invitations per organisation; 20 courses per group; 20 group suggestions open per group per helper. Phase 2's limits (20 groups per person, 30 members per group, 50 open suggestions per learner per group) apply unchanged, and a group suggestion skips anyone already at 50.

**Generality for Phase 7 (schools).** Nothing is workplace-specific in the tables. Two small helpers decide what an organisation's kind allows, and Phase 7 replaces them (`CREATE OR REPLACE`) rather than the triggers: `private.manager_organisation_allows_minors(organisation)` (false for every kind in Phase 3) and `private.manager_group_shows_questions(group)` (false for any organisation's group). Phase 7 adds `school` handling to the create function's kind check.

## 3. Server functions

Every function: `SECURITY DEFINER`, `SET search_path = ''`, `EXECUTE` revoked from `PUBLIC` and `anon`, granted to `authenticated`, and starts with Phase 2's `private.manager_require_caller()` (switch `people.manager_mode`, signed in, not a guest; child profiles are guests) followed by its own switch check, which refuses with `42501 feature_disabled`. "Not allowed" and "no such thing" give the same error so ids cannot be probed.

### 3.1 Group tools (`private.people_require_group_tools()`)

| Function | Does |
|---|---|
| `suggest_to_manager_group(group, item_kind, item_id, note, due_on)` | Caller helps in the group. Creates one suggestion for every member the caller `manager_can_see`, skipping anyone blocked either way (Phase 4) or at the 50 limit. Item and date rules as Phase 2; in an organisation's group the item must be one of its courses. Returns how many it reached; none → `P0001 nobody_to_suggest`, nothing kept |
| `withdraw_manager_group_suggestion(suggestion)` | The person who made it. Every copy goes |
| `get_manager_group_suggestions(group)` | The caller's group view: each group suggestion in the group, and for each person the caller can still see, where it stands (`done`, `started`, `not_started`, or `not_shared` when outside what they share). In name order, no totals, no ranking |
| `set_manager_member_roles(group, member, helps, co_owner)` | An owner. Giving `helps` or `co_owner` needs an adult (and, in an organisation's group, its staff). Refused: leaving the group without an owner (`P0001 last_owner`), taking `helps` from a parent whose teenager is in the group (`P0001 guardian_link`), leaving someone with no role (`P0001 needs_a_role`). Changing the learner side stays the learner's own choice (Phase 2) |
| `approve_manager_group_for_minor(group, minor, approve)` | A parent of a teenager in the group approves (or withdraws) every other current member at once, skipping the teenager's other parents and anyone blocked. Returns the names it covered |
| `delete_manager_group(group)` | A group owner (with `people.group_tools` on), or an owner of the group's organisation (with `people.organisations` on) |
| `get_my_group_details()` | For each of my groups: its organisation (name, kind) if any, the courses it covers, whether I can delete it, whether everyone there is asked to share. Needs either switch |

### 3.2 Organisations (`private.people_require_organisations()`)

| Function | Does |
|---|---|
| `create_organisation(name, kind, display_name, agree_limits)` | Adults only; `agree_limits` must be true; `school` refused. The caller becomes its owner |
| `get_my_organisations()` | For each organisation I am staff of: name, kind, my role, the staff, its groups (name, courses, helpers' names, how many people learn there) and open staff invitations (owners). **No one's progress** |
| `create_organisation_invite(organisation)` | Owners; returns the code once |
| `preview_organisation_invite(code)` / `accept_organisation_invite(code, display_name)` | Adults only; accepting makes the person a manager |
| `revoke_organisation_invite(invite)` | The creator or an owner |
| `set_organisation_member_role(organisation, member, role)` | Owners; at least one owner always remains (`P0001 last_owner`) |
| `hand_over_organisation(organisation, member)` | An owner makes another staff member an owner and becomes a manager, in one step |
| `remove_organisation_member(organisation, member)` / `leave_organisation(organisation)` | Removes the person from the staff and from every group of the organisation. The last owner cannot leave (`P0001 hand_over_first`) |
| `delete_organisation(organisation, confirm_name)` | Owners; the typed name must match. Deletes its groups (ending their sharing) and the organisation |
| `create_organisation_group(organisation, name, display_name, courses)` | Staff. A "helping" group: the creator helps, the people invited learn |
| `set_organisation_group_courses(group, courses)` | An owner of the organisation or of the group. A course taken off the list leaves every learner's share there at once; one added is shared only when each learner chooses it |
| `add_organisation_member_to_group(group, member)` | Owners: a staff member joins a team as a helper |

**Always on (only `people.manager_mode`):** `get_manager_invite_limits(code)` returns, for a group invitation, the organisation's name and kind and the courses the group covers, so the join screen can say exactly what will be shared even if a Phase 3 switch is later turned off.

**One Phase 2 function is redefined:** `get_manager_concept_questions` gains one check (`manager_group_shows_questions`), returning nothing in an organisation's group. Signature and grants unchanged; the parallel phases do not redefine it.

### 3.3 Workplace limits as triggers (whatever the switches say)

So the limits hold for every Phase 2 path too (`accept_manager_invite`, `set_my_manager_share`, `create_manager_assignment`):

- **Members** (`manager_group_members`, before insert or update): in an organisation's group, a non-adult is refused (`P0001 adults_only`) unless the organisation's kind allows minors; a helper must be its staff (`P0001 staff_only`).
- **Shares** (`manager_shares`, before insert or update): scope must be `courses` there (`P0001 courses_only`).
- **Shared courses** (`manager_share_courses`, before insert): must be on the group's list (`22023 course_not_in_group`).
- **Suggestions** (`manager_assignments`, before insert): the item must be on the group's list, or a lesson inside one of its courses (`22023 course_not_in_group`).
- **Course list** (`manager_group_courses`, after delete): removes that course from every share in the group.
- **Organisation** (before delete): deletes its groups first (the Phase 2 foreign key would otherwise only detach them and lift the limits).
- **Staff** (after delete): removes the person from the organisation's groups; passes ownership to the longest-standing manager when no owner is left; deletes the organisation when no staff are left.
- **Group owner in an organisation** (after a member leaves): Phase 2 passes ownership to the longest-standing adult; in an organisation's group it passes to the longest-standing staff helper instead, so a learner never becomes a team's owner.

Groups cannot be moved into or out of an organisation: limits apply from the day a team is made, and people join knowing them.

## 4. Age and children

- Phase 2 §3 stands for every group. Teenagers keep joining only through a parent; a parent's one-step approval (§3.1) covers only members present at that moment, never later joiners, never blocked people.
- An organisation's groups and staff are **adults only** in Phase 3. Child profiles cannot use People at all (Phase 5, guests).
- Teenagers still cannot create groups or invite; a parent starts the study group and invites their own teenager and the other parents, who invite theirs.

## 5. Privacy, the workplace and cost

- **Joining needs the adult's yes; an adult can always leave** (Phase 2 `leave_manager_group`, unchanged; no organisation function can add a learner). Staff are added only by accepting an invitation.
- **Managers see only what helps learning.** In an organisation's groups: the summary (activity, suggestions, concepts they keep missing) for the courses the team covers that the person chose; never the questions behind a concept, never other groups or courses, never which other groups the person is in. The organisation's owners see the team list and staff, never anyone's progress unless they help in that team.
- **Not for grading, hiring or discipline.** The app cannot enforce this, so it shows only what helps learning (above), the owner agrees to it when creating the organisation (`limits_agreed_at`), the per-person screen in an organisation's group repeats it to helpers, and a short terms paragraph is drafted in the MM-G1 pull request, to be added to `docs/legal/TERMS_OF_SERVICE.md` only with the owner's yes.
- **The group view** lists people in name order with where each suggestion stands. No totals, scores, rankings or comparisons.
- **Analytics:** no new events; the notice is untouched.
- **Cost:** database rows only. No email, push, AI or paid service; invitations are links the person shares themselves.

## 6. Feature switches (FLAG-010)

| Key | Controls | Server gate | Default |
|---|---|---|---|
| `people.group_tools` | Suggest to everyone, the group view, co-owners and helpers, a parent's one-step approval, deleting a group | `private.people_require_group_tools()` in every §3.1 function (deleting: either switch, by path) | **OFF**; **ON** since 2026-12-08 |
| `people.organisations` | Organisations, their staff and teams, course lists | `private.people_require_organisations()` in every §3.2 function | **OFF**; **ON** since 2026-12-08 |

Both: owner = the owner; dependencies = `people.manager_mode`, Phase 2 tables, Phase 4 blocks; safe OFF fallback = Phase 2 exactly, data kept, existing group suggestions stay as ordinary suggestions, organisations' groups keep working as Phase 2 groups **with the §3.3 limits still enforced**, staff screens hidden; privacy and cost as §5; release evidence = the pgTAP file, widget tests and the local walk (§9).

## 7. Screens

All inside `/progress/people`. Nothing on Learn, nothing badges Progress.

- **Group card (People):** for helpers, **Suggest to everyone** and **Group suggestions** (each with who has done, started or not started it, and **Withdraw**); for owners, a member's **⋮** gains **Make co-owner** / **Let them help** / **Stop helping**, and the card gains **Delete group**; for a parent with a teenager in a study group, **Let everyone here see {name}'s progress**. An organisation's group shows "Part of {organisation}. Shares only: {courses}."
- **Join screen:** a study group starts on "Share everything" with "Everyone in a study group shares their progress with each other. You can change this at any time." An organisation's group shows its name and kind and a checkbox per course it covers (all ticked, at least one needed), no "Everything", and: "{organisation} sees only the courses you tick, and only what helps you learn. It isn't for grading, hiring or discipline. You can leave at any time."
- **People → Organisations** (adults, switch on): your organisations and **Start an organisation** (name, kind, your name, and the agreement box).
- **`/progress/people/org/:id`:** staff with roles (owners: invite, make owner, hand over, remove), teams with their courses and helpers (**New team**, **Courses**, **Add a helper**, **Delete team**, **Invite someone** opening Phase 2's invite as a learner), **Leave** and, for owners, **Delete organisation** (type the name).
- **`/progress/people/org-join?code=…`:** who invites you, what being staff means, your name, **Join**.
- **Per-person screen in an organisation's group:** no questions on tap; the line "These figures are to help {name} learn, not for grading, hiring or discipline."

Every new string is listed in the build PR for the owner's yes. `docs/ui/progress.md` §5.5 and the decision log (entry J3) are updated with the code.

## 8. Tests

**pgTAP** (`supabase/tests/manager_mode_groups_orgs_test.sql`, synthetic fixtures, rolled back), each way round its own assertion:

- **Switches:** with `people.group_tools` off every §3.1 function refuses (`42501`); with `people.organisations` off every §3.2 function refuses; with `people.manager_mode` off everything refuses, including `get_manager_invite_limits`; with both Phase 3 switches off the §3.3 limits still refuse an "everything" share, an outside course, an outside helper and a teenager in an organisation's group.
- **Signed out and guests:** refused.
- **Group suggestions:** reaches only people the caller can see (not unshared, not a teenager without approval, not blocked, not the caller); a non-helper and a non-member get the same error as a made-up id; withdraw removes every copy; the group view shows `not_shared` outside a course share; nobody reachable keeps nothing.
- **Co-owners:** only owners change roles; adults only; last owner kept; guardian keeps helping; a co-owner can remove and delete.
- **Parent's one-step approval:** only the teenager's parent; covers current non-parent members, skips blocked; later joiners not covered; withdrawing removes all.
- **Delete group:** owner or organisation owner only; memberships, shares, suggestions, notes gone; the learner's `learning_events` and `learner_activity_progress` untouched.
- **Organisations:** create (adults, agreement, no `school`); invite, preview, accept, used/expired/revoked codes, own code; roles, last owner, hand over; remove and leave also leave the teams; delete needs the name and removes the teams; staff limits.
- **Workplace limits:** "everything" share refused; course outside the list refused at join and at change; outside helper refused at accept and by role change; teenager refused; outside suggestion refused; questions empty there but present in an ordinary group; removing a course takes it out of every share; an owner who is not helping in a team sees nobody's progress.
- **Erasure:** deleting a staff account passes ownership or deletes an empty organisation; deleting a learner leaves the organisation alone; ANA-007 guards unchanged.
- **Privileges:** no new table readable by `anon` or `authenticated`; no new function callable by `anon`.

**Flutter:** service tests for every call and error code; widget tests for the group card tools, the suggest-to-everyone dialog, the group view, role menu, delete, the parent's one-step approval, the join screen's study-group default and organisation course boxes, the organisations list and screen, the staff join screen, and each switch OFF hiding its parts.

## 9. Walk-through

On a throwaway local stack with every switch on there only: an organisation owner (O) creates "Acme" (workplace) and a team "Excel basics" with one course; invites a manager (M) as staff; M joins and is added to the team; M invites adult learner L to the team; L sees the limits, ticks the course, joins; L studies; M sees L's summary without questions; M suggests to everyone; L sees "From M". A co-manager (C) is made co-owner of a family group by its owner and can remove and delete. An outsider (X) sees nothing and gets refusals; a guest is refused. Each step checks the rows in the database. O hands the organisation to M; M deletes the team; L's progress rows are still there.

## 10. Pull requests

Each: full local CI (every `jobs.verify` step, `flutter test`, pgTAP on a throwaway stack with its own project id and ports, never the shared one), self-host bundle and security matrix regenerated, removed strings grepped against `tool/tests/test_browser_smoke.py`, auto-merge, `main` merged in to stay current (no rebase or force-push). After merge: guarded deploy from a fresh worktree at `origin/main`, dry run first. Both switches stay OFF in production.

| PR | Contents |
|---|---|
| **MM-G0** | This plan |
| **MM-G1** | Everything else in one batch: the migration (§2, §3, §6) with its pgTAP file; switch keys in Dart and the registry seed; models, service, providers; the People, join, organisation and staff-join screens with widget tests; `CODEBASE_MAP.md` People section, `docs/ui/progress.md` and the decision log, ANA-007 erasure doc, the doc's Part 3 status, the terms paragraph; the new wording listed for the owner |

**Migration version:** `20261213210000`, by the AGENTS.md rule at build time (Phase 8 holds `20261213170000`, #572 `20261213180000`, #573 `20261213190000`, #575 `20261213200000`). Phase 7 builds on this model in a parallel session and will take a later version.

## 11. Owner decisions still open

None block building. Before switching on: the owner's yes to the wording and the terms paragraph (listed in MM-G1) and to each switch. Engineering calls taken here under the delegation, which the owner may reverse: two switches rather than one (organisations carry more risk than family group tools); an organisation's groups are adults-only, "helping"-style, and its helpers must be staff; no questions on tap in an organisation's group; a parent's one-step approval never covers later joiners; no admin age-correction tool yet.
