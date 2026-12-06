import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/screens/governance/product_analytics_overview_screen.dart';
import 'package:learning_pwa/services/analytics/analytics_eligibility.dart';
import 'package:learning_pwa/services/analytics/product_analytics_overview_service.dart';

class _EligibilityStub extends AnalyticsEligibilityService {
  int reads = 0;

  @override
  Future<AnalyticsEligibilitySummary> summary() async {
    reads++;
    return const AnalyticsEligibilitySummary(
      registered: 4,
      eligible: 2,
      optedIn: 1,
    );
  }
}

class _OverviewStub extends ProductAnalyticsOverviewService {
  final bool allowed;
  final String status;
  int fetchCalls = 0;

  _OverviewStub({required this.allowed, required this.status});

  @override
  Future<bool> isAdmin() async => allowed;

  @override
  Future<ProductAnalyticsOverview> fetch({int days = 7}) async {
    fetchCalls++;
    return ProductAnalyticsOverview(
      status: status,
      days: days,
      asOf: DateTime.utc(2026, 11, 9, 20),
      coverage: 'opted_in_eligible_accounts_only',
      activeUsers: status == 'measured' ? 5 : null,
      eventCount: status == 'measured' ? 20 : null,
      sessionStarts: status == 'measured' ? 10 : null,
      resourceOpens: status == 'measured' ? 3 : null,
      externalClicks: status == 'measured' ? 1 : null,
    );
  }
}

class _DailyStub extends _OverviewStub {
  final bool fail;
  _DailyStub({this.fail = false}) : super(allowed: true, status: 'measured');

  @override
  Future<ProductAnalyticsDaily> fetchDaily({int days = 30}) async {
    if (fail) throw StateError('offline');
    return ProductAnalyticsDaily.fromJson({
      'as_of': '2026-12-01T12:00:00Z',
      'final_through': '2026-11-22',
      'days': [
        {
          'day': '2026-11-21',
          'status': 'measured',
          'final': true,
          'active_users': 7,
          'sessions': 9,
          'events': 30,
          'late_events': 0,
          'clock_ahead_events': 0,
          'learners_studying': 5,
          'lesson_days_completed': 4,
          'active_study_minutes': 55,
        },
        {
          'day': '2026-11-29',
          'status': 'small_cohort_suppressed',
          'final': false,
        },
        {
          'day': '2026-11-30',
          'status': 'measured',
          'final': false,
          'active_users': 6,
          'sessions': 6,
          'events': 12,
          'late_events': 1,
          'clock_ahead_events': 0,
        },
      ],
    });
  }
}

void main() {
  Future<void> render(WidgetTester tester, _OverviewStub service) async {
    await tester.pumpWidget(
      MaterialApp(home: ProductAnalyticsOverviewScreen(service: service)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('non-admin does not trigger aggregate query', (tester) async {
    final service = _OverviewStub(allowed: false, status: 'measured');
    await render(tester, service);
    expect(find.textContaining('Access Denied'), findsOneWidget);
    expect(service.fetchCalls, 0);
    expect(find.text('20'), findsNothing);
  });

  testWidgets('no recorded eligible events show Not measured', (tester) async {
    final service = _OverviewStub(allowed: true, status: 'not_measured');
    await render(tester, service);
    expect(find.textContaining('Not measured'), findsWidgets);
    expect(find.text('20'), findsNothing);
  });

  testWidgets('small cohort is suppressed even for admin', (tester) async {
    final service = _OverviewStub(
      allowed: true,
      status: 'small_cohort_suppressed',
    );
    await render(tester, service);
    expect(find.textContaining('Small cohort suppressed'), findsOneWidget);
    expect(find.text('20'), findsNothing);
  });

  testWidgets('verified eligible aggregates are labeled', (tester) async {
    final service = _OverviewStub(allowed: true, status: 'measured');
    await render(tester, service);
    expect(find.text('Opt-in active users'), findsOneWidget);
    expect(find.text('Events'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('daily series shows provisional, withheld and final days', (
    tester,
  ) async {
    await render(tester, _DailyStub());
    expect(find.text('Daily (UTC)'), findsOneWidget);
    expect(find.textContaining('Final through 2026-11-22'), findsOneWidget);
    expect(find.text('2026-11-30  (provisional)'), findsOneWidget);
    expect(
      find.textContaining('6 active · 6 sessions · 12 events · 1 late'),
      findsOneWidget,
    );
    expect(find.text('Fewer than 5 users; withheld'), findsOneWidget);
    expect(find.text('2026-11-21'), findsOneWidget);
    expect(
      find.textContaining('5 studying · 4 lesson-days done · 55 min'),
      findsOneWidget,
    );
  });

  testWidgets('a failed daily series never hides or fakes the totals', (
    tester,
  ) async {
    await render(tester, _DailyStub(fail: true));
    expect(find.text('20'), findsOneWidget);
    expect(find.textContaining('Daily series unavailable'), findsOneWidget);
  });

  testWidgets('the Who can opt in tab reads the counts from the server', (
    tester,
  ) async {
    final eligibility = _EligibilityStub();
    await tester.pumpWidget(
      MaterialApp(
        home: ProductAnalyticsOverviewScreen(
          service: _OverviewStub(allowed: true, status: 'measured'),
          eligibility: eligibility,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Who can opt in').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Who can opt in').first);
    await tester.pumpAndSettle();
    expect(eligibility.reads, 1);
    expect(find.text('Can opt in'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });
}
