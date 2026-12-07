# UI architecture — Recommendation ethics

Part of the [UI architecture baseline](README.md). Covers §8 of the former `UI_ARCHITECTURE_LOCKED.md`. Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 8. Recommendation ethics

Because personalised systems can end up performing the learner's regulation *for* them rather than developing it — an emerging concern in the SRL literature, and the failure mode you correctly flagged:

1. The system **recommends and schedules**. It never removes the ability to choose.
2. **The learner's most recent explicit choice outranks any system recommendation.** No backlog, streak, schedule, or score may promote itself over an intent the learner just expressed. This is what §5.2 enforces, and why the review-supersession thresholds were deleted (A1).
   - **One exception (v1.9, J1, owner decision 2 of 2026-12-06):** for a learner under 18, a suggestion from their own parent or guardian in People leads Learn (§5.2 case 2a), after any half-done activity. It still never locks anything: the learner can open something else at any time. Suggestions from anyone else, and every suggestion to an adult, stay a quiet line beside the learner's own next step.
3. Locking is prerequisite-based only. Never used to enforce pacing, drive engagement, or manufacture progression.
4. Scaffolding **fades**: as `RetrievalState.confidence` rises for a context, rationale lines and prompts reduce. (Expertise-reversal effect — support that helps a novice hurts an expert.)
5. When the learner overrides a recommendation, the app accepts it silently. No "are you sure?", no warning, no scolding.
6. Reasons are shown only when non-trivial (§1.2h). We do not train users to ignore our explanations.
