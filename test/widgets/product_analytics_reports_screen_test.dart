import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/screens/governance/product_analytics_overview_screen.dart';
import 'package:learning_pwa/services/analytics/lesson_comparisons.dart';
import 'package:learning_pwa/services/analytics/product_analytics_overview_service.dart';
import 'package:learning_pwa/services/analytics/product_analytics_reports.dart';
import 'package:learning_pwa/widgets/analytics/lesson_comparisons_view.dart';
import 'package:learning_pwa/widgets/analytics/product_analytics_report_views.dart';

/// Answers captured from the real functions.
final _answers =
    jsonDecode(
          File('test/fixtures/analytics/ana_108_reports.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

final _gaps =
    jsonDecode(
          File('test/fixtures/analytics/ana_204_gaps.json').readAsStringSync(),
        )
        as Map<String, dynamic>;

final _steps =
    jsonDecode(
          File(
            'test/fixtures/analytics/mkt_104_first_steps.json',
          ).readAsStringSync(),
        )
        as Map<String, dynamic>;

final _comparisons =
    jsonDecode(
          File(
            'test/fixtures/analytics/ana_205_comparisons.json',
          ).readAsStringSync(),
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
  Future<FirstStepsReport> fetchFirstSteps({int days = 7}) async {
    calls.add('first_steps $days');
    if (fail) throw StateError('offline');
    return FirstStepsReport.fromJson(_steps[suffix] as Map<String, dynamic>);
  }

  @override
  Future<GapReport> fetchGaps({int days = 7}) async {
    calls.add('gaps $days');
    if (fail) throw StateError('offline');
    return GapReport.fromJson(_gaps[suffix] as Map<String, dynamic>);
  }

  @override
  Future<OperationsReport> fetchOperations({int days = 7}) async =>
      OperationsReport.fromJson(_give('operations', days));
}

class _Comparisons extends LessonComparisonService {
  int reads = 0;
  final stopped = <String>[];

  @override
  Future<LessonComparisons> fetch() async {
    reads++;
    return LessonComparisons.fromJson(_comparisons[stopped.isEmpty ? 'waiting' : 'too_few']);
  }

  @override
  Future<void> stop(String id) async => stopped.add(id);
}

void main() {
  late _Comparisons comparisons;

  Future<void> open(WidgetTester tester, _Service service, [String? tab]) async {
    comparisons = _Comparisons();
    await tester.pumpWidget(
      MaterialApp(
        home: ProductAnalyticsOverviewScreen(
          service: service,
          comparisons: comparisons,
        ),
      ),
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
    expect(valueOf('Links shown'), '34 links to 24 people');
    expect(valueOf('Of those, opened'), '12 links by 7 people');
    expect(valueOf('Share of shown links opened'), '35.3%');
    expect(valueOf('Came back to LearningApp'), '12 times by 12 people');
    expect(valueOf('Share that came back'), '46.2%');
    expect(
      valueOf('Answered a question we scored'),
      'Withheld (fewer than 5 people)',
    );
    expect(valueOf('Started'), '43 times by 30 people');
    expect(valueOf('Left before the end'), '5 times by 5 people');
    expect(valueOf('Share of started simulations finished'), '14.0%');
    // Shown, opened, and where they come from; not the withheld total.
    expect(find.text('Issuer or board'), findsNWidgets(3));
    expect(find.textContaining('Activation and retention'), findsOneWidget);
  });

  testWidgets('where official links come from shows without any people', (
    tester,
  ) async {
    await open(tester, _Service(suffix: 'empty'), 'Usage & discovery');
    expect(valueOf('Issuer or board'), '1 listing, checked 2001-02-03');
    expect(
      valueOf('Official preparation'),
      '1 listing, checked 2001-02-04 to 2001-02-05',
    );
    expect(valueOf('Regulator'), 'None');
    expect(find.text('Links shown'), findsNothing);
  });

  testWidgets('a withheld part is explained, not shown', (tester) async {
    await open(tester, _Service(suffix: 'part_withheld'), 'Usage & discovery');
    expect(valueOf('Searches'), '12 searches by 7 people');
    expect(valueOf('Split not shown'), 'One part rests on fewer than 5 people');
    expect(find.textContaining('Nothing recorded is 7 days old'), findsOneWidget);
    expect(find.text('Found nothing'), findsNothing);
    expect(
      valueOf('Share that found nothing'),
      'Needs 20 people and the full split',
    );
  });

  testWidgets('first steps shows who started, and when they chose', (
    tester,
  ) async {
    final service = _Service();
    await open(tester, service, 'First steps');
    expect(service.calls.last, 'first_steps 7');
    expect(find.textContaining('2026-11-20 to 2026-11-26'), findsOneWidget);
    expect(valueOf('Chose a first goal'), '24 people');
    expect(valueOf('Studied or answered a question'), '9 people');
    expect(valueOf('Answered a question we scored'), '7 people');
    expect(valueOf('Did so on another day too'), '9 people');
    expect(valueOf('Share that started'), '37.5%');
    expect(find.textContaining('Where people came from'), findsOneWidget);
  });

  testWidgets('first steps says why a figure is missing', (tester) async {
    await open(tester, _Service(suffix: 'part_withheld'), 'First steps');
    expect(
      valueOf('Answered a question we scored'),
      'Withheld (a group under 5 people)',
    );
    expect(
      valueOf('Share that started'),
      'Needs 20 people and no small group',
    );
    for (final (suffix, why) in const [
      ('empty', 'This is not zero new learners'),
      ('small', 'Fewer than five people'),
      ('few_chose', 'Withheld (a group under 5 people)'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, _Service(suffix: suffix), 'First steps');
      expect(find.textContaining(why), findsOneWidget, reason: suffix);
      expect(find.text('Studied or answered a question'), findsNothing);
      expect(find.textContaining(RegExp(r'^\d+ people')), findsNothing);
    }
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

  testWidgets('learning shows scores before and after, and what is withheld', (
    tester,
  ) async {
    await open(tester, _Service(), 'Learning & content');
    final compared = find.text('Could be compared');
    expect(compared, findsNWidgets(2));
    // Four more than the twenty below finished.
    expect(
      valueOf('Finished all lessons'),
      'Withheld (fewer than 5 other people)',
    );
    expect(valueOf('Could be compared'), '21 objectives by 20 people');
    expect(valueOf('Scored higher'), '15 people');
    expect(valueOf('Scored the same'), '0 people');
    expect(valueOf('Scored lower'), '5 people');
    expect(valueOf('Average before finishing'), '27.5%');
    expect(valueOf('Average in the 7 days after'), '75.0%');
    expect(valueOf('Change'), '+47.5 points');
    expect(valueOf('Plausible range'), '+6.1 to +88.9 points');
    expect(find.textContaining('The range includes zero'), findsNothing);
    // Later: eight people, three of whom did worse.
    expect(find.text('8 objectives by 8 people'), findsOneWidget);
    expect(
      valueOf('Higher, same or lower'),
      'Not shown: one part rests on fewer than 5 people',
    );
    expect(valueOf('Average scores'), 'Needs 20 people');
    expect(
      find.textContaining('does not show that the lessons caused'),
      findsOneWidget,
    );
  });

  testWidgets('a change that may be zero says so, and nobody yet is not a zero', (
    tester,
  ) async {
    final json = _answer('learning_full');
    final change = json['learning_change'] as Map<String, dynamic>;
    ((change['after'] as Map)['averages'] as Map<String, dynamic>).addAll(<String, dynamic>{
      'second': 0.255,
      'change': -0.02,
      'low': -0.1,
      'high': 0.06,
    });
    change['later'] = {
      'compared': {'status': 'measured', 'people': 0, 'count': 0},
      'averages': null,
      'directions': {'higher': 0, 'same': 0, 'lower': 0},
    };
    await tester.pumpWidget(
      MaterialApp(
        home: SingleChildScrollView(
          child: LearningReportView(LearningReport.fromJson(json)),
        ),
      ),
    );
    expect(valueOf('Change'), '−2.0 points');
    expect(valueOf('Plausible range'), '−10.0 to +6.0 points');
    expect(find.textContaining('The range includes zero'), findsOneWidget);
    // Nobody could be compared later: no row of zeros.
    expect(find.text('None'), findsWidgets);
    expect(find.text('0 people'), findsOneWidget);
    expect(find.text('Average scores'), findsNothing);
  });

  testWidgets('gaps names goals, missing parts, requests and empty searches', (
    tester,
  ) async {
    await open(tester, _Service(), 'Gaps');
    expect(valueOf('ANA-204 nothing'), 'Nothing yet, chosen by 7 people');
    expect(valueOf('ANA-204 outline'), 'Outline only');
    expect(valueOf('ANA-204 lessons'), 'Lessons, no objectives');
    expect(find.textContaining('shown from 5 people'), findsOneWidget);
    final report = GapReport.fromJson(_gaps['full'] as Map<String, dynamic>);
    expect(valueOf('Goals'), '${report.goals.length} of ${report.publicGoals}');
    expect(
      valueOf('Fewer than 6 independent checks'),
      '${report.missing['check']}',
    );
    expect(valueOf('Waiting for review'), '1');
    expect(valueOf('Everything in Library'), '26 searches by 20 people');
    expect(valueOf('Goals only'), '10 searches by 10 people');
    expect(find.text('23.1%'), findsOneWidget);
    expect(find.text('Needs 20 people'), findsOneWidget);
    expect(find.textContaining('What people searched for'), findsOneWidget);
  });

  testWidgets('gaps says why a figure about people is missing', (tester) async {
    for (final (suffix, choices, searches) in const [
      ('empty', 'nobody has opted in', 'This is not zero searches'),
      ('small', 'fewer than 5 have opted in', 'Fewer than five people searched'),
      ('split_hidden', 'shown from 5 people', 'would give it away'),
    ]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, _Service(suffix: suffix), 'Gaps');
      expect(
        find.textContaining(choices),
        findsOneWidget,
        reason: suffix,
      );
      expect(find.textContaining(searches), findsOneWidget, reason: suffix);
      expect(find.text('Everything in Library'), findsNothing);
      // Our own content does not depend on people.
      expect(find.text('ANA-204 nothing'), findsOneWidget);
    }
  });

  testWidgets('operations shows gates, failures and gaps', (tester) async {
    await open(tester, _Service(), 'Operations & data quality');
    expect(valueOf('Product analytics switch'), 'On');
    expect(valueOf('Privacy notice'), 'Approved (pgtap-ana108-v1)');
    expect(valueOf('Events older than 90 days'), 'None');
    expect(valueOf('Last daily clean-up'), '2026-12-02 05:20 UTC');
    expect(valueOf('Result'), 'All passed');
    expect(valueOf('Study time matches its records'), 'Yes');
    expect(valueOf('Accepted'), '62');
    expect(valueOf('Library search'), '5 failures by 5 people');
    expect(valueOf('Server problem'), '5 failures by 5 people');
    expect(find.textContaining('Refused and repeated events'), findsOneWidget);
  });

  testWidgets('operations says when the clean-up has not run', (tester) async {
    await open(tester, _Service(suffix: 'empty'), 'Operations & data quality');
    expect(valueOf('Last daily clean-up'), 'Has not run yet');
    expect(valueOf('Result'), 'Have not run yet');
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

  testWidgets('a stopped comparison is read again', (tester) async {
    await open(tester, _Service(), 'Comparisons');
    expect(comparisons.reads, 1);
    await tester.ensureVisible(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Stop'));
    await tester.pumpAndSettle();
    expect(comparisons.stopped, hasLength(1));
    expect(comparisons.reads, 2);
    expect(find.text('Never shown: under 20 people in a group'), findsOneWidget);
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
    const views = {
      'Usage & discovery': UsageReportView,
      'First steps': FirstStepsReportView,
      'Learning & content': LearningReportView,
      'Comparisons': LessonComparisonsView,
      'Gaps': GapReportView,
      'Operations & data quality': OperationsReportView,
    };
    for (final tab in [null, ...views.keys]) {
      await tester.pumpWidget(const SizedBox());
      await open(tester, _Service());
      if (tab != null) {
        // At this size a label can be wider than the screen, so a tap on its
        // middle would miss.
        final labels = tester.widgetList<Tab>(find.byType(Tab)).toList();
        DefaultTabController.of(
          tester.element(find.byType(TabBarView)),
        ).index = labels.indexWhere((t) => t.text == tab);
        await tester.pumpAndSettle();
        expect(find.byType(views[tab]!), findsOneWidget);
      }
      expect(tester.takeException(), isNull, reason: '$tab');
    }
  });
}
