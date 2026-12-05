import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/analytics/product_analytics_privacy_service.dart';
import 'package:learning_pwa/services/analytics/product_analytics_service.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';
import 'package:learning_pwa/services/analytics/product_event_outbox.dart';
import 'package:learning_pwa/services/analytics/product_telemetry.dart';
import 'package:learning_pwa/widgets/analytics/analytics_opt_in_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Sink implements ProductEventSink {
  final sent = <ProductEvent>[];

  @override
  Future<void> send(List<ProductEvent> events) async => sent.addAll(events);
}

final _now = DateTime.utc(2026, 11, 19, 12);

ProductAnalyticsPrivacyStatus status({
  bool eligible = true,
  bool consented = true,
  bool released = true,
}) => ProductAnalyticsPrivacyStatus(
  eligible: eligible,
  consented: consented,
  isAnonymous: false,
  policyReady: released,
  policyVersion: productAnalyticsNoticeVersion,
  collectionActive: released,
  changedAt: _now,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late _Sink sink;
  late int fetches;

  ProductTelemetry make({
    bool enabled = true,
    String? user = 'u-1',
    bool guest = false,
    ProductAnalyticsPrivacyStatus? privacy,
    bool privacyFails = false,
  }) {
    sink = _Sink();
    fetches = 0;
    return ProductTelemetry(
      enabled: () => enabled,
      currentUserId: () => user,
      isGuest: () => guest,
      fetchPrivacy: () async {
        fetches++;
        if (privacyFails) throw StateError('offline');
        return privacy ?? status();
      },
      outbox: (p) => ProductEventOutbox(
        sender: sink,
        getPrivacy: p,
        currentUserId: () => user,
        now: () => _now,
      ),
      now: () => _now,
      flushDelay: Duration.zero,
    );
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  test(
    'records and sends an allowlisted event when everything allows it',
    () async {
      final t = make();
      await t.track(ProductEventKind.surfaceViewed, {'surface': 'library'});
      await settle();
      expect(sink.sent.single.kind, ProductEventKind.surfaceViewed);
      expect(sink.sent.single.dimensions, {'surface': 'library'});
    },
  );

  for (final (name, t) in [
    ('switch off', () => make(enabled: false)),
    ('signed out', () => make(user: null)),
    ('guest', () => make(guest: true)),
    ('not eligible', () => make(privacy: status(eligible: false))),
    ('not opted in', () => make(privacy: status(consented: false))),
    ('not released', () => make(privacy: status(released: false))),
    ('privacy check fails', () => make(privacyFails: true)),
  ]) {
    test('records nothing when $name', () async {
      final tel = t();
      await tel.track(ProductEventKind.surfaceViewed, {'surface': 'learn'});
      await settle();
      expect(sink.sent, isEmpty);
    });
  }

  group('simulations', () {
    test('a start and one ending', () async {
      final t = make();
      final ended = t.simulationStarted('networking-basics');
      ended('completed');
      ended('left');
      await settle();
      expect(sink.sent.map((e) => e.kind.wireName), [
        'simulation_started',
        'simulation_ended',
      ]);
      expect(sink.sent.last.dimensions, {
        'simulation_id': 'networking-basics',
        'outcome': 'completed',
      });
    });

    test('a guest run never reaches the account they then sign in to', () async {
      var user = 'guest-1';
      var guest = true;
      sink = _Sink();
      final t = ProductTelemetry(
        enabled: () => true,
        currentUserId: () => user,
        isGuest: () => guest,
        fetchPrivacy: () async => status(),
        outbox: (p) => ProductEventOutbox(
          sender: sink,
          getPrivacy: p,
          currentUserId: () => user,
          now: () => _now,
        ),
        now: () => _now,
        flushDelay: Duration.zero,
      );
      // Linking a guest keeps the same id, so both cases must hold.
      final linked = t.simulationStarted('networking-basics');
      final switched = t.simulationStarted('atm-withdrawal');
      await settle();
      guest = false;
      linked('completed');
      await settle();
      user = 'u-2';
      switched('left');
      await settle();
      expect(sink.sent, isEmpty);
    });

    test('a run belongs to the account that started it', () async {
      var user = 'u-1';
      sink = _Sink();
      final t = ProductTelemetry(
        enabled: () => true,
        currentUserId: () => user,
        isGuest: () => false,
        fetchPrivacy: () async => status(),
        outbox: (p) => ProductEventOutbox(
          sender: sink,
          getPrivacy: p,
          currentUserId: () => user,
          now: () => _now,
        ),
        now: () => _now,
        flushDelay: Duration.zero,
      );
      final ended = t.simulationStarted('networking-basics');
      await settle();
      user = 'u-2';
      ended('completed');
      await settle();
      expect(sink.sent.map((e) => e.kind), [ProductEventKind.simulationStarted]);
    });

    test('an unknown simulation is not recorded', () async {
      final t = make();
      t.simulationStarted('typed by someone')('left');
      await settle();
      expect(sink.sent, isEmpty);
    });
  });

  test('the server privacy check is cached, not repeated per event', () async {
    final t = make();
    for (var i = 0; i < 5; i++) {
      await t.track(ProductEventKind.surfaceViewed, {'surface': 'learn'});
    }
    expect(fetches, 1);
    t.invalidate();
    await t.track(ProductEventKind.surfaceViewed, {'surface': 'learn'});
    expect(fetches, 2);
  });

  test('the opt-in card shares that answer', () async {
    final t = make();
    await t.privacyStatus();
    await t.privacyStatus();
    await t.track(ProductEventKind.surfaceViewed, {'surface': 'progress'});
    expect(fetches, 1);
    t.invalidate();
    await t.privacyStatus();
    expect(fetches, 2);
  });

  test('the first events wait for the switches to load', () async {
    final switches = Completer<bool>();
    var clock = _now;
    sink = _Sink();
    final t = ProductTelemetry(
      enabled: () => switches.future,
      currentUserId: () => 'u-1',
      isGuest: () => false,
      fetchPrivacy: () async => status(),
      outbox: (p) => ProductEventOutbox(
        sender: sink,
        getPrivacy: p,
        currentUserId: () => 'u-1',
        now: () => clock,
      ),
      now: () => clock,
      flushDelay: Duration.zero,
    );
    final start = t.sessionStarted('learn');
    final view = t.track(ProductEventKind.surfaceViewed, {'surface': 'learn'});
    clock = _now.add(const Duration(seconds: 3));
    switches.complete(true);
    await Future.wait([start, view]);
    await settle();
    expect(sink.sent.map((e) => e.kind).toSet(),
        {ProductEventKind.appSessionStarted, ProductEventKind.surfaceViewed});
    expect(sink.sent.map((e) => e.occurredAt).toSet(), {_now},
        reason: 'the time it happened, not the time it could be stored');
  });

  test('a session starts when the person opts in after opening the app',
      () async {
    var consented = false;
    sink = _Sink();
    final t = ProductTelemetry(
      enabled: () => true,
      currentUserId: () => 'u-1',
      isGuest: () => false,
      fetchPrivacy: () async => status(consented: consented),
      outbox: (p) => ProductEventOutbox(
        sender: sink,
        getPrivacy: p,
        currentUserId: () => 'u-1',
        now: () => _now,
      ),
      now: () => _now,
      flushDelay: Duration.zero,
    );
    await t.sessionStarted('learn');
    consented = true;
    t.invalidate();
    await t.sessionStarted('library');
    await t.sessionStarted('progress');
    await settle();
    expect(sink.sent.single.dimensions, {'surface': 'library'});
  });

  test('nothing done as one account is recorded for the next', () async {
    final switches = Completer<bool>();
    var user = 'u-1';
    sink = _Sink();
    final t = ProductTelemetry(
      enabled: () => switches.future,
      currentUserId: () => user,
      isGuest: () => false,
      fetchPrivacy: () async => status(),
      outbox: (p) => ProductEventOutbox(
        sender: sink,
        getPrivacy: p,
        currentUserId: () => user,
        now: () => _now,
      ),
      now: () => _now,
      flushDelay: Duration.zero,
    );
    final pending = t.track(ProductEventKind.surfaceViewed, {'surface': 'learn'});
    user = 'u-2';
    switches.complete(true);
    await pending;
    await settle();
    expect(sink.sent, isEmpty);
  });

  test('an answer asked for before a withdrawal is not used after it', () async {
    final first = Completer<ProductAnalyticsPrivacyStatus>();
    final answers = [first.future, Future.value(status(consented: false))];
    sink = _Sink();
    final t = ProductTelemetry(
      enabled: () => true,
      currentUserId: () => 'u-1',
      isGuest: () => false,
      fetchPrivacy: () => answers.removeAt(0),
      outbox: (p) => ProductEventOutbox(
        sender: sink,
        getPrivacy: p,
        currentUserId: () => 'u-1',
        now: () => _now,
      ),
      now: () => _now,
      flushDelay: Duration.zero,
    );
    final pending = t.track(ProductEventKind.surfaceViewed, {'surface': 'learn'});
    await settle();
    t.invalidate(); // the learner withdrew while the question was on its way
    first.complete(status());
    await pending;
    await t.track(ProductEventKind.surfaceViewed, {'surface': 'library'});
    await settle();
    expect(answers, isEmpty);
    expect(sink.sent, isEmpty);
  });

  test(
    'the session start is recorded once; bad dimensions never throw',
    () async {
      final t = make();
      await t.sessionStarted('learn');
      await t.sessionStarted('learn');
      await t.track(ProductEventKind.lessonEngaged, {'answer': 'secret'});
      await settle();
      expect(
        sink.sent.where((e) => e.kind == ProductEventKind.appSessionStarted),
        hasLength(1),
      );
      expect(
        sink.sent.where((e) => e.kind == ProductEventKind.lessonEngaged),
        isEmpty,
        reason: 'non-allowlisted keys are refused by ProductEvent',
      );
    },
  );

  test('a shown link is recorded once per app run and choice', () async {
    final t = make();
    Future<void> show(String id, [String kind = 'issuer']) =>
        t.officialLinkShown(catalogId: id, kind: kind);
    await Future.wait([show('state:a'), show('state:a')]);
    await show('state:a');
    await show('state:a', 'preparation');
    await show('state:b');
    await settle();
    expect(sink.sent.map((e) => e.kind).toSet(),
        {ProductEventKind.externalResourceShown});
    expect(sink.sent.map((e) => e.dimensions.values.join(' ')),
        ['state:a issuer', 'state:a preparation', 'state:b issuer']);
    // Withdrawing deletes what was recorded, so a new opt-in starts again.
    t.invalidate();
    await show('state:a');
    await settle();
    expect(sink.sent, hasLength(4));
  });

  test('links shown together ask for the privacy status once', () async {
    final t = make();
    await Future.wait([
      for (final id in ['a', 'b', 'c'])
        t.officialLinkShown(catalogId: 'state:$id', kind: 'issuer'),
    ]);
    await settle();
    expect(sink.sent, hasLength(3));
    expect(fetches, 1);
  });

  test('a link shown before the person opted in can be recorded later',
      () async {
    var consented = false;
    sink = _Sink();
    Future<ProductAnalyticsPrivacyStatus> privacy() async =>
        status(consented: consented);
    final t = ProductTelemetry(
      enabled: () => true,
      currentUserId: () => 'u-1',
      isGuest: () => false,
      fetchPrivacy: privacy,
      outbox: (p) => ProductEventOutbox(
        sender: sink,
        getPrivacy: p,
        currentUserId: () => 'u-1',
        now: () => _now,
      ),
      now: () => _now,
      privacyTtl: Duration.zero,
      flushDelay: Duration.zero,
    );
    await t.officialLinkShown(catalogId: 'state:a', kind: 'issuer');
    consented = true;
    await t.officialLinkShown(catalogId: 'state:a', kind: 'issuer');
    await settle();
    expect(sink.sent, hasLength(1));
  });

  group('opt-in card', () {
    Future<void> pump(
      WidgetTester tester,
      ProductAnalyticsPrivacyStatus? s,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            analyticsOptInStatusProvider.overrideWith((ref) async => s),
          ],
          child: const MaterialApp(home: Scaffold(body: AnalyticsOptInCard())),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('invites someone who can opt in, with a plain disclosure', (
      tester,
    ) async {
      await pump(tester, status(consented: false));
      expect(find.byKey(const Key('analytics_opt_in_card')), findsOneWidget);
      expect(
        find.textContaining('your first answer to each question we score'),
        findsOneWidget,
      );
      expect(find.textContaining('your answers'), findsNothing);
    });

    testWidgets('hidden when not eligible, already opted in, or unknown', (
      tester,
    ) async {
      for (final s in [
        status(eligible: false, consented: false),
        status(),
        null,
      ]) {
        await pump(tester, s);
        expect(find.byKey(const Key('analytics_opt_in_card')), findsNothing);
      }
    });

    testWidgets('"No thanks" is remembered on this device', (tester) async {
      await pump(tester, status(consented: false));
      await tester.tap(find.byKey(const Key('analytics_opt_in_dismiss')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('analytics_opt_in_card')), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AnalyticsOptInCard.dismissedKey), isTrue);
    });
  });
}
