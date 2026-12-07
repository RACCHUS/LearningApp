# UI architecture — Next-Action engine

Part of the [UI architecture baseline](README.md). Covers §5.2 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

### 5.2 The Next-Action engine (precedence)

`Learn` renders whatever this returns. Evaluate top-down; first match wins.

```dart
/// What the learner would actually do. The engine never branches on this;
/// it selects an activity and the UI renders whatever kind came back.
sealed class LearningActivity {
  Duration get estimate;
  String get title;
}
class LessonActivity   extends LearningActivity { final String lessonId; }
class StudySetActivity extends LearningActivity { final String studySetId; }
class ReviewActivity   extends LearningActivity { final List<String> conceptIds; }

sealed class NextAction {}
class ChooseSomething   extends NextAction {}                              // zero state
class ResumeActivity    extends NextAction { LearningActivity a; int i; }  // partially done
class AssignedActivity  extends NextAction { AssignedItem item; }          // a parent's suggestion (2a)
class ReinforceConcepts extends NextAction { ReviewActivity a; }           // targeted remediation
class StartActivity     extends NextAction { LearningActivity a; }         // next available
class ReviewOnly        extends NextAction { ReviewActivity a; }           // nothing left but reviews
class ContextComplete   extends NextAction {}                              // nothing left at all
```

| # | Condition | Primary action | Rationale line shown |
|---|---|---|---|
| 1 | No non-archived contexts | `ChooseSomething` (or `AssignedActivity` when 2a's suggestion exists) | — |
| 2 | `ResumePointer` has `0 < itemIndex < itemCount` | `ResumeActivity` | "Picking up where you left off." |
| 2a | An open suggestion from the learner's parent or guardian while the learner is under 18, for something other than the active context | `AssignedActivity` — **Open** goes to the goal, course or lesson; **Choose something else** goes to Library | "From Mum." |
| 3 | Last activity's post-check accuracy `< 0.6` on ≥3 concepts | `ReinforceConcepts` | "You missed these last time." |
| 4 | The context yields a next available activity | `StartActivity` | *(none — trivial reason, stays silent per §1.2h)* |
| 5 | No activity remains **and** `dueCount > 0` | `ReviewOnly` — "Review 23 concepts · ~9 min" **+ the §5.2.1 offer as secondary** | "You've finished the material here." |
| 6 | No activity remains, nothing due | `ContextComplete` — the §5.2.1 offer as primary | "You've finished this course." |

#### 5.2.0 Suggestions from People (v1.9, J1)

Behind `people.assignments_in_learn` (default **OFF**). People in a learner's group can suggest a goal, course or lesson (Manager mode). The engine receives the open ones as `List<AssignedItem>`; with the switch off the list is empty and Learn is unchanged.

- **Adults (and anyone whose suggestion is not from their parent):** a suggestion never becomes the primary action. Learn shows **one quiet line** under the Continue card, styled like the review prompt: "Mum suggests: Fractions", the date and note under it, and an outlined **Open**. Only one line: the open suggestion with the nearest date, else the oldest (`NextActionEngine.firstAssignment`). It is left out when it is what the learner is already studying. §8.2 stands: the learner's own choice leads.
- **Under-18s with a suggestion from their parent or guardian** (the server's `leads`): case 2a. A half-done activity still comes first. If the suggestion is the active context itself, the context simply continues. When the learner has nothing started, the suggestion replaces the zero state's first screen. The learner can still choose something else; the suggestion stays primary until it is marked done or withdrawn. See §8.2's exception.
- Built in `lib/services/next_action_engine.dart` (`AssignedItem`, `AssignedActivity`, `suggestionLine`), `lib/widgets/learn/suggestion_line.dart` and `learnSuggestionsProvider` (`lib/providers/people_provider.dart`).

#### 5.2.1 The context-exhausted offer (C1)

> **The forward-progress offer is a function of context exhaustion, never of `dueCount`.**

When a context has no remaining activity, the app always surfaces a way onward — the next course in the path if one exists, otherwise switch context or browse. Cases 5 and 6 differ **only in which slot that offer occupies**: secondary in case 5 (review is legitimately primary, because there genuinely is nothing else *in this context* to do), primary in case 6.

Why this is not cosmetic: reviews regenerate indefinitely, so `dueCount > 0` is a completed context's **steady state**. Gating the offer behind `dueCount == 0` would have hidden the exit from every finished course essentially forever — a learner who abandons a course but leaves the context active would face a permanent wall of reviews with no visible way out. That is the trap §7.3 exists to prevent, reintroduced through precedence ordering rather than through navigation.

**Resolving "next available activity" (case 4), per `rootType`** — this is the whole of B2:

| `rootType` | Next activity |
|---|---|
| `path` · `course` · `module` | Next unlocked `LessonActivity` in sequence |
| `lesson` | The lesson itself, while unfinished |
| `studySet` | A `StudySetActivity` over: due items first, then unseen items, else the full set |

**Study sets never complete.** Practice material is repeatable by nature, so a `studySet` context yields a valid `StartActivity` indefinitely and case 6 is unreachable for it. That is what makes the §12 bare-study-set guarantee actually pass — in v1.1 it could not.

**The review-supersession rule (amended A1):**

> **Reviews are strongly surfaced. They do not replace the learner's forward progress.** Review becomes the primary action only when there is no activity to continue (case 5), or when the learner has explicitly opted into a review-first policy. There is no backlog size at which the app overrides an intent the learner just expressed.

The general form, and the reason the thresholds are gone: **the learner's most recent explicit choice outranks any system recommendation.** Switching context, opening the course outline, and picking a lesson are all explicit choices. The engine adapts to them; it does not argue with them.

**Secondary review prompt:** rendered below the primary **iff** `dueCount > 0` and the primary is not case 5. It states the count plainly — `6 concepts ready for review · ~4 min` — and its **emphasis does not scale with backlog size**. 300 due items look exactly like 6 due items, only with a larger number. If `dueCount == 0` the entire section, divider included, is removed from the tree. No empty card, ever.

*(Deferred to §13: a `reviewEmphasis` preference — balanced / prioritise reviews / prioritise new material. That is the correct mechanism for review-first behaviour: a learner policy, not a system threshold.)*

**Copy rules:** `"6 ready"`, never `"6 overdue!"`. No red. No urgency, debt, or loss framing. No "don't lose your streak". No countdowns. No expiring rewards. (Exclamation marks are governed by §9.2, not banned outright.)
