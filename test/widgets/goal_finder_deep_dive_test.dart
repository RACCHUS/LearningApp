import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/deep_dive.dart';
import 'package:learning_pwa/models/goal_finder/figure_it_out_start.dart';
import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/pending_hand_off.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/models/goal_finder/saved_plan.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/canonical_taxonomy_provider.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/goal_finder/deep_dive_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/job_finder_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/providers/taxonomy_provider.dart'
    show targetCrosswalkOccupationsProvider;
import 'package:learning_pwa/screens/learn/figure_it_out_screen.dart';
import 'package:learning_pwa/screens/learn/your_plans_screen.dart';
import 'package:learning_pwa/services/goal_finder/pending_hand_off_store.dart';
import 'package:learning_pwa/services/goal_finder/saved_plan_store.dart';
import 'package:learning_pwa/widgets/goal_finder/deep_dive_flow.dart';
import 'package:learning_pwa/widgets/goal_finder/pending_hand_off_note.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Read once, outside the test clock.
final _questionMap = File(
  'content/figure_it_out/question_map.json',
).readAsStringSync();

const _jobsJson = '''
{"release": "O*NET 31.0", "credit": "O*NET credit line", "skills": ["Speaking"],
 "jobs": [
  {"code": "29-1141.00", "title": "Registered Nurses", "skills": [0],
   "tasks": ["Record patients' medical information."]},
  {"code": "47-2111.00", "title": "Electricians", "skills": [0],
   "tasks": ["Install wiring."]},
  {"code": "15-1252.00", "title": "Software Developers", "skills": [0],
   "tasks": ["Write programs."]}
 ]}
''';

const _finderJson = '''
{"release": "O*NET 31.0", "credit": "O*NET credit line",
 "interest_areas": ["Realistic", "Investigative", "Artistic", "Social",
                    "Enterprising", "Conventional"],
 "jobs": [
  {"code": "29-1141.00", "zone": 4, "interests": [2, 4, 1, 6, 2, 4],
   "names": ["Staff Nurse", "RN"]},
  {"code": "47-2111.00", "zone": 3, "interests": [7, 3, 1, 1, 2, 3],
   "names": ["Wireman"]},
  {"code": "15-1252.00", "zone": 4, "interests": [2, 7, 2, 1, 2, 5],
   "names": ["Coder"]}
 ]}
''';

final _algebra = LearningTarget(
  id: 'clep-algebra',
  targetType: TargetType.standardizedExam,
  title: 'CLEP College Algebra',
  slug: 'clep-algebra',
  isOfficial: true,
  isPublic: true,
  createdAt: DateTime(2026, 12, 10),
  updatedAt: DateTime(2026, 12, 10),
);

/// Help me dig into this, the hand-off cards and the four ways back
/// (figure-it-out plan §4, FIO-4), behind learning.goal_finder.
void main() {
  late List<Uri> launched;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    launched = [];
  });

  List<Override> overrides({bool on = true}) => [
    goalFinderEnabledProvider.overrideWithValue(on),
    authProvider.overrideWith((ref) => _Auth(AuthInitial())),
    questionMapLoaderProvider.overrideWithValue(() async => _questionMap),
    onetJobWordsLoaderProvider.overrideWithValue(() async => _jobsJson),
    jobFinderLoaderProvider.overrideWithValue(() async => _finderJson),
    targetsListProvider.overrideWith((ref, args) async {
      final q = args.search?.toLowerCase();
      return [
        if (q == null || _algebra.title.toLowerCase().contains(q)) _algebra,
      ];
    }),
    targetIdsWithContentProvider.overrideWith((ref) async => {'clep-algebra'}),
    targetDetailProvider.overrideWith(
      (ref, id) async => id == _algebra.id ? _algebra : null,
    ),
    targetVersionProvider.overrideWith((ref, id) async => null),
    catalogClustersProvider.overrideWith((ref) async => const []),
    targetCrosswalkOccupationsProvider.overrideWith((ref, id) async => []),
    schoolsProgramsEnabledProvider.overrideWithValue(false),
    pathwayDirectoryEnabledProvider.overrideWithValue(false),
    contentFreshnessLabelsEnabledProvider.overrideWithValue(true),
    freshnessTodayProvider.overrideWithValue(DateTime(2026, 12, 10)),
    handOffLauncherProvider.overrideWithValue((uri) async {
      launched.add(uri);
      return true;
    }),
  ];

  GoRouter router(String at) => GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/learn',
        builder: (context, state) => const Scaffold(
          body: Column(children: [Text('Learn page'), PendingHandOffNote()]),
        ),
      ),
      GoRoute(
        path: '/figure-it-out',
        builder: (context, state) => FigureItOutScreen(
          start: FigureItOutStart.fromQuery(state.uri.queryParameters),
        ),
      ),
      GoRoute(
        path: '/your-plans',
        builder: (context, state) => const YourPlansScreen(),
      ),
      // FIO-11's own checks: the quiz gives back two tiles.
      GoRoute(
        path: '/figure-it-out/quiz',
        builder: (context, state) => Scaffold(
          body: TextButton(
            onPressed: () => context.pop(['caring', 'teaching_kids']),
            child: Text('Quiz ${state.uri.query}'),
          ),
        ),
      ),
      for (final path in [
        '/figure-it-out/self-check/:targetId',
        '/library',
        '/target/:id',
        '/taxonomy/occupation/:code',
        '/create-lesson',
      ])
        GoRoute(
          path: path,
          builder: (context, state) =>
              Scaffold(body: Text('Opened ${state.uri}')),
        ),
    ],
  );

  Future<GoRouter> pump(
    WidgetTester tester, {
    Size size = const Size(1280, 1000),
    bool on = true,
    String at = '/figure-it-out',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = router(at);
    addTearDown(r.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(on: on),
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

  Future<PendingHandOff?> pending() async => PendingHandOffStore(
    SavedPlanStore.guestOwner,
    prefs: await SharedPreferences.getInstance(),
  ).read();

  /// "I have no idea yet", computers, a job: at the directions.
  Future<void> toDirections(WidgetTester tester) async {
    await tap(tester, 'figure-answer-no_idea');
    await tap(tester, 'figure-tile-computers');
    await tap(tester, 'figure-continue');
    await tap(tester, 'figure-answer-job');
    expect(find.text('Which of these sounds right?'), findsOneWidget);
  }

  for (final (name, size) in [
    ('phone', const Size(390, 844)),
    ('desktop', const Size(1280, 1000)),
  ]) {
    testWidgets('$name: not sure of the directions, the Interest Profiler, '
        'and back by tapping the top areas', (tester) async {
      await pump(tester, size: size);
      await toDirections(tester);
      await tap(tester, 'figure-not-sure');

      expect(find.text("Not sure? That's fine."), findsOneWidget);
      expect(find.byKey(const Key('dig-best')), findsOneWidget);
      expect(
        find.byKey(const Key('dig-keep-going')),
        findsNothing,
        reason: 'here "Not sure" only ends the run: the best options do',
      );
      await tap(tester, 'dig-in');
      expect(find.text('What are you unsure about?'), findsOneWidget);
      expect(find.byKey(const Key('dig-topic-suits_me')), findsOneWidget);
      expect(find.byKey(const Key('dig-topic-job_real')), findsOneWidget);
      expect(
        find.byKey(const Key('dig-topic-work_values')),
        findsNothing,
        reason: 'we have no work-values check of our own yet',
      );

      await tap(tester, 'dig-topic-suits_me');
      expect(
        find.byKey(const Key('dig-option-interest_quiz')),
        findsOneWidget,
        reason: 'our own quick quiz (FIO-11) sits next to it',
      );
      await tap(tester, 'dig-option-interest_profiler');
      expect(find.text('O*NET Interest Profiler'), findsOneWidget);
      expect(
        find.textContaining("LearningApp doesn't run this site"),
        findsOneWidget,
      );
      expect(find.textContaining('Answer the 30 questions'), findsOneWidget);
      expect(
        find.text("Remember your top two. You'll tap them when you come back."),
        findsOneWidget,
      );
      expect(find.byKey(const Key('freshness-label')), findsOneWidget);
      expect(await pending(), isNull, reason: 'nothing until they go');

      await tap(tester, 'handoff-go');
      expect(
        launched.single.toString(),
        'https://www.onetinterestprofiler.org/',
      );
      final out = await pending();
      expect(out!.handOffId, 'interest_profiler');
      expect(out.questionId, 'a_direction');
      expect(find.text("I'm back: what did you find?"), findsOneWidget);

      await tap(tester, 'handoff-area-Social');
      await tap(tester, 'handoff-area-Investigative');
      await tap(tester, 'handoff-continue');
      expect(find.text('Which of these sounds right?'), findsOneWidget);
      expect(await pending(), isNull, reason: 'back, so forgotten');
      // Social first, then Investigative: the caring jobs lead now.
      expect(find.text('Registered Nurses'), findsOneWidget);
    });
  }

  testWidgets('"I didn\'t finish" keeps the trip; Learn asks "What did you '
      'find?" and "It didn\'t help" goes back to the quick options', (
    tester,
  ) async {
    final r = await pump(tester);
    await toDirections(tester);
    await tap(tester, 'figure-not-sure');
    await tap(tester, 'dig-in');
    await tap(tester, 'dig-topic-suits_me');
    await tap(tester, 'dig-option-interest_profiler');
    await tap(tester, 'handoff-go');
    await tap(tester, 'handoff-not-finished');
    expect(find.text('Which of these sounds right?'), findsOneWidget);
    expect(
      find.textContaining("We'll ask about O*NET Interest Profiler next time"),
      findsOneWidget,
    );
    expect((await pending())!.asked, isFalse);

    r.go('/learn');
    await tester.pumpAndSettle();
    expect(
      find.text('You went to O*NET Interest Profiler. What did you find?'),
      findsOneWidget,
    );
    expect((await pending())!.asked, isTrue, reason: 'asked on one visit');

    await tap(tester, 'handoff-note-open');
    expect(find.text("I'm back: what did you find?"), findsOneWidget);
    await tap(tester, 'handoff-open-again');
    expect(launched, hasLength(2));
    await tap(tester, 'handoff-did-not-help');
    expect(find.text("Not sure? That's fine."), findsOneWidget);
    expect(await pending(), isNull);
    await tap(tester, 'dig-best');
    expect(find.byKey(const Key('figure-plan-heading')), findsOneWidget);
    expect(find.byKey(const Key('figure-plan-dig-in')), findsOneWidget);
  });

  testWidgets('not sure what help a job needs: My Next Move, then pick the '
      'job from our list', (tester) async {
    await pump(tester, size: const Size(390, 844));
    await tap(tester, 'figure-answer-know_job');
    await tester.enterText(
      find.byKey(const Key('figure-interview-search')),
      'RN',
    );
    await tester.pumpAndSettle();
    await tap(tester, 'figure-search-job-29-1141.00');
    expect(find.text('What do you need help with?'), findsOneWidget);
    await tap(tester, 'figure-not-sure');
    expect(find.byKey(const Key('dig-keep-going')), findsOneWidget);
    await tap(tester, 'dig-in');
    expect(find.byKey(const Key('dig-topic-licence')), findsOneWidget);
    expect(find.byKey(const Key('dig-topic-where_study')), findsOneWidget);
    await tap(tester, 'dig-topic-job_real');
    expect(find.byKey(const Key('dig-option-ooh')), findsOneWidget);
    await tap(tester, 'dig-option-my_next_move');
    await tap(tester, 'handoff-go');
    expect(launched.single.host, 'www.mynextmove.org');

    await tester.enterText(find.byKey(const Key('handoff-search')), 'wire');
    await tester.pumpAndSettle();
    expect(find.text('Also called Wireman'), findsOneWidget);
    expect(find.byKey(const Key('handoff-onet-credit')), findsOneWidget);
    await tap(tester, 'handoff-job-47-2111.00');
    expect(find.text('What do you need help with?'), findsOneWidget);
    await tap(tester, 'figure-so-far');
    expect(find.byKey(const Key('figure-plan-aim')), findsOneWidget);
    expect(find.text('Electricians'), findsOneWidget);
  });

  testWidgets('keep going without it is the usual "Not sure"; a question '
      'with nothing to dig into moves on as before', (tester) async {
    await pump(tester);
    await tap(tester, 'figure-answer-know_job');
    await tap(tester, 'figure-not-sure');
    await tap(tester, 'dig-keep-going');
    expect(find.text('What do you need help with?'), findsOneWidget);

    await tap(tester, 'figure-back-button');
    await tap(tester, 'figure-back-button');
    await tap(tester, 'figure-answer-for_someone');
    await tap(tester, 'figure-not-sure');
    expect(find.text("Not sure? That's fine."), findsNothing);
    expect(find.text('What do they enjoy?'), findsOneWidget);
  });

  testWidgets('Back closes the deep dive, back at the question', (
    tester,
  ) async {
    await pump(tester);
    await toDirections(tester);
    await tap(tester, 'figure-not-sure');
    await tap(tester, 'dig-in');
    await tap(tester, 'figure-back-button');
    expect(find.text('Which of these sounds right?'), findsOneWidget);
  });

  testWidgets('choosing for a child: only the helper\'s card', (tester) async {
    await pump(tester, size: const Size(390, 844));
    await tap(tester, 'figure-answer-for_someone');
    await tap(tester, 'figure-answer-child');
    await tap(tester, 'figure-answer-age_6_8');
    await tap(tester, 'figure-not-sure');
    await tap(tester, 'dig-in');
    expect(find.byKey(const Key('dig-topic-child_likes')), findsOneWidget);
    expect(find.byKey(const Key('dig-topic-suits_me')), findsNothing);
    await tap(tester, 'dig-topic-child_likes');
    expect(find.text('Career exploration for students'), findsOneWidget);
    expect(find.textContaining('for you, the grown-up'), findsOneWidget);
    await tap(tester, 'handoff-go');
    await tap(tester, 'handoff-tile-nature_animals');
    await tap(tester, 'handoff-continue');
    expect(find.text('Where are you with it now?'), findsOneWidget);
  });

  testWidgets('the note: dismiss forgets the trip; it shows on the saved '
      'plan it came from; nothing while the switch is off', (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await SavedPlanStore(SavedPlanStore.guestOwner, prefs: prefs).save(
      SavedPlan(
        id: 'p1',
        name: 'Computers',
        savedAt: DateTime(2026, 12, 10),
        answers: const {
          'trail': ['step1'],
        },
        aim: 'Computers',
      ),
    );
    final store = PendingHandOffStore(SavedPlanStore.guestOwner, prefs: prefs);
    final trip = PendingHandOff(
      handOffId: 'ooh',
      questionId: 'a_direction',
      run: const {
        'trail': ['step1'],
      },
      wentAt: DateTime(2026, 12, 10),
      planId: 'p1',
    );
    await store.write(trip);
    await pump(tester, at: '/your-plans');
    expect(find.byKey(const Key('handoff-note')), findsOneWidget);
    expect(
      find.text(
        'You went to Occupational Outlook Handbook. What did you find?',
      ),
      findsOneWidget,
    );
    await tap(tester, 'handoff-note-dismiss');
    expect(find.byKey(const Key('handoff-note')), findsNothing);
    expect(await store.read(), isNull);

    await store.write(trip);
    await pump(tester, at: '/learn', on: false);
    expect(find.byKey(const Key('handoff-note')), findsNothing);
  });

  testWidgets('a trip that no longer fits the questions is forgotten', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await PendingHandOffStore(SavedPlanStore.guestOwner, prefs: prefs).write(
      PendingHandOff(
        handOffId: 'interest_profiler',
        questionId: 'gone',
        run: const {
          'trail': ['step1', 'gone'],
        },
        wentAt: DateTime(2026, 12, 10),
      ),
    );
    await pump(tester, at: FigureItOutStart.handOffBackRoute);
    expect(find.text('Which is closest to you?'), findsOneWidget);
    expect(await pending(), isNull);
  });

  testWidgets('our own check as a screen (FIO-11) sits next to the official '
      'one, and the tiles it gives back go into the run', (tester) async {
    final raw = jsonDecode(_questionMap) as Map<String, dynamic>;
    final map = QuestionMap.fromJson(raw);
    final engine = InterviewEngine(map);
    MapAnswer pick(String q, String a) =>
        map.questions[q]!.answers.firstWhere((x) => x.id == a);
    var s = InterviewState.start(map);
    s = engine.pickOne(s, pick('step1', 'no_idea'));
    s = engine.answer(s, const InterviewAnswer(picks: ['computers']));
    s = engine.pickOne(s, pick('a_for', 'job'));
    InterviewState? done;
    final r = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: SingleChildScrollView(
              child: DeepDiveFlow(
                engine: engine,
                dives: DeepDiveMap.fromJson(raw),
                state: s,
                questionId: 'a_direction',
                start: DigStart.topics,
                ownCheckRoutes: const {
                  'interest_quiz': '/quiz',
                  'self_check': '/check/{targetId}',
                },
                onBestOptions: () {},
                onDone: (next) => done = next,
                onClose: () {},
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/quiz',
          builder: (context, state) => Scaffold(
            body: TextButton(
              onPressed: () => context.pop(['caring', 'teaching_kids']),
              child: const Text('Quiz done'),
            ),
          ),
        ),
      ],
    );
    addTearDown(r.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp.router(routerConfig: r),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'dig-topic-suits_me');
    expect(find.byKey(const Key('dig-option-interest_quiz')), findsOneWidget);
    expect(
      find.byKey(const Key('dig-option-interest_profiler')),
      findsOneWidget,
    );
    await tap(tester, 'dig-option-interest_quiz');
    await tester.tap(find.text('Quiz done'));
    await tester.pumpAndSettle();
    expect(done!.current, 'a_direction');
    expect(done!.answers['a_enjoy']!.picks, ['caring', 'teaching_kids']);
  });

  testWidgets('in the interview, our quick quiz opens from the deep dive and '
      'its tiles answer "What do you enjoy?"', (tester) async {
    await pump(tester, size: const Size(390, 844));
    await toDirections(tester);
    await tap(tester, 'figure-not-sure');
    await tap(tester, 'dig-in');
    await tap(tester, 'dig-topic-suits_me');
    await tap(tester, 'dig-option-interest_quiz');
    expect(find.text('Quiz '), findsOneWidget, reason: 'for me: no ?who=');
    await tester.tap(find.text('Quiz '));
    await tester.pumpAndSettle();
    expect(find.text('Which of these sounds right?'), findsOneWidget);
    expect(await pending(), isNull, reason: 'ours is no trip away');
    // Caring for people leads now.
    expect(find.text('Registered Nurses'), findsOneWidget);
  });

  testWidgets('"Can you do this?" is offered under My level only once a goal '
      'is picked, and opens for that goal', (tester) async {
    final r = await pump(tester);
    await tap(tester, 'figure-answer-in_program');
    await tester.enterText(
      find.byKey(const Key('figure-interview-search')),
      'algebra',
    );
    await tester.pumpAndSettle();
    await tap(tester, 'figure-search-goal-clep-algebra');
    expect(find.text("What's giving you trouble?"), findsOneWidget);
    await tap(tester, 'figure-not-sure');
    await tap(tester, 'dig-in');
    await tap(tester, 'dig-topic-my_level');
    expect(find.byKey(const Key('dig-option-goal_check')), findsOneWidget);
    await tap(tester, 'dig-option-self_check');
    expect(r.state.uri.toString(), '/figure-it-out/self-check/clep-algebra');
  });
}
