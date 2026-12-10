# LearningApp Privacy Policy

> [!IMPORTANT]
> **DRAFT PRIVACY POLICY — PENDING OPERATIONAL VERIFICATION AND QUALIFIED LEGAL REVIEW**  
> This policy is an architectural design draft specifying the planned privacy and data governance framework for LearningApp. It does **not** constitute a completed legal compliance program, legal advice, or an active operational warranty. Statements describing technical capabilities (including self-service account deletion, verified parental consent mechanisms, and automated data exports) represent target product specifications under active development and must be validated through technical release gates and formal legal counsel prior to public launch.

**Status:** Draft / Pending Operational & Legal Verification  
**Effective Date:** Pending Public Launch  
**Last Revised:** December 2026 (§2.1 repeating dates and Add to calendar, approved 2026-12-10; §2.1 Dates to remember and USAJOBS, approved 2026-12-10; §2.1 What I've learned, approved 2026-12-10; earlier: §2.3 résumé builder kept on the device; §2.4 product analytics described as four kinds of information; searches, official links, failures, first answers, simulations and lesson comparisons in optional product analytics; §2.7 outside AI assistants)  
**Application:** LearningApp (`RACCHUS/LearningApp`)  

---

## 1. Overview & Principles

LearningApp values learner privacy. This Privacy Policy outlines what information we plan to collect, how it will be processed, how children and minor accounts are isolated, and the privacy controls designed for our users.

Our core privacy principles:
- **Data Minimization**: We collect only what is strictly necessary to deliver personalized educational study and progress tracking.
- **Offline & Local Priority**: Foundational literacy profiles, oral progress, and pre-reader practice data remain stored locally on your device by default.
- **Children's Privacy First**: Accounts for minors default to private study mode, with zero public exposure, zero public directory listings, and no unsolicited communications.
- **Learner Ownership**: Target features will allow learners to inspect, export, and permanently delete their accounts and study history.

---

## 2. Information We Collect

### 2.1 Information You Provide Directly
- **Account Registration**: Email address and display name when creating an authenticated account.
- **User-Created Content**: Custom private learning goals, self-reported pathway checklist milestones, notes, and private study collections.
- **What I've learned (when offered)**: if you list what you have learned, here or elsewhere (a title, its kind, where, the month you finished and whether it is finished), we keep it in your account when you are signed in, and only you can read it; as a guest it stays in this browser. We never check it, it never counts toward readiness, and it is not part of analytics. You can delete any item at any time, and deleting your account removes the list. The words offered for talking your plan through with an AI are made on your device: we send nothing to any AI, and what you paste into one is covered by that service's own terms.
- **Dates to remember (when offered)**: if you add a date you want to be reminded of, we keep its title, the date, the days you chose and your time zone in your account, only you can read it, and we use it only to send your reminders. If you choose, we also keep how often it repeats. A date is deleted 30 days after it passes, when you delete it, or with your account; a date you set to repeat (like a licence renewal) moves to its next time instead, until you delete it. The reminder itself doesn't say which date it is.
- **Add to calendar (when offered)**: the calendar file is made on your device and saved where your downloads go. Nothing about it is sent to us or anyone else.
- **USAJOBS (when offered)**: to show open federal jobs for a career, the app sends the career's name, and nothing about you, to USAJOBS, the U.S. Office of Personnel Management's job site. Applying happens on USAJOBS under its own terms.
- **Community Contributions (Adults $\ge 18$ only — Disabled during Phase 0)**: Questions, answers, comments, and feedback submitted to public community areas once public UGC is enabled.
- **Moderation Reports**: Information submitted when flagging inappropriate content or requesting review.

### 2.2 Automatically Collected Usage Telemetry
- **Study Progress**: Lesson completions, review intervals (SM-2 spaced repetition), quiz scores, and concept mastery evidence used to adapt study schedules.
- **Technical Diagnostics**: Device type, browser environment, client error logs, and session connectivity necessary to maintain service reliability.

### 2.3 Information Kept Strictly On-Device
- **Foundational Literacy Practice**: Tactile Zaner-Bloser handwriting canvas strokes, pre-reader audio settings, and caseworker profile presets are stored locally via `SharedPreferences` / Hive and are not transmitted to backend servers unless cloud synchronization is explicitly enabled.

- **Résumé builder (when offered)**: a résumé you write in LearningApp is saved only in this browser on this device. It is never sent to our servers, and we keep no copy. Anyone who uses the same browser can open it. Files you export (PDF, Word, text or a JSON backup) are made on your device and saved where you choose. You can delete it with Delete my résumé; deleting your account also removes it from this device.

- **On-device key points (experimental)**: when your browser has a built-in AI model (for example desktop Chrome), you can ask for key points of the section you are reading. The text is processed by your browser on your device; LearningApp sends it nowhere and does not save the result. Only how long it took is kept, on your device.

### 2.4 Optional Analytics You Choose to Turn On
> Owner decision 2026-11-23: the wording of this section is accepted for now. The sentences on searches, goals and failures were approved on 2026-12-02, those on official links on 2026-12-03, those on first answers on 2026-12-03, and those on simulations and lesson comparisons on 2026-12-05. On 2026-12-05 the product analytics part was rewritten as four kinds of information (notice `kinds-2026-12-05`), approved the same day; nothing new is collected. Like the rest of this policy it still awaits qualified legal review before public launch.

- **Product analytics (opt-in)**: if you opt in from Settings → Privacy, we record four kinds of information, linked to your account. Your learning progress, scores and study time are saved whether or not you opt in.
  - *What you use*: which main screens, lessons, simulations and official links you open, which official links we show you, when the app starts, whether a search found anything and the type of goal you choose. For simulations, whether you finish, leave or hit a fault.
  - *When something fails*: which part of the app failed and the kind of fault, such as no connection or a timeout.
  - *Your first answer to each scored question*: whether it was right and, for multiple choice, which option you picked. We use it to find faulty questions and to see whether scores go up after studying.
  - *Group comparisons*: we may show you one of two reviewed versions of a lesson, picked at random, and compare how each group does. We also count things like how many people use the outside-study companion, come back to study after opening a link, study in the week after choosing their first goal, or take a LearningApp check after studying something outside it. We only show these results for groups of five or more people, and 20 or more for lesson comparisons.
  - We never record anything you type, the words you search for, AI replies, lesson content, the names or links of what you study outside LearningApp, or payment details. We may record new details within these four kinds without asking you again. Before we record a new kind of information, we will ask you to opt in again.
- **Prompt-quality sharing (separate opt-in)**: if you also turn this on in the lesson generator, each AI reply you check there shares only which AI you picked, whether the reply passed, error codes and counts. For AI lessons you add to a goal topic, how your later checks on that topic go is also counted, only in groups of five or more people and from progress the app already keeps. Never your prompts, replies or answers. If you opted in before this was included, it is not counted for you unless you opt in again.
- Both are off unless you turn them on, are available only to reviewed adult accounts, are kept for up to 90 days (first answers and the lesson version you were given are kept until you opt out or delete your account), and can be exported or turned off at any time in Settings → Privacy. Turning either off deletes what it recorded.

### 2.5 Studying With Outside Resources
> Owner decision 2026-11-26: the owner asked the AI building the app to choose this wording, and it is accepted for now. Like the rest of this policy it still awaits qualified legal review before public launch.

- **Your outside resources**: when you add a course, video or book you study elsewhere, we keep its name, kind, optional link, cost, the outline you paste, which topics you tick and which parts you mark studied. Signed in, only you can read them; they are deleted when you delete the resource or your account. As a guest they stay on your device. We never visit or fetch your links, and what you mark studied never counts toward readiness: only LearningApp's own checks do.
- **Adding a page from a link or bookmark**: the page's address and title travel in the part of LearningApp's address after the "#", which browsers do not send to servers. Nothing reaches our servers until you press Add.
- **Your own AI chat**: the "second opinion" prompt is text you copy into an AI service of your choice. LearningApp sends it nowhere; that service's own privacy policy applies to what you paste there.
- **Floating window and reminders**: the small study window and its timer keep nothing. If your browser already allows LearningApp to show notifications, it shows one when your planned time is up; LearningApp never asks for that permission for this.
- **Browser extension**: the LearningApp companion extension for Chrome, Edge and Firefox has one permission, activeTab. When you click its button, your browser lets it read the address and title of the tab you are on. It passes them to LearningApp after the "#" in the address, so our servers do not receive them unless you choose to save the page as one of your resources. The extension does not read page content, other tabs or your browsing history, stores nothing, and makes no network requests of its own. The same text is published at https://learningapp-2ed8a.web.app/extension-privacy.html.
- **Embedded YouTube player**: LearningApp uses YouTube API Services to show YouTube's embedded player when you choose to play a video inside the app. Nothing is requested from YouTube until you press play. LearningApp does not record what you watch. YouTube receives the request from your browser, may store data on your device, and handles it under the Google Privacy Policy (https://www.google.com/policies/privacy). This part, with the rest of this section, is published at https://learningapp-2ed8a.web.app/outside-study-privacy.html and linked from the player.
- **Recommended resources**: the list of other ways to study a goal is built into the app, so viewing it sends nothing. Links to providers are not paid placements, and we are not affiliated with them.

### 2.6 Practice Workbooks You Upload
> Written by the AI building the app under the owner's delegation of privacy wording (2026-11-26), and accepted by the owner with the activation of the feature on 2026-12-02. Like the rest of this policy it still awaits qualified legal review before public launch.

- **Excel workbook check**: in the Excel lesson, a signed-in learner may upload the practice workbook to have its total formula checked. The file is sent to LearningApp, checked, and discarded; it is not stored, and it is not sent to an AI service. We keep the result, a short hint code and a fingerprint of the file (SHA-256), never the file's name or its cells. A correct or not-yet result is saved to your skill record with your other learning history. An unfinished attempt is removed when you start over, or by routine cleanup from a day after it expires; everything is removed when you delete your account. Upload only the practice workbook, with nothing personal in it.

### 2.7 Outside AI Assistants You Connect
> Wording approved by the owner on 2026-12-03. The feature is switched off, so nobody can connect an assistant yet. Like the rest of this policy it still awaits qualified legal review before public launch.

- **Outside AI assistants you connect**: if you connect an outside AI assistant to your account, it can read the names of your goals with their dates, counts of your study and of the reviews that are due, your email address, and the name and picture from your Google sign-in. It cannot read questions, your answers, notes or cards, or change anything. Nothing is shared unless you connect one. The company that runs the assistant handles what it reads under its own privacy policy. You can disconnect it at any time in Settings; that stops new reading and does not take back what it already has. We keep counts of its requests linked to your account for two days, and totals without you in them.

---

## 3. How We Use Information

We use collected information solely to:
- Authenticate your access and synchronize your learning progress across devices.
- Calculate adaptive review schedules and diagnostic concept readiness.
- Maintain community safety, investigate abuse reports, and enforce our Terms of Service.
- Monitor service health, fix technical bugs, and optimize application performance.

We **do not sell, rent, or monetize personal information** to third-party data brokers or advertisers.

---

## 4. Minor Safety & Children's Privacy (COPPA & FERPA Considerations)

### 4.1 Strict Policy Boundary
- Public posting, creator publishing, and public discussion features are restricted to verified adult users ($\ge 18$).
- Minor accounts are restricted from public directory listing, public broadcasting, and direct messaging with adult strangers.
- Public user-generated content (UGC) is disabled platform-wide during the initial foundation phase.

### 4.2 Children Under 13 (COPPA Operational Framework)
- LearningApp does not knowingly collect personally identifiable information from children under 13 without verified parental or authorized school consent.
- **Important Statutory Limitation**: A caseworker, guardian, or teacher relationship does not automatically establish valid parental consent under COPPA.
  - Where schools provide consent on behalf of parents, FTC rules strictly require that the Service be used solely for the school's educational benefit and not for any commercial purposes of the operator.
- When children under 13 use the Service:
  - Accounts must be created, managed, or authorized by a parent, legal guardian, or an accredited educational institution under contract.
  - The account operates strictly in **Private Study Mode**.
  - All public profile visibility, social interaction, and messaging capabilities are permanently disabled.
  - Progress data is accessible only to the authenticated parent/guardian or authorized school instructor.

### 4.3 Student Education Records (FERPA Framework)
- When the Service is utilized in an institutional or school classroom context:
  - Student education records are subject to FERPA requirements based on the school's relationship with the service (e.g. "School Official" exception with legitimate educational interests).
  - The educational institution maintains direct control over the maintenance and use of student education records.
  - Student records are never redisclosed to third parties without prior institutional authorization.

---

## 5. Data Retention & Deletion ("Right to be Forgotten" — Target Specifications)

> [!NOTE]
> The account deletion and export capabilities described below represent target functional requirements currently under active engineering development. Operational self-service workflows will be verified before public availability. As of December 2026 anyone with an account, guests included, can delete it in Settings → **Delete my account**, which erases the account's data. Someone who cannot sign in, or who has stored Excel practice files, still asks the operator. This has had no legal review. The exact list of what is deleted and what is kept without the person is in [ANA_007_ELIGIBILITY_AND_ERASURE.md](../analytics/ANA_007_ELIGIBILITY_AND_ERASURE.md).

1. **Active Accounts**: We retain study progress, learning targets, and account credentials for as long as your account remains active.
2. **Account Deletion (Under Development)**:
   - Planned workflow: Users will be able to request complete deletion of their account and personal data through Profile Settings or designated privacy intake channels.
   - Target technical execution:
     - The personal identity record (`public.users`) and authentication credentials (`auth.users`) are permanently deleted.
     - Private learning targets, custom curriculum notes, and study sets are completely purged.
     - Spaced repetition logs (`review_items`) and concept progress states (`user_concept_state`) are permanently removed.
     - To the extent any public community discussions exist in future phases, authored questions/answers will be anonymized to preserve instructional graph continuity. (Today they are deleted with the account.)
     - Lessons the person contributed and that were published under a Creative Commons licence stay available under that licence, without the person's name or account.
3. **Data Portability (Under Development)**:
   - Planned capability for users to download a machine-readable export (JSON) of their personal learning goals, study sets, and progress logs.

---

## 6. Security & Data Protection

- All data in transit is encrypted using Transport Layer Security (TLS 1.3).
- Data at rest in cloud databases is protected by database encryption and enforced by Postgres Row-Level Security (RLS) policies ensuring users can only read and write their own authorized records.
- Server administrative keys are isolated to secure backend infrastructure and are never exposed to client-side bundles.

---

## 7. Changes to This Privacy Policy

We may update this Privacy Policy periodically as features evolve and legal reviews are completed. Any material changes will be announced with prominent notice within the application prior to taking effect.

---

## 8. Contact & Data Protection Officer (Draft — Pending Operational Launch)

> [!NOTE]
> Contact channels below are provisional placeholders pending operational corporate establishment.

For privacy questions, data requests, or parental inquiries:
- **Privacy Intake:** `[privacy@domain-pending.example]`
- **Technical Support:** `[support@domain-pending.example]`
- **Repository Support:** [`RACCHUS/LearningApp`](https://github.com/RACCHUS/LearningApp)
