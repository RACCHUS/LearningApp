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

#### 5.2.2 Coming back after a break (v1.12, K3)

Behind `learning.return_catch_up` (default **OFF**). With the switch off, nothing below applies and Learn is unchanged.

After a week or more away (`ReturnCatchUpPolicy`: last review, resume point or context visit on this device at least 7 days ago), when more than 10 reviews are due in the active context, review is offered as **a short catch-up of at most 10**, the ones most likely forgotten first. It stays that way for 7 days after the return; each visit offers the next 10, so the rest really do come back over the following days.

- **Precedence is unchanged.** Only the batch and the words change, in the slots where review already appears: case 4's `PrioritizedReview` and case 6's `ReviewOnly` carry the capped list and the line "Welcome back. Start with a short catch-up; the rest can wait for another day." The secondary review prompt reads "Welcome back. A short catch-up: 10 concepts · ~7 min" and opens only those 10.
- Reinforcement (case 3) keeps its own line but, after a break, offers at most the first 10 concepts it would have shown.
- Continue (case 2), a parent's suggestion (2a) and the learner's forward choice (case 4 under *prioritise new*) are untouched, and §5.2.1's offer stays.
- **Never shown** in the catch-up's words: the number of days away, the size of the pile, "overdue", "missed", streak talk, red, or an exclamation mark.
- Kept on the device only (`returnStartedAt` per learner); a guest and an account behave the same.
- Built in `lib/services/return_catch_up_policy.dart`, `lib/providers/return_catch_up_provider.dart`, `NextActionEngine.resolve(catchUp:)` and `ReviewPrompt`.

**Copy rules:** `"6 ready"`, never `"6 overdue!"`. No red. No urgency, debt, or loss framing. No "don't lose your streak". No countdowns. No expiring rewards. (Exclamation marks are governed by §9.2, not banned outright.)
