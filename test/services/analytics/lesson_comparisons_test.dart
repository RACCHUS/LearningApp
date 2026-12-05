import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/analytics/lesson_comparisons.dart';

/// Answers captured from the real function.
Map<String, dynamic> _answer(String name) =>
    (jsonDecode(
          File(
            'test/fixtures/analytics/ana_205_comparisons.json',
          ).readAsStringSync(),
        )
        as Map<String, dynamic>)[name]
        as Map<String, dynamic>;

void main() {
  LessonComparison only(String name) =>
      LessonComparisons.fromJson(_answer(name)).comparisons.single;

  test('reads every state the server can answer', () {
    for (final (name, status) in [
      ('not_started', ComparisonStatus.notStarted),
      ('waiting', ComparisonStatus.waiting),
      ('complete', ComparisonStatus.complete),
      ('fewer', ComparisonStatus.fewerThanPlanned),
      ('too_few', ComparisonStatus.tooFew),
    ]) {
      expect(only(name).status, status, reason: name);
    }
    final r = only('complete').result!;
    expect(r.published.people, 25);
    expect(r.change, closeTo(r.other.score - r.published.score, 0.001));
  });

  test('gives versions out only while it runs', () {
    final c = only('waiting');
    expect(c.givesOut(c.startedAt!.add(const Duration(days: 1))), isTrue);
    expect(c.givesOut(c.endsAt!), isFalse);
    expect(only('not_started').givesOut(DateTime.now()), isFalse);
  });

  test('a malformed or early result is refused', () {
    void refuses(String name, void Function(Map<String, dynamic> report) spoil) {
      final answer = _answer(name);
      spoil(
        ((answer['comparisons'] as List).single as Map)['report']
            as Map<String, dynamic>,
      );
      expect(
        () => LessonComparisons.fromJson(answer),
        throwsA(anyOf(isFormatException, isA<TypeError>())),
      );
    }

    final result = only('complete');
    expect(result.result, isNotNull);
    refuses('waiting', (r) {
      r['result'] =
          ((_answer('complete')['comparisons'] as List).single
              as Map)['report']['result'];
    });
    refuses('complete', (r) => r['result'] = null);
    refuses('complete', (r) => r['status'] = 'nearly');
    refuses('complete', (r) => r['result']['groups']['other']['people'] = 19);
    refuses('complete', (r) => r['result']['groups']['other']['score'] = 1.2);
    refuses('complete', (r) => r['result']['low'] = 0.9);
    refuses('complete', (r) => r.remove('other_clearly_worse'));
  });
}
