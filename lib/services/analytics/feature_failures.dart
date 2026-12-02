import 'dart:async';

import 'package:http/http.dart' show ClientException;
import 'package:learning_pwa/services/analytics/product_event.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Where a failure was seen. The names are the only thing recorded.
enum ObservedFeature {
  librarySearch('library_search'),
  libraryCatalog('library_catalog'),
  goal('goal'),
  lesson('lesson'),
  progress('progress');

  const ObservedFeature(this.wireName);
  final String wireName;
}

/// Records one event. `ProductTelemetry.track` in the app.
typedef RecordProductEvent = Future<void> Function(
  ProductEventKind kind, [
  Map<String, String> dimensions,
]);

/// The kind of failure, from the error's type and status code only. The
/// message is never read: it can hold a URL, a title or something typed.
String failureCategory(Object error) {
  if (error is TimeoutException) return 'timeout';
  if (error is ClientException) return 'offline';
  if (error is PostgrestException) {
    return switch (error.code) {
      '57014' || '504' => 'timeout',
      '42501' || '401' || '403' || 'PGRST301' || 'PGRST302' || 'PGRST303' =>
        'denied',
      'PGRST116' || 'P0002' || '404' => 'not_found',
      _ => 'server',
    };
  }
  if (error is AuthRetryableFetchException) return 'offline';
  if (error is AuthException) return 'denied';
  return 'unknown';
}

/// Records that something the learner needed did not load, as a fixed
/// category. Each feature and category is recorded at most once per app run,
/// so a broken connection cannot flood the queue.
class FeatureFailureReporter {
  FeatureFailureReporter(this._record);

  final RecordProductEvent _record;
  final Set<String> _reported = {};
  final Set<String> _failedSearches = {};

  void report(ObservedFeature feature, Object error) {
    final category = failureCategory(error);
    if (!_reported.add('${feature.wireName}/$category')) return;
    unawaited(_record(ProductEventKind.featureErrorObserved, {
      'error_category': category,
      'feature': feature.wireName,
    }));
  }

  /// A Library read failed and returned an empty list. With [search] it was a
  /// search, so the empty result must not be counted as "found nothing". The
  /// text stays in memory and is never recorded.
  void libraryReadFailed(Object error, {String? search}) {
    final text = search?.trim() ?? '';
    if (text.isNotEmpty) _failedSearches.add(text);
    report(
      text.isEmpty
          ? ObservedFeature.libraryCatalog
          : ObservedFeature.librarySearch,
      error,
    );
  }

  bool searchFailed(String query) => _failedSearches.contains(query.trim());
}
