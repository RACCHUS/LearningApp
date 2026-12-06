import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/analytics/analytics_eligibility.dart';
import 'package:learning_pwa/widgets/analytics/analytics_eligibility_view.dart';

class _Service extends AnalyticsEligibilityService {
  final calls = <String>[];
  EligibilityOutcome? answer;
  bool fail = false;

  @override
  Future<EligibilityOutcome> set({
    required String email,
    required bool eligible,
    bool confirmedAdult = false,
  }) async {
    if (fail) throw StateError('offline');
    calls.add('$email $eligible $confirmedAdult');
    return answer ??
        (eligible ? EligibilityOutcome.allowed : EligibilityOutcome.removed);
  }
}

void main() {
  late _Service service;
  late int changed;

  Future<void> show(WidgetTester tester) async {
    service = _Service();
    changed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AnalyticsEligibilityView(
              const AnalyticsEligibilitySummary(
                registered: 4,
                eligible: 1,
                optedIn: 0,
              ),
              service: service,
              onChanged: () => changed++,
            ),
          ),
        ),
      ),
    );
  }

  FilledButton allow(WidgetTester tester) => tester.widget<FilledButton>(
    find.widgetWithText(FilledButton, 'Allow to opt in'),
  );
  OutlinedButton takeBack(WidgetTester tester) => tester.widget<OutlinedButton>(
    find.widgetWithText(OutlinedButton, 'Take it back'),
  );

  test('the summary refuses an answer it does not recognize', () {
    expect(
      AnalyticsEligibilitySummary.fromJson({
        'registered': 4,
        'eligible': 1,
        'opted_in': 0,
      }).registered,
      4,
    );
    expect(
      () => AnalyticsEligibilitySummary.fromJson({'registered': 4}),
      throwsFormatException,
    );
  });

  testWidgets('shows the counts', (tester) async {
    await show(tester);
    expect(find.text('Registered accounts'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Can opt in'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('Opted in'), findsOneWidget);
  });

  testWidgets('allowing someone needs an email and the adult confirmation', (
    tester,
  ) async {
    await show(tester);
    expect(allow(tester).onPressed, isNull);
    expect(takeBack(tester).onPressed, isNull);

    await tester.enterText(
      find.byKey(const Key('eligibility_email')),
      ' mum@example.invalid ',
    );
    await tester.pump();
    expect(allow(tester).onPressed, isNull, reason: 'not yet confirmed');
    expect(takeBack(tester).onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('eligibility_adult')));
    await tester.pump();
    await tester.tap(find.text('Allow to opt in'));
    await tester.pumpAndSettle();

    expect(service.calls, ['mum@example.invalid true true']);
    expect(changed, 1);
    expect(find.textContaining('can now opt in'), findsOneWidget);
  });

  testWidgets('taking it back sends no confirmation and says what happens', (
    tester,
  ) async {
    await show(tester);
    await tester.enterText(
      find.byKey(const Key('eligibility_email')),
      'mum@example.invalid',
    );
    await tester.tap(find.byKey(const Key('eligibility_adult')));
    await tester.pump();
    await tester.tap(find.text('Take it back'));
    await tester.pumpAndSettle();

    expect(service.calls, ['mum@example.invalid false false']);
    expect(changed, 1);
    expect(find.textContaining('events deleted'), findsOneWidget);
  });

  testWidgets('an unknown email changes nothing and says so', (tester) async {
    await show(tester);
    service.answer = EligibilityOutcome.notFound;
    await tester.enterText(
      find.byKey(const Key('eligibility_email')),
      'nobody@example.invalid',
    );
    await tester.tap(find.byKey(const Key('eligibility_adult')));
    await tester.pump();
    await tester.tap(find.text('Allow to opt in'));
    await tester.pumpAndSettle();

    expect(changed, 0);
    expect(find.textContaining('No registered account'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('eligibility_email')),
        matching: find.text('nobody@example.invalid'),
      ),
      findsOneWidget,
      reason: 'the email stays, so it can be corrected',
    );
  });

  testWidgets('a failure changes nothing and says so', (tester) async {
    await show(tester);
    service.fail = true;
    await tester.enterText(
      find.byKey(const Key('eligibility_email')),
      'mum@example.invalid',
    );
    await tester.pump();
    await tester.tap(find.text('Take it back'));
    await tester.pumpAndSettle();

    expect(changed, 0);
    expect(
      find.text('That did not work. Nothing was changed.'),
      findsOneWidget,
    );
  });
}
