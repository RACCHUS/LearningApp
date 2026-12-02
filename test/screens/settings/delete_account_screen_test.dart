import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/account_deletion_provider.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/screens/settings/delete_account_screen.dart';
import 'package:learning_pwa/screens/settings_screen.dart';
import 'package:learning_pwa/services/account/account_deletion_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  Future<void> signOut() async => state = GuestMode();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Service implements AccountDeletionService {
  final confirmations = <String>[];
  final clearedFor = <String>[];
  AccountDeletionProblem? problem;
  bool deviceCleared = true;
  Completer<void>? gate;
  void Function()? onDeleted;

  @override
  Future<bool> deleteMyAccount({required String confirmation}) async {
    confirmations.add(confirmation);
    await gate?.future;
    if (problem case final p?) throw AccountDeletionException(p);
    onDeleted?.call();
    return deviceCleared;
  }

  @override
  Future<bool> clearDevice(String userId) async {
    clearedFor.add(userId);
    return true;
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
  late _Auth auth;
  late int restarts;

  Future<void> show(
    WidgetTester tester, {
    required AuthState as,
    bool enabled = true,
    bool canRestart = true,
    Size size = const Size(1000, 4000),
    String at = '/settings/delete-account',
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    service = _Service();
    auth = _Auth(as);
    restarts = 0;
    final router = GoRouter(
      initialLocation: at,
      routes: [
        GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen()),
        GoRoute(
          path: '/settings/delete-account',
          builder: (_, __) => const DeleteAccountScreen(),
        ),
        for (final path in ['/learn', '/login'])
          GoRoute(path: path, builder: (_, __) => Text('at $path')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => auth),
          accountDeletionEnabledProvider.overrideWithValue(enabled),
          accountDeletionServiceProvider.overrideWithValue(service),
          appRestartProvider.overrideWithValue(() {
            restarts++;
            return canRestart;
          }),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  final submit = find.byKey(const ValueKey('delete-account-submit'));
  final field = find.byKey(const ValueKey('delete-account-confirmation'));
  final problemText = find.byKey(const ValueKey('delete-account-problem'));
  final tile = find.byKey(const Key('settings-delete-account'));
  bool canSubmit(WidgetTester tester) =>
      tester.widget<FilledButton>(submit).onPressed != null;

  Future<void> confirm(WidgetTester tester) async {
    await tester.enterText(field, 'DELETE');
    await tester.pump();
    await tester.tap(submit);
    await tester.pumpAndSettle();
  }

  group('Settings entry', () {
    testWidgets('is hidden while the feature is off', (tester) async {
      await show(tester, as: _signedIn(), enabled: false, at: '/settings');
      expect(tile, findsNothing);
    });

    testWidgets('is hidden without an account', (tester) async {
      await show(tester, as: GuestMode(), at: '/settings');
      expect(tile, findsNothing);
    });

    testWidgets('opens the screen, for guests too', (tester) async {
      await show(tester, as: _signedIn(guest: true), at: '/settings');
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(submit, findsOneWidget);
    });
  });

  testWidgets('switched off: no form, even by its address', (tester) async {
    await show(tester, as: _signedIn(), enabled: false);
    expect(
      find.byKey(const ValueKey('delete-account-planned')),
      findsOneWidget,
    );
    expect(submit, findsNothing);
  });

  testWidgets('signed out: no form', (tester) async {
    await show(tester, as: GuestMode());
    expect(
      find.byKey(const ValueKey('delete-account-signed-out')),
      findsOneWidget,
    );
    expect(submit, findsNothing);
  });

  testWidgets('names the account and lists what goes and what stays', (
    tester,
  ) async {
    await show(tester, as: _signedIn());
    expect(find.textContaining('learner@example.invalid'), findsOneWidget);
    for (final line in [...deletedWithAccount, ...keptWithoutAccount]) {
      expect(find.text(line), findsOneWidget);
    }
  });

  testWidgets('a guest account is called that', (tester) async {
    await show(tester, as: _signedIn(guest: true));
    expect(find.textContaining('your guest account'), findsOneWidget);
  });

  testWidgets('works on a small phone', (tester) async {
    await show(tester, as: _signedIn(), size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('only the exact word unlocks the button', (tester) async {
    await show(tester, as: _signedIn());
    expect(canSubmit(tester), isFalse);
    for (final text in ['delete', 'DELET', 'learner@example.invalid']) {
      await tester.enterText(field, text);
      await tester.pump();
      expect(canSubmit(tester), isFalse, reason: text);
    }
    await tester.enterText(field, 'DELETE ');
    await tester.pump();
    expect(canSubmit(tester), isTrue);
    expect(service.confirmations, isEmpty);
  });

  testWidgets('deletes once, confirms it, then clears again and restarts', (
    tester,
  ) async {
    await show(tester, as: _signedIn());
    service
      ..gate = Completer<void>()
      ..onDeleted = auth.signOut;
    await tester.enterText(field, 'DELETE');
    await tester.pump();
    await tester.tap(submit);
    await tester.pump();
    expect(canSubmit(tester), isFalse, reason: 'no second request');
    service.gate!.complete();
    await tester.pumpAndSettle();

    expect(service.confirmations, ['DELETE']);
    // Signing out must not replace the confirmation with "not signed in".
    expect(find.text('Your account was deleted.'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);

    await tester.tap(find.byKey(const ValueKey('delete-account-finish')));
    await tester.pumpAndSettle();
    expect(service.clearedFor, ['u1']);
    expect(restarts, 1);
  });

  testWidgets('goes to Learn where the app cannot restart', (tester) async {
    await show(tester, as: _signedIn(guest: true), canRestart: false);
    await confirm(tester);
    await tester.tap(find.byKey(const ValueKey('delete-account-finish')));
    await tester.pumpAndSettle();
    expect(find.text('at /learn'), findsOneWidget);
  });

  testWidgets('says when the device was not cleared', (tester) async {
    await show(tester, as: _signedIn());
    service.deviceCleared = false;
    await confirm(tester);
    expect(find.textContaining('could not be removed'), findsOneWidget);
  });

  testWidgets('an old sign-in offers to sign in again', (tester) async {
    await show(tester, as: _signedIn());
    service.problem = AccountDeletionProblem.recentSignInRequired;
    await confirm(tester);
    expect(find.textContaining('within 15 minutes'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('delete-account-sign-in-again')),
    );
    await tester.pumpAndSettle();
    expect(find.text('at /login'), findsOneWidget);
  });

  testWidgets('a guest is never told to sign out', (tester) async {
    await show(tester, as: _signedIn(guest: true));
    service.problem = AccountDeletionProblem.sessionEnded;
    await confirm(tester);
    expect(problemText, findsOneWidget);
    expect(
      find.byKey(const ValueKey('delete-account-sign-in-again')),
      findsNothing,
    );
  });

  testWidgets('every other refusal says whether anything was deleted', (
    tester,
  ) async {
    await show(tester, as: _signedIn());
    for (final problem in AccountDeletionProblem.values) {
      service.problem = problem;
      await confirm(tester);
      final text = tester.widget<Text>(problemText).data!;
      expect(
        text,
        startsWith(
          problem == AccountDeletionProblem.unconfirmed
              ? 'No answer arrived'
              : 'Nothing was deleted.',
        ),
      );
    }
  });
}
