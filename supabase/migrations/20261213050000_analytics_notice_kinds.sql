-- The optional analytics notice names kinds of information, not single events.
--
-- Until now each new event changed the notice wording and its version, and
-- analytics.invalidate_old_product_policy() then withdrew every opt-in and
-- deleted every event: five times between 2026-11-26 and 2026-12-05. The new
-- notice (lib/services/analytics/analytics_notice.dart) names four kinds:
-- what you use, when something fails, first answers to scored questions and
-- group comparisons. It says new details within these kinds may be recorded
-- without asking again, and a new kind needs a new opt-in. A new event that
-- fits a kind therefore leaves this version alone.
--
-- Nothing else changes: the same events, values, eligibility and retention.
-- Production had no opt-ins and no events when this was written (2026-12-05),
-- so the withdrawal this version change triggers removes nothing.

UPDATE analytics.product_release_gate
   SET approved_policy_version = 'kinds-2026-12-05',
       policy_approved_at = now(),
       reviewed_by = 'owner (notice wording approved in chat, 2026-12-05)',
       changed_at = now()
 WHERE id = 1
   AND approved_policy_version IS DISTINCT FROM 'kinds-2026-12-05';
