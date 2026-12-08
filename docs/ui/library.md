# UI architecture — Library

Part of the [UI architecture baseline](README.md). Covers §5.4 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

### 5.4 LIBRARY

The screen where complexity is *invited*. Higher information density is correct here.

```
Library                                    [?] [Account]

  [ 🔍 Search ]

  Your Learning
    ▸ Contexts        4      ▸ Paths          2
    ▸ Courses         7      ▸ Lessons       48
    ▸ Study sets     12      ▸ Pinned         5
    ▸ Recent
    ▸ Résumé                    (only while learning.resume_builder is on)

  [ Words ]                                  [ + Create ]

  Discover
    [ Categories ]
    Source: Trusted catalog ▾   (Official · Reviewed community · My goals)
    ...results with source labels...
    Next steps                 (only entries whose switch is on)
      💼 Getting the job

  Empty search → "Nothing found for "query"."  [ + Create "query" ]

  + Create opens one chooser: Goal · Study set · Lesson · Import
```

- Search and all filter chips live here and **only** here, except the desktop/tablet rail search, which is a shortcut that lands on this same Library search (G1).
- Default Discover source is **Trusted catalog**. Unreviewed personal goals are hidden until the learner chooses **My goals**.
- Source labels distinguish Official, Catalog, reviewed community, pending/rejected community, and personal drafts. They are backed by `review_status` / `is_official` in the database, not by UI-only badges.
- Create lives here and **only** here (plus the Learn zero-state **Create your own** path into the same dialog). Library has **one** Create button, which opens a single chooser, plus a Create action in the empty-search state that carries the query into that chooser (v1.7, H1–H2). It is a normal-weight button, not the loudest element on the screen.
- **Create Goal** fields: Goal type, Title, Organization, Description/purpose. All remain editable. Title, organization, and purpose suggest trusted catalog values for the selected type. Career and academic titles also suggest bounded SOC and CIP matches; selecting a classification still creates a private draft, never an official catalog row. Selecting an existing catalog target may open that target instead of duplicating it.
- Owners of unreviewed or rejected personal goals may request community review from the target detail screen. Approval and public publication are service-role only.
- **Checklists for your next step** (v1.18, J6; behind `learning.readiness_checklists`, on since 2026-12-08). The target detail screen shows one card, after the goal's description, with the checked lists that fit the goal's type: a career, certification, licence or course goal gets *Starting a new job*, *Applying for a job* and (except courses) *Starting a training program or apprenticeship*; an academic program gets *Applying to college*, *The FAFSA* and *Applying for a scholarship*. The learner can remove any and add any other. Each list shows its freshness label (with "This looks out of date" in its details); each item shows its source, or **General advice** when it has none, and items for some people only carry a plain label (**If you are under 18**, **For a federal government job**) because the app does not know the learner's age or job. Ticks and choices are saved **on this device only**, per account and goal, and **never count toward readiness**: the card says so. Nothing is added to Learn, there is no reminder, and the card is hidden on a child's profile.
- **Next steps** (v1.19, J7). Discover ends with **Next steps**: what comes after studying. Each entry shows only while its own switch is on, and the heading is hidden when none is. First entry: **Getting the job** (behind `learning.job_search_guide`, on since 2026-12-08), a lesson of job-search tips in which every tip ends with its evidence label (**strong**, **moderate**, **common practice** or **official**) and its sources, with flashcards (including interview questions to rehearse aloud) and practice questions on scams, interview answers and showing a skill with an example, all in normal spaced review. It opens like any lesson and can be started as a learning context. The lesson is not bundled with the app: it lives only in the database, where the switch publishes or hides it, so while the switch is off nobody can open it, whatever the app shows.
- Absorbs today's `Lessons | Courses | Study Sets` tabs plus `/careers`, `/my-careers`, `/course-management`, `/lesson-selection`, `/content-picker`.
- **Résumé** (v1.20, J8; NS-3, behind `learning.resume_builder`, on since 2026-12-08) is the last row of **Your Learning**, shown only while the switch is on and never on a child's profile (whether or not `people.child_profiles` is on). Guests and teens see it. It opens `/resume`: one ATS-safe template (single column; headings Contact, Summary, Experience, Education, Skills, Certifications and licences; real text; no tables, images or text boxes; contact details in the body), with export to PDF, Word (.docx), plain text and JSON Resume, and import of JSON Resume. The résumé is kept **in this browser only** (a Hive box per account, no server table, RPC or sync, no analytics), and the screen always shows "Saved in this browser only. Anyone who uses this browser can open it." **Delete my résumé** asks first; it is also in Settings whenever a résumé is saved, switch on or off. Signing out repeats the shared-browser line when a résumé exists, and **Delete my account** removes it. There are no photo, date-of-birth or Social Security number fields, and a nine-digit number shaped like an SSN gets a warning. Words: `lib/models/resume/resume_texts.dart`. Plan: `LEARNINGAPP_NEXT_STEPS_PATHWAYS_PLAN_V1_0_2026-12-07.md` §5.
- **Résumé help from the app** (v1.21, J9; NS-4, behind `learning.resume_from_app`, off by default, and only where the résumé builder shows). Three folded cards in the builder, each only suggesting: nothing reaches the résumé until the learner taps it. **From what you studied here** (under Education) offers one line per goal with practiced topics, "Studied *goal*: *n* of *m* topics practiced", from the same counts as the goal's readiness; **Add to Education** adds it under "LearningApp (online self-study)" for the learner to edit. It never says passed, certified, mastered or completed, and exams and licences stay typed by the learner. **Words for a job** (under Skills) searches the O*NET 31.0 occupations shipped with the app (`assets/onet/onet_31_0_job_words.json`, made by `tool/onet_job_words.py`) on the device: up to 8 skills, tap to add to Skills, and up to 5 core tasks, tap to copy, with O*NET's credit line and licence link. **Compare with a job ad** splits a pasted ad's main words into "Already in your résumé" and "Not in your résumé yet", in memory only; the ad is never saved. No AI, no server call, no analytics.
- **Schools & programs** (v1.22, J10; NS-5, behind `content.schools_and_programs`, off by default, never on a child's profile). Programs at US colleges and training schools from the US Department of Education's College Scorecard, imported by `tool/catalog_scorecard.py` (pinned SHA-256 of both bulk files; private tables; one release published at a time). Two places: a **Next steps** entry opening a search (school or field, 2 letters at least, or a state; optional credential), and **Programs that lead here** on an occupation page, from the fields the federal CIP–SOC crosswalk links to the job, with the note "These programs teach this field. Federal data links the field to this job. It is not a guarantee of the job." One card per program: school, place, public or private, credential and field, yearly cost, average cost after grants, finish rate, typical debt and, unless the learner's stated age is under 18, typical pay 1 and 5 years after (the server leaves pay out). Missing or suppressed values say "not published", never zero; cost and finish rate are marked as whole-school figures. Every card names the release and carries "Data: U.S. Department of Education, College Scorecard"; the list shows the release's freshness label. Sorted by school name, 25 at a time; nothing is ranked. Words: `lib/models/pathways/pathway_texts.dart`.
- **Paying for school** (v1.23, J11; NS-6, behind `content.pathway_directory`, off by default, never on a child's profile). A **Next steps** entry opening the directory's `paying` sections from `content/pathways/pathway_directory.json`: federal student aid (FAFSA, Pell, FSEOG, work-study, Direct and PLUS loans), Florida aid (the state FAFSA deadline, FFAA, Bright Futures, FSAG), where to look for more (the school's aid office, the CareerOneStop Scholarship Finder as a link only, Florida's aid office) and the FTC's scam rules, always shown last and set apart. Each section is a dated V3 fact set with its official links, a freshness label naming the check and the report button. Public aid only: no private scholarship listings, no ranking, no "you qualify". A link that will not open is copied instead.
- Any **path, course, module, lesson or study set** can be turned into a Learning Context via a "Start learning this" action — matching `ContextRootType` exactly (B1). Concepts cannot; they are measurement atoms, not destinations.
