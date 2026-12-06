import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/services/account/guest_progress_adoption.dart';
import 'package:learning_pwa/widgets/account/guest_adoption_prompt.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

const _me = '11111111-1111-4111-8111-111111111111';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  void set(AuthState next) => state = next;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Adoption implements GuestProgressAdoption {
  _Adoption(this.work);
  GuestWork work;
  final calls = <String>[];

  @override
  Future<GuestWork> pending(String accountId) async {
    calls.add('pending');
    return work;
  }

  @override
  Future<AdoptionReport> adopt(String accountId) async {
    calls.add('adopt $accountId');
    work = const GuestWork();
    return const AdoptionReport();
  }

  @override
  Future<void> decline(String accountId) async {
    calls.add('decline $accountId');
    work = const GuestWork();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AuthState _signedIn({bool anonymous = false}) => AuthSuccess(
  User(
    id: _me,
    isAnonymous: anonymous,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-12-01T00:00:00Z',
  ),
);

LearningContext _goal(String label) => LearningContext(
  id: label,
  userId: 'local-user',
  label: label,
  rootType: ContextRootType.target,
  rootId: label,
  lastActiveAt: DateTime.utc(2026, 12, 6),
);

/// "Keep what you did as a guest?" (docs/ui/learn.md §5.1D).
void main() {
  late _Auth auth;
  late _Adoption adoption;
  late List<String> syncs;
  late List<String> uploads;
  late bool syncOk;

  setUp(() {
    auth = _Auth(GuestMode());
    adoption = _Adoption(GuestWork(goals: [_goal('CLEP College Algebra')]));
    syncs = [];
    uploads = [];
    syncOk = true;
  });

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => auth),
          guestProgressAdoptionProvider.overrideWithValue(adoption),
          guestAdoptionAccountSyncProvider.overrideWithValue((id) async {
            syncs.add(id);
            return syncOk;
          }),
          guestAdoptionProgressUploadProvider.overrideWithValue(
            () async => uploads.add('upload'),
          ),
          learningContextsProvider.overrideWith(
            (ref) =>
                LearningContextsNotifier.stub(const LearningContextsState()),
          ),
        ],
        child: const MaterialApp(
          home: GuestAdoptionPrompt(child: Scaffold(body: Text('Learn'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('nothing is asked while a guest', (tester) async {
    await pump(tester);
    expect(find.byKey(const Key('guest-adoption-dialog')), findsNothing);
    expect(adoption.calls, isEmpty);
  });

  testWidgets('signing in asks, names the goal, and keeps it on yes', (
    tester,
  ) async {
    await pump(tester);
    auth.set(_signedIn());
    await tester.pumpAndSettle();

    expect(syncs, [_me]);
    expect(find.text(GuestAdoptionPrompt.title), findsOneWidget);
    expect(find.textContaining('CLEP College Algebra'), findsOneWidget);

    await tester.tap(find.byKey(const Key('guest-adoption-keep')));
    await tester.pumpAndSettle();

    expect(adoption.calls, contains('adopt $_me'));
    expect(adoption.calls, isNot(contains('decline $_me')));
    expect(uploads, ['upload']);
    expect(find.byKey(const Key('guest-adoption-dialog')), findsNothing);
  });

  testWidgets('no thanks leaves the guest work alone and is remembered', (
    tester,
  ) async {
    await pump(tester);
    auth.set(_signedIn());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('guest-adoption-decline')));
    await tester.pumpAndSettle();

    expect(adoption.calls, contains('decline $_me'));
    expect(adoption.calls, isNot(contains('adopt $_me')));
    expect(uploads, isEmpty);
  });

  testWidgets('tapping outside does not decide', (tester) async {
    await pump(tester);
    auth.set(_signedIn());
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.text(GuestAdoptionPrompt.title), findsOneWidget);
  });

  testWidgets('when the account cannot be reached, nothing is asked yet', (
    tester,
  ) async {
    syncOk = false;
    await pump(tester);
    auth.set(_signedIn());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('guest-adoption-dialog')), findsNothing);
    expect(adoption.calls, isNot(contains('adopt $_me')));

    // A later auth event (token refresh, next launch) tries again.
    syncOk = true;
    auth.set(_signedIn());
    await tester.pumpAndSettle();
    expect(find.text(GuestAdoptionPrompt.title), findsOneWidget);
  });

  testWidgets('an anonymous guest session is not asked', (tester) async {
    await pump(tester);
    auth.set(_signedIn(anonymous: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('guest-adoption-dialog')), findsNothing);
  });

  testWidgets('with no guest work there is no question and no sync', (
    tester,
  ) async {
    adoption.work = const GuestWork();
    await pump(tester);
    auth.set(_signedIn());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('guest-adoption-dialog')), findsNothing);
    expect(syncs, isEmpty);
  });

  test('the body names up to two goals, then counts the rest', () {
    expect(GuestAdoptionPrompt.goalList(['A']), 'A');
    expect(GuestAdoptionPrompt.goalList(['A', 'B']), 'A and B');
    expect(
      GuestAdoptionPrompt.goalList(['A', 'B', 'C', 'D']),
      'A, B and 2 more',
    );
    expect(
      GuestAdoptionPrompt.body(const GuestWork(lessonRecords: 3)),
      contains('studied on this device as a guest'),
    );
  });
}
