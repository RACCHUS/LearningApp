import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:learning_pwa/services/analytics/feature_failures.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';
import 'package:learning_pwa/services/learning_target_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../test_helpers/offline_supabase_client.dart';

void main() {
  late List<Map<String, String>> sent;
  late FeatureFailureReporter reporter;

  setUp(() {
    sent = [];
    reporter = FeatureFailureReporter((kind, [dimensions = const {}]) async {
      expect(kind, ProductEventKind.featureErrorObserved);
      sent.add(dimensions);
    });
  });

  test('every error becomes one of the accepted categories', () {
    PostgrestException db(String code) =>
        PostgrestException(message: 'secret title', code: code);
    final cases = <Object, String>{
      ClientException('failed https://example.org/secret'): 'offline',
      TimeoutException('slow'): 'timeout',
      db('57014'): 'timeout',
      db('42501'): 'denied',
      db('PGRST301'): 'denied',
      db('PGRST116'): 'not_found',
      db('XX000'): 'server',
      const AuthException('no'): 'denied',
      StateError('anything'): 'unknown',
    };
    for (final MapEntry(key: error, value: category) in cases.entries) {
      expect(failureCategory(error), category, reason: '$error');
    }
    expect(
      cases.values.toSet(),
      ProductEvent.allowedValues[ProductEventKind.featureErrorObserved]![
          'error_category'],
    );
  });

  test('the same failure is recorded once, without its message', () {
    for (var i = 0; i < 3; i++) {
      reporter.report(ObservedFeature.lesson, StateError('secret title $i'));
    }
    reporter.report(ObservedFeature.goal, StateError('x'));
    expect(sent, [
      {'error_category': 'unknown', 'feature': 'lesson'},
      {'error_category': 'unknown', 'feature': 'goal'},
    ]);
  });

  test('a failed search is remembered, and its words are not recorded',
      () async {
    final service = LearningTargetService(
      supabase: OfflineSupabaseClient(),
      onListFailed: reporter.libraryReadFailed,
      onTargetFailed: (e) => reporter.report(ObservedFeature.goal, e),
    );
    expect(await service.getTargets(search: ' my illness '), isEmpty);
    expect(await service.searchConcepts(query: 'other words'), isEmpty);
    expect(reporter.searchFailed('my illness'), isTrue);
    expect(reporter.searchFailed('other words'), isTrue);
    expect(reporter.searchFailed('calculus'), isFalse);
    expect(sent.map((d) => d['feature']).toSet(), {'library_search'});

    expect(await service.getTargets(), isEmpty);
    expect(await service.getTarget('a-goal'), isNull);
    expect(sent.map((d) => d['feature']).toSet(),
        {'library_search', 'library_catalog', 'goal'});
    expect(sent.toString(), isNot(contains('illness')));
  });
}
