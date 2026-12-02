import 'dart:async';

import 'package:learning_pwa/services/analytics/feature_failures.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';

/// Records whether a Library search found nothing, a few or many results.
///
/// The words are compared in memory to tell one search from the next and are
/// never recorded. A search counts once it has loaded and stayed unchanged for
/// [settle], so half-typed words are not counted.
class LibrarySearchObserver {
  LibrarySearchObserver(
    this._record, {
    this.settle = const Duration(seconds: 1),
  });

  static const int minLength = 2;

  /// The most results that still count as "a few".
  static const int few = 5;

  final RecordProductEvent _record;
  final Duration settle;

  Timer? _timer;
  ({String query, bool goalOnly, int results})? _pending;
  ({String query, bool goalOnly})? _recorded;

  /// Call with what is on screen. [ready] is false while any source is
  /// loading or failed: an incomplete count is not a result.
  void update({
    required String query,
    required bool goalOnly,
    required bool ready,
    required int results,
  }) {
    final text = query.trim().toLowerCase();
    if (text.length < minLength) {
      _cancel();
      _recorded = null;
      return;
    }
    if (!ready || _recorded == (query: text, goalOnly: goalOnly)) {
      _cancel();
      return;
    }
    final next = (query: text, goalOnly: goalOnly, results: results);
    if (_pending == next) return;
    _cancel();
    _pending = next;
    _timer = Timer(settle, _flush);
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
    _pending = null;
  }

  void _flush() {
    final search = _pending;
    _cancel();
    if (search == null) return;
    _recorded = (query: search.query, goalOnly: search.goalOnly);
    unawaited(_record(ProductEventKind.resourceSearchSubmitted, {
      'source_type': search.goalOnly ? 'library_goal' : 'library',
      'result_band': switch (search.results) {
        0 => 'none',
        <= few => 'few',
        _ => 'many',
      },
    }));
  }

  /// Leaving the page right after the results appeared still counts.
  void dispose() => _flush();
}
