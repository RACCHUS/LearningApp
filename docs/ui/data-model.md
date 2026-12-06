# UI architecture — Data model: optional hierarchy, LearningContext, ResumePointer

Part of the [UI architecture baseline](README.md). Covers §4 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 4. Locked data model — hierarchical but optional

### 4.1 The hierarchy

```
Goal          (optional)   e.g. "Career: Software Engineering"
 └─ Path      (optional)   e.g. "Flutter Developer"
     └─ Course            e.g. "Dart Fundamentals"        ← the only required container
         └─ Module        (optional)  e.g. "State Management"
             └─ Lesson
                 └─ Concept / Skill   ← the atom of measurement

StudySet  ──────────────► Concepts        (orthogonal, not inside the tree)
```

Every level except **Course**, **Lesson** and **Concept** is nullable. A course with no path and no goal is a first-class citizen. So is a study set with no course.

Valid shapes, all of which must work without inventing a fake parent:

| Learner says | Shape |
|---|---|
| "I want to be a software engineer" | Goal → Path → Course → Module → Lesson |
| "I want to learn Calculus" | Course → Lesson |
| "I'm taking BIO 101" | Course → Module → Lesson |
| "I imported this textbook" | Course (auto-created) → Module per chapter → Lesson |
| "I want to study these 40 flashcards" | StudySet → Concepts (no course at all) |

### 4.2 `LearningContext` — the new central abstraction

This is the piece neither prior proposal had, and it is what makes the optional hierarchy actually implementable. A **Learning Context** is a user-level pointer to *a thing they are pursuing*, regardless of which level of the tree that thing lives at.

```dart
/// Concepts are deliberately absent: they are measurement atoms, not destinations.
/// `goal` is absent until a Goal entity exists — see §4.3 (D4).
enum ContextRootType { path, course, module, lesson, studySet }

class LearningContext {
  final String id;
  final String userId;
  final String label;          // user-editable: "Software Engineering", "Spanish 1"
  final ContextRootType rootType;
  final String rootId;         // FK into the corresponding table
  final String? emoji;
  final DateTime lastActiveAt; // drives switcher ordering
  final bool isArchived;
  final int sortOrder;         // >= 0 pins the context; -1 = unpinned (§5.1C)
}
```

```dart
/// Only kinds that can be meaningfully resumed. Review sessions are excluded —
/// see D5: a due-set is a query result, not a persistable object.
enum ResumableKind { lesson, studySet }

class ResumePointer {         // one per context
  final String contextId;
  final ResumableKind kind;
  final String activityId;    // lessonId | studySetId
  final int? itemIndex;       // position inside the activity
  final String? courseId;     // breadcrumb only — may be null (B1, B2)
  final String? moduleId;     // breadcrumb only — may be null
  final DateTime updatedAt;
}
```

The breadcrumb fields exist **only** to render the orientation line in §5.1B. They are never required, and nothing in the engine may branch on their presence — that was the coupling that made a bare study set unrepresentable in v1.1.

**Review sessions are not resumable in v1 (D5 — locked).** Exiting a review rebuilds the batch from current due state on re-entry. This is not merely the simpler option: a review batch is a *query over items that are due right now*, and answering items mutates that set. Persisting a batch would replay items that have since left the due window and pin a stale index over a shifting list — so rebuilding is the semantically correct behaviour, not a shortcut. Answered items are already durably recorded on `ReviewableItem`, so no work is lost. A persisted `ReviewSession` is deferred to §13.

**Consequences (all locked):**
- The context switcher lists `LearningContext` rows. It does not care that one is a career path and another is a bare study set.
- "Add something" in the switcher creates a `LearningContext` around whatever the user picked or created in Library.
- Archiving a context removes it from the switcher without deleting content. This is how a user with 12 subjects avoids a 12-item dropdown.
- The Learn screen reads exactly two things: the active `LearningContext` and its `ResumePointer`.

### 4.3 Mapping onto what already exists

| Locked concept | Existing code | Work required |
|---|---|---|
| Goal | *(none)* | Conceptual layer only in v1 — **not** a `ContextRootType` (D4). Optional grouping over `CareerPath`. A nullable `goalId` on path is enough; no Goal model, no Goal UI, no Goal context root until there is a real entity to point at. |
| Path | `CareerPath` — `lib/models/career_path.dart` | Rename in UI copy only ("Path"). No schema change. |
| Course | `Course` — `lib/models/course_models.dart` | None. |
| Module | `LessonSeries` — `lib/models/course_models.dart` (has `courseId`, `seriesOrder`) | Rename in UI copy to "Module". Keep optional. No schema change. |
| Lesson | `Lesson` — `lib/models/lesson.dart` | None. |
| Concept | `Concept` — `lib/models/concept.dart` | Currently a JSON array on the lesson rather than a joined child. Acceptable for v1; promote to a real relation when concept-level analytics land in Progress. |
| StudySet | existing study-set screens/models | None. |
| **LearningContext** | **does not exist** | **New model + Hive adapter + Supabase table + provider.** This is the main new build. |
| **ResumePointer** | partially covered by `lessonLastStudiedProvider` and the continue-hero logic | **New**, per-context. |

Hive type IDs: use **10** for `LearningContext`, **11** for `ResumePointer`. (Verified free per `/memories/repo/flutter_app_patterns.md`; ids 7 and 10–19 are unused. Update `lib/core/hive_type_ids.dart` in the same commit.)
