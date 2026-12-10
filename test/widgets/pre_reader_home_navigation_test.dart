import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/screens/literacy/who_is_learning_screen.dart';
import 'package:learning_pwa/services/pre_reader_audio_service.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_entry_banner.dart';
import 'package:learning_pwa/widgets/learn/zero_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth() : super(AuthInitial());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The Learn zero state reads sign-in state (guest note) and example goals.
final List<Override> _zeroStateOverrides = [
  authProvider.overrideWith((ref) => _Auth()),
  goalsWithContentProvider.overrideWith((ref) async => const []),
];

class _RecordingSpeech extends PreReaderAudioService {
  final List<String> spoken = [];

  @override
  Future<void> speak(
    String text, {
    PreReaderTrack track = PreReaderTrack.adult,
    double? customRate,
  }) async {
    spoken.add(text);
  }

  @override
  Future<void> enablePreReaderDefaults({
    PreReaderTrack track = PreReaderTrack.adult,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('only the explicit picture button opens the non-reader setup', (
    tester,
  ) async {
    final audio = _RecordingSpeech();
    final router = GoRouter(
      initialLocation: '/learn',
      routes: [
        GoRoute(
          path: '/learn',
          builder: (context, state) => Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const Text('Regular home section'),
                  TextButton(
                    key: const Key('regular-library-link'),
                    onPressed: () => context.go('/library'),
                    child: const Text('Library'),
                  ),
                  const PreReaderEntryBanner(),
                ],
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/library',
          builder: (context, state) =>
              const Scaffold(body: Center(child: Text('Library destination'))),
        ),
        GoRoute(
          path: '/literacy/who',
          builder: (context, state) => const WhoIsLearningScreen(),
        ),
        GoRoute(
          path: '/literacy',
          builder: (context, state) =>
              const Scaffold(body: Center(child: Text('Literacy destination'))),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._zeroStateOverrides,
          preReaderAudioServiceProvider.overrideWithValue(audio),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    final entry = find.byKey(const Key('pre-reader-entry-card'));
    final corner = tester.getTopLeft(entry) + const Offset(5, 5);
    await tester.tapAt(corner); // Background is not a navigation target.
    await tester.pumpAndSettle();
    expect(find.text('Regular home section'), findsOneWidget);
    expect(find.byType(WhoIsLearningScreen), findsNothing);

    // The card never speaks by itself; its speaker does, and never navigates.
    expect(audio.spoken, isEmpty);
    await tester.tap(find.byKey(const Key('pre-reader-listen-button')));
    await tester.pumpAndSettle();
    expect(find.text('Regular home section'), findsOneWidget);
    expect(find.byType(WhoIsLearningScreen), findsNothing);
    expect(audio.spoken.last, PreReaderEntryBanner.entryInstructions);

    await tester.tap(find.byKey(const Key('pre-reader-open-button')));
    await tester.pumpAndSettle();
    expect(find.byType(WhoIsLearningScreen), findsOneWidget);
    // The question is spoken as the screen opens.
    expect(audio.spoken.last, WhoIsLearningScreen.question);

    // One tap on a picture chooses; then the hand-over (research rule 33)
    // leaves the next tap to the learner.
    await tester.tap(find.byKey(const Key('pre-reader-youth-card')));
    await tester.pumpAndSettle();
    expect(audio.spoken.last, WhoIsLearningScreen.handOver);
    await tester.tap(find.byKey(const Key('who-your-turn')));
    await tester.pumpAndSettle();
    expect(find.text('Literacy destination'), findsOneWidget);
  });

  testWidgets(
    'actual Learn zero-state explore action opens Library, not literacy',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/learn',
        routes: [
          GoRoute(
            path: '/learn',
            builder: (context, state) => const Scaffold(
              body: SingleChildScrollView(child: LearnZeroState()),
            ),
          ),
          GoRoute(
            path: '/library',
            builder: (context, state) =>
                const Scaffold(body: Text('Library destination')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: _zeroStateOverrides,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('zero-explore-learning-btn')));
      await tester.pumpAndSettle();
      expect(find.text('Library destination'), findsOneWidget);
    },
  );
}
