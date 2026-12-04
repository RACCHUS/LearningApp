import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/providers/product_telemetry_provider.dart';
import 'package:learning_pwa/providers/prompt_quality_provider.dart';
import 'package:learning_pwa/services/analytics/product_telemetry.dart';
import 'package:learning_pwa/services/analytics/prompt_quality_reporter.dart';
import 'package:learning_pwa/screens/settings/product_analytics_privacy_screen.dart';
import 'package:learning_pwa/services/analytics/product_analytics_privacy_service.dart';

class _PrivacyStub extends ProductAnalyticsPrivacyService {
  ProductAnalyticsPrivacyStatus value;
  bool fail = false;
  int withdrawalCalls = 0;

  _PrivacyStub(this.value) : super(currentUserId: () => 'synthetic-user');

  @override
  Future<ProductAnalyticsPrivacyStatus> status() async {
    if (fail) throw StateError('backend unavailable');
    return value;
  }

  @override
  Future<ProductAnalyticsPrivacyStatus> chooseConsent(bool consent) async {
    if (consent) throw StateError('not available');
    withdrawalCalls++;
    value = ProductAnalyticsPrivacyStatus(
      eligible: value.eligible,
      consented: false,
      isAnonymous: value.isAnonymous,
      collectionActive: false,
      policyReady: false,
    );
    return value;
  }

  @override
  Future<String> exportJson({int maximumRecords = 10000}) async {
    return '{"events":[]}';
  }
}

class _Telemetry implements ProductTelemetry {
  int forgotten = 0;

  @override
  void invalidate() => forgotten++;

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Telemetry telemetry;
  setUp(() => telemetry = _Telemetry());

  const ineligible = ProductAnalyticsPrivacyStatus(
    eligible: false,consented: false,isAnonymous: true,
    collectionActive: false,policyReady: false);
  const optedIn = ProductAnalyticsPrivacyStatus(
    eligible: true,consented: true,isAnonymous: false,
    collectionActive: false,policyReady: false);

  Future<void> show(WidgetTester tester, _PrivacyStub service,
      {Future<int> Function()? clear}) async {
    // Tall enough that the controls below the notice are built and tappable
    // (a result message then shows in the list and in the snack bar).
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        productTelemetryProvider.overrideWithValue(telemetry),
        promptQualityStatusProvider
            .overrideWith((ref) async => PromptQualityStatus.off),
      ],
      child: MaterialApp(
        home: ProductAnalyticsPrivacyScreen(
          service: service,
          currentUserId: () => 'synthetic-user',
          clearLocalEvents: clear ?? () async => 0,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('guest sees disabled collection and cannot opt in',
      (tester) async {
    await show(tester, _PrivacyStub(ineligible));
    expect(find.textContaining('Off — not collecting'), findsOneWidget);
    final enable = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Opt in to optional analytics'));
    expect(enable.onPressed, isNull);
    expect(find.textContaining('Enrollment not yet available'),
        findsOneWidget);
  });

  testWidgets('the screen and the opt-in dialog both show the whole notice',
      (tester) async {
    // The approved version includes both of these; consent must never be asked
    // without them.
    const ready = ProductAnalyticsPrivacyStatus(
        eligible: true,consented: false,isAnonymous: false,
        collectionActive: true,policyReady: true,
        policyVersion: productAnalyticsNoticeVersion);
    await show(tester, _PrivacyStub(ready));
    expect(find.textContaining(outsideStudyCountsNotice), findsOneWidget);
    expect(find.text(searchesLinksAndFailuresNotice), findsOneWidget);
    // The owner's approved words, 2026-12-05.
    expect(searchesLinksAndFailuresNotice,
        'We also record whether a search found anything, which official links '
        'we show you and which you open, which simulations you start and '
        'whether you finish, leave or hit a fault, the type of goal you choose '
        'and when something fails. In groups of five or more people, we count how many '
        'come back to study after opening a link. We never record the words '
        'you search for.');
    // The owner's approved words, 2026-12-03. The server keeps first answers
    // (private.item_response_log), so nothing may say we never record answers.
    expect(find.text(firstAnswersNotice), findsOneWidget);
    expect(firstAnswersNotice,
        'When we score a question, we also keep your first answer to it: '
        'whether it was right and, for multiple choice, which option you '
        'picked. We use this to find faulty questions and, in groups of five '
        'or more people, to see whether scores go up after studying. We keep '
        'it until you opt out or delete your account. In groups of five or '
        'more people, we also count how many study or answer a question in '
        'the week after choosing their first goal.');
    expect(find.text(lessonComparisonsNotice), findsOneWidget);
    expect(lessonComparisonsNotice,
        'We may show you one of two reviewed versions of a lesson, picked at '
        'random, and compare how each group does. We only show results for '
        'groups of 20 or more people.');
    expect(find.textContaining('your answers'), findsNothing);
    expect(outsideStudyCountsNotice,
        contains('never record the names or links'));
    final optIn = find.widgetWithText(
        FilledButton, 'Opt in to optional analytics');
    await tester.scrollUntilVisible(optIn, 200);
    await tester.tap(optIn);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
        find.descendant(of: find.byType(AlertDialog),
            matching: find.textContaining(outsideStudyCountsNotice)),
        findsOneWidget);
    expect(
        find.descendant(of: find.byType(AlertDialog),
            matching: find.textContaining(searchesLinksAndFailuresNotice)),
        findsOneWidget);
    expect(
        find.descendant(of: find.byType(AlertDialog),
            matching: find.textContaining(firstAnswersNotice)),
        findsOneWidget);
    expect(
        find.descendant(of: find.byType(AlertDialog),
            matching: find.textContaining(lessonComparisonsNotice)),
        findsOneWidget);
    expect(find.textContaining('your answers'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('an older notice than the approved one cannot be agreed to',
      (tester) async {
    const changed = ProductAnalyticsPrivacyStatus(
        eligible: true,consented: false,isAnonymous: false,
        collectionActive: true,policyReady: true,
        policyVersion: 'a-later-notice');
    await show(tester, _PrivacyStub(changed));
    final enable = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Opt in to optional analytics'));
    expect(enable.onPressed, isNull);
  });

  testWidgets('explicit withdrawal erases local queue before server action',
      (tester) async {
    var cleared = false;
    final stub = _PrivacyStub(optedIn);
    await show(tester, stub,clear: () async {
      cleared = true;
      return 2;
    });
    await tester.scrollUntilVisible(
      find.text('Withdraw consent and erase server events'), 200);
    await tester.tap(
      find.text('Withdraw consent and erase server events'));
    await tester.pumpAndSettle();
    expect(cleared, isTrue);
    expect(stub.withdrawalCalls, 1);
    expect(find.textContaining('Consent withdrawn'), findsWidgets);
    expect(stub.value.consented, isFalse);
    // The app must not go on using the answer it cached before.
    expect(telemetry.forgotten, greaterThan(0));
  });

  testWidgets('unavailable backend never becomes guessed opt-out',
      (tester) async {
    final stub = _PrivacyStub(optedIn)..fail = true;
    await show(tester, stub);
    expect(find.textContaining('privacy controls are unavailable'),
        findsOneWidget);
    expect(find.text('Opt in to optional analytics'), findsNothing);
    expect(find.text('Withdraw consent and erase server events'), findsNothing);
  });

  testWidgets('device erasure works without server enrollment',
      (tester) async {
    var count = 0;
    await show(tester, _PrivacyStub(ineligible),clear: () async {
      count++;
      return 1;
    });
    await tester.scrollUntilVisible(
      find.text('Erase queued events on this device'), 200);
    await tester.tap(find.text('Erase queued events on this device'));
    await tester.pumpAndSettle();
    expect(count, 1);
    expect(find.textContaining('Cleared 1 queued'), findsWidgets);
  });
}
