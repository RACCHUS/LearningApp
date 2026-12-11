import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/literacy/picture_goal.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/picture_goal_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/literacy/basics_check_screen.dart';
import 'package:learning_pwa/screens/literacy/foundational_literacy_screen.dart';
import 'package:learning_pwa/screens/literacy/what_do_you_want_screen.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/services/pre_reader_audio_service.dart';
import 'package:learning_pwa/widgets/literacy/first_try_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class _RecordingSounds extends PicturePathSounds {
  final List<String> played = [];

  @override
  void tap() => played.add('tap');

  @override
  void right() => played.add('right');

  @override
  void tryAgain() => played.add('try again');
}

GoRouter _router(String initial) => GoRouter(
  initialLocation: initial,
  routes: [
    GoRoute(
      path: '/learn',
      builder: (context, state) => const Scaffold(body: Text('Learn page')),
    ),
    GoRoute(
      path: '/literacy/who',
      builder: (context, state) => const Scaffold(body: Text('Who page')),
    ),
    GoRoute(
      path: BasicsCheckScreen.path,
      builder: (context, state) =>
          const Scaffold(body: Text('Basics check page')),
    ),
    GoRoute(
      path: WhatDoYouWantScreen.path,
      builder: (context, state) => const WhatDoYouWantScreen(),
    ),
    GoRoute(
      path: '/literacy',
      builder: (context, state) => FoundationalLiteracyScreen(
        openTile: state.uri.queryParameters['open'],
      ),
    ),
    for (final path in ['/domains', '/milestones'])
      GoRoute(
        path: path,
        builder: (context, state) =>
            Scaffold(body: Text('Opened ${state.uri}')),
      ),
  ],
);

Map<String, Object> _firstTryDone() => {
  for (final track in PreReaderTrack.values)
    FoundationalLiteracyScreen.firstTryDoneKey(track): true,
};

/// "What do you want to do?" and "the basics first, then your goal" inside
/// the pictures path (figure-it-out plan §13.2, FIO-5).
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
    bool on = true,
    PreReaderTrack track = PreReaderTrack.adult,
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
          goalFinderEnabledProvider.overrideWithValue(on),
          siteFeatureSnapshotPendingProvider.overrideWithValue(false),
          preReaderAudioServiceProvider.overrideWithValue(speech),
          picturePathSoundsProvider.overrideWithValue(sounds),
          preReaderProvider.overrideWith(
            (ref) => PreReaderNotifier(
              audioService: speech,
              initialProfile: PreReaderProfile(enabled: true, track: track),
            ),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  /// Everything listed is on screen: nothing to scroll to.
  void expectAllOnScreen(WidgetTester tester, List<String> keys, Size size) {
    for (final key in keys) {
      final rect = tester.getRect(find.byKey(Key(key)));
      expect(rect.bottom, lessThanOrEqualTo(size.height), reason: key);
      expect(rect.right, lessThanOrEqualTo(size.width), reason: key);
      expect(rect.height, greaterThanOrEqualTo(64), reason: key);
    }
  }

  for (final (name, size) in [
    ('phone', const Size(375, 667)),
    ('desktop', const Size(1280, 900)),
  ]) {
    group('at $name width', () {
      testWidgets('My goal is first on More; the question is spoken, three '
          'pictures a page and More, nothing to scroll', (tester) async {
        final r = await pump(tester, size: size);
        await tap(tester, 'literacy-more');
        expect(find.byKey(const Key('literacy-tile-want')), findsOneWidget);
        expect(find.text(PictureGoalWords.tileLabel), findsOneWidget);

        await tap(tester, 'literacy-tile-speak-want');
        expect(speech.spoken.last, PictureGoalWords.tileSpoken);

        await tap(tester, 'literacy-tile-want');
        expect(r.state.uri.path, WhatDoYouWantScreen.path);
        expect(speech.spoken.last, PictureGoalWords.question);
        expectAllOnScreen(tester, [
          'literacy-tile-goal-drive',
          'literacy-tile-goal-money',
          'literacy-tile-goal-health',
          'literacy-more',
        ], size);
        // Only the short labels under the pictures, for helpers.
        for (final label in ['Drive', 'Money', 'Health', 'More']) {
          expect(find.text(label), findsOneWidget);
        }

        await tap(tester, 'literacy-tile-speak-goal-drive');
        expect(speech.spoken.last, 'Driving: road signs and the driving test.');

        await tap(tester, 'literacy-more');
        expect(speech.spoken.last, PictureGoalWords.question);
        expectAllOnScreen(tester, [
          'literacy-tile-goal-cook',
          'literacy-tile-goal-care',
          'literacy-tile-goal-my-child',
          'literacy-more',
        ], size);

        await tap(tester, 'literacy-more');
        expectAllOnScreen(tester, [
          'literacy-tile-goal-forms',
          'literacy-tile-goal-work-safety',
        ], size);
        expect(find.byKey(const Key('literacy-more')), findsNothing);

        // Back goes back page by page, then to the start screen.
        await tap(tester, 'want-back');
        expect(
          find.byKey(const Key('literacy-tile-goal-cook')),
          findsOneWidget,
        );
        await tap(tester, 'want-back');
        expect(
          find.byKey(const Key('literacy-tile-goal-drive')),
          findsOneWidget,
        );
        await tap(tester, 'want-back');
        expect(r.state.uri.path, '/literacy');
        expect(sounds.played, everyElement('tap'));
      });

      testWidgets('a goal that needs reading: the book first and filled, '
          'then the goal; the book opens Letters, and the start screen shows '
          'both as steps 1 and 2', (tester) async {
        final r = await pump(tester, initial: '/literacy/want', size: size);
        await tap(tester, 'literacy-tile-goal-drive');
        final drive = pictureGoalById('drive')!;
        expect(speech.spoken.last, PictureGoalWords.basicsFirst(drive));

        final book = tester.getRect(find.byKey(const Key('want-basics')));
        final goal = tester.getRect(find.byKey(const Key('want-goal')));
        final arrow = tester.getRect(find.byKey(const Key('want-arrow')));
        expect(book.right, lessThanOrEqualTo(arrow.left));
        expect(arrow.right, lessThanOrEqualTo(goal.left));
        expect(book.bottom, lessThanOrEqualTo(size.height));
        expect(goal.bottom, lessThanOrEqualTo(size.height));
        expect(book.height, greaterThanOrEqualTo(64));
        expect(
          find.descendant(
            of: find.byKey(const Key('want-basics')),
            matching: find.byKey(const Key('literacy-step-1')),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('want-goal')),
            matching: find.byKey(const Key('literacy-step-2')),
          ),
          findsOneWidget,
        );

        await tap(tester, 'want-basics-speak');
        expect(speech.spoken.last, PictureGoalWords.basicsSpoken);
        await tap(tester, 'want-goal-speak');
        expect(speech.spoken.last, drive.spokenName);

        // Back undoes the choice.
        await tap(tester, 'want-back');
        expect(find.byKey(const Key('want-basics')), findsNothing);
        await tap(tester, 'literacy-tile-goal-drive');

        await tap(tester, 'want-basics');
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString(PictureGoalNotifier.key), 'drive');
        expect(r.state.uri.toString(), '/literacy?open=basics');
        expect(
          find.byKey(const Key('literacy-current-letter')),
          findsOneWidget,
        );

        await tap(tester, 'literacy-back');
        expect(find.byKey(const Key('literacy-tile-carry-on')), findsOneWidget);
        expect(find.byKey(const Key('literacy-tile-goal')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('literacy-tile-carry-on')),
            matching: find.byKey(const Key('literacy-step-1')),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('literacy-tile-goal')),
            matching: find.byKey(const Key('literacy-step-2')),
          ),
          findsOneWidget,
        );
        expect(speech.spoken.last, PictureGoalWords.startScreen(drive));
        expectAllOnScreen(tester, [
          'literacy-tile-carry-on',
          'literacy-tile-goal',
          'literacy-more',
        ], size);

        // The goal stays one tap away: it opens its page.
        await tap(tester, 'literacy-tile-goal');
        expect(r.state.uri.toString(), '/milestones?category=driver');
      });

      testWidgets('a goal that works without reading says so, comes first '
          'and is filled; it opens its page from the start screen', (
        tester,
      ) async {
        final r = await pump(tester, initial: '/literacy/want', size: size);
        await tap(tester, 'literacy-tile-goal-money');
        final money = pictureGoalById('money')!;
        expect(speech.spoken.last, PictureGoalWords.basicsFirst(money));
        final book = tester.getRect(find.byKey(const Key('want-basics')));
        final goal = tester.getRect(find.byKey(const Key('want-goal')));
        expect(goal.right, lessThanOrEqualTo(book.left));

        await tap(tester, 'want-goal');
        expect(r.state.uri.toString(), '/domains?category=cash');
        r.pop();
        await tester.pumpAndSettle();
        expect(r.state.uri.path, '/literacy');
        expect(
          find.descendant(
            of: find.byKey(const Key('literacy-tile-goal')),
            matching: find.byKey(const Key('literacy-step-1')),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('literacy-tile-letters')),
            matching: find.byKey(const Key('literacy-step-2')),
          ),
          findsOneWidget,
        );
        // The goal is not "Carry on": the basics stay next to it.
        expect(find.byKey(const Key('literacy-tile-carry-on')), findsNothing);
      });
    });
  }

  testWidgets('"Help my child" opens Stories inside the path', (tester) async {
    // Desktop width: the story reader's controls overflow a 375 px phone
    // (a known issue of the story reader, not of this page).
    await pump(tester, initial: '/literacy/want', size: const Size(1280, 900));
    await tap(tester, 'literacy-more');
    await tap(tester, 'literacy-tile-goal-my-child');
    await tap(tester, 'want-goal');
    expect(speech.spoken.last, 'Stories. To hear a line, tap the play button.');
  });

  testWidgets('the first try still comes first', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pump(tester, initial: '/literacy/want');
    await tap(tester, 'literacy-tile-goal-health');
    await tap(tester, 'want-basics');
    expect(find.byType(FirstTryPage), findsOneWidget);
  });

  testWidgets('from the start screen: My goal asks first, the first try '
      'comes before the basics, and Back shows steps 1 and 2', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final r = await pump(tester);
    await tap(tester, 'literacy-more');
    await tap(tester, 'literacy-tile-want');
    // The goal question is not an activity: no first try in front of it.
    expect(find.byType(FirstTryPage), findsNothing);
    expect(r.state.uri.path, WhatDoYouWantScreen.path);

    await tap(tester, 'literacy-tile-goal-drive');
    await tap(tester, 'want-basics');
    // Back on the page underneath: it opens the basics, not More.
    expect(r.state.uri.toString(), '/literacy');
    expect(find.byType(FirstTryPage), findsOneWidget);
    await tap(tester, 'first-try-picture');
    await tap(tester, 'first-try-go-on');
    expect(find.byKey(const Key('literacy-current-letter')), findsOneWidget);

    await tap(tester, 'literacy-back');
    expect(find.byKey(const Key('literacy-more')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('literacy-tile-carry-on')),
        matching: find.byKey(const Key('literacy-step-1')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('literacy-tile-goal')),
        matching: find.byKey(const Key('literacy-step-2')),
      ),
      findsOneWidget,
    );

    // The same answer again opens it again.
    await tap(tester, 'literacy-more');
    await tap(tester, 'literacy-tile-want');
    await tap(tester, 'literacy-tile-goal-drive');
    await tap(tester, 'want-basics');
    expect(find.byType(FirstTryPage), findsNothing);
    expect(find.byKey(const Key('literacy-current-letter')), findsOneWidget);
  });

  testWidgets('the helper menu takes the goal off the start screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      ..._firstTryDone(),
      PictureGoalNotifier.key: 'cook',
    });
    await pump(tester);
    expect(find.byKey(const Key('literacy-tile-goal')), findsOneWidget);
    expect(
      speech.spoken.first,
      PictureGoalWords.startScreen(pictureGoalById('cook')!),
    );
    await tap(tester, 'literacy-helper-menu');
    await tap(tester, 'literacy-remove-goal');
    expect(find.byKey(const Key('literacy-tile-goal')), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(PictureGoalNotifier.key), isNull);
  });

  testWidgets('switch off: no My goal, no goal picture, and the question '
      'goes back to the start screen', (tester) async {
    SharedPreferences.setMockInitialValues({
      ..._firstTryDone(),
      PictureGoalNotifier.key: 'drive',
    });
    final r = await pump(tester, on: false);
    expect(find.byKey(const Key('literacy-tile-goal')), findsNothing);
    expect(find.byKey(const Key('literacy-step-1')), findsNothing);
    expect(speech.spoken.first, FoundationalLiteracyScreen.startPrompt);
    await tap(tester, 'literacy-more');
    expect(find.byKey(const Key('literacy-tile-want')), findsNothing);
    expect(find.byKey(const Key('literacy-tile-basics-check')), findsNothing);
    r.go(WhatDoYouWantScreen.path);
    await tester.pumpAndSettle();
    expect(r.state.uri.path, '/literacy');
    expect(find.byKey(const Key('literacy-tile-goal-drive')), findsNothing);
  });

  for (final track in PreReaderTrack.values) {
    for (final (name, size) in [
      ('phone', const Size(375, 667)),
      ('desktop', const Size(1280, 900)),
    ]) {
      testWidgets('${track.name} at $name width: The basics on More opens the '
          'basics check, with nothing to scroll', (tester) async {
        SharedPreferences.setMockInitialValues({
          ..._firstTryDone(),
          PictureGoalNotifier.key: 'drive',
        });
        final r = await pump(tester, track: track, size: size);
        await tap(tester, 'literacy-more');
        final more = tester.allWidgets
            .map((w) => w.key)
            .whereType<ValueKey<String>>()
            .map((k) => k.value)
            .where(
              (k) => k.startsWith('literacy-tile-') && !k.contains('speak'),
            )
            .toList();
        expect(more, contains('literacy-tile-basics-check'));
        expectAllOnScreen(tester, more, size);

        await tap(tester, 'literacy-tile-speak-basics-check');
        expect(
          speech.spoken.last,
          'Pictures and sound: letters, sounds and numbers.',
        );
        await tap(tester, 'literacy-tile-basics-check');
        expect(r.state.uri.path, BasicsCheckScreen.path);
      });
    }
  }

  testWidgets('a child is learning: the question is skipped', (tester) async {
    SharedPreferences.setMockInitialValues({
      ..._firstTryDone(),
      PictureGoalNotifier.key: 'drive',
    });
    final r = await pump(tester, track: PreReaderTrack.youth);
    expect(find.byKey(const Key('literacy-tile-goal')), findsNothing);
    await tap(tester, 'literacy-more');
    expect(find.byKey(const Key('literacy-tile-want')), findsNothing);
    r.go(WhatDoYouWantScreen.path);
    await tester.pumpAndSettle();
    expect(r.state.uri.path, '/literacy');
  });
}
