import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/phonics_item.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/screens/literacy/foundational_literacy_screen.dart';
import 'package:learning_pwa/screens/literacy/watch_how_screen.dart';
import 'package:learning_pwa/screens/literacy/who_is_learning_screen.dart';
import 'package:learning_pwa/services/pre_reader_audio_service.dart';
import 'package:learning_pwa/widgets/literacy/audio_phonics_widget.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_entry_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The pictures path's "Watch how" demonstration
/// (docs/ui/accessibility/non-reader-research.md rule 35).
class _RecordingSpeech extends PreReaderAudioService {
  final List<String> spoken = [];
  int stops = 0;

  @override
  Future<void> speak(
    String text, {
    PreReaderTrack track = PreReaderTrack.adult,
    double? customRate,
  }) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> enablePreReaderDefaults({
    PreReaderTrack track = PreReaderTrack.adult,
  }) async {}
}

void main() {
  late _RecordingSpeech speech;
  late bool activated;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    speech = _RecordingSpeech();
    activated = true;
  });

  Future<GoRouter> pump(
    WidgetTester tester, {
    String initial = WatchHowScreen.path,
    PreReaderTrack track = PreReaderTrack.adult,
    bool enabled = true,
    Size size = const Size(375, 667),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: initial,
      routes: [
        GoRoute(
          path: '/literacy/who',
          builder: (context, state) => const WhoIsLearningScreen(),
        ),
        GoRoute(
          path: WatchHowScreen.path,
          builder: (context, state) => WatchHowScreen(
            track: state.uri.queryParameters['who'] == 'child'
                ? PreReaderTrack.youth
                : PreReaderTrack.adult,
            hasBeenActivated: () => activated,
          ),
        ),
        GoRoute(
          path: '/literacy',
          builder: (context, state) => const FoundationalLiteracyScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preReaderAudioServiceProvider.overrideWithValue(speech),
          preReaderProvider.overrideWith(
            (ref) => PreReaderNotifier(
              audioService: speech,
              initialProfile: PreReaderProfile(enabled: enabled, track: track),
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    return router;
  }

  /// After the tap that opens the demo: builds it and starts its clock, so
  /// the demo's time is 0 when this returns.
  Future<void> opened(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  /// Runs the demo on to [at] from its start, a frame at a time.
  Future<void> runTo(WidgetTester tester, Duration at, Duration from) async {
    var now = from;
    while (now < at) {
      final step = at - now < const Duration(milliseconds: 100)
          ? at - now
          : const Duration(milliseconds: 100);
      await tester.pump(step);
      now += step;
    }
  }

  /// Where the hand's fingertip is on screen.
  Offset fingertip(WidgetTester tester) {
    final hand = tester.getRect(
      find.descendant(
        of: find.byKey(const Key('watch-how-hand')),
        matching: find.byIcon(Icons.touch_app_rounded),
      ),
    );
    return hand.topLeft + Offset(hand.width * 0.40, hand.height * 0.12);
  }

  test('is 30 to 60 seconds long and speaks the screens\' own lines', () {
    for (final track in PreReaderTrack.values) {
      final length = WatchHowScreen.lengthFor(track);
      expect(length.inSeconds, inInclusiveRange(30, 60));
    }
    final adult = WatchHowScreen.stepsFor(PreReaderTrack.adult);
    expect(adult.map((s) => s.line), [
      PreReaderEntryBanner.entryInstructions,
      WhoIsLearningScreen.question,
      WhoIsLearningScreen.handOver,
      FoundationalLiteracyScreen.startPrompt,
      AudioPhonicsWidget.promptFor(foundationalPhonicsCatalog.first),
    ]);
    final child = WatchHowScreen.stepsFor(PreReaderTrack.youth);
    expect(child[3].line, FoundationalLiteracyScreen.startPromptYouth);
    expect(WatchHowScreen.pathFor(PreReaderTrack.youth), contains('who=child'));
  });

  testWidgets('who is learning offers it; it plays the path through, taps '
      'each thing the line names, and hands over', (tester) async {
    await pump(tester, initial: '/literacy/who', enabled: false);
    speech.spoken.clear();

    final button = find.byKey(const Key('who-watch-how'));
    expect(button, findsOneWidget);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    await tester.tap(button);
    await opened(tester);
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byType(WatchHowScreen), findsOneWidget);
    expect(speech.spoken, [PreReaderEntryBanner.entryInstructions]);

    // At each tap, the fingertip is on the thing the line asks for.
    final steps = WatchHowScreen.stepsFor(PreReaderTrack.adult);
    final targets = [
      find.descendant(
        of: find.byKey(const Key('watch-how-stage')),
        matching: find.byKey(const Key('pre-reader-open-button')),
      ),
      find.byKey(const ValueKey('watch-how-grown-up')),
      find.descendant(
        of: find.byKey(const Key('watch-how-stage')),
        matching: find.byKey(const Key('who-your-turn')),
      ),
      find.descendant(
        of: find.byKey(const Key('watch-how-stage')),
        matching: find.byKey(const Key('literacy-tile-letters')),
      ),
      find.byKey(const ValueKey('watch-how-right-picture')),
    ];
    var start = Duration.zero;
    var now = const Duration(milliseconds: 800);
    for (var i = 0; i < steps.length; i++) {
      final tap = start + steps[i].tapTime + const Duration(milliseconds: 50);
      await runTo(tester, tap, now);
      now = tap;
      expect(
        tester.getRect(targets[i]).contains(fingertip(tester)),
        isTrue,
        reason: 'step ${steps[i].id}',
      );
      expect(find.byKey(const Key('watch-how-tapped')), findsOneWidget);
      start += steps[i].length;
    }

    final item = foundationalPhonicsCatalog.first;
    expect(speech.spoken, [
      PreReaderEntryBanner.entryInstructions,
      WhoIsLearningScreen.question,
      WhoIsLearningScreen.handOver,
      FoundationalLiteracyScreen.startPrompt,
      AudioPhonicsWidget.promptFor(item),
    ]);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      speech.spoken.last,
      AudioPhonicsWidget.praiseFor(
        item,
        item.anchorsFor(PreReaderTrack.adult).firstWhere((a) => a.isCorrect),
        youth: false,
      ),
    );
    expect(find.text('Apple'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(speech.spoken.last, WatchHowScreen.turnLine);
    final myTurn = find.byKey(const Key('watch-how-my-turn'));
    final again = find.byKey(const Key('watch-how-again'));
    expect(tester.getSize(myTurn).height, greaterThanOrEqualTo(64));
    expect(tester.getSize(again).height, greaterThanOrEqualTo(64));

    // Watch again starts it over.
    await tester.tap(again);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(speech.spoken.last, PreReaderEntryBanner.entryInstructions);
    expect(find.byKey(const Key('watch-how-stage')), findsOneWidget);

    await tester.pumpAndSettle();
    await tester.tap(myTurn);
    await tester.pumpAndSettle();
    expect(find.byType(WhoIsLearningScreen), findsOneWidget);
    expect(find.byType(WatchHowScreen), findsNothing);
  });

  testWidgets('Skip is always there, stops the speech and goes back', (
    tester,
  ) async {
    await pump(tester, initial: '/literacy/who', enabled: false);
    await tester.tap(find.byKey(const Key('who-watch-how')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(seconds: 8));

    final skip = find.byKey(const Key('watch-how-skip'));
    expect(tester.getSize(skip).height, greaterThanOrEqualTo(48));
    final stopsBefore = speech.stops;
    final spokenBefore = speech.spoken.length;
    await tester.tap(skip);
    await tester.pumpAndSettle();
    expect(find.byType(WhoIsLearningScreen), findsOneWidget);
    expect(find.byType(WatchHowScreen), findsNothing);
    expect(speech.stops, greaterThan(stopsBefore));
    expect(speech.spoken.length, spokenBefore);
  });

  testWidgets('child path: behind the grown-up check, and a child taps '
      'the children', (tester) async {
    await pump(tester, initial: '/literacy', track: PreReaderTrack.youth);
    await tester.tap(find.byKey(const Key('literacy-helper-menu')));
    await tester.pumpAndSettle();
    final gate = tester.widget<GrownUpGate>(find.byType(GrownUpGate));
    await tester.enterText(
      find.byKey(const Key('grown-up-gate-input')),
      '${gate.answer}',
    );
    await tester.tap(find.byKey(const Key('grown-up-gate-ok')));
    await tester.pumpAndSettle();
    speech.spoken.clear();
    await tester.tap(find.byKey(const Key('literacy-watch-how')));
    await opened(tester);
    await tester.pump(const Duration(milliseconds: 800));

    final screen = tester.widget<WatchHowScreen>(find.byType(WatchHowScreen));
    expect(screen.track, PreReaderTrack.youth);
    expect(speech.spoken, [PreReaderEntryBanner.entryInstructions]);

    final steps = WatchHowScreen.stepsFor(PreReaderTrack.youth);
    final whoTap =
        steps[0].length + steps[1].tapTime + const Duration(milliseconds: 50);
    await runTo(tester, whoTap, const Duration(milliseconds: 800));
    expect(
      tester
          .getRect(find.byKey(const ValueKey('watch-how-child')))
          .contains(fingertip(tester)),
      isTrue,
    );
    await runTo(
      tester,
      steps[0].length + steps[1].length + const Duration(milliseconds: 500),
      whoTap,
    );
    expect(speech.spoken.last, WhoIsLearningScreen.handOver);
    await runTo(
      tester,
      steps[0].length +
          steps[1].length +
          steps[2].length +
          const Duration(milliseconds: 500),
      steps[0].length + steps[1].length + const Duration(milliseconds: 500),
    );
    expect(speech.spoken.last, FoundationalLiteracyScreen.startPromptYouth);

    // Skip goes back to the start screen.
    await tester.tap(find.byKey(const Key('watch-how-skip')));
    await tester.pumpAndSettle();
    expect(find.byType(FoundationalLiteracyScreen), findsOneWidget);
  });

  testWidgets('grown-up path: the helper menu opens it with no check', (
    tester,
  ) async {
    await pump(tester, initial: '/literacy');
    await tester.tap(find.byKey(const Key('literacy-helper-menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('grown-up-gate')), findsNothing);
    await tester.tap(find.byKey(const Key('literacy-watch-how')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    final screen = tester.widget<WatchHowScreen>(find.byType(WatchHowScreen));
    expect(screen.track, PreReaderTrack.adult);
  });

  testWidgets('before any tap on the page it waits behind a play button '
      'and says nothing', (tester) async {
    activated = false;
    await pump(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(speech.spoken, isEmpty);
    final play = find.byKey(const Key('watch-how-play'));
    expect(tester.getSize(play).shortestSide, greaterThanOrEqualTo(48));
    expect(find.byKey(const Key('watch-how-hand')), findsNothing);

    await tester.tap(play);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(speech.spoken, [PreReaderEntryBanner.entryInstructions]);
    expect(find.byKey(const Key('watch-how-play')), findsNothing);
  });

  testWidgets('sound off stops the voice and keeps the pictures going', (
    tester,
  ) async {
    await pump(tester);
    expect(speech.spoken, hasLength(1));
    final sound = find.byKey(const Key('watch-how-sound'));
    expect(tester.getSize(sound).shortestSide, greaterThanOrEqualTo(48));
    final stopsBefore = speech.stops;
    await tester.tap(sound);
    await tester.pump();
    expect(speech.stops, greaterThan(stopsBefore));
    await tester.pump(const Duration(seconds: 12));
    expect(speech.spoken, hasLength(1));
    expect(find.byKey(const ValueKey('watch-how-grown-up')), findsOneWidget);
  });

  testWidgets('nothing in the demo picture can be tapped or read out as '
      'buttons', (tester) async {
    await pump(tester);
    final stage = find.byKey(const Key('watch-how-stage'));
    final handle = tester.ensureSemantics();
    final node = tester.getSemantics(stage);
    expect(node.label, contains('grown-up taps the book'));
    expect(node.mergeAllDescendantsIntoThisNode || !node.hasChildren, isTrue);
    handle.dispose();

    await tester.tap(stage, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(WatchHowScreen), findsOneWidget);
  });

  for (final size in const [Size(375, 667), Size(1280, 800)]) {
    testWidgets('fits a ${size.width.toInt()}x${size.height.toInt()} '
        'screen at every step', (tester) async {
      await pump(tester, size: size);
      final total = WatchHowScreen.lengthFor(PreReaderTrack.adult);
      await runTo(tester, total, const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('watch-how-my-turn')), findsOneWidget);
      // The phone is drawn as big as the screen allows.
      final body = tester.getSize(find.byType(Scaffold).last);
      expect(body.width, size.width);
    });
  }
}
