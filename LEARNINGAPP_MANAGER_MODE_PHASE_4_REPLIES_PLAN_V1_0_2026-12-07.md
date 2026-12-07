# LearningApp — Manager mode, Phase 4: replies

## Implementation Plan — v1.0 (2026-12-07)

**Status:** accepted under the owner's standing delegation ("all your calls"). Plan #561; built in MM-R1. Build behind a new switch, `people.note_replies`, **OFF** in production until the owner says yes to the wording and to switching it on. **ON since 2026-12-07** (owner: "Approve all four"; migration `20261213190000`).
**Baseline:** `origin/main` at `5f394897`, newest migration `20261213110000`.
**Source:** [docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md](docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md) Part 3 (Phase 4: "short learner replies to a manager's note, with report and block", before it starts: "moderation queue running") and Part 4 decision 6 ("short learner replies later, once moderation is ready"). Builds on the Phase 2 plan, [LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md](LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md), whose rules all stand.
**Binding constraints, unchanged:** one owner, AI builds and reviews, zero spend; append-only migrations through the guarded deploy; default-OFF switch with real server gates (AGENTS.md FLAG-010); no badges; no push or email; the learner never sees the word "manager".

---

## 1. What Phase 4 delivers

1. **Reply.** A learner can answer a note someone left them with a short reply (up to 280 characters, at most 3 replies per note). The reply goes to the person who wrote the note, and to nobody else except, for a teenager, their parent or guardian.
2. **Report.** Whoever receives a note, a suggestion's note or a reply can report it. The report goes into the app's existing moderation queue, the reported text is removed from their screen at once, and the owner reviews it.
3. **Block.** Whoever receives one can also block its writer. A block takes effect at once, in every group, both ways: no notes, suggestions or replies between the two, and the notes between them are deleted. It can be undone from People.

Managers still cannot start a conversation beyond the one-way note (Phase 2). Replies are not chat: no reply to a reply, no typing indicators, no read receipts beyond the Phase 2 "seen".

## 2. The moderation queue (the gate in the doc)

**It is already running.** ECO-00B (`20261017000000_moderation_trust_and_safety.sql`) built `public.moderation_reports`, `public.moderation_actions`, `apply_moderation_action` and the queue screen `/moderation` (Settings → Moderation, shown to holders of `moderation_roles`). Community Q&A (`20261024000000`) and community lessons (`20261113010000`, `report_lesson_contribution`) already file into it with their own report functions. Phase 4 reuses it rather than building a second queue:

- New report target types `manager_note`, `manager_assignment` and `manager_note_reply`, added with the same drop-and-re-add of `moderation_reports_target_type_check` that `20261113010000` used. Every existing value is kept.
- A dedicated `report_people_message` (§4) files the report, like `report_lesson_contribution`: same reasons, the same 10-per-hour limit and duplicate guard.
- **The moderator can read what was reported, and nothing else.** Manager mode messages are private, so the queue cannot read them directly. At report time the server copies the reported text (and, for a reply, the note it answered, which the reporter wrote) into `private.people_reported_messages`, keyed by the report. A moderator-only `get_reported_people_message(report)` returns it. The copy is deleted when the report is resolved (dismissed or actioned) and when either person's account is deleted.
- **The queue screen** gains the three target types in `ModerationTargetType` (without them the screen cannot parse such a report) and a **Read the reported message** button for them.
- **What the moderator's actions do.** The reported text is already gone from the reporter's screen and the message is deleted (§4), so `hide` and `delete` need nothing more; every action is logged as today. There is no account suspension anywhere in the app yet; Phase 4 adds none. If a writer must be stopped, the owner removes them from the group or deletes the account, as for any other report. The reporter is not told the outcome (no messaging channel exists, and none is added).
- **Who sees reports:** the owner, as admin, and any moderator the owner appoints. No email or push: the owner checks the queue. Zero cost.

## 3. Data model

All new tables live in `private` with row-level security on and every privilege revoked from `anon` and `authenticated`, as in Phase 2. Every column naming a person has a foreign key to `auth.users` **ON DELETE CASCADE**, so the ANA-007 standing guards pass with no new exception.

| Table | Holds | Notes |
|---|---|---|
| `manager_note_replies` | `id`, `note_id` (→ `manager_notes` ON DELETE CASCADE), `group_id`, `author_id` (the learner), `recipient_id` (the note's writer), `body` (1–280), `created_at`, `seen_at` | Deleted with the note, so leaving, removal and account deletion clear replies exactly as Phase 2 clears notes |
| `people_blocks` | `blocker_id`, `blocked_id`, `created_at`; PK both | Person to person, in every group. Named `people_*` so Phase 8 (study partners) can reuse it |
| `people_reported_messages` | `report_id` (→ `moderation_reports` ON DELETE CASCADE, PK), `kind` (`note` · `assignment` · `reply`), `author_id`, `recipient_id`, `group_id`, `body`, `context_body` (the note a reply answers), `sent_at` | The moderator's copy (§2). Deleted on resolution |

**Limits:** 3 replies per note; 20 replies per person per day; 200 blocks per person; reports as in the queue (10 an hour).

## 4. Server functions

Every function: `SECURITY DEFINER`, `SET search_path = ''`, `EXECUTE` revoked from `PUBLIC` and `anon`, granted to `authenticated`, and starts with Phase 2's `private.manager_require_caller()` (switch `people.manager_mode`, signed in, not a guest) followed by `private.people_require_replies()`, which refuses with `42501` while `people.note_replies` is off. (Calling the Phase 2 check by name keeps the ANA-010 definer audit, which looks for it, unchanged.) No Phase 2 function is redefined: the parallel Phase 5, 6 and 8 work may touch them, and redefining one would silently drop the other's change.

| Function | Does |
|---|---|
| `reply_to_manager_note(note, body)` | Caller is the note's learner; the note's writer can still see them (`manager_can_see(writer, me, group)`: both still members, the share still on, and for a teenager the writer still a guardian or approved); no block either way; body 1–280; limits. Inserts the reply addressed to the note's writer |
| `get_my_note_replies()` | For the learner: for each note addressed to them, their replies and `can_reply` (the checks above). The app joins this to the Phase 2 notes list |
| `get_manager_note_replies(group, learner)` | Needs `manager_can_see(me, learner, group)`. Replies to notes **I** wrote, plus, when I am the learner's guardian, every reply the teenager wrote in that group (§5) |
| `get_my_unseen_note_reply_counts()` | Per group and learner, how many replies to me I have not opened. People shows "New reply" on that person's line. No badge anywhere else |
| `mark_note_replies_seen(ids)` | The reply's recipient only |
| `report_people_message(kind, id, reason, details, also_block)` | `kind` is `note`, `assignment` or `reply`. Caller must be the one it was addressed to (the note's or suggestion's learner; the reply's recipient), otherwise the same error as a made-up id. Reasons as in the queue. Copies the text (§2), files the report, deletes the message (a suggestion keeps its item and loses its note), and blocks the writer when asked |
| `block_person_from_message(kind, id)` | Blocks the writer of a message addressed to me, without reporting |
| `block_person(group, person)` | Blocks a member of a group I am in whom I may know about (`manager_person_reachable`), so a teenager cannot be probed |
| `unblock_person(person)` / `get_my_blocks()` | The list shows the name each blocked person uses in a group we still share, else "Someone you blocked" (app text) |
| `get_reported_people_message(report)` | **Moderators only** (`private.is_moderator()`), not behind either switch, so reports stay reviewable after a switch goes off. Kind, text, the note a reply answered, when it was sent, the account ids of writer and recipient and whether each is a teenager. Never an email |

**What a block does, at once and in one transaction:**
1. Stores the block.
2. Deletes every note between the two people, both ways, in every group (their replies go with them), and every suggestion the blocked person made for the blocker.
3. Deletes any parent's approval that lets one of them see the other when the other is a teenager, in every group.
4. From then on, triggers refuse (`P0001 blocked`) any new note, suggestion, reply or teenager approval between them, **whether or not `people.note_replies` is on**: a block keeps working if the switch is turned off.

A block does not stop an adult's progress sharing: that stays the learner's own choice, and the block screen says so ("To stop them seeing your progress, stop sharing as well"). Unblocking restores nothing.

## 5. Age rules (Phase 2 §3 stands; additions)

- A teenager replies only to notes from people who may see them: their parent or guardian, or someone a parent approved in that group. Checked again at reply time, so a withdrawn approval or a stopped share ends replies at once.
- **A teenager's parent or guardian sees the teenager's replies to anyone in the group**, as they already see others' notes to the teenager on the summary. The reply box tells the teenager so.
- **No block between a teenager and their own parent or guardian, either way** (`P0001 guardian_link`). A teenager can still report a parent's note; the report reaches the owner. This follows Phase 2 rule 5 (a teenager cannot leave or stop sharing with a group that holds their parent).
- A teenager's block on another adult also removes that adult's approval to see them (§4 step 3), and a parent cannot re-approve that adult while the block stands.
- The "Makes me feel unsafe" reason (`minor_safety`) is offered only when the reporter or the writer is a teenager.

## 6. Feature switch (FLAG-010)

| Key | Controls | Server gate | Default |
|---|---|---|---|
| `people.note_replies` | Replies, report and block in People | `private.people_require_replies()` in every function of §4 except the moderator reader; blocks already made are enforced by triggers regardless | **OFF** |

Owner = the owner; dependencies = `people.manager_mode`, the moderation queue; safe OFF fallback = Phase 2 exactly (one-way notes), replies kept but unread, blocks still enforced, reports still reviewable; privacy = a learner's reply reaches the note's writer (and a teenager's parent); a reported message is copied for review and deleted on resolution; no analytics events; cost = database rows only, no email, no push, no AI; release evidence = the pgTAP file, widget tests and the local walk (§9).

## 7. Screens

All inside `/progress/people` and the per-person screen. Nothing on Learn, nothing badges Progress.

- **Learner, "Notes for you":** each note gets **Reply** (when `can_reply`) and a **⋮** menu with **Report** and **Block {name}**. My replies show under the note ("You replied: …"). The reply sheet: three quick replies ("Thanks!", "Got it", "Can you help me with this?"), a 280-character field, **Send**. For a teenager: "Your parent or guardian can see your replies."
- **Learner, "Suggestions for you":** the **⋮** menu gets **Report** and **Block {name}** for a suggestion with a note.
- **Manager, per-person screen:** under each of my notes, the learner's replies, newest last, with **Report** and **Block**; opening the screen marks them seen. A guardian also sees the teenager's replies to others, labelled with whom they answered.
- **People:** "New reply" on a person's line when they replied; **People you blocked** at the bottom when non-empty, each with **Unblock**.
- **Report sheet:** reasons, optional details (up to 500), "Also block {name}", **Report**. After: "Thanks. It's been removed and the app's owner will look at it."
- **Block confirmation:** says what a block does (§4) in two sentences.
- **Moderation queue:** the three target types and **Read the reported message**.

Every new string is listed in the build PR for the owner's yes.

## 8. Tests

**pgTAP** (`supabase/tests/manager_mode_replies_test.sql`, synthetic fixtures, rolled back), each way round its own assertion:

- **Switch:** with `people.note_replies` off every §4 function refuses (`42501`) except the moderator reader; with `people.manager_mode` off everything refuses; blocks still refuse new notes with the switch off.
- **Signed out and guests:** refused.
- **Reply rules:** only the note's learner replies; not to someone else's note; not after the writer left, was removed, or the share stopped; not after a parent withdrew approval; body length; 3 per note; 20 a day.
- **Who reads replies:** the note's writer; another manager in the group does not; a non-member does not; a guardian sees their teenager's replies to others; an approved adult does not see the teenager's replies to the parent.
- **Removed or departed members:** leaving or removal deletes their notes' replies; account deletion deletes replies, blocks and reported copies.
- **Report:** only the addressee; a made-up id and someone else's message give the same error; the text is copied, the message deleted, the queue row filed with the right type; duplicate and hourly limits; `also_block` blocks; moderators read the copy, others cannot; resolving deletes the copy.
- **Block:** both directions refused for notes, suggestions, replies; notes and suggestions removed; teenager approvals removed and re-approval refused; teenager ↔ guardian block refused both ways; a teenager the caller may not know about cannot be blocked (same error as a stranger); unblock.
- **Privileges:** no new table readable by `anon` or `authenticated`; no new function callable by `anon`; ANA-007 guards pass unchanged.

**Flutter:** service tests for every call and error code; widget tests for the reply sheet (quick replies, length, teenager line), the note menu (Report, Block), the report sheet, the blocked list and Unblock, the manager's replies under notes, "New reply", the guardian-link refusal message, switch OFF hiding everything; the moderation queue parses the new target types.

## 9. Walk-through

On a throwaway local stack with both switches on there: two adults (A, B) in a "together" group, a parent P with teenager T, an outsider O and a guest. A notes B; B replies; A sees it and "New reply"; rows land in `manager_note_replies`. P notes T; T replies with the teenager line shown; P sees it. P approves A for T; A notes T; T replies; P sees T's reply to A. T reports A's note with "Also block": the note goes, `moderation_reports` and `people_reported_messages` gain a row, the block lands, A loses sight of T; the owner (admin) reads it in `/moderation` and resolves it; the copy goes. T cannot block P. B blocks A; A cannot note B. O sees nothing; the guest is refused. Switch off: People shows Phase 2 only.

## 10. Pull requests

Each: full local CI (every `jobs.verify` step, `flutter test`, pgTAP on a throwaway stack with its own project id and ports, never the shared one), self-host bundle and security matrix regenerated, removed strings grepped against `tool/tests/test_browser_smoke.py`, auto-merge, `main` merged in to stay current (no rebase or force-push). After merge: guarded deploy from a fresh worktree detached at `origin/main`, dry run first. The switch stays OFF in production.

| PR | Contents |
|---|---|
| **MM-R0** | This plan |
| **MM-R1** | Everything else in one batch: the migration (§2–§6) with its pgTAP file; switch key in Dart and the registry seed; service, models, provider; the learner, manager, People and moderation queue screens with widget tests; `CODEBASE_MAP.md` People section, `docs/ui/progress.md`, ANA-007 erasure doc, the doc's Part 3 status; the new wording listed for the owner |

**Migration version:** the AGENTS.md rule at build time (`20261213130000`: `20261213120000` went to freshness FR-5, #564, while this was built). Phases 5, 6 and 8 run in parallel and may take the same version; whichever merges second renames its own unmerged file.

**Overlap with Phase 8:** study partners also need report and block (doc §2.5). Phase 8 should reuse `private.people_blocks` and the queue; if it also extends `moderation_reports_target_type_check`, the second to merge must carry the other's values in its list (the constraint is replaced whole). Recorded in the shared notes for the parallel sessions.

## 11. Owner decisions still open

None block building. Before switching on: the owner's yes to the wording (listed in MM-R1) and to the switch. Engineering calls taken here under the delegation, which the owner may reverse: teenagers cannot block a parent (they can report); a parent sees their teenager's replies; reported text is kept only until the report is resolved; no account suspension is added.
