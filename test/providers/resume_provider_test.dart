import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/people/child_profile_models.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/resume_provider.dart';
import 'package:learning_pwa/services/resume/resume_store.dart';
import 'package:learning_pwa/widgets/resume/resume_device_actions.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import '../test_helpers/resume_fakes.dart';

const _id = '11111111-1111-4111-8111-111111111111';

AuthState _user({bool anonymous = false}) => AuthSuccess(
  User(
    id: _id,
    email: anonymous ? '' : 'learner@example.invalid',
    isAnonymous: anonymous,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-12-01T00:00:00Z',
  ),
);

void main() {
  group('who sees the builder', () {
    ProviderContainer container({
      required bool on,
      required AuthState auth,
      Future<MyChildStatus> Function()? child,
    }) {
      final c = ProviderContainer(
        overrides: [
          resumeBuilderSwitchProvider.overrideWithValue(on),
          authProvider.overrideWith((ref) => FakeAuth(auth)),
          if (child != null)
            myChildStatusProvider.overrideWith((ref) => child()),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('switch off: nobody', () {
      expect(
        container(on: false, auth: _user()).read(resumeBuilderEnabledProvider),
        isFalse,
      );
    });

    test('switch on: accounts and signed-out guests', () {
      expect(
        container(on: true, auth: _user()).read(resumeBuilderEnabledProvider),
        isTrue,
      );
      expect(
        container(
          on: true,
          auth: GuestMode(),
        ).read(resumeBuilderEnabledProvider),
        isTrue,
      );
    });

    test('a guest sign-in that is not a child', () async {
      final c = container(
        on: true,
        auth: _user(anonymous: true),
        child: () async => MyChildStatus.notChild,
      );
      expect(
        c.read(resumeBuilderEnabledProvider),
        isFalse,
        reason: 'hidden until known',
      );
      await c.read(myChildStatusProvider.future);
      expect(c.read(resumeBuilderEnabledProvider), isTrue);
    });

    test("never a child's profile", () async {
      final c = container(
        on: true,
        auth: _user(anonymous: true),
        child: () async => const MyChildStatus(isChild: true),
      );
      await c.read(myChildStatusProvider.future);
      expect(c.read(resumeBuilderEnabledProvider), isFalse);
      expect(await c.read(savedResumeProvider.future), isFalse);
    });

    test('owner is the account, or one entry without an account', () {
      expect(container(on: true, auth: _user()).read(resumeOwnerProvider), _id);
      expect(
        container(on: true, auth: GuestMode()).read(resumeOwnerProvider),
        ResumeStore.guestOwner,
      );
    });
  });

  group('outside the builder', () {
    late MemoryResumeStore store;
    late FakeAuth auth;

    setUp(() {
      store = MemoryResumeStore();
      auth = FakeAuth(_user());
    });

    Widget harness(Widget child) => ProviderScope(
      key: UniqueKey(),
      overrides: [
        authProvider.overrideWith((ref) => auth = FakeAuth(_user())),
        resumeStoreProvider.overrideWithValue(store),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    );

    testWidgets('Settings offers deletion only while one is saved', (
      tester,
    ) async {
      await tester.pumpWidget(harness(const ResumeSettingsTile()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settings-delete-resume')), findsNothing);

      store.saved[_id] = const Resume(name: 'Ana');
      await tester.pumpWidget(harness(const ResumeSettingsTile()));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-delete-resume')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('resume-delete-confirm')));
      await tester.pumpAndSettle();

      expect(store.saved, isEmpty);
      expect(find.text(ResumeTexts.deleted), findsOneWidget);
      expect(find.byKey(const Key('settings-delete-resume')), findsNothing);
    });

    Widget signOutButton() => Consumer(
      builder: (context, ref, _) => TextButton(
        onPressed: () async {
          if (await confirmSignOutKeepsResume(context, ref)) {
            await ref.read(authProvider.notifier).signOut();
          }
        },
        child: const Text('go'),
      ),
    );

    testWidgets('signing out without a résumé asks nothing', (tester) async {
      await tester.pumpWidget(harness(signOutButton()));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text(ResumeTexts.signOutTitle), findsNothing);
      expect(auth.signedOut, isTrue);
    });

    testWidgets('signing out with a résumé: says who can open it', (
      tester,
    ) async {
      store.saved[_id] = const Resume(name: 'Ana');
      await tester.pumpWidget(harness(signOutButton()));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();

      expect(find.text(ResumeTexts.signOutTitle), findsOneWidget);
      expect(find.text(ResumeTexts.sharedDevice), findsOneWidget);
      await tester.tap(find.text(ResumeTexts.cancel));
      await tester.pumpAndSettle();
      expect(auth.signedOut, isFalse);

      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sign-out-keep-resume')));
      await tester.pumpAndSettle();
      expect(auth.signedOut, isTrue);
      expect(store.saved, contains(_id), reason: 'signing out keeps it');
    });

    testWidgets('or deletes it, then signs out', (tester) async {
      store.saved[_id] = const Resume(name: 'Ana');
      await tester.pumpWidget(harness(signOutButton()));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sign-out-delete-resume')));
      await tester.pumpAndSettle();
      expect(store.saved, isEmpty);
      expect(auth.signedOut, isTrue);
    });
  });
}
