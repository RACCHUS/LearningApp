import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/assessment/diagnostic_assessment.dart';
import 'package:learning_pwa/models/curriculum_node.dart';
import 'package:learning_pwa/models/goal_finder/basics_check.dart';
import 'package:learning_pwa/models/goal_finder/figure_it_out_start.dart';
import 'package:learning_pwa/models/goal_finder/interest_quiz.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/canonical_taxonomy_provider.dart';
import 'package:learning_pwa/providers/diagnostic_assessment_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/job_finder_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/screens/learn/figure_it_out_screen.dart';
import 'package:learning_pwa/screens/learn/interest_quiz_screen.dart';
import 'package:learning_pwa/screens/learn/self_check_screen.dart';
import 'package:learning_pwa/screens/literacy/basics_check_screen.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/services/pre_reader_audio_service.dart';
import 'package:learning_pwa/widgets/goal_finder/our_check_frame.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Speech extends PreReaderAudioService {
  final List<String> spoken = [];

  @override
  Future<void> speak(
    String text, {
    PreReaderTrack track = PreReaderTrack.adult,
    double? customRate,
  }) async => spoken.add(text);

  @override
  Future<void> stop() async {}
}

class _Sounds extends PicturePathSounds {
  int taps = 0;

  @override
  void tap() => taps++;

  @override
  void right() {}

  @override
  void tryAgain() {}
}

/// Read once, outside the test clock.
final _questionMap = File(
  'content/figure_it_out/question_map.json',
).readAsStringSync();

const _jobsJson = '''
{"release": "O*NET 31.0", "credit": "O*NET credit line", "skills": ["Speaking"],
 "jobs": [
  {"code": "15-1252.00", "title": "Software Developers", "skills": [0],
   "tasks": ["Write programs."]},
  {"code": "43-9021.00", "title": "Data Entry Keyers", "skills": [0],
   "tasks": []}
 ]}
''';

const _finderJson = '''
{"release": "O*NET 31.0", "credit": "O*NET credit line",
 "interest_areas": ["Realistic", "Investigative", "Artistic", "Social",
                    "Enterprising", "Conventional"],
 "jobs": [
  {"code": "15-1252.00", "zone": 4, "interests": [2, 7, 3, 1, 2, 5],
   "names": []},
  {"code": "43-9021.00", "zone": 2, "interests": [1, 2, 1, 1, 1, 7],
   "names": []}
 ]}
''';

final _goal = LearningTarget(
  id: 'clep-algebra',
  targetType: TargetType.standardizedExam,
  title: 'CLEP College Algebra',
  slug: 'clep-algebra',
  isOfficial: true,
  isPublic: true,
  createdAt: DateTime(2026, 12, 10),
  updatedAt: DateTime(2026, 12, 10),
);

CurriculumNode _node(
  String id,
  String title, {
  String? parent,
  int order = 0,
}) => CurriculumNode(
  id: id,
  targetVersionId: 'v1',
  parentId: parent,
  nodeType: parent == null ? 'domain' : 'objective',
  title: title,
  sortOrder: order,
  createdAt: DateTime(2026, 12, 10),
  updatedAt: DateTime(2026, 12, 10),
);

const _phone = Size(375, 667);
const _desktop = Size(1280, 900);

/// Our own checks (figure-it-out plan §10, FIO-11): the quick interest
/// quiz, the "Can you do this?" list and the basics check, at phone and
/// desktop width, behind learning.goal_finder.
void main() {
  late _Speech speech;
  late _Sounds sounds;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    speech = _Speech();
    sounds = _Sounds();
  });

  List<Override> overrides({
    bool on = true,
    bool diagnostic = false,
    PreReaderTrack track = PreReaderTrack.adult,
  }) => [
    goalFinderEnabledProvider.overrideWithValue(on),
    authProvider.overrideWith((ref) => _Auth(AuthInitial())),
    questionMapLoaderProvider.overrideWithValue(() async => _questionMap),
    onetJobWordsLoaderProvider.overrideWithValue(() async => _jobsJson),
    jobFinderLoaderProvider.overrideWithValue(() async => _finderJson),
    targetIdsWithContentProvider.overrideWith((ref) async => {_goal.id}),
    targetDetailProvider.overrideWith(
      (ref, id) async => id == _goal.id ? _goal : null,
    ),
    targetVersionProvider.overrideWith(
      (ref, id) async => TargetVersion(
        id: 'v1',
        targetId: id,
        versionCode: '2026-R1',
        status: TargetVersionStatus.published,
        createdAt: DateTime(2026, 12, 10),
        updatedAt: DateTime(2026, 12, 10),
      ),
    ),
    targetCurriculumNodesProvider.overrideWith(
      (ref, versionId) async => [
        _node('t1', 'Equations', order: 1),
        _node('a', 'Solve linear equations', parent: 't1', order: 1),
        _node('b', 'Solve quadratic equations', parent: 't1', order: 2),
        _node('t2', 'Functions', order: 2),
        _node('c', 'Graph a function', parent: 't2', order: 1),
      ],
    ),
    diagnosticAvailabilityProvider.overrideWith(
      (ref, key) async => DiagnosticAvailability(
        targetVersionId: key.targetVersionId,
        isPublishedVersion: true,
        availableItemCount: diagnostic ? 20 : 0,
        representedConceptCount: diagnostic ? 6 : 0,
        minimumItemCount: 8,
        minimumConceptCount: 3,
      ),
    ),
    catalogClustersProvider.overrideWith((ref) async => const []),
    schoolsProgramsEnabledProvider.overrideWithValue(false),
    pathwayDirectoryEnabledProvider.overrideWithValue(false),
    preReaderAudioServiceProvider.overrideWithValue(speech),
    picturePathSoundsProvider.overrideWithValue(sounds),
    preReaderProvider.overrideWith(
      (ref) => PreReaderNotifier(
        audioService: speech,
        initialProfile: PreReaderProfile(
          enabled: true,
          track: track,
          autoSpeakScreens: true,
        ),
      ),
    ),
  ];

  GoRouter router(String at) => GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/figure-it-out',
        builder: (context, state) => FigureItOutScreen(
          start: FigureItOutStart.fromQuery(state.uri.queryParameters),
        ),
      ),
      GoRoute(
        path: '/figure-it-out/quiz',
        builder: (context, state) => InterestQuizScreen(
          who: QuizFor.parse(state.uri.queryParameters['who']),
        ),
      ),
      GoRoute(
        path: '/figure-it-out/self-check/:targetId',
        builder: (context, state) =>
            SelfCheckScreen(targetId: state.pathParameters['targetId']!),
      ),
      GoRoute(
        path: BasicsCheckScreen.path,
        builder: (context, state) => const BasicsCheckScreen(),
      ),
      for (final path in [
        '/learn',
        '/library',
        '/literacy',
        '/target/:id',
        '/target/:id/diagnostic/:version',
        '/taxonomy/occupation/:code',
      ])
        GoRoute(
          path: path,
          builder: (context, state) =>
              Scaffold(body: Text('Opened ${state.uri}')),
        ),
    ],
  );

  Future<GoRouter> pump(
    WidgetTester tester,
    String at, {
    Size size = _desktop,
    bool on = true,
    bool diagnostic = false,
    PreReaderTrack track = PreReaderTrack.adult,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = router(at);
    addTearDown(r.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(on: on, diagnostic: diagnostic, track: track),
        child: MaterialApp.router(routerConfig: r),
      ),
    );
    await tester.pumpAndSettle();
    return r;
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Answers every quiz item: [liked] scales "I'd love it", the rest
  /// "Not at all".
  Future<void> answerQuiz(WidgetTester tester, Set<OrvisArea> liked) async {
    for (final item in quizItems) {
      expect(find.text(item.text), findsOneWidget);
      await tap(tester, 'quiz-face-${liked.contains(item.area) ? 5 : 1}');
    }
  }

  group('the quick interest quiz', () {
    for (final (name, size) in [('phone', _phone), ('desktop', _desktop)]) {
      testWidgets('at $name width: a quick guide, 24 faces, then what you '
          'seem to like and jobs that fit', (tester) async {
        await pump(tester, '/figure-it-out/quiz', size: size);
        expect(find.byKey(const Key('quiz-intro')), findsOneWidget);
        expect(find.text('A quick guide, not a test'), findsOneWidget);
        expect(
          find.textContaining('Oregon Vocational Interest'),
          findsOneWidget,
        );
        expect(find.byType(HelpAction), findsOneWidget);
        await tap(tester, 'quiz-start');
        expect(find.text('1 of 24'), findsOneWidget);
        expect(find.text('Would you like to'), findsOneWidget);

        // Hear it: says the question, only when asked.
        expect(speech.spoken, isEmpty);
        await tap(tester, 'quiz-hear');
        expect(speech.spoken.single, quizItems.first.spoken());

        await answerQuiz(tester, {OrvisArea.analysis, OrvisArea.organization});
        expect(tester.takeException(), isNull);
        expect(find.text('What you seem to like'), findsOneWidget);
        expect(find.byKey(const Key('quiz-area-analysis')), findsOneWidget);
        expect(find.byKey(const Key('quiz-area-organization')), findsOneWidget);
        expect(find.byKey(const Key('quiz-area-altruism')), findsNothing);
        expect(find.text('Jobs that fit these'), findsOneWidget);
        expect(find.byKey(const Key('quiz-job-43-9021.00')), findsOneWidget);
        expect(find.text('O*NET credit line'), findsOneWidget);
        expect(find.byKey(const Key('quiz-use')), findsOneWidget);
        // Nothing is ever shown as a score.
        expect(find.textContaining('%'), findsNothing);
      });
    }

    testWidgets('Back goes to the last question; Skip leaves it out', (
      tester,
    ) async {
      await pump(tester, '/figure-it-out/quiz', size: _phone);
      await tap(tester, 'quiz-start');
      await tap(tester, 'quiz-skip');
      expect(find.text('2 of 24'), findsOneWidget);
      await tap(tester, 'our-check-back');
      expect(find.text('1 of 24'), findsOneWidget);
      await tap(tester, 'our-check-back');
      expect(find.byKey(const Key('quiz-intro')), findsOneWidget);
    });

    testWidgets('nothing above "Not sure": no guess, pick the pictures '
        'yourself', (tester) async {
      await pump(tester, '/figure-it-out/quiz');
      await tap(tester, 'quiz-start');
      for (var i = 0; i < quizItems.length; i++) {
        await tap(tester, 'quiz-face-3');
      }
      expect(find.byKey(const Key('quiz-result-nothing')), findsOneWidget);
      expect(find.byKey(const Key('quiz-use')), findsNothing);
      expect(find.byKey(const Key('quiz-pick-myself')), findsOneWidget);
    });

    testWidgets('for a child: "Would they like to", and no jobs', (
      tester,
    ) async {
      await pump(tester, '/figure-it-out/quiz?who=child');
      await tap(tester, 'quiz-start');
      expect(find.text('Would they like to'), findsOneWidget);
      await answerQuiz(tester, {OrvisArea.analysis});
      expect(find.text('What they seem to like'), findsOneWidget);
      expect(find.text('Jobs that fit these'), findsNothing);
      expect(find.byKey(const Key('quiz-job-15-1252.00')), findsNothing);
    });

    testWidgets('switch off: only Library', (tester) async {
      await pump(tester, '/figure-it-out/quiz', on: false);
      expect(find.text(OurCheckFrame.offText), findsOneWidget);
      expect(find.byKey(const Key('quiz-start')), findsNothing);
    });

    for (final (name, size) in [('phone', _phone), ('desktop', _desktop)]) {
      testWidgets('at $name width, from "What do you enjoy?": the quiz picks '
          'the tiles and the learner still presses Continue', (tester) async {
        await pump(tester, '/figure-it-out', size: size);
        await tap(tester, 'figure-answer-no_idea');
        expect(find.text('What do you enjoy?'), findsOneWidget);
        await tap(tester, 'figure-quiz');
        await tap(tester, 'quiz-start');
        await answerQuiz(tester, {OrvisArea.adventure, OrvisArea.altruism});
        await tap(tester, 'quiz-use');

        expect(find.text('What do you enjoy?'), findsOneWidget);
        final semantics = tester.ensureSemantics();
        for (final id in ['sports_fitness', 'nature_animals', 'caring']) {
          expect(
            tester.getSemantics(find.byKey(Key('figure-tile-$id'))),
            containsSemantics(isSelected: true),
            reason: id,
          );
        }
        expect(
          tester.getSemantics(find.byKey(const Key('figure-tile-computers'))),
          containsSemantics(isSelected: false),
        );
        semantics.dispose();
        await tap(tester, 'figure-continue');
        expect(find.text("What's it for?"), findsOneWidget);
      });
    }

    testWidgets('one-tile questions don\'t offer it', (tester) async {
      await pump(tester, '/figure-it-out');
      await tap(tester, 'figure-answer-know_area');
      expect(find.text('Which area?'), findsOneWidget);
      expect(find.byKey(const Key('figure-quiz')), findsNothing);
    });
  });

  group('"Can you do this?"', () {
    for (final (name, size) in [('phone', _phone), ('desktop', _desktop)]) {
      testWidgets('at $name width: tick the outline, then where to start', (
        tester,
      ) async {
        await pump(
          tester,
          '/figure-it-out/self-check/clep-algebra',
          size: size,
        );
        expect(find.text('CLEP College Algebra'), findsOneWidget);
        expect(find.text('Equations'), findsOneWidget);
        expect(find.text('Graph a function'), findsOneWidget);
        expect(find.byKey(const Key('self-check-diagnostic')), findsNothing);

        await tap(tester, 'self-check-a-yes');
        await tap(tester, 'self-check-b-yes');
        await tap(tester, 'self-check-c-notYet');
        await tap(tester, 'self-check-done');
        expect(tester.takeException(), isNull);
        expect(find.text('Start with'), findsOneWidget);
        expect(find.byKey(const Key('self-check-start')), findsOneWidget);
        expect(find.text('Functions'), findsWidgets);
        expect(find.text('You said you can do 2 of 3.'), findsOneWidget);
        expect(find.text('• Equations'), findsOneWidget);

        await tap(tester, 'self-check-change');
        expect(find.byKey(const Key('self-check-done')), findsOneWidget);
        await tap(tester, 'self-check-done');
        await tap(tester, 'self-check-open-goal');
        expect(find.text('Opened /target/clep-algebra'), findsOneWidget);
      });
    }

    testWidgets('a goal with a short check offers it first', (tester) async {
      await pump(
        tester,
        '/figure-it-out/self-check/clep-algebra',
        diagnostic: true,
      );
      await tap(tester, 'self-check-diagnostic');
      expect(
        find.text('Opened /target/clep-algebra/diagnostic/v1'),
        findsOneWidget,
      );
    });

    testWidgets('switch off: only Library', (tester) async {
      await pump(tester, '/figure-it-out/self-check/clep-algebra', on: false);
      expect(find.text(OurCheckFrame.offText), findsOneWidget);
      expect(find.text('Equations'), findsNothing);
    });
  });

  group('the basics check', () {
    Future<void> answer(WidgetTester tester, {required bool right}) async {
      for (final item in basicsItemsFor(PreReaderTrack.adult)) {
        final r = item.choices.indexWhere((c) => c.right);
        await tap(tester, 'basics-choice-${right ? r : (r + 1) % 3}');
      }
    }

    for (final (name, size) in [('phone', _phone), ('desktop', _desktop)]) {
      testWidgets('at $name width: nine spoken picture questions with '
          'nothing to scroll, then the book first', (tester) async {
        await pump(tester, BasicsCheckScreen.path, size: size);
        // Spoken on arrival: the tap that opened the pictures path let the
        // browser speak.
        expect(speech.spoken.first, contains('mmm'));
        expect(find.byType(Scrollable), findsNothing);
        expect(find.byKey(const Key('basics-progress')), findsOneWidget);
        for (var i = 0; i < 3; i++) {
          final box = tester.getSize(find.byKey(Key('basics-choice-$i')));
          expect(box.height, greaterThanOrEqualTo(64));
        }
        expect(
          find.textContaining('test'),
          findsOneWidget,
          reason: 'only the helper line: "It is not a test."',
        );

        await answer(tester, right: false);
        expect(tester.takeException(), isNull);
        expect(sounds.taps, 9);
        expect(find.byKey(const Key('basics-start-book')), findsOneWidget);
        expect(speech.spoken.last, BasicsCheckScreen.startText);
        expect(
          find.textContaining(RegExp('level|score', caseSensitive: false)),
          findsNothing,
        );
        await tap(tester, 'basics-start-book');
        expect(find.text('Opened /literacy'), findsOneWidget);
      });
    }

    testWidgets('all right: carry on', (tester) async {
      await pump(tester, BasicsCheckScreen.path, size: _phone);
      await answer(tester, right: true);
      expect(find.byKey(const Key('basics-carry-on')), findsOneWidget);
      expect(find.byKey(const Key('basics-start-book')), findsNothing);
      expect(speech.spoken.last, BasicsCheckScreen.carryOnText);
    });

    testWidgets('only numbers missed: a helper line to the Prealgebra short '
        'check', (tester) async {
      await pump(tester, BasicsCheckScreen.path, size: _phone);
      for (final item in basicsItemsFor(PreReaderTrack.adult)) {
        final r = item.choices.indexWhere((c) => c.right);
        final wrong = item.area == BasicsArea.numbers;
        await tap(tester, 'basics-choice-${wrong ? (r + 1) % 3 : r}');
      }
      expect(find.byKey(const Key('basics-carry-on')), findsOneWidget);
      await tester.tap(find.text(BasicsCheckScreen.numbersHelperLine));
      await tester.pumpAndSettle();
      expect(find.text('Opened /library?search=Prealgebra'), findsOneWidget);
    });

    testWidgets('a child sees the youth pictures and no helper link out', (
      tester,
    ) async {
      await pump(
        tester,
        BasicsCheckScreen.path,
        size: _phone,
        track: PreReaderTrack.youth,
      );
      expect(find.text('🐵'), findsOneWidget);
      for (final item in basicsItemsFor(PreReaderTrack.youth)) {
        final r = item.choices.indexWhere((c) => c.right);
        final wrong = item.area == BasicsArea.numbers;
        await tap(tester, 'basics-choice-${wrong ? (r + 1) % 3 : r}');
      }
      expect(find.text(BasicsCheckScreen.numbersHelperLine), findsNothing);
    });

    testWidgets('Back undoes the last tap', (tester) async {
      await pump(tester, BasicsCheckScreen.path, size: _phone);
      await tap(tester, 'basics-choice-0');
      await tap(tester, 'basics-back');
      expect(speech.spoken.last, contains('mmm'));
      expect(find.text('💵'), findsOneWidget);
    });

    testWidgets('switch off: back to the pictures path', (tester) async {
      await pump(tester, BasicsCheckScreen.path, on: false);
      expect(find.text('Opened /literacy'), findsOneWidget);
    });
  });
}
