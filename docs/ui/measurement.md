# UI architecture — Two measurements: completion and retrieval strength

Part of the [UI architecture baseline](README.md). Covers §6 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 6. Two measurements, never merged

| | **Structural progress** | **Retrieval strength** |
|---|---|---|
| Question | "How far through this have you gone?" | "What does your retrieval history suggest you're holding on to?" |
| Unit | Path / Course / Module | Concept / Skill |
| Source | lessons completed ÷ lessons total | **Band:** `repetitionLevel`. **Confidence:** `totalReviews`, `lastReviewedAt`, `accuracy`, `repetitionLevel`. See §6.2 — `computeMastery()` itself stays single-input |
| Display | **percentage** — `63% complete` | **band + confidence** — never a percentage |
| Where | Course outline, Library, Progress §2 | Progress §1, targeted-review prompts |

`Course 100% complete` alongside `Concepts: mostly developing` is a **valid, expected, and important** state. The UI must be capable of showing it and must never smooth it over.

### 6.1 Retrieval bands (amended A2 — heuristic, not validated)

> **Scope declaration, binding on all copy:** this model classifies **retrieval history**. It is not a validated measure of mastery, understanding, or transfer. An SM-2 repetition level encodes *when we intend to ask again* — a scheduling artefact that correlates with retention rather than measuring it. Every band name below is therefore a claim about **retention**, never about knowing. Rejecting `87.3% mastery` and then shipping `secure` would have been the same error in a smaller font.

```dart
/// Classification of retrieval history. NOT a mastery measurement.
enum RetrievalBand { needsReinforcement, developing, wellRetained, wellEstablished }
enum Confidence    { low, medium, high }   // our confidence in the classification

class RetrievalState {
  final RetrievalBand band;
  final Confidence confidence;   // f(totalReviews, accuracy, recency) — see §6.1
  final int evidenceCount;       // == ReviewableItem.totalReviews
}
```

**Every cutoff below is an engineering heuristic chosen for v1.** No study produced these numbers. They are listed as heuristic in the appendix and are expected to move once we have retention data.

| Band | SM-2 level (existing `repetitionLevel`, capped at 6) | Learner-facing copy |
|---|---|---|
| `needsReinforcement` | 0–1 | Needs reinforcement |
| `developing` | 2–3 | Developing |
| `wellRetained` | 4–5 | Well retained |
| `wellEstablished` | 6 | Well established |

| Confidence | Condition *(heuristic, and computable from today's schema — B5)* |
|---|---|
| `low` | `totalReviews < 3`, **or** `lastReviewedAt` is null or older than 60 days |
| `medium` | `totalReviews` 3–5, reviewed within 60 days |
| `high` | `totalReviews >= 6` **and** `accuracy >= 0.8` **and** `repetitionLevel >= 4` |

> **Why not "across ≥3 sessions"** (B5): `ReviewableItem` stores a single `lastReviewedAt` timestamp, with no review log and no session grouping, so session counts are **not computable** from the current schema. v1.1 specified a tier the database cannot answer. `repetitionLevel >= 4` is used instead as the long-interval proxy — a defensible substitute, since the level only ever increments on a successful recall and levels 4+ sit at long intervals. True session counting needs a `review_log` table; deferred to §13.

Copy is always band + confidence: **"Well retained · high confidence"**. Never a percentage. Never the words *mastered*, *secure*, *knows*, or *learned*.

### 6.2 What the algorithm actually does today (B5 — verified in code)

v1.1 described §6 as a pure display layer over an algorithm that already weighed five inputs. It does not. Corrected:

| Input | Status |
|---|---|
| `repetitionLevel` | **Used.** `computeMastery()` is `min(level, 6) / 6`, averaged across items. That is the entire algorithm. |
| `easeFactor` | Persisted on `ReviewableItem`, **not used** |
| `lastReviewedAt` (recency) | Persisted, **not used** by `computeMastery()` |
| `accuracy` (`correctReviews / totalReviews`) | Persisted with a getter, **not used** |
| Hint independence | **Not collected anywhere.** No hint instrumentation exists; every `hint` in `lib/` is a `hintText` on a `TextField` |

Consequences, locked:

- **P4 ships bands over the existing single-input algorithm.** Display-layer only, as originally scoped. Honest, and shippable now.
- Ease, recency and accuracy are **available but unused** — folding them in is a small, well-scoped follow-up, not a research project. Deferred to §13 as a weighted model.
- Hint independence requires **new instrumentation** before it can be an input. Removed from §6 rather than left as an aspiration dressed as a spec.
- `DifficultyCategory.mastered` in `lib/models/spaced_repetition.dart` violates the A2 language ban. It may remain as an internal identifier but **must not reach any user-facing string**; P4 adds the mapping to §6.1 copy.

The raw double stays internal and is never rendered.

**Path to a real knowledge model** (deferred, §13): transfer evidence — the same concept retrieved through a *different* question format — is the first upgrade that would justify stronger language. Until then these bands describe behaviour, not understanding.
