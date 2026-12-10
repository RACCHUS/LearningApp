import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/screens/literacy/foundational_literacy_screen.dart';
import 'package:learning_pwa/screens/literacy/who_is_learning_screen.dart';
import 'package:learning_pwa/services/pre_reader_audio_service.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_entry_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The pictures path's first screens, redesigned from
/// docs/ui/accessibility/non-reader-research.md (2026-12-09).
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
  Future<void> stop() async {}

  @override
  Future<void> enablePreReaderDefaults({
    PreReaderTrack track = PreReaderTrack.adult,
  }) async {}
}

/// Starts the notifier on [track] without touching storage.
PreReaderNotifier _notifier(
  _RecordingSpeech speech, {
  PreReaderTrack track = PreReaderTrack.adult,
  bool autoSpeak = true,
}) => PreReaderNotifier(
  audioService: speech,
  initialProfile: PreReaderProfile(
    enabled: true,
    track: track,
    autoSpeakScreens: autoSpeak,
  ),
);

GoRouter _router(String initial) => GoRouter(
  initialLocation: initial,
  routes: [
    GoRoute(
      path: '/learn',
      builder: (context, state) =>
          const Scaffold(body: Center(child: Text('Learn destination'))),
    ),
    GoRoute(
      path: '/literacy/who',
      builder: (context, state) => const WhoIsLearningScreen(),
    ),
    GoRoute(
      path: '/literacy',
      builder: (context, state) => const FoundationalLiteracyScreen(),
    ),
  ],
);

void main() {
  late _RecordingSpeech speech;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    speech = _RecordingSpeech();
  });

  Future<GoRouter> pump(
    WidgetTester tester, {
    String initial = '/literacy',
    PreReaderTrack track = PreReaderTrack.adult,
    bool autoSpeak = true,
    Size size = const Size(375, 667),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = _router(initial);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preReaderAudioServiceProvider.overrideWithValue(speech),
          preReaderProvider.overrideWith(
            (ref) => _notifier(speech, track: track, autoSpeak: autoSpeak),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  group('who is learning', () {
    testWidgets('speaks its question, shows no words but the helper line '
        'and Watch how, '
        'and one tap goes in', (tester) async {
      await pump(tester, initial: '/literacy/who');
      expect(speech.spoken.first, WhoIsLearningScreen.question);

      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .whereType<String>()
          .toList();
      // Two words on the "Watch how" picture button, like More (rule 35).
      expect(texts, ['Watch how', WhoIsLearningScreen.helperLine]);
      expect(find.byKey(const Key('help-action')), findsOneWidget);

      // Grown-up pictures are taller than the children's.
      final adultIcon = tester.getSize(
        find.descendant(
          of: find.byKey(const Key('pre-reader-adult-card')),
          matching: find.byIcon(Icons.man_rounded),
        ),
      );
      final childIcon = tester.getSize(
        find.descendant(
          of: find.byKey(const Key('pre-reader-youth-card')),
          matching: find.byIcon(Icons.boy_rounded),
        ),
      );
      expect(adultIcon.height, greaterThan(childIcon.height));

      await tester.tap(find.byKey(const Key('pre-reader-youth-card')));
      await tester.pumpAndSettle();
      expect(find.byType(FoundationalLiteracyScreen), findsOneWidget);
    });

    testWidgets('screen readers find each picture as its own button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, initial: '/literacy/who');
      for (final name in ['Grown-up', 'Child']) {
        final data = tester
            .getSemantics(find.bySemanticsLabel(name))
            .getSemanticsData();
        expect(data.label, name);
        expect(data.hasAction(SemanticsAction.tap), isTrue, reason: name);
      }
      await tester.tap(find.byKey(const Key('pre-reader-adult-card')));
      await tester.pumpAndSettle();
      for (final tile in literacyHubMain[PreReaderTrack.adult]!) {
        final data = tester
            .getSemantics(find.bySemanticsLabel(tile.label))
            .getSemanticsData();
        expect(data.label, tile.label);
        expect(data.hasAction(SemanticsAction.tap), isTrue, reason: tile.id);
      }
      handle.dispose();
    });

    testWidgets('respects "speak by itself" off', (tester) async {
      await pump(tester, initial: '/literacy/who', autoSpeak: false);
      expect(speech.spoken, isEmpty);
      await tester.tap(find.byKey(const Key('who-hear-again')));
      await tester.pump();
      expect(speech.spoken, [WhoIsLearningScreen.question]);
    });
  });

  group('start screen', () {
    testWidgets('grown-up: three big pictures and More, all on a small '
        'phone, with one speaker, Help and a helper menu', (tester) async {
      await pump(tester);
      expect(speech.spoken.first, FoundationalLiteracyScreen.startPrompt);

      for (final tile in literacyHubMain[PreReaderTrack.adult]!) {
        expect(find.byKey(Key('literacy-tile-${tile.id}')), findsOneWidget);
      }
      final screen = tester.getSize(find.byType(Scaffold).first);
      for (final key in [
        const Key('literacy-tile-letters'),
        const Key('literacy-tile-signs'),
        const Key('literacy-more'),
      ]) {
        final rect = tester.getRect(find.byKey(key));
        expect(rect.bottom, lessThanOrEqualTo(screen.height), reason: '$key');
        expect(rect.height, greaterThanOrEqualTo(64), reason: '$key');
      }
      expect(find.byType(Scrollable), findsNothing);

      expect(find.byKey(const Key('literacy-hear-again')), findsOneWidget);
      expect(find.byKey(const Key('help-action')), findsOneWidget);
      expect(find.byKey(const Key('literacy-helper-menu')), findsOneWidget);
      expect(find.byKey(const Key('literacy-home')), findsOneWidget);
    });

    testWidgets('every activity is reachable from the two picture pages', (
      tester,
    ) async {
      for (final track in PreReaderTrack.values) {
        final all = {
          ...literacyHubMain[track]!.map((t) => t.section),
          ...literacyHubMore[track]!.map((t) => t.section),
        };
        expect(
          all,
          containsAll([
            LiteracyHubSection.letters,
            LiteracyHubSection.blending,
            LiteracyHubSection.survival,
            LiteracyHubSection.personalId,
            LiteracyHubSection.stories,
            LiteracyHubSection.diagnostic,
            LiteracyHubSection.topics,
          ]),
          reason: track.name,
        );
        expect(literacyHubMain[track]!.length, lessThanOrEqualTo(3));
      }
    });

    testWidgets('a tile speaker says what it is and does not open it', (
      tester,
    ) async {
      await pump(tester);
      speech.spoken.clear();
      await tester.tap(find.byKey(const Key('literacy-tile-speak-signs')));
      await tester.pumpAndSettle();
      expect(speech.spoken.single, contains('Signs'));
      expect(find.byKey(const Key('literacy-more')), findsOneWidget);
    });

    testWidgets('coming back offers to carry on first', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('literacy-tile-signs')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('literacy-back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('literacy-tile-carry-on')), findsOneWidget);
      expect(speech.spoken.last, FoundationalLiteracyScreen.carryOnPrompt);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(FoundationalLiteracyScreen.lastTileKey), 'signs');
    });

    testWidgets('letters: back and next arrows, no strip off the side', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('literacy-tile-letters')));
      await tester.pumpAndSettle();
      expect(find.text('Aa'), findsOneWidget);
      await tester.tap(find.byKey(const Key('literacy-letter-next')));
      await tester.pumpAndSettle();
      expect(find.text('Bb'), findsOneWidget);
      // The sound activity speaks for itself; the screen doesn't talk over it.
      expect(speech.spoken.last, contains('letter B'));
      expect(speech.spoken.where((s) => s.startsWith('Letter B.')), isEmpty);
      // Write mode is a picture button too.
      await tester.tap(find.byKey(const Key('literacy-mode-write')));
      // The tracing guide dot pulses forever, so don't wait for it to settle.
      await tester.pump(const Duration(seconds: 2));
      expect(speech.spoken.last, contains('Trace the letter B'));
      await tester.tap(find.byKey(const Key('literacy-hear-again')));
      await tester.pump();
      expect(speech.spoken.last, contains('follow the dot'));
    });

    testWidgets('child: bigger pictures, helper menu behind a grown-up check', (
      tester,
    ) async {
      await pump(tester, track: PreReaderTrack.youth);
      expect(speech.spoken.first, FoundationalLiteracyScreen.startPromptYouth);
      expect(find.byKey(const Key('literacy-tile-draw')), findsOneWidget);
      final draw = tester.getSize(find.byKey(const Key('literacy-tile-draw')));
      // About 2 cm for young children (research rule 28).
      expect(draw.shortestSide, greaterThanOrEqualTo(120));

      await tester.tap(find.byKey(const Key('literacy-helper-menu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('grown-up-gate')), findsOneWidget);
      expect(speech.spoken.last, contains('Ask a grown-up'));
      expect(find.byKey(const Key('literacy-change-who')), findsNothing);

      // A wrong answer keeps the menu closed.
      await tester.enterText(find.byKey(const Key('grown-up-gate-input')), '0');
      await tester.tap(find.byKey(const Key('grown-up-gate-ok')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('grown-up-gate')), findsOneWidget);
      expect(find.byKey(const Key('literacy-change-who')), findsNothing);
    });

    testWidgets('grown-up: the helper menu changes who is learning', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('literacy-helper-menu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('grown-up-gate')), findsNothing);
      await tester.tap(find.byKey(const Key('literacy-change-who')));
      await tester.pumpAndSettle();
      expect(find.byType(WhoIsLearningScreen), findsOneWidget);
    });

    testWidgets('Home goes back to Learn', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('literacy-home')));
      await tester.pumpAndSettle();
      expect(find.text('Learn destination'), findsOneWidget);
    });
  });

  test('the grown-up check spells numbers out', () {
    expect(GrownUpGate.words(47), 'forty-seven');
    expect(GrownUpGate.words(21), 'twenty-one');
  });

  test('the Learn card says what to tap, last', () {
    expect(PreReaderEntryBanner.entryInstructions, endsWith('the book.'));
    expect(
      PreReaderEntryBanner.label.toLowerCase(),
      isNot(contains('no reading')),
    );
  });
}
