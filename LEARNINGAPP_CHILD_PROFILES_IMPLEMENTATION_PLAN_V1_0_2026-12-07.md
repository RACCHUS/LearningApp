# LearningApp — Children's profiles (Manager mode Phase 5)

## Implementation Plan — v1.0 (2026-12-07)

**Status:** accepted under the owner's standing delegation for engineering calls. **Built behind a switch that cannot be turned on until a legal review is recorded** (§10). Nothing here is a legal conclusion: §2 lists questions for a lawyer. CP-1 #568 deployed 2026-12-07 with the switch off. On 2026-12-08 the owner said yes to the words in #568 and chose to wait for a lawyer's answers before the review is recorded; the form for recording it is in Admin → Features.
**Baseline:** `origin/main` at `5f394897`, newest migration `20261213110000`.
**Source:** [docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md](docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md) §2.4, Part 3 (Phase 5: "Parent-created profiles for under-13s, family-device sign-in, parent controls"; before it starts: "Legal review; Phase 2"), and Part 4 decisions 3 and 9 ("A lawyer before parent-created profiles for under-13s (COPPA)"). Phase 2 plan: [LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md](LEARNINGAPP_MANAGER_MODE_IMPLEMENTATION_PLAN_V1_0_2026-12-06.md). This plan changes none of the owner's decisions.
**Binding constraints, unchanged:** one owner, AI builds and reviews, zero spend; append-only migrations through the guarded deploy path; default-OFF switches with real server gates (AGENTS.md FLAG-010); three navigation destinations, nothing new on Learn; no analytics notice change; new learner-facing words, terms and privacy text need the owner's yes.

---

## 1. What Phase 5 delivers

A parent with an account can, from **Progress → People**:

1. **Add a child** under 13: a first name or nickname, the month and year of birth, and the parent's consent after reading a short notice (§5).
2. **Start the child's profile on this device.** The device then belongs to the child until a parent signs in again (§6). The child needs no email and no password.
3. **Switch** between their own account and each child's profile on the same device: a parent opens a profile with one tap; the child gets back to the parent's account only by a parent signing in.
4. **See** what each child did (the Phase 2 summary: activity, lessons finished, concepts they keep missing, questions on tap) and **delete everything** about a child with one confirmed action (§7).

A child on their profile can learn: Learn, Library and Progress, lessons, flashcards, practice and reviews, as a guest can today, minus everything in §3.

**Not in Phase 5:** a profile on more than one device; a second parent on the same profile; a parent choosing which courses a child may open or setting study time; suggestions from parent to child in Learn; turning a profile into the child's own account at 13 or 18. These are listed in §15 for later.

## 2. Legal questions for the reviewer

Decision 9 asks for a lawyer before this is released. The switch stays OFF in production until the owner records the review (§10). These are the questions; the reviewer's answers may change §3–§11 before release. Nothing below is a legal conclusion.

**Context the reviewer needs.** LearningApp is a free web app (PWA) run by one person in Florida, used by family and friends but reachable by anyone. No ads, no sale of data, no paid services. Data is stored by Supabase (database, sign-in) and the app is served from Firebase Hosting. Today the terms (§3) say under-18s use Private Study Mode with a parent's consent, and Manager mode refuses anyone who states they are under 13.

### 2.1 COPPA (United States)

1. **Does COPPA apply, and how?** Once child profiles exist the operator has actual knowledge that it collects information from children under 13. Is the app then a general-audience service with actual knowledge, a mixed-audience service, or directed to children? Does the family-and-friends scale or the absence of any revenue change anything?
2. **What counts as personal information here?** The profile holds: a first name or nickname typed by the parent, birth month and year, a persistent account identifier and session tokens, and learning records (answers scored right or wrong, times, lessons finished, concepts). Supabase's logs hold IP addresses and the identifier. Which of these are personal information collected *from the child*, and does the "support for the internal operations" exception cover the identifier and tokens?
3. **Is our consent method verifiable parental consent?** Planned method: the parent is signed in to their own registered account (Google or email), has stated they are an adult, reads a direct notice, states they are the child's parent or legal guardian and ticks consent. Is that "reasonably calculated, in light of available technology, to ensure that the person providing consent is the child's parent"? If not, which method from the Rule fits a zero-cost app (for example: a signed consent form returned by post or scan; "email plus", if it is available when nothing is disclosed to third parties, which would need us to send a confirmation email; a knowledge-based or ID check through a provider)? What does each cost?
4. **Direct notice and privacy policy.** Is the draft notice in §13 sufficient as the direct notice to the parent? What must the privacy policy's children's section contain (operator name and contact, what is collected, how used, no disclosure, parents' rights)? Does an individual operator need to publish a postal address or phone number?
5. **Service providers.** Are Supabase and Firebase Hosting service providers whose processing needs no separate consent? Do we need their data processing terms on file, and are their standard free-tier terms enough? We plan no other recipient (no analytics, no AI provider, no push service for children: §3). The 2025 amendments to the COPPA Rule added separate consent for disclosures to third parties: confirm that nothing here triggers it.
6. **Security programme and retention policy.** The amended Rule asks for a written information security programme and a written retention policy (please confirm the requirements and the compliance date). Is §11 (deletion after 12 months without use, deletion on request, backups no older than 30 days) an adequate retention policy? What should the written security programme contain for a one-person project?
7. **Parents' rights.** Do these meet the right to review, delete and refuse further collection: the in-app summary; opening the child's profile on the family device to see everything the child sees; one-tap deletion that removes everything at once (§7, §11)? Must we also offer a download? How fast must a deletion take effect, and are backups up to 30 days old acceptable?
8. **Age screening elsewhere.** Sign-up does not ask for age today; Manager mode asks for month and year and refuses under-13s. Once child profiles exist, do we need a neutral age screen at account sign-up, and what must happen if a registered account turns out to belong to a child under 13?
9. **State laws.** Which state children's privacy or age-appropriate-design laws apply to a free service run from Florida that family members in other states may use?
10. **Terms.** Terms §3 needs a change to allow parent-created profiles under 13. Who accepts the terms for a child profile, and what should they say?

### 2.2 GDPR-K and the UK Children's Code (only if a child lives in the EU or UK)

11. Will any child profile be used by a child living in the EU or UK? If yes: what is the lawful basis for a child's learning records; whose consent is needed and at what age (Article 8 sets 13 to 16 by country; the UK sets 13)?
12. Does the UK Age Appropriate Design Code apply to a free family app reachable in the UK, and if so, do we need a data protection impact assessment? Is what the child sees about their parent's view (§13: "A parent can see your progress") enough for its standard on parental controls?

If no child outside the US will use it, the reviewer may say so and skip 11–12; the owner records that answer.

### 2.3 Free routes to an answer

None of these is a lawyer's opinion unless a lawyer gives it, and none costs money as far as we know:

- **A law school clinic.** Many US law schools run technology, privacy or small-business clinics in which supervised students advise individuals and small projects at no charge. A Florida school is the natural first ask.
- **Pro bono programmes** run by bar associations or legal aid organisations for small nonprofits and open-source projects. Eligibility varies; some refer to volunteer lawyers.
- **The FTC's own guidance** (the COPPA Rule at 16 CFR Part 312 and the FTC's COPPA FAQs) is free to read, and the FTC's business guidance pages list a staff contact for COPPA questions. Staff answers are informal and are not legal advice, so they would not by themselves meet decision 9.
- **The UK ICO** (only if §2.2 applies) publishes the Children's Code and runs a free helpline for small organisations.

### 2.4 What "recorded" means

The owner records the review in **Admin → Features** (§10), with **Record the legal review** on the Children's profiles card: who reviewed it (for example "Florida law school clinic, supervised by …"), a short summary of the answers, and a reference (date of the letter or email). If the answers require changes, those changes ship and are walked before the owner records the review.

## 3. Data minimisation: what a child profile can and cannot do

A child profile is a guest-style sign-in (§6) linked to the parent on the server. Everything a guest cannot do today, a child cannot do either. Guest status is **locked** for a child: the server refuses to give the profile an email, a phone number or a Google sign-in (§9.1), so every existing "guests refused" check keeps holding for children. On top of that, these server gates refuse a child even where a guest is allowed:

| Area | Child profile | Enforced by |
|---|---|---|
| Lessons, flashcards, practice, reviews, Progress | Yes | Existing guest rules (including the 5-lesson cap for lessons a guest makes) |
| Optional analytics (product events, prompt-quality sharing) | **No** | Guests are refused today; guest status is locked |
| Manager mode, groups, invitations, notes, replies (Phase 4), study partners (Phase 8) | **No** | `manager_require_caller` refuses guests; locked guest status; Phases 4 and 8 also call `private.is_child_profile` |
| Community Q&A: questions, answers, votes | **No** | Row trigger on each table (§9.2) |
| Educator profiles and follows | **No** | Row trigger |
| Making anything public or shareable by link: lessons, courses, goals, career paths | **No** (private only) | Row trigger on visibility columns |
| Public contributions (CC BY) and their events | **No** | Row trigger |
| Free text sent to staff: wanted topics and votes, resource nominations, refresh proposals, check disputes | **No** | Row trigger |
| Reports of harmful content (`moderation_reports`) | Yes | A safety feature; the text goes only to staff |
| Push notifications and reminders | **No** | Row trigger on `push_subscriptions` and `reminders` |
| AI generation through the managed provider | **No** | `ai_managed_admit` refuses a child |
| Bring-your-own-key AI, outside apps (MCP), Excel uploads | **No** | Already refused for guests (and BYOK is latched off) |
| Deleting their own data | Hidden in the app; the server allows it | Deleting is always safe for privacy; the parent is the one who deletes (§7) |

**Nothing about a child reaches anyone but their parent.** No discovery, no public profile, no messaging, no push to the child, no analytics, no AI provider.

## 4. Data model

One new table in `private`, row-level security on, every privilege revoked from `anon` and `authenticated`, reached only through checked functions (the Phase 2 pattern).

| Table | Holds | Notes |
|---|---|---|
| `child_profiles` | `id`, `parent_id` (→ `auth.users`, cascade), `child_id` (→ `auth.users`, cascade, unique, null until claimed), `display_name` (1–40), `birth_year`, `birth_month`, `consent_version`, `consented_at`, `claim_code_hash` (SHA-256, unique, null once claimed), `claim_expires_at`, `claimed_at`, `parent_viewed_at`, `created_at` | One row per child. The parent's consent is the row: who (`parent_id`), when, against which notice version |
| `child_profile_legal_reviews` | `id`, `recorded_by` (→ `auth.users`, cascade), `reviewer`, `summary`, `reference`, `recorded_at` | The latch (§10). Written only by an administrator through a checked function |

`private.is_child_profile(uuid)`: true when a claimed profile has that `child_id`. Used by every gate in §3 and available to Phases 4 and 8.

**Limits:** 10 profiles per parent; an unclaimed profile's code lasts 30 minutes and can be renewed; a parent must be a registered account that stated an adult age in People (Phase 2's `manager_age_statements`).

## 5. How a profile is created and owned

1. The parent, signed in and stated adult, opens **People → Children's profiles → Add a child**.
2. They enter a first name or nickname and the child's month and year of birth. The server refuses unless the child is under 13 (a 13–17-year-old uses their own account with the parent in a Phase 2 group).
3. They read the notice (§13) and tick "I am this child's parent or legal guardian, and I agree to LearningApp keeping this child's learning progress as described". The server stores the consent version and time with the profile; without the tick the server refuses.
4. The server returns a one-time code (shown to nobody; the app uses it at once, §6). Only its SHA-256 hash is stored.

The profile belongs to the parent's account: only that parent can see it, open it on a device, rename it or delete it. Deleting the parent's account deletes every profile and everything in it (§11).

## 6. Family-device sign-in

The child has no email and no password. The device holds the child's sign-in; the parent's account holds the authority.

- **Starting a profile.** On the parent's device, after §5: the app signs the parent out (ending that session on the server), starts a new guest sign-in, and calls `claim_child_profile(code)`. The server links the new sign-in to the profile only if it is a guest created in the last 15 minutes, is not already a child, and the code is valid. So an old guest session, with someone else's history, can never become a child's profile. From then on the device is on the child's profile.
- **Where the child's sign-in lives.** In the browser's storage for this site, as every sign-in does today, plus a per-device list of children's sign-ins (child id, name, latest refresh token), kept current on every token refresh. Nothing about the parent's sign-in is stored by this feature.
- **Child → parent.** Settings shows "This is Ana's profile" and **A parent signs in**. That opens the ordinary sign-in screen (Google or email). Signing in replaces the child's session on the device; the child's stored sign-in stays valid for next time. There is no PIN: the parent's real sign-in is the lock, so a child cannot reach the parent's account, Manager mode, or a sibling's profile.
- **Parent → child.** In People → Children's profiles, each profile started on this device shows **Open Ana's profile**. The app signs the parent out, then restores the child's stored sign-in.
- **Another device.** A profile lives on the device where it was started. If that device's storage is cleared, the profile's sign-in is lost; the parent still sees its summary and can delete it, and can add the child again. (Moving a profile between devices needs a server-issued sign-in; §15.)
- **Siblings.** Each child has their own profile; switching between them goes through a parent signing in.

## 7. Parent controls

| Control | What it does |
|---|---|
| **Children's profiles** (People) | Each child: name, age in years, started on this device or not, last studied, days studied in the last 7 days |
| **See Ana's progress** | The Phase 2 summary for everything the child does: activity, lessons finished, concepts they keep missing, the questions behind a concept on tap. Never live answers |
| **Open Ana's profile** | §6; the parent sees exactly what the child sees |
| **Rename** | Changes the name only |
| **Delete Ana's profile and everything in it** | The parent types `DELETE`; the server requires a sign-in in the last 15 minutes in the session that asks (as `delete_my_account` does), then deletes the child's account and with it every row (ANA-007's erasure), and erases the child's sign-in traces. The device removes the child's stored sign-in and local data |
| **Set up on this device** | For a profile never started: issues a fresh code and starts it here |

## 8. Server functions

Every function: `SECURITY DEFINER`, `SET search_path = ''`, `EXECUTE` revoked from `PUBLIC` and `anon`, granted to `authenticated`. Errors use `42501` for refused, `22023` for bad input, `P0001` with a short machine message for states the app explains.

`private.child_profiles_require_on()` refuses unless the switch `people.child_profiles` is on **and** a legal review is recorded (§10).

| Function | Who | Switch | Does |
|---|---|---|---|
| `create_child_profile(name, year, month, consent)` | Registered adult parent | Required | §5; returns the profile id and the code |
| `renew_child_profile_code(profile)` | Its parent | Required | New 30-minute code for an unclaimed profile |
| `claim_child_profile(code)` | A fresh guest | Required | §6 |
| `get_my_child_profile()` | Anyone signed in | **Not** required | For the device: am I a child profile, my name. Works with the switch off so the app keeps a child's restrictions |
| `get_my_child_profiles()` | Parent | Not required | §7's list. Works with the switch off so a parent can always see and delete |
| `get_child_profile_summary(profile)` | Its parent | Not required | §7's summary |
| `get_child_profile_concept_questions(profile, concept)` | Its parent | Not required | Up to 5 question texts, as Phase 2 |
| `rename_child_profile(profile, name)` | Its parent | Required | |
| `delete_child_profile(profile, confirmation)` | Its parent | Not required | §7. Deleting must work even when the switch is off |
| `record_child_profiles_legal_review(reviewer, summary, reference)` | Administrator | — | §10 |

"Not the parent" and "no such profile" return the same error, so ids cannot be probed.

## 9. Server gates on existing features

### 9.1 Guest status is locked for a child

A trigger on `auth.users` refuses any update that would give a child's account an email, a phone number, or `is_anonymous = false`. That blocks upgrading the profile to an account by email or by linking Google, from the app or the Auth API, so the profile stays a guest and every guest rule keeps applying.

### 9.2 Row triggers

`private.refuse_child_profile_rows()`, a `BEFORE INSERT OR UPDATE` trigger with the person column as its argument, raises `child_profile` (`42501`) when that person is a child. Triggers fire for direct writes and for `SECURITY DEFINER` functions alike. On: `community_questions.author_id`, `community_answers.author_id`, `community_votes.user_id`, `educator_profiles.id`, `educator_follows.follower_id`, `content_contributions.contributor_id`, `content_contribution_events.actor_id`, `content_refresh_proposals.proposer_id`, `learning_check_disputes.reporter_id`, `content_wanted_needs.proposed_by`, `content_wanted_votes.user_id`, `content_wanted_links.linked_by`, `external_resource_nominations.user_id`, `push_subscriptions.user_id`, `reminders.user_id`.

`private.keep_child_content_private()` refuses a child's row that is not private: `lessons.visibility`, `courses.visibility` and `courses.is_public`, `learning_targets.is_public`, `career_paths.is_public`.

### 9.3 Functions

`ai_managed_admit` refuses a child (`code = 'child_profile'`), so nothing a child types reaches an AI provider.

The triggers and the AI check apply **whether or not the switch is on**: a child stays protected if the switch is later turned off.

## 10. Switch and legal latch (FLAG-010)

| Key | Controls | Server gate | Default |
|---|---|---|---|
| `people.child_profiles` | Creating, starting, renaming and claiming child profiles; the Children's profiles card in People | `private.child_profiles_require_on()` in each function in §8 marked "Required" | **OFF**, `release_ready = false` |

**The latch.** A trigger on `private.site_feature_controls` refuses to set `enabled` or `release_ready` to true for `people.child_profiles` unless a row exists in `child_profile_legal_reviews`. That row is written only by `record_child_profiles_legal_review`, which requires a signed-in administrator, a reviewer, a summary and a reference. The gate function also checks the row on every call. CI (`tool/verify_feature_registry.py`) fails if any migration writes to `child_profile_legal_reviews` or turns on `people.child_profiles` or its `release_ready`. So neither CI, nor a migration, nor the generic switch screen can turn it on before the owner records the review.

**Classification.** Owner: the owner. Dependencies: accounts, guest sign-in, `manager_age_statements` (Phase 2), the progress tables Phase 2 reads. Safe OFF fallback: no profile can be created, started or claimed; existing profiles keep every restriction, and parents can still see and delete them. Privacy: a child's learning records, visible only to their parent; no analytics, nothing public, no third party beyond hosting. Cost: database rows only; no email, push or AI. Release evidence: **legal review recorded** (§2.4), the pgTAP file (§12), widget tests, and the walk (§12.3).

## 11. Retention and erasure

- **On request:** §7's delete, immediately, in one transaction.
- **Parent deletes their own account:** every profile and every child account under it are deleted in the same transaction (a trigger after a `child_profiles` row is removed deletes the child's `auth.users` row).
- **Inactivity:** a daily job (05:40 UTC, pg_cron) deletes a profile, and the child's account, when neither the child studied or signed in nor the parent opened its summary for 12 months; unclaimed profiles are deleted when their code has expired for a day. It runs whether or not the switch is on, so profiles left after a switch-off still expire; with no profiles it does nothing. The 12 months is a proposal for the reviewer (§2.1 q6).
- **Backups:** the ANA-007 rule (no dump older than 30 days) applies.
- **Device:** deleting a profile removes its stored sign-in and its local data on the device that asks. Another device keeps nothing because a profile lives on one device.
- `docs/analytics/ANA_007_ELIGIBILITY_AND_ERASURE.md` lists child profiles under *Deleted*.

## 12. Tests

### 12.1 pgTAP (`supabase/tests/child_profiles_test.sql`)

Synthetic fixtures, rolled back. Each bypass gets its own assertion:

- **Switch and latch:** with the switch off, or on without a review, create, renew, claim and rename refuse; the trigger refuses `enabled` and `release_ready` without a review, including from a direct `UPDATE`; `record_child_profiles_legal_review` refuses non-administrators and guests; with a review recorded the switch can be turned on.
- **Who can create:** signed out, guests, child profiles, registered accounts with no age statement, teenagers: refused. A child aged 13 or more: refused. No consent: refused. More than 10: refused.
- **Claim:** a registered account cannot claim; an old guest (over 15 minutes) cannot; an existing child cannot claim a second profile; used, expired and made-up codes fail; codes are stored hashed.
- **Parent only:** another adult, the child, a guest and a made-up id get the same error from summary, questions, rename, renew and delete.
- **Locked guest status:** setting an email, a phone or `is_anonymous = false` on a child's `auth.users` row fails; the same on an ordinary guest succeeds.
- **Every row trigger in §9.2:** a child insert fails on each table; a guest insert on the same tables is not affected by this trigger.
- **Public content:** a child cannot insert or update a lesson, course, goal or career path to public or unlisted; private works.
- **AI:** `ai_managed_admit` refuses a child.
- **Manager mode:** a child cannot create a group, accept an invitation or state an age; a parent cannot reach a child's profile through Manager mode functions.
- **Analytics:** a child cannot record a product event or give consent.
- **Erasure:** `delete_child_profile` leaves 0 rows naming the child in every table (the ANA-007 search); deleting the parent's account removes the child accounts; a child deleting their own account removes the profile row; the retention job deletes only what is due.
- **Privileges:** neither table is readable by `anon` or `authenticated`; no function is callable by `anon`.

### 12.2 App tests

Widget tests for the Children's profiles card, the add-a-child form (consent required), the parent summary, the child's Settings card; unit tests for the device store (kept current on refresh, removed on delete) and for the child restrictions in the app (no guest upgrade, no People, no delete-account, no reminders, no AI generation, no contribute or nominate).

### 12.3 Walk (throwaway stack, switch on there, review recorded there)

Playwright on a separate local stack: a parent adds a child and starts the profile on the same browser; the child studies a lesson; rows land under the child's id; the child cannot upgrade, open People or post anything public; a parent signs in again and sees the summary; another adult and a guest see nothing and cannot claim; the parent deletes the profile and a search finds 0 rows naming the child.

## 13. Screens and words (drafts for the owner's yes)

**Where.** A **Children's profiles** card in People (Progress → People), for parents who stated an adult age, shown while the switch is on or while the parent has profiles (so they can always see and delete them). People asks the server for the parent's profiles once per visit; with none and the switch off, nothing is shown. Nothing new on Learn; nothing badges Progress.

| Screen | Words (draft) |
|---|---|
| Card title | Children's profiles |
| Card text | Children under 13 can learn on this device with a profile you create. They don't need an email or a password. |
| Add a child | Add a child · First name or nickname · Month and year of birth |
| Too old | Children 13 and over can have their own account. Invite them to a group in People instead. |
| Notice (direct notice draft) | LearningApp keeps your child's learning progress (lessons finished, answers marked right or wrong, and when they studied) so they can pick up where they left off and you can see how they are doing. We keep the name you type and the month and year of birth. We don't show anything about your child to anyone but you, we don't use analytics on their profile, and we don't send it to any other company except the services that host the app. You can see their progress and delete their profile and everything in it at any time. If neither of you uses the profile for 12 months, we delete it. |
| Consent | I am this child's parent or legal guardian, and I agree to LearningApp keeping this child's learning progress as described. |
| Start | Start Ana's profile on this device · You will be signed out. To come back to your account, sign in again. |
| Open | Open Ana's profile |
| Other device | Ana's profile is on another device. |
| Summary | See Ana's progress |
| Delete | Delete Ana's profile · This deletes Ana's profile and all of Ana's progress. It can't be undone. Type DELETE to confirm. |
| Child's Settings | This is Ana's profile. A parent can see your progress. · A parent signs in |

The terms (§3) and the privacy policy (§4.2) change only after the review, with the reviewer's wording, and with the owner's yes. The analytics notice and its version do not change.

## 14. Pull requests

Each: full local CI (every `jobs.verify` step, `flutter test`, the pgTAP suite on a throwaway stack with its own `project_id` and ports), self-host bundle and security matrix regenerated, removed strings grepped against `tool/tests/test_browser_smoke.py`, auto-merge, `main` merged in (never rebased). After a migration merges: the guarded deploy (`dart run tool/guarded_supabase_deploy.dart`), dry run first, from a fresh worktree at `origin/main`.

| PR | Contents |
|---|---|
| **CP-0** | This plan |
| **CP-1** | Server and app together: the migration (§4, §8–§11), the pgTAP file, the switch key in Dart, the CI latch check, ANA-007 and the codebase map; the Children's profiles card, add-a-child, family-device sign-in, parent summary and delete, the child's restrictions in the app; widget and unit tests; the walk |

Then the report to the owner: the questions in §2 and the words in §13. The switch stays OFF in production.

## 15. Later (not in Phase 5)

- A profile on more than one device (a server-issued sign-in for the child, which needs an Edge Function or Auth hook).
- A second parent on the same profile.
- Parent choices: which courses the child may open; study time; the parent's suggestion leading Learn's next action for a child (decision 2, as for teenagers).
- At 13: offering the child their own account with the parent as manager (Phase 2), keeping their progress; at 18 the doc's rule applies.
- Schools (Phase 7) and anything involving strangers (Phase 8) never include child profiles.
