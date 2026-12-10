import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/screens/literacy/foundational_literacy_screen.dart';
import 'package:learning_pwa/screens/literacy/who_is_learning_screen.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/services/pre_reader_audio_service.dart';
import 'package:learning_pwa/widgets/literacy/first_try_page.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_feedback.dart';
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

/// Records the wordless sounds instead of playing them.
class _RecordingSounds extends PicturePathSounds {
  final List<String> played = [];

  @override
  void tap() => played.add('tap');

  @override
  void right() => played.add('right');

  @override
  void tryAgain() => played.add('try again');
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

/// Storage where the first try (research rule 36) is already done.
Map<String, Object> _firstTryDone() => {
  for (final track in PreReaderTrack.values)
    FoundationalLiteracyScreen.firstTryDoneKey(track): true,
};

void main() {
  late _RecordingSpeech speech;
  late _RecordingSounds sounds;

  setUp(() {
    SharedPreferences.setMockInitialValues(_firstTryDone());
    speech = _RecordingSpeech();
    sounds = _RecordingSounds();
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
          picturePathSoundsProvider.overrideWithValue(sounds),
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
        'and Watch how, and one tap chooses', (tester) async {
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
      expect(sounds.played, ['tap']);
      expect(find.byKey(const Key('who-your-turn')), findsOneWidget);
    });

    testWidgets("then hands over: 'Now it's your turn', shown and said, "
        'and the learner makes the next tap (rule 33)', (tester) async {
      await pump(tester, initial: '/literacy/who');
      await tester.tap(find.byKey(const Key('pre-reader-adult-card')));
      await tester.pumpAndSettle();

      expect(find.text(WhoIsLearningScreen.handOverTitle), findsOneWidget);
      expect(find.text(WhoIsLearningScreen.handOverHelperLine), findsOneWidget);
      expect(speech.spoken.last, WhoIsLearningScreen.handOver);
      expect(find.byType(FoundationalLiteracyScreen), findsNothing);

      // One big hand, on screen without scrolling on a small phone.
      final hand = tester.getRect(find.byKey(const Key('who-your-turn')));
      expect(hand.shortestSide, greaterThanOrEqualTo(125));
      expect(hand.bottom, lessThanOrEqualTo(667));
      expect(find.byType(Scrollable), findsNothing);

      // Back returns to the choice, in case the helper picked wrong.
      await tester.tap(find.byKey(const Key('who-back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pre-reader-adult-card')), findsOneWidget);
      await tester.tap(find.byKey(const Key('pre-reader-adult-card')));
      await tester.pumpAndSettle();

      sounds.played.clear();
      await tester.tap(find.byKey(const Key('who-your-turn')));
      await tester.pumpAndSettle();
      expect(sounds.played, ['tap']);
      expect(find.byType(FoundationalLiteracyScreen), findsOneWidget);
    });

    testWidgets('the helper line speaks when touched', (tester) async {
      await pump(tester, initial: '/literacy/who');
      speech.spoken.clear();
      await tester.tap(find.byKey(const Key('who-helper-line')));
      await tester.pump();
      expect(speech.spoken, [WhoIsLearningScreen.helperLine]);
      expect(
        tester.getSize(find.byKey(const Key('who-helper-line'))).height,
        greaterThanOrEqualTo(48),
      );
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
      final hand = tester
          .getSemantics(
            find.bySemanticsLabel(WhoIsLearningScreen.handOverButton),
          )
          .getSemanticsData();
      expect(hand.hasAction(SemanticsAction.tap), isTrue);
      await tester.tap(find.byKey(const Key('who-your-turn')));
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

  group('first try (rule 36)', () {
    testWidgets('the first picture opened starts with a sure success that '
        'says nothing can break, then goes on to what was picked', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await pump(tester);
      await tester.tap(find.byKey(const Key('literacy-tile-signs')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('first-try-picture')), findsOneWidget);
      expect(speech.spoken.last, FirstTryPage.prompt(PreReaderTrack.adult));
      expect(speech.spoken.last, contains('Nothing here can break'));
      expect(speech.spoken.last, endsWith('Tap the apple.'));
      expect(find.text(FirstTryPage.promise), findsOneWidget);
      // One thing to tap: the arrow waits until the picture is tapped.
      expect(
        find.byKey(const Key('first-try-go-on')).hitTestable(),
        findsNothing,
      );
      // Nothing that looks like a test: no question count, no score.
      expect(find.textContaining('of 3'), findsNothing);
      expect(find.byType(Scrollable), findsNothing);
      final picture = tester.getRect(
        find.byKey(const Key('first-try-picture')),
      );
      expect(picture.shortestSide, greaterThanOrEqualTo(125));

      // The promise speaks when touched.
      await tester.tap(find.byKey(const Key('first-try-promise')));
      await tester.pump();
      expect(speech.spoken.last, FirstTryPage.promise);

      sounds.played.clear();
      await tester.tap(find.byKey(const Key('first-try-picture')));
      await tester.pumpAndSettle();
      expect(sounds.played, ['right']);
      expect(find.byKey(const Key('first-try-check')), findsOneWidget);
      expect(speech.spoken.last, FirstTryPage.success(PreReaderTrack.adult));
      final goOn = tester.getRect(find.byKey(const Key('first-try-go-on')));
      expect(goOn.height, greaterThanOrEqualTo(64));
      expect(goOn.bottom, lessThanOrEqualTo(667));

      await tester.tap(find.byKey(const Key('first-try-go-on')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('survival-hear-goal')), findsNothing);
      expect(find.byKey(const Key('first-try-picture')), findsNothing);
      expect(find.byKey(const Key('literacy-back')), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getBool(
          FoundationalLiteracyScreen.firstTryDoneKey(PreReaderTrack.adult),
        ),
        isTrue,
      );

      // Only once: the next picture opens straight away.
      await tester.tap(find.byKey(const Key('literacy-back')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('literacy-tile-words')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('first-try-picture')), findsNothing);
    });

    testWidgets('a child gets it too, in a child\'s words', (tester) async {
      SharedPreferences.setMockInitialValues({
        FoundationalLiteracyScreen.firstTryDoneKey(PreReaderTrack.adult): true,
      });
      await pump(tester, track: PreReaderTrack.youth);
      await tester.tap(find.byKey(const Key('literacy-tile-draw')));
      await tester.pumpAndSettle();
      expect(speech.spoken.last, FirstTryPage.prompt(PreReaderTrack.youth));
      // Back leaves it undone, so it is there next time.
      await tester.tap(find.byKey(const Key('literacy-back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('literacy-more')), findsOneWidget);
      await tester.tap(find.byKey(const Key('literacy-tile-carry-on')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('first-try-picture')), findsOneWidget);
    });
  });

  group('feedback (rules 17–19)', () {
    bool glowing(WidgetTester tester, String key) =>
        tester.widget<PicturePathGlow>(find.byKey(Key(key))).on;

    testWidgets('every tap makes a sound; what is spoken lights up', (
      tester,
    ) async {
      await pump(tester);
      // The opening prompt ("Tap a picture") lights up the pictures.
      expect(glowing(tester, 'literacy-glow-letters'), isTrue);
      await tester.pump(const Duration(seconds: 13));
      expect(glowing(tester, 'literacy-glow-letters'), isFalse);

      await tester.tap(find.byKey(const Key('literacy-tile-speak-signs')));
      await tester.pumpAndSettle();
      expect(sounds.played, ['tap']);
      expect(glowing(tester, 'literacy-glow-signs'), isTrue);
      expect(glowing(tester, 'literacy-glow-letters'), isFalse);
      // If the browser never says the speech ended, the light still goes out.
      await tester.pump(const Duration(seconds: 13));
      expect(glowing(tester, 'literacy-glow-signs'), isFalse);

      await tester.tap(find.byKey(const Key('literacy-more')));
      await tester.pumpAndSettle();
      expect(sounds.played, ['tap', 'tap']);
    });

    testWidgets('the letter speaks when touched', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('literacy-tile-letters')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('literacy-speak-letter')));
      await tester.pump();
      expect(speech.spoken.last, 'Letter A.');
    });

    testWidgets('a wrong picture gets three steps of help and never a '
        '"failed" screen', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('literacy-tile-letters')));
      await tester.pumpAndSettle();
      // Adult letter A: Apple is right; Door and Hammer are not.
      sounds.played.clear();

      Future<void> tapCard(String label) async {
        await tester.ensureVisible(find.byKey(Key('anchor-card-$label')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key('anchor-card-$label')));
      }

      await tapCard('Door');
      await tester.pumpAndSettle();
      expect(sounds.played.last, 'try again');
      expect(speech.spoken.last, 'Door. Not that one. Try again.');
      expect(glowing(tester, 'anchor-glow-Door'), isTrue);
      expect(glowing(tester, 'anchor-glow-Apple'), isFalse);

      await tapCard('Hammer');
      await tester.pumpAndSettle();
      expect(
        speech.spoken.last,
        contains('Tap the picture that starts with A.'),
      );
      expect(speech.spoken.last, contains('listen for'));
      expect(glowing(tester, 'anchor-glow-Apple'), isFalse);

      await tapCard('Door');
      await tester.pumpAndSettle();
      expect(speech.spoken.last, endsWith('Tap the picture that is lit up.'));
      // The right picture stays lit until it is chosen.
      await tester.pump(const Duration(seconds: 13));
      expect(glowing(tester, 'anchor-glow-Apple'), isTrue);
      expect(sounds.played, ['try again', 'try again', 'try again']);

      await tapCard('Apple');
      await tester.pump();
      expect(sounds.played.last, 'right');
      expect(speech.spoken.last, "That's right. Apple starts with A.");
      // Then on to the next letter, with no score or "failed" page between.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(speech.spoken.last, startsWith('The letter B'));
    });

    testWidgets('signs: find the sign gets the same three steps', (
      tester,
    ) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('literacy-tile-signs')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('survival-mode-toggle-btn')));
      await tester.pumpAndSettle();
      final goal = speech.spoken.last;
      final target = RegExp(
        r'Find the sign for (.+)\.$',
      ).firstMatch(goal)!.group(1)!;
      final options = tester
          .widgetList<InkWell>(
            find.byWidgetPredicate(
              (w) =>
                  w is InkWell &&
                  (w.key is ValueKey<String>) &&
                  (w.key! as ValueKey<String>).value.startsWith(
                    'survival-sign-',
                  ),
            ),
          )
          .map((w) => (w.key! as ValueKey<String>).value.substring(14))
          .toList();
      final wrong = options.firstWhere((o) => o != target);
      sounds.played.clear();
      for (var i = 0; i < 3; i++) {
        await tester.ensureVisible(find.byKey(Key('survival-sign-$wrong')));
        await tester.tap(find.byKey(Key('survival-sign-$wrong')));
        await tester.pumpAndSettle();
      }
      expect(sounds.played, ['try again', 'try again', 'try again']);
      expect(speech.spoken.last, endsWith('Tap the sign that is lit up.'));
      expect(glowing(tester, 'survival-glow-$target'), isTrue);
      // A tap does not reshuffle the signs.
      final after = tester
          .widgetList<InkWell>(
            find.byWidgetPredicate(
              (w) =>
                  w is InkWell &&
                  (w.key is ValueKey<String>) &&
                  (w.key! as ValueKey<String>).value.startsWith(
                    'survival-sign-',
                  ),
            ),
          )
          .map((w) => (w.key! as ValueKey<String>).value.substring(14))
          .toList();
      expect(after, options);
      await tester.ensureVisible(find.byKey(Key('survival-sign-$target')));
      await tester.tap(find.byKey(Key('survival-sign-$target')));
      await tester.pump();
      expect(sounds.played.last, 'right');
      expect(speech.spoken.last, startsWith("That's right. That is $target."));
    });

    testWidgets('a child in an activity hears it again after about 7 '
        'seconds of quiet, up to three times', (tester) async {
      await pump(tester, track: PreReaderTrack.youth);
      await tester.tap(find.byKey(const Key('literacy-tile-letters')));
      await tester.pumpAndSettle();
      // A touch on empty space starts the count from now.
      await tester.tapAt(const Offset(4, 400));
      speech.spoken.clear();

      await tester.pump(const Duration(seconds: 6));
      expect(speech.spoken, isEmpty);
      await tester.pump(const Duration(seconds: 1, milliseconds: 100));
      expect(speech.spoken, hasLength(1));
      expect(speech.spoken.single, startsWith('Letter A.'));
      await tester.pump(const Duration(seconds: 15));
      expect(speech.spoken, hasLength(3));
      await tester.pump(const Duration(seconds: 30));
      expect(speech.spoken, hasLength(3));

      // A touch starts the count again.
      await tester.tapAt(const Offset(4, 400));
      await tester.pump(const Duration(seconds: 7, milliseconds: 100));
      expect(speech.spoken, hasLength(4));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a grown-up hears it again only once, after a longer wait', (
      tester,
    ) async {
      await pump(tester);
      await tester.tapAt(const Offset(4, 400));
      speech.spoken.clear();
      await tester.pump(const Duration(seconds: 15));
      expect(speech.spoken, isEmpty);
      await tester.pump(const Duration(seconds: 6));
      expect(speech.spoken, [FoundationalLiteracyScreen.startPrompt]);
      await tester.pump(const Duration(seconds: 60));
      expect(speech.spoken, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('with "speak by itself" off the re-prompt only shows', (
      tester,
    ) async {
      await pump(tester, autoSpeak: false);
      expect(speech.spoken, isEmpty);
      await tester.tapAt(const Offset(4, 400));
      await tester.pump(const Duration(seconds: 20, milliseconds: 100));
      expect(speech.spoken, isEmpty);
      expect(glowing(tester, 'literacy-glow-letters'), isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('no re-prompt over the name-and-address form', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(const Key('literacy-more')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('literacy-tile-my-name')));
      await tester.pumpAndSettle();
      speech.spoken.clear();
      await tester.pump(const Duration(seconds: 60));
      expect(speech.spoken, isEmpty);
    });
  });
}
