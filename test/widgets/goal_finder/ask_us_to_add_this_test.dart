import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:learning_pwa/providers/goal_finder/goal_request_provider.dart';
import 'package:learning_pwa/screens/learn/goal_requests_screen.dart';
import 'package:learning_pwa/services/goal_finder/goal_request_service.dart';
import 'package:learning_pwa/widgets/goal_finder/ask_us_to_add_this.dart';
import 'package:learning_pwa/widgets/goal_finder/goal_request_report_back.dart';

class _FakeService extends GoalRequestService {
  _FakeService({
    this.outcome = GoalRequestOutcome.sent,
    this.made = const [],
    this.requests = const [],
  });

  final GoalRequestOutcome outcome;
  final List<GoalMadeLink> made;
  final List<MyGoalRequest> requests;
  final sent = <GoalNeed>[];
  int calls = 0;

  @override
  Future<GoalRequestOutcome> ask(GoalNeed need) async {
    calls++;
    sent.add(need);
    return outcome;
  }

  @override
  Future<List<GoalMadeLink>> madeFor(GoalNeed need) async {
    calls++;
    return made;
  }

  @override
  Future<List<MyGoalRequest>> mine() async {
    calls++;
    return requests;
  }
}

class _FakeStore extends GoalRequestStore {
  _FakeStore({Set<String>? asked, Set<String>? told})
    : askedIds = asked ?? {},
      toldKeys = told ?? {},
      super('test');

  final Set<String> askedIds;
  final Set<String> toldKeys;

  @override
  Future<Set<String>> asked() async => {...askedIds};

  @override
  Future<void> rememberAsked(String needId) async => askedIds.add(needId);

  @override
  Future<Set<String>> told() async => {...toldKeys};

  @override
  Future<void> markTold(Iterable<String> keys) async => toldKeys.addAll(keys);
}

final _need = GoalNeed.job(
  '29-1141.00',
  'Registered Nurses',
  path: 'job page → Registered Nurses',
);

MyGoalRequest _request(String outcome) => MyGoalRequest.fromJson({
  'request_id': 'r1',
  'words': 'Registered Nurses',
  'path': 'job page → Registered Nurses',
  'asked_at': '2026-12-10T10:00:00Z',
  'outcome': outcome,
  'made': outcome == 'made'
      ? [
          {'kind': 'goal', 'ref': 'g9', 'title': 'Nursing basics'},
        ]
      : [],
});

Widget _host(
  Widget child, {
  required bool on,
  required _FakeService service,
  _FakeStore? store,
  bool signedIn = false,
}) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: ListView(children: [child])),
      ),
      GoRoute(
        path: goalRequestsRoute,
        builder: (_, _) => const Text('asked-for page'),
      ),
      GoRoute(
        path: '/target/:id',
        builder: (_, s) => Text('goal ${s.pathParameters['id']}'),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      goalFinderRequestsEnabledProvider.overrideWithValue(on),
      goalRequestHearsBackProvider.overrideWithValue(signedIn),
      goalRequestServiceProvider.overrideWithValue(service),
      goalRequestStoreProvider.overrideWithValue(store ?? _FakeStore()),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

void main() {
  group('switch off', () {
    testWidgets('pages outside the interview show nothing and call nothing', (
      tester,
    ) async {
      final service = _FakeService(
        made: const [
          GoalMadeLink(kind: 'goal', ref: 'g9', title: 'Nursing basics'),
        ],
      );
      await tester.pumpWidget(
        _host(
          GoalRequestSection(need: _need, askable: true),
          on: false,
          service: service,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('goal-request-section')), findsNothing);
      expect(find.text('Ask us to add this'), findsNothing);
      expect(service.calls, 0);
    });

    testWidgets('nothing about it renders anywhere and nothing is called', (
      tester,
    ) async {
      // Something was made, this browser asked, and the learner is signed
      // in: with the switch off none of it may show (learning.goal_finder is
      // already on, so a greyed-out control would reach every learner).
      final service = _FakeService(
        made: const [
          GoalMadeLink(kind: 'goal', ref: 'g9', title: 'Nursing basics'),
        ],
        requests: [_request('made')],
      );
      await tester.pumpWidget(
        _host(
          GoalRequestReportBack(
            child: Column(
              children: [
                PlanCardRequest(need: _need, noLessons: true, forChild: false),
                PlanCardRequest(need: _need, noLessons: true, forChild: true),
                GoalRequestSection(need: _need, askable: true),
                MadeForThis(need: _need),
                AskUsToAddThis(need: _need),
              ],
            ),
          ),
          on: false,
          signedIn: true,
          service: service,
          store: _FakeStore(asked: {'job:29-1141'}),
        ),
      );
      await tester.pumpAndSettle();
      for (final words in [
        'Ask us to add this',
        'Not available yet.',
        'Added since someone asked',
        'Nursing basics',
        'Things you asked for',
        'You asked us to add this.',
      ]) {
        expect(find.textContaining(words), findsNothing, reason: words);
      }
      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(service.calls, 0);
    });

    testWidgets('Things you asked for says it is not available', (
      tester,
    ) async {
      final service = _FakeService();
      await tester.pumpWidget(
        _host(
          const SizedBox(height: 600, child: GoalRequestsScreen()),
          on: false,
          signedIn: true,
          service: service,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('goal-requests-off')), findsOneWidget);
      expect(service.calls, 0);
    });
  });

  group('switch on', () {
    testWidgets('says what is kept, then sends only the words and path', (
      tester,
    ) async {
      final service = _FakeService();
      final store = _FakeStore();
      await tester.pumpWidget(
        _host(
          GoalRequestSection(need: _need, askable: true),
          on: true,
          service: service,
          store: store,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ask-us-button')));
      await tester.pumpAndSettle();
      expect(
        find.text('We keep only these words: "Registered Nurses"'),
        findsOneWidget,
      );
      expect(
        find.text('And where you asked from: job page → Registered Nurses'),
        findsOneWidget,
      );
      expect(find.text('Nothing else about you.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ask-us-send')));
      await tester.pumpAndSettle();
      expect(service.sent.single.id, 'job:29-1141');
      expect(find.text("Thanks. It's on our list."), findsOneWidget);
      expect(store.askedIds, {'job:29-1141'});
      expect(find.byKey(const Key('ask-us-asked')), findsOneWidget);
    });

    testWidgets('cancel sends nothing', (tester) async {
      final service = _FakeService();
      await tester.pumpWidget(
        _host(AskUsToAddThis(need: _need), on: true, service: service),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ask-us-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(service.sent, isEmpty);
    });

    testWidgets('too many today is said plainly', (tester) async {
      await tester.pumpWidget(
        _host(
          AskUsToAddThis(need: _need),
          on: true,
          service: _FakeService(outcome: GoalRequestOutcome.rateLimited),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ask-us-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ask-us-send')));
      await tester.pumpAndSettle();
      expect(
        find.text('Too many requests today. Try again tomorrow.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('ask-us-button')), findsOneWidget);
    });

    testWidgets('signed in, an asked need links to Things you asked for', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          AskUsToAddThis(need: _need),
          on: true,
          signedIn: true,
          service: _FakeService(),
          store: _FakeStore(asked: {'job:29-1141'}),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ask-us-see-asked')));
      await tester.pumpAndSettle();
      expect(find.text('asked-for page'), findsOneWidget);
    });

    testWidgets('what was made since someone asked opens from the page '
        'and replaces Ask us to add this', (tester) async {
      await tester.pumpWidget(
        _host(
          GoalRequestSection(need: _need, askable: true),
          on: true,
          service: _FakeService(
            made: const [
              GoalMadeLink(kind: 'goal', ref: 'g9', title: 'Nursing basics'),
              GoalMadeLink(kind: 'resource', ref: 'not-in-catalog', title: 'x'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Added since someone asked'), findsOneWidget);
      expect(find.byKey(const Key('made-for-not-in-catalog')), findsNothing);
      expect(find.byKey(const Key('ask-us-button')), findsNothing);
      await tester.tap(find.text('Nursing basics'));
      await tester.pumpAndSettle();
      expect(find.text('goal g9'), findsOneWidget);
    });

    testWidgets('Things you asked for shows each answer', (tester) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(height: 600, child: GoalRequestsScreen()),
          on: true,
          signedIn: true,
          service: _FakeService(requests: [_request('made')]),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text("Added. It's here now."), findsOneWidget);
      expect(find.text('Nursing basics'), findsOneWidget);
    });

    testWidgets('guests are asked to sign in and nothing is read', (
      tester,
    ) async {
      final service = _FakeService(requests: [_request('made')]);
      await tester.pumpWidget(
        _host(
          const SizedBox(height: 600, child: GoalRequestsScreen()),
          on: true,
          service: service,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('goal-requests-sign-in')), findsOneWidget);
      expect(service.calls, 0);
    });
  });

  group('report-back', () {
    Widget host(_FakeService service, _FakeStore store, {bool on = true}) =>
        ProviderScope(
          overrides: [
            goalFinderRequestsEnabledProvider.overrideWithValue(on),
            goalRequestHearsBackProvider.overrideWithValue(true),
            goalRequestServiceProvider.overrideWithValue(service),
            goalRequestStoreProvider.overrideWithValue(store),
          ],
          child: const MaterialApp(
            home: Scaffold(body: GoalRequestReportBack(child: Text('app'))),
          ),
        );

    testWidgets('tells once when something asked for is made', (tester) async {
      final store = _FakeStore(asked: {'job:29-1141'});
      final service = _FakeService(requests: [_request('made')]);
      await tester.pumpWidget(host(service, store));
      await tester.pumpAndSettle();
      expect(
        find.text('You asked us to add "Registered Nurses". It\'s here now.'),
        findsOneWidget,
      );
      expect(store.toldKeys, {'r1:made'});

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(host(service, store));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('goal-request-report-back')), findsNothing);
    });

    testWidgets('a request still waiting says nothing', (tester) async {
      await tester.pumpWidget(
        host(
          _FakeService(requests: [_request('open')]),
          _FakeStore(asked: {'job:29-1141'}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('goal-request-report-back')), findsNothing);
    });

    testWidgets('no request from this browser, or the switch off: no call', (
      tester,
    ) async {
      final service = _FakeService(requests: [_request('made')]);
      await tester.pumpWidget(host(service, _FakeStore()));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        host(service, _FakeStore(asked: {'job:29-1141'}), on: false),
      );
      await tester.pumpAndSettle();
      expect(service.calls, 0);
    });
  });
}
