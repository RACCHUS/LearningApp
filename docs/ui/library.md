# UI architecture — Library

Part of the [UI architecture baseline](README.md). Covers §5.4 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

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

  Empty search → "Nothing found for "query"."  [ + Create "query" ]

  + Create opens one chooser: Goal · Study set · Lesson · Import
```

- Search and all filter chips live here and **only** here, except the desktop/tablet rail search, which is a shortcut that lands on this same Library search (G1).
- Default Discover source is **Trusted catalog**. Unreviewed personal goals are hidden until the learner chooses **My goals**.
- Source labels distinguish Official, Catalog, reviewed community, pending/rejected community, and personal drafts. They are backed by `review_status` / `is_official` in the database, not by UI-only badges.
- Create lives here and **only** here (plus the Learn zero-state **Create your own** path into the same dialog). Library has **one** Create button, which opens a single chooser, plus a Create action in the empty-search state that carries the query into that chooser (v1.7, H1–H2). It is a normal-weight button, not the loudest element on the screen.
- **Create Goal** fields: Goal type, Title, Organization, Description/purpose. All remain editable. Title, organization, and purpose suggest trusted catalog values for the selected type. Career and academic titles also suggest bounded SOC and CIP matches; selecting a classification still creates a private draft, never an official catalog row. Selecting an existing catalog target may open that target instead of duplicating it.
- Owners of unreviewed or rejected personal goals may request community review from the target detail screen. Approval and public publication are service-role only.
- Absorbs today's `Lessons | Courses | Study Sets` tabs plus `/careers`, `/my-careers`, `/course-management`, `/lesson-selection`, `/content-picker`.
- Any **path, course, module, lesson or study set** can be turned into a Learning Context via a "Start learning this" action — matching `ContextRootType` exactly (B1). Concepts cannot; they are measurement atoms, not destinations.
