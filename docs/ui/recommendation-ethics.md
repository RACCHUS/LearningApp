# UI architecture — Recommendation ethics

Part of the [UI architecture baseline](README.md). Covers §8 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 8. Recommendation ethics

Because personalised systems can end up performing the learner's regulation *for* them rather than developing it — an emerging concern in the SRL literature, and the failure mode you correctly flagged:

1. The system **recommends and schedules**. It never removes the ability to choose.
2. **The learner's most recent explicit choice outranks any system recommendation.** No backlog, streak, schedule, or score may promote itself over an intent the learner just expressed. This is what §5.2 enforces, and why the review-supersession thresholds were deleted (A1).
3. Locking is prerequisite-based only. Never used to enforce pacing, drive engagement, or manufacture progression.
4. Scaffolding **fades**: as `RetrievalState.confidence` rises for a context, rationale lines and prompts reduce. (Expertise-reversal effect — support that helps a novice hurts an expert.)
5. When the learner overrides a recommendation, the app accepts it silently. No "are you sure?", no warning, no scolding.
6. Reasons are shown only when non-trivial (§1.2h). We do not train users to ignore our explanations.
