# UI architecture — Deliberately deferred

Part of the [UI architecture baseline](README.md). Covers §13 of the former `UI_ARCHITECTURE_LOCKED.md` (v1.7). Section numbers are unchanged, so existing references such as "§5.2" still point to the same text.

## 13. Deliberately deferred

Not rejected — out of scope for v1, and not to be smuggled in.

- Goal layer UI — the entity, plus `goal` as a `ContextRootType` (D4). A nullable `goalId` on path is sufficient for now
- **Persisted `ReviewSession`** — resumable half-finished review batches (D5). Requires deciding how a stored batch reconciles with a due-set that has since changed
- Expandable **Why?** recommendation explainer (§1.2h)
- **`reviewEmphasis` preference** — balanced / prioritise reviews / prioritise new material. The correct mechanism for review-first behaviour (A1): a learner policy, not a system threshold. Ships when we have data on real backlog behaviour.
- Cross-context interleaving
- **Weighted retrieval model** — fold `easeFactor`, recency and `accuracy` into `computeMastery()`. All three are already persisted; this is a small follow-up, not a research project (B5).
- **`review_log` table** — prerequisite for genuine session-count confidence tiers (B5).
- **Hint instrumentation** — prerequisite before hint independence can be a retrieval input at all (B5).
- Transfer-based retrieval evidence — the same concept via different question formats. Prerequisite for any language stronger than §6.1 permits.
- Social / sharing / leaderboards
- AI tutor chat inside a lesson
- Density preference beyond comfortable/compact
