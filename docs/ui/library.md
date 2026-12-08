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
- **Checklists for your next step** (v1.18, J6; behind `learning.readiness_checklists`, off by default). The target detail screen shows one card, after the goal's description, with the checked lists that fit the goal's type: a career, certification, licence or course goal gets *Starting a new job*, *Applying for a job* and (except courses) *Starting a training program or apprenticeship*; an academic program gets *Applying to college*, *The FAFSA* and *Applying for a scholarship*. The learner can remove any and add any other. Each list shows its freshness label (with "This looks out of date" in its details); each item shows its source, or **General advice** when it has none, and items for some people only carry a plain label (**If you are under 18**, **For a federal government job**) because the app does not know the learner's age or job. Ticks and choices are saved **on this device only**, per account and goal, and **never count toward readiness**: the card says so. Nothing is added to Learn, there is no reminder, and the card is hidden on a child's profile.
- **Next steps** (v1.19, J7). Discover ends with **Next steps**: what comes after studying. Each entry shows only while its own switch is on, and the heading is hidden when none is. First entry: **Getting the job** (behind `learning.job_search_guide`, off by default), a lesson of job-search tips in which every tip ends with its evidence label (**strong**, **moderate**, **common practice** or **official**) and its sources, with flashcards (including interview questions to rehearse aloud) and practice questions on scams, interview answers and showing a skill with an example, all in normal spaced review. It opens like any lesson and can be started as a learning context. The lesson is not bundled with the app: it lives only in the database, where the switch publishes or hides it, so while the switch is off nobody can open it, whatever the app shows.
- Absorbs today's `Lessons | Courses | Study Sets` tabs plus `/careers`, `/my-careers`, `/course-management`, `/lesson-selection`, `/content-picker`.
- Any **path, course, module, lesson or study set** can be turned into a Learning Context via a "Start learning this" action — matching `ContextRootType` exactly (B1). Concepts cannot; they are measurement atoms, not destinations.
