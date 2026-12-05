import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/analytics/lesson_comparisons.dart';
import 'package:learning_pwa/widgets/analytics/lesson_comparisons_view.dart';

Map<String, dynamic> _answer(String name) =>
    (jsonDecode(
          File(
            'test/fixtures/analytics/ana_205_comparisons.json',
          ).readAsStringSync(),
        )
        as Map<String, dynamic>)[name]
        as Map<String, dynamic>;

class _Service extends LessonComparisonService {
  final calls = <String>[];
  bool fail = false;

  @override
  Future<void> start(String id) async {
    if (fail) throw StateError('offline');
    calls.add('start $id');
  }

  @override
  Future<void> stop(String id) async {
    if (fail) throw StateError('offline');
    calls.add('stop $id');
  }
}

void main() {
  late _Service service;
  late int changed;

  Future<void> show(WidgetTester tester, Map<String, dynamic> answer) async {
    service = _Service();
    changed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LessonComparisonsView(
              LessonComparisons.fromJson(answer),
              service: service,
              onChanged: () => changed++,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('before the end no score is shown', (tester) async {
    await show(tester, _answer('waiting'));
    expect(find.text('Hidden until the end'), findsOneWidget);
    expect(find.textContaining('average score'), findsNothing);
    expect(find.textContaining('points'), findsNothing);
    expect(find.byKey(const Key('comparison_verdict')), findsNothing);
  });

  testWidgets('starting asks first, says what happens, and reads again', (
    tester,
  ) async {
    await show(tester, _answer('not_started'));
    await tester.ensureVisible(find.text('Start'));
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot be started a second time'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(service.calls, isEmpty);
    expect(changed, 0);

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Start').last);
    await tester.pumpAndSettle();
    expect(service.calls.single, startsWith('start '));
    expect(changed, 1);
  });

  testWidgets('a failed stop says that nothing was changed', (tester) async {
    await show(tester, _answer('waiting'));
    service.fail = true;
    await tester.ensureVisible(find.text('Stop'));
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Stop'));
    await tester.pumpAndSettle();
    expect(find.text('That did not work. Nothing was changed.'), findsOneWidget);
  });

  testWidgets('a result gives both groups, the range and one conclusion', (
    tester,
  ) async {
    final answer = _answer('complete');
    final result =
        ((answer['comparisons'] as List).single as Map)['report']['result']
            as Map<String, dynamic>;
    for (final (change, low, high, says) in [
      (0.28, 0.05, 0.5, 'The other version taught more'),
      (-0.28, -0.5, -0.05, 'The published version taught more'),
      (0.1, -0.1, 0.3, 'no clear difference'),
      (0.28, 0.0, 0.56, 'no clear difference'),
    ]) {
      result.addAll({'change': change, 'low': low, 'high': high});
      await show(tester, answer);
      expect(
        find.descendant(
          of: find.byKey(const Key('comparison_verdict')),
          matchRoot: true,
          matching: find.textContaining(says),
        ),
        findsOneWidget,
        reason: '$low to $high',
      );
    }
    expect(find.text('Published version: average score'), findsOneWidget);
    expect(find.text('Other version: average score'), findsOneWidget);
  });

  testWidgets('warnings are shown, and a changed lesson cannot be started', (
    tester,
  ) async {
    final answer = _answer('waiting');
    final c = (answer['comparisons'] as List).single as Map<String, dynamic>;
    (c['report'] as Map)['other_clearly_worse'] = true;
    (c['report'] as Map)['uneven'] = true;
    await show(tester, answer);
    expect(find.textContaining('Stop this comparison.'), findsOneWidget);
    expect(find.textContaining('more than chance explains'), findsOneWidget);

    final before = _answer('not_started');
    ((before['comparisons'] as List).single as Map)['lesson_changed'] = true;
    await show(tester, before);
    expect(find.text('Start'), findsNothing);
    expect(find.textContaining('Everyone gets the published lesson'), findsOneWidget);
  });

  testWidgets('nothing overflows on a small phone with large text', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    for (final name in ['not_started', 'waiting', 'complete', 'too_few']) {
      await show(tester, _answer(name));
      expect(tester.takeException(), isNull, reason: name);
    }
  });
}
