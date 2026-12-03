import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/account_deletion_provider.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/outside_assistant_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/settings/connect_assistant_screen.dart';
import 'package:learning_pwa/screens/settings/connected_assistants_screen.dart';
import 'package:learning_pwa/screens/settings_screen.dart';
import 'package:learning_pwa/services/account/outside_assistant_service.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

const _id = 'abcdefghijklmnopqrstuvwxyz012345';
const _link = '/connect-assistant?authorization_id=$_id';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records every call, so a test can say that nothing was asked.
class _Service implements OutsideAssistantService {
  final calls = <String>[];
  Object request = AssistantRequest(
    name: 'Study helper',
    returnTo: Uri.parse('https://assistant.example/cb'),
  );
  List<ConnectedAssistant> connected = [
    ConnectedAssistant(
      clientId: 'c1',
      name: 'Study helper',
      connectedAt: DateTime(2026, 12, 3),
    ),
  ];
  OutsideAssistantProblem? problem;
  Completer<void>? gate;

  Future<T> _answer<T>(String call, T value) async {
    calls.add(call);
    await gate?.future;
    if (problem case final p?) throw OutsideAssistantException(p);
    return value;
  }

  @override
  Future<Object> readRequest(String requestId) =>
      _answer('read $requestId', request);

  @override
  Future<Uri> decide(String requestId, {required bool approve}) => _answer(
    approve ? 'approve $requestId' : 'deny $requestId',
    Uri.parse('https://assistant.example/cb?done=1'),
  );

  @override
  Future<List<ConnectedAssistant>> listConnected() =>
      _answer('list', List.of(connected));

  @override
  Future<void> disconnect(String clientId) async {
    await _answer('disconnect $clientId', null);
    connected.removeWhere((a) => a.clientId == clientId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AuthState _signedIn({bool guest = false}) => AuthSuccess(
  User(
    id: 'u1',
    email: guest ? '' : 'learner@example.invalid',
    isAnonymous: guest,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-12-01T00:00:00Z',
  ),
);

void main() {
  late _Service service;
  late List<Uri> opened;
  late bool canLeave;

  setUp(() {
    service = _Service();
    opened = [];
    canLeave = true;
  });

  Future<void> show(
    WidgetTester tester, {
    AuthState? as,
    bool? enabled = true,
    String at = _link,
    Size size = const Size(1000, 4000),
    double textScale = 1,
    bool settle = true,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: at,
      routes: [
        GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
        GoRoute(
          path: '/settings/connected-assistants',
          builder: (_, __) => const ConnectedAssistantsScreen(),
        ),
        GoRoute(
          path: '/connect-assistant',
          builder: (_, state) => ConnectAssistantScreen(
            requestId: state.uri.queryParameters['authorization_id'],
          ),
        ),
        for (final path in ['/learn', '/login'])
          GoRoute(path: path, builder: (_, __) => Text('at $path')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => _Auth(as ?? _signedIn())),
          accountDeletionEnabledProvider.overrideWithValue(false),
          outsideAssistantsEnabledProvider.overrideWithValue(enabled),
          outsideAssistantServiceProvider.overrideWithValue(service),
          outsideAssistantReturnProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return canLeave;
          }),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    settle ? await tester.pumpAndSettle() : await tester.pump();
  }

  Finder key(String value) => find.byKey(ValueKey(value));
  final approve = key('connect-assistant-approve');
  final deny = key('connect-assistant-deny');

  group('the switches', () {
    Future<bool?> read(Set<String> on) async {
      final container = ProviderContainer(
        overrides: [
          siteFeatureSnapshotProvider.overrideWith(
            (ref) async => {
              for (final key in on)
                key: const SiteFeatureSetting(
                  enabled: true,
                  maturity: 'experimental',
                  revision: 1,
                ),
            },
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(container.read(outsideAssistantsEnabledProvider), isNull);
      await container.read(siteFeatureSnapshotProvider.future);
      return container.read(outsideAssistantsEnabledProvider);
    }

    const all = {'ai.external_mcp', 'mcp.remote', 'mcp.personal_read'};

    test('off unless all three are on', () async {
      expect(await read({}), isFalse);
      for (final key in all) {
        expect(await read(all.difference({key})), isFalse, reason: key);
      }
      // The runtime snapshot is only read in builds made for it.
      expect(await read(all), SiteFeatureRuntime.snapshotEnabled);
    });
  });

  group('asks the sign-in server nothing', () {
    testWidgets('while switched off', (tester) async {
      await show(tester, enabled: false);
      expect(key('connect-assistant-off'), findsOneWidget);
      expect(service.calls, isEmpty);
    });

    testWidgets('while the switches are loading', (tester) async {
      await show(tester, enabled: null, settle: false);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(service.calls, isEmpty);
    });

    testWidgets('for someone signed out', (tester) async {
      await show(tester, as: GuestMode());
      expect(key('connect-assistant-signed-out'), findsOneWidget);
      expect(service.calls, isEmpty);
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('at /login'), findsOneWidget);
    });

    testWidgets('for a guest account', (tester) async {
      await show(tester, as: _signedIn(guest: true));
      expect(key('connect-assistant-guest'), findsOneWidget);
      expect(service.calls, isEmpty);
    });

    testWidgets('for a link without a usable id', (tester) async {
      await show(tester, at: '/connect-assistant?authorization_id=..%2Fuser');
      expect(key('connect-assistant-bad-link'), findsOneWidget);
      expect(service.calls, isEmpty);
    });
  });

  group('deciding', () {
    testWidgets('says who asks, where it leads and what it reads', (
      tester,
    ) async {
      await show(tester);
      expect(service.calls, ['read $_id']);
      expect(find.textContaining('calls itself “Study helper”'), findsOneWidget);
      expect(find.textContaining('has not checked who runs it'), findsOneWidget);
      expect(find.textContaining('assistant.example'), findsOneWidget);
      expect(find.textContaining('learner@example.invalid'), findsOneWidget);
      for (final line in [...assistantCanRead, ...assistantCannot]) {
        expect(find.text(line), findsOneWidget);
      }
      // An image from the assistant's own server would tell it who is looking.
      expect(find.byType(Image), findsNothing);
      // Refusing is the same kind of button as approving.
      expect(
        tester.widget(deny).runtimeType,
        tester.widget(approve).runtimeType,
      );
      expect(opened, isEmpty);
    });

    testWidgets('connecting approves once and goes back', (tester) async {
      await show(tester);
      service.gate = Completer();
      await tester.tap(approve);
      await tester.pump();
      await tester.tap(approve, warnIfMissed: false);
      await tester.tap(deny, warnIfMissed: false);
      service.gate!.complete();
      await tester.pumpAndSettle();
      expect(service.calls, ['read $_id', 'approve $_id']);
      expect('${opened.single}', 'https://assistant.example/cb?done=1');
      expect(find.textContaining('Connected.'), findsOneWidget);
    });

    testWidgets('refusing is sent and goes back', (tester) async {
      await show(tester);
      await tester.tap(deny);
      await tester.pumpAndSettle();
      expect(service.calls, ['read $_id', 'deny $_id']);
      expect(opened, hasLength(1));
      expect(find.textContaining('Not connected.'), findsOneWidget);
    });

    testWidgets('an assistant connected before goes straight back', (
      tester,
    ) async {
      service.request = Uri.parse('https://assistant.example/cb?code=1');
      await show(tester);
      expect(service.calls, ['read $_id']);
      expect('${opened.single}', 'https://assistant.example/cb?code=1');
      expect(approve, findsNothing);
    });

    testWidgets('a page that cannot leave says so and offers a button', (
      tester,
    ) async {
      canLeave = false;
      await show(tester);
      await tester.tap(approve);
      await tester.pumpAndSettle();
      expect(find.textContaining('could not take you back'), findsOneWidget);
      canLeave = true;
      await tester.tap(key('connect-assistant-return'));
      await tester.pumpAndSettle();
      expect(opened, hasLength(2));
      expect(service.calls.where((c) => c.startsWith('approve')), hasLength(1));
    });

    testWidgets('a lost answer is not called a refusal', (tester) async {
      await show(tester);
      service.problem = OutsideAssistantProblem.unconfirmed;
      await tester.tap(approve);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('we do not know whether it was connected'),
        findsOneWidget,
      );
      expect(opened, isEmpty);
    });

    testWidgets('a request that is gone offers no decision', (tester) async {
      service.problem = OutsideAssistantProblem.gone;
      await show(tester);
      expect(key('connect-assistant-problem'), findsOneWidget);
      expect(approve, findsNothing);
      expect(deny, findsNothing);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      await show(tester, size: const Size(320, 640), textScale: 2);
      await tester.scrollUntilVisible(approve, 300);
      expect(tester.takeException(), isNull);
    });
  });

  group('connected assistants', () {
    const page = '/settings/connected-assistants';

    testWidgets('disconnects after a confirmation', (tester) async {
      await show(tester, at: page);
      expect(find.text('Study helper'), findsOneWidget);
      await tester.tap(key('disconnect-c1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(service.calls, ['list']);

      await tester.tap(key('disconnect-c1'));
      await tester.pumpAndSettle();
      await tester.tap(key('connected-assistants-confirm'));
      await tester.pumpAndSettle();
      expect(service.calls, ['list', 'disconnect c1', 'list']);
      expect(find.text('“Study helper” is disconnected.'), findsOneWidget);
      expect(key('connected-assistants-none'), findsOneWidget);
    });

    testWidgets('still works while the feature is off', (tester) async {
      await show(tester, at: page, enabled: false);
      expect(key('disconnect-c1'), findsOneWidget);
    });

    testWidgets('a failed disconnect is not reported as done', (tester) async {
      await show(tester, at: page);
      await tester.tap(key('disconnect-c1'));
      await tester.pumpAndSettle();
      service.problem = OutsideAssistantProblem.unconfirmed;
      await tester.tap(key('connected-assistants-confirm'));
      await tester.pumpAndSettle();
      expect(find.textContaining('could not confirm'), findsOneWidget);
      expect(find.textContaining('do not know what is'), findsOneWidget);
      expect(key('connected-assistants-none'), findsNothing);
    });

    testWidgets('a guest or signed-out person asks nothing', (tester) async {
      for (final state in [GuestMode(), _signedIn(guest: true)]) {
        await show(tester, at: page, as: state);
        expect(key('connected-assistants-no-account'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
      expect(service.calls, isEmpty);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      await show(tester, at: page, size: const Size(320, 640), textScale: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('Settings entry', () {
    final entry = find.byKey(const Key('settings-connected-assistants'));

    testWidgets('is there only for an account while on', (tester) async {
      for (final (state, enabled, shown) in [
        (_signedIn(), true, true),
        (_signedIn(), false, false),
        (_signedIn(), null, false),
        (_signedIn(guest: true), true, false),
        (GuestMode(), true, false),
      ]) {
        await show(tester, as: state, enabled: enabled, at: '/settings');
        expect(entry, shown ? findsOneWidget : findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
      expect(service.calls, isEmpty);
    });
  });
}
