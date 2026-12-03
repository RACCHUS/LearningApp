import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/screens/governance/product_analytics_overview_screen.dart';
import 'package:learning_pwa/services/analytics/product_analytics_overview_service.dart';
import 'package:learning_pwa/services/analytics/product_analytics_reports.dart';

/// Answers captured from the real functions.
final _answers =
    jsonDecode(
          File('test/fixtures/analytics/ana_108_reports.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

Map<String, dynamic> _answer(String name) =>
    jsonDecode(jsonEncode(_answers[name])) as Map<String, dynamic>;

class _Service extends ProductAnalyticsOverviewService {
  _Service({this.suffix = 'full', this.admin = true});

  /// Which captured answer to give: `empty`, `small` or `full`.
  String suffix;
  final bool admin;
  bool fail = false;
  final calls = <String>[];

  Map<String, dynamic> _give(String report, int days) {
    calls.add('$report $days');
    if (fail) throw StateError('offline');
    return _answer('${report}_$suffix');
  }

  @override
  Future<bool> isAdmin() async => admin;

  @override
  Future<ProductAnalyticsOverview> fetch({int days = 7}) async {
    calls.add('overview $days');
    return ProductAnalyticsOverview.fromJson(_answer('overview_part_withheld'));
  }

  @override
  Future<ProductAnalyticsDaily> fetchDaily({int days = 30}) async =>
      throw StateError('not under test');

  @override
  Future<UsageReport> fetchUsage({int days = 7}) async =>
      UsageReport.fromJson(_give('usage', days));

  @override
  Future<LearningReport> fetchLearning({int days = 7}) async =>
      LearningReport.fromJson(_give('learning', days));

  @override
  Future<OperationsReport> fetchOperations({int days = 7}) async =>
      OperationsReport.fromJson(_give('operations', days));
}

void main() {
  Future<void> open(WidgetTester tester, _Service service, [String? tab]) async {
    await tester.pumpWidget(
      MaterialApp(home: ProductAnalyticsOverviewScreen(service: service)),
    );
    await tester.pumpAndSettle();
    if (tab != null) {
      await tester.ensureVisible(find.text(tab));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tab));
      await tester.pumpAndSettle();
    }
  }

  String valueOf(String label) {
    final row = find.ancestor(of: find.text(label), matching: find.byType(Row));
    final texts = find.descendant(of: row.first, matching: find.byType(Text));
    return (texts.evaluate().last.widget as Text).data!;
  }

  testWidgets('a learner sees no report and none is asked for', (tester) async {
    final service = _Service(admin: false);
    await open(tester, service);
    expect(find.textContaining('Access Denied'), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    expect(service.calls, isEmpty);
  });

  testWidgets('the overview shows accounts apart and withholds a small total', (
    tester,
  ) async {
    await open(tester, _Service());
    expect(valueOf('Guests'), '1');
    expect(valueOf('Registered'), '33');
    expect(valueOf('Reviewed as eligible'), '30');
    expect(valueOf('Opted in'), '30');
    // Three people opened an official link.
    expect(find.text('Withheld (fewer than 5 people)'), findsOneWidget);
    expect(find.textContaining('Not available. Nothing is sold'), findsOneWidget);
  });

  testWidgets('usage shows counts, people and the share', (tester) async {
    final service = _Service();
    await open(tester, service, 'Usage & discovery');
    expect(service.calls.where((c) => c.startsWith('usage')), ['usage 7']);
    expect(valueOf('Searches'), '27 searches by 21 people');
    expect(valueOf('Found nothing'), '5 searches by 5 people');
    expect(valueOf('Share that found nothing'), '18.5%');
    expect(valueOf('Official links'), 'Withheld (fewer than 5 people)');
    expect(valueOf('Lessons for a gap in outside study'), 'None');
    expect(find.text('Issuer or board'), findsNothing);
    expect(find.textContaining('Activation and retention'), findsOneWidget);
  });

  testWidgets('a withheld part is explained, not shown', (tester) async {
    await open(tester, _Service(suffix: 'part_withheld'), 'Usage & discovery');
    expect(valueOf('Searches'), '12 searches by 7 people');
    expect(valueOf('Split not shown'), 'One part rests on fewer than 5 people');
    expect(find.text('Found nothing'), findsNothing);
    expect(
      valueOf('Share that found nothing'),
      'Needs 20 people and the full split',
    );
  });

  testWidgets('learning keeps evidence apart and always shows our content', (
    tester,
  ) async {
    await open(tester, _Service(), 'Learning & content');
    expect(valueOf('Questions answered'), '10 questions by 5 people');
    expect(valueOf('Timed exams finished'), 'None');
    expect(valueOf('Lessons marked complete'), '5 lessons by 5 people');
    expect(find.textContaining('Not evidence'), findsNWidgets(2));
    final content = LearningReport.fromJson(_answer('learning_full')).content;
    expect(
      valueOf('Goals with a curriculum'),
      '${content.goalsWithCurriculum} of ${content.goals}',
    );

    await tester.pumpWidget(const SizedBox());
    await open(tester, _Service(suffix: 'empty'), 'Learning & content');
    expect(find.textContaining('This is not zero learning'), findsOneWidget);
    expect(find.text('Questions answered'), findsNothing);
    expect(find.text('Goals with a curriculum'), findsOneWidget);
  });

  testWidgets('operations shows gates, failures and gaps', (tester) async {
    await open(tester, _Service(), 'Operations & data quality');
    expect(valueOf('Product analytics switch'), 'On');
    expect(valueOf('Privacy notice'), 'Approved (pgtap-ana108-v1)');
    expect(valueOf('Events older than 90 days'), 'None');
    expect(valueOf('Accepted'), '62');
    expect(valueOf('Library search'), '5 failures by 5 people');
    expect(valueOf('Server problem'), '5 failures by 5 people');
    expect(find.textContaining('Refused and repeated events'), findsOneWidget);
  });

  testWidgets('a small group shows no count anywhere', (tester) async {
    for (final tab in [
      'Usage & discovery',
      'Learning & content',
      'Operations & data quality',
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, _Service(suffix: 'small'), tab);
      expect(find.textContaining('Fewer than five people'), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'by \d+ people')),
        findsNothing,
        reason: tab,
      );
    }
  });

  testWidgets('a failed report shows no figures and can be tried again', (
    tester,
  ) async {
    final service = _Service();
    await open(tester, service, 'Usage & discovery');
    service.fail = true;
    await tester.tap(find.byTooltip('Refresh analytics'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No counts are being assumed'), findsOneWidget);
    expect(find.text('Searches'), findsNothing);
    service.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(valueOf('Searches'), '27 searches by 21 people');
  });

  testWidgets('the period applies to every report', (tester) async {
    final service = _Service();
    await open(tester, service, 'Usage & discovery');
    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();
    expect(service.calls, containsAll(['overview 30', 'usage 30']));
    await tester.ensureVisible(find.text('Learning & content'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Learning & content'));
    await tester.pumpAndSettle();
    expect(service.calls.last, 'learning 30');
  });

  testWidgets('nothing overflows on a small phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final tab in [
      null,
      'Usage & discovery',
      'Learning & content',
      'Operations & data quality',
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, _Service(), tab);
      expect(tester.takeException(), isNull, reason: '$tab');
    }
  });
}
