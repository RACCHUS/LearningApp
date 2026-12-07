/// Coming back after a break (Phase 6, `learning.return_catch_up`).
///
/// Pure rules, no storage or clock of their own. After a week or more away,
/// review is offered in batches of at most [batchSize], the ones most likely
/// forgotten first, for [window] after the return. The rest stay scheduled.
/// Nothing here names the days away or the size of the pile.
abstract final class ReturnCatchUpPolicy {
  /// Away at least this long counts as a break. Missing a day or two does
  /// not harm a habit; a week is when reviews pile up.
  static const Duration breakLength = Duration(days: 7);

  /// How long after the return the batches stay short.
  static const Duration window = Duration(days: 7);

  /// The most reviews offered at once while catching up.
  static const int batchSize = 10;

  /// When the current return started, or null when there is none.
  ///
  /// A stored start inside [window] stays. Otherwise a last study at least
  /// [breakLength] ago starts a new return now. A learner who has never
  /// studied ([lastStudiedAt] null) is not returning from anything.
  static DateTime? returnStartedAt({
    required DateTime now,
    DateTime? lastStudiedAt,
    DateTime? storedReturnStart,
  }) {
    if (storedReturnStart != null &&
        !storedReturnStart.isAfter(now) &&
        now.difference(storedReturnStart) < window) {
      return storedReturnStart;
    }
    if (lastStudiedAt != null && now.difference(lastStudiedAt) >= breakLength) {
      return now;
    }
    return null;
  }

  /// The batch to offer while a return is open: the first [batchSize] of
  /// [dueIdsByNeed]. Null when nothing needs shortening.
  static CatchUpPlan? plan(List<String> dueIdsByNeed) {
    if (dueIdsByNeed.length <= batchSize) return null;
    return CatchUpPlan(
      conceptIds: List.unmodifiable(dueIdsByNeed.take(batchSize)),
      totalDue: dueIdsByNeed.length,
    );
  }

  /// The latest moment the learner is known to have studied, or null.
  static DateTime? latest(Iterable<DateTime?> moments) {
    DateTime? out;
    for (final m in moments) {
      if (m != null && (out == null || m.isAfter(out))) out = m;
    }
    return out;
  }
}

/// A short review batch after a break.
class CatchUpPlan {
  const CatchUpPlan({required this.conceptIds, required this.totalDue});

  /// The reviews to offer now, most likely forgotten first.
  final List<String> conceptIds;

  /// Everything due; used only to decide, never shown as a pile.
  final int totalDue;
}
