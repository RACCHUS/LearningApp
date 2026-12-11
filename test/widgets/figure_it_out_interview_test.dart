import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/figure_it_out_start.dart';
import 'package:learning_pwa/models/goal_finder/interview.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/taxonomy/target_crosswalk_occupation.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/canonical_taxonomy_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/job_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/topic_directory_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/providers/taxonomy_provider.dart'
    show targetCrosswalkOccupationsProvider;
import 'package:learning_pwa/screens/learn/figure_it_out_screen.dart';
import 'package:learning_pwa/screens/learn/your_plans_screen.dart';
import 'package:learning_pwa/services/goal_finder/saved_plan_store.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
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
  {"code": "47-2111.00", "title": "Electricians", "skills": [0], "tasks": []}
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
   "names": ["Wireman"]}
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

List<Override> _overrides({bool on = true}) => [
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
  catalogClustersProvider.overrideWith((ref) async => const []),
  targetCrosswalkOccupationsProvider.overrideWith(
    (ref, id) async => [
      if (id == _algebra.id)
        const TargetCrosswalkOccupation(
          occupationId: 'o1',
          occupationCode: '47-2111',
          occupationTitle: 'Electricians',
          occupationLevel: 'detailed_occupation',
          fieldId: 'f1',
          fieldName: 'Math',
          fieldRole: 'supporting',
        ),
    ],
  ),
  schoolsProgramsEnabledProvider.overrideWithValue(false),
  pathwayDirectoryEnabledProvider.overrideWithValue(false),
  topicDirectoryLoaderProvider.overrideWithValue(
    (path) async => _directory[path]!,
  ),
];

/// The shipped topic directory (FIO-10), read once outside the test clock.
final _directory = {
  for (final path in [
    'data/directory/sources.json',
    'data/directory/life_tests.json',
    'data/directory/school.json',
  ])
    path: File(path).readAsStringSync(),
};

/// Help me figure it out as an interview (figure-it-out plan §3, FIO-2),
/// behind learning.goal_finder.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  GoRouter router({String at = '/figure-it-out'}) => GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/learn',
        builder: (context, state) => const Scaffold(body: Text('Learn page')),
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
      for (final path in [
        '/library',
        '/target/:id',
        '/taxonomy/occupation/:code',
        '/literacy/who',
        '/literacy',
        '/create-lesson',
        '/figure-it-out/topic/:id',
        '/milestones',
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
    bool on = true,
    String at = '/figure-it-out',
  }) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = router(at: at);
    addTearDown(r.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(on: on),
        child: MaterialApp.router(routerConfig: r),
      ),
    );
    await tester.pumpAndSettle();
    return r;
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('switch off: today\'s screen stays', (tester) async {
    await pump(tester, on: false);
    expect(find.byKey(const Key('figure-unsure-choice')), findsOneWidget);
    expect(find.byKey(const Key('figure-answer-no_idea')), findsNothing);
  });

  testWidgets('switch on: Step 1 has the eight cards, Help stays in the '
      'chrome, and nothing else to tap', (tester) async {
    await pump(tester);
    expect(find.text('Which is closest to you?'), findsOneWidget);
    for (final id in [
      'no_idea',
      'know_area',
      'know_job',
      'know_credential',
      'in_program',
      'one_thing',
      'for_someone',
      'read_write',
    ]) {
      expect(find.byKey(Key('figure-answer-$id')), findsOneWidget);
    }
    expect(find.byType(HelpAction), findsOneWidget);
    expect(find.byKey(const Key('figure-skip')), findsNothing);
    expect(find.byKey(const Key('figure-so-far')), findsNothing);
  });

  testWidgets('a job by another name, what it takes, brand new: the plan '
      'starts at the job page with the O*NET credit', (tester) async {
    final r = await pump(tester);
    await tap(tester, 'figure-answer-know_job');
    expect(find.text('Which job?'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('figure-interview-search')),
      'RN',
    );
    await tester.pumpAndSettle();
    expect(find.text('Also called RN'), findsOneWidget);
    await tap(tester, 'figure-search-job-29-1141.00');
    await tap(tester, 'figure-answer-what_it_takes');
    expect(find.text('Where are you with it now?'), findsOneWidget);
    expect(
      find.byKey(const Key('figure-not-sure')),
      findsNothing,
      reason: 'the level question has Skip only',
    );
    await tap(tester, 'figure-answer-brand_new');

    expect(find.byKey(const Key('figure-plan-heading')), findsOneWidget);
    expect(find.text('Registered Nurses'), findsOneWidget);
    expect(find.textContaining('about 4 years'), findsOneWidget);
    expect(find.text('See what the job takes'), findsOneWidget);
    expect(find.text('Brand new'), findsOneWidget);
    expect(find.byKey(const Key('figure-onet-credit')), findsOneWidget);

    await tap(tester, 'figure-plan-start');
    expect(r.state.uri.toString(), '/taxonomy/occupation/29-1141.00');
  });

  testWidgets('a goal found by name opens at the right place for the level', (
    tester,
  ) async {
    final r = await pump(tester);
    await tap(tester, 'figure-answer-know_credential');
    await tester.enterText(
      find.byKey(const Key('figure-interview-search')),
      'algebra',
    );
    await tester.pumpAndSettle();
    await tap(tester, 'figure-search-goal-clep-algebra');
    await tap(tester, 'figure-answer-study');
    await tap(tester, 'figure-answer-close');
    await tap(tester, 'figure-skip'); // no date
    expect(find.text('CLEP College Algebra'), findsOneWidget);
    expect(find.textContaining('practise the weak topics'), findsOneWidget);
    await tap(tester, 'figure-plan-start');
    expect(r.state.uri.toString(), '/target/clep-algebra');
  });

  testWidgets('"Not sure" twice stops asking; with nothing to study the plan '
      'says so and offers what is close', (tester) async {
    await pump(tester);
    await tap(tester, 'figure-answer-know_area');
    // Where there is something to dig into, "Not sure" asks first (FIO-4).
    await tap(tester, 'figure-not-sure');
    await tap(tester, 'dig-keep-going');
    expect(find.text('What do you want from it?'), findsOneWidget);
    await tap(tester, 'figure-not-sure');
    expect(
      find.byKey(const Key('dig-keep-going')),
      findsNothing,
      reason: 'a second "Not sure" stops asking',
    );
    await tap(tester, 'dig-best');
    expect(find.byKey(const Key('figure-plan-no-lessons')), findsOneWidget);
    expect(find.byKey(const Key('figure-plan-dig-in')), findsOneWidget);
    expect(find.text('Look for something close in Library'), findsOneWidget);
    expect(find.text('Make your own'), findsOneWidget);

    await tap(tester, 'figure-plan-change');
    expect(find.text('What do you want from it?'), findsOneWidget);
    await tap(tester, 'figure-so-far');
    await tap(tester, 'figure-plan-restart');
    expect(find.text('Which is closest to you?'), findsOneWidget);
  });

  testWidgets('interest tiles: up to three, then job ideas in plain words', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, 'figure-answer-no_idea');
    for (final t in ['caring', 'science', 'art_music', 'food']) {
      await tap(tester, 'figure-tile-$t');
    }
    final selected = tester
        .widgetList<Semantics>(
          find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.selected == true,
          ),
        )
        .length;
    expect(selected, 3, reason: 'a fourth pick is ignored');
    await tap(tester, 'figure-continue');
    await tap(tester, 'figure-answer-job');
    expect(find.text('Registered Nurses'), findsOneWidget);
    expect(find.textContaining('about 4 years'), findsOneWidget);
    expect(
      find.text('Electricians'),
      findsNothing,
      reason: 'not in the picked areas',
    );
  });

  testWidgets('choosing for a child: no job pages, no Make your own', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, 'figure-answer-for_someone');
    await tap(tester, 'figure-answer-child');
    await tap(tester, 'figure-answer-age_6_8');
    await tap(tester, 'figure-tile-nature_animals');
    await tap(tester, 'figure-continue');
    await tap(tester, 'figure-answer-brand_new');
    expect(find.byKey(const Key('figure-plan-heading')), findsOneWidget);
    expect(find.text('Something to explore together'), findsOneWidget);
    expect(find.text('Make your own'), findsNothing);
    expect(find.byKey(const Key('figure-onet-credit')), findsNothing);
  });

  testWidgets('a topic from the directory: ours first, then its free ways '
      '(FIO-10)', (tester) async {
    final r = await pump(tester);
    await tap(tester, 'figure-answer-one_thing');
    await tester.enterText(
      find.byKey(const Key('figure-interview-search')),
      'naturalization',
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Also called Naturalization test'),
      findsOneWidget,
    );
    await tap(tester, 'figure-search-topic-us-citizenship-test');
    expect(find.byKey(const Key('figure-plan-heading')), findsOneWidget);
    expect(find.text('U.S. citizenship test'), findsOneWidget);
    expect(find.text('Life test'), findsOneWidget);
    expect(
      find.text('Practise in LearningApp: US Citizenship (2025)'),
      findsOneWidget,
    );
    expect(find.text('Other free ways to learn it'), findsOneWidget);
    expect(find.byKey(const Key('figure-plan-no-lessons')), findsNothing);
    await tap(tester, 'figure-plan-start');
    expect(r.state.uri.toString(), '/milestones?category=citizenship');
  });

  testWidgets('every state\'s permit test shares one row; nothing to learn '
      'from still leads to the topic page (FIO-10)', (tester) async {
    final r = await pump(tester);
    await tap(tester, 'figure-answer-one_thing');
    await tester.enterText(
      find.byKey(const Key('figure-interview-search')),
      'permit test',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('figure-search-group-drivers-permit')),
      findsOneWidget,
    );
    expect(find.text('Pick your state'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('figure-interview-search')),
      'hunter safety',
    );
    await tester.pumpAndSettle();
    await tap(tester, 'figure-search-topic-hunter-education');
    expect(find.byKey(const Key('figure-plan-no-lessons')), findsOneWidget);
    expect(find.text('About Hunter education'), findsOneWidget);
    await tap(tester, 'figure-plan-start');
    expect(r.state.uri.toString(), '/figure-it-out/topic/hunter-education');
  });

  testWidgets('the book card opens the pictures path', (tester) async {
    final r = await pump(tester);
    await tap(tester, 'figure-answer-read_write');
    expect(r.state.uri.toString(), '/literacy/who');
  });

  testWidgets('Back on the first question leaves', (tester) async {
    final r = await pump(tester);
    r.go('/learn');
    await tester.pumpAndSettle();
    r.push('/figure-it-out');
    await tester.pumpAndSettle();
    await tap(tester, 'figure-answer-know_job');
    await tap(tester, 'figure-back-button');
    expect(find.text('Which is closest to you?'), findsOneWidget);
    await tap(tester, 'figure-back-button');
    expect(find.text('Learn page'), findsOneWidget);
  });

  group('Your plans (FIO-3)', () {
    Future<void> walkToNursePlan(WidgetTester tester) async {
      await tap(tester, 'figure-answer-know_job');
      await tester.enterText(
        find.byKey(const Key('figure-interview-search')),
        'RN',
      );
      await tester.pumpAndSettle();
      await tap(tester, 'figure-search-job-29-1141.00');
      await tap(tester, 'figure-answer-what_it_takes');
      await tap(tester, 'figure-answer-brand_new');
    }

    testWidgets('save the plan, tick a step, and find it again', (
      tester,
    ) async {
      final r = await pump(tester);
      await walkToNursePlan(tester);
      expect(find.byKey(const Key('figure-plan-done-0')), findsNothing);
      await tap(tester, 'figure-plan-save');
      expect(find.byKey(const Key('figure-plan-saved')), findsOneWidget);

      var plans = await SavedPlanStore(SavedPlanStore.guestOwner).list();
      expect(plans, hasLength(1));
      expect(plans.single.name, 'Registered Nurses');
      expect(plans.single.steps.first, 'See what the job takes');

      await tap(tester, 'figure-plan-done-0');
      plans = await SavedPlanStore(SavedPlanStore.guestOwner).list();
      expect(plans.single.done, {'See what the job takes'});

      // Changing an answer updates the same saved plan.
      await tap(tester, 'figure-plan-change');
      await tap(tester, 'figure-answer-know_little');
      await tester.pumpAndSettle();
      plans = await SavedPlanStore(SavedPlanStore.guestOwner).list();
      expect(plans, hasLength(1));
      expect(
        plans.single
            .stateFor(
              InterviewEngine(
                QuestionMap.fromJson(
                  jsonDecode(_questionMap) as Map<String, dynamic>,
                ),
              ).map,
            )!
            .answerTo('c_overview_level')!
            .answerId,
        'know_little',
      );

      await tap(tester, 'figure-plan-your-plans');
      expect(r.state.uri.toString(), '/your-plans');
      expect(find.text('Registered Nurses'), findsOneWidget);
      expect(find.text('1 of 1 steps done', findRichText: true), findsNothing);
      expect(find.textContaining('steps done'), findsOneWidget);
    });

    testWidgets('a saved plan opens at its plan card, ticks kept', (
      tester,
    ) async {
      await pump(tester);
      await walkToNursePlan(tester);
      await tap(tester, 'figure-plan-save');
      await tap(tester, 'figure-plan-done-0');
      final id = (await SavedPlanStore(
        SavedPlanStore.guestOwner,
      ).list()).single.id;

      final r = await pump(tester, at: '/figure-it-out?plan=$id');
      expect(r.state.uri.queryParameters['plan'], id);
      expect(find.byKey(const Key('figure-plan-heading')), findsOneWidget);
      expect(find.text('Registered Nurses'), findsOneWidget);
      expect(find.byKey(const Key('figure-plan-saved')), findsOneWidget);
      final tick = tester.getSemantics(
        find.byKey(const Key('figure-plan-done-0')),
      );
      expect(tick.label, 'Done: See what the job takes');

      // Change my answers goes into the questions; Back from the plan card
      // goes back to Your plans.
      await tap(tester, 'figure-plan-change');
      expect(find.text('Where are you with it now?'), findsOneWidget);
      await tap(tester, 'figure-answer-brand_new');
      r.go('/your-plans');
      await tester.pumpAndSettle();
      r.push('/figure-it-out?plan=$id');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('figure-plan-heading')), findsOneWidget);
      await tap(tester, 'figure-back-button');
      expect(r.state.uri.toString(), '/your-plans');
    });

    testWidgets('Your plans: rename and delete (it asks first)', (
      tester,
    ) async {
      await pump(tester);
      await walkToNursePlan(tester);
      await tap(tester, 'figure-plan-save');
      final id = (await SavedPlanStore(
        SavedPlanStore.guestOwner,
      ).list()).single.id;
      await pump(tester, at: '/your-plans');
      expect(find.text(YourPlansScreen.deviceNote), findsOneWidget);

      await tap(tester, 'your-plans-menu-$id');
      await tester.tap(find.text('Rename').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('your-plans-rename-field')),
        'My nursing plan',
      );
      await tap(tester, 'your-plans-rename-save');
      expect(find.text('My nursing plan'), findsOneWidget);

      await tap(tester, 'your-plans-menu-$id');
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      expect(find.text('Delete this plan?'), findsOneWidget);
      await tap(tester, 'your-plans-delete-yes');
      expect(find.text('My nursing plan'), findsNothing);
      expect(find.byKey(const Key('your-plans-start')), findsOneWidget);
      expect(await SavedPlanStore(SavedPlanStore.guestOwner).list(), isEmpty);

      // Opened straight from a link, Back goes to Library.
      final r = await pump(tester, at: '/your-plans');
      await tap(tester, 'your-plans-back');
      expect(r.state.uri.toString(), '/library');
    });

    testWidgets('switch off: Your plans sends you to Library', (tester) async {
      await pump(tester, on: false, at: '/your-plans');
      expect(
        find.text('Your plans are not available right now.'),
        findsOneWidget,
      );
    });
  });

  group('opened from another page (context jumps)', () {
    testWidgets('"Is this right for me?" starts at Step 3, and Back goes back '
        'to the goal', (tester) async {
      final r = await pump(tester, at: '/target/clep-algebra');
      r.push(
        FigureItOutStart.route(
          goalId: 'clep-algebra',
          title: 'CLEP College Algebra',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Where are you with it now?'), findsOneWidget);
      await tap(tester, 'figure-answer-close');
      expect(find.text('CLEP College Algebra'), findsOneWidget);
      await tap(tester, 'figure-plan-change');
      await tap(tester, 'figure-back-button');
      expect(r.state.uri.toString(), '/target/clep-algebra');
    });

    testWidgets('"What does this lead to?" lists the jobs the goal leads to', (
      tester,
    ) async {
      final r = await pump(
        tester,
        at: FigureItOutStart.route(
          goalId: 'clep-algebra',
          leadsTo: true,
          title: 'CLEP College Algebra',
        ),
      );
      expect(find.text('What can it lead to?'), findsOneWidget);
      expect(find.text('Electricians'), findsOneWidget);
      expect(find.text('Registered Nurses'), findsNothing);
      await tap(tester, 'figure-suggest-job-47-2111.00');
      expect(find.text('Where are you with it now?'), findsOneWidget);
      await tap(tester, 'figure-answer-brand_new');
      expect(find.text('Electricians'), findsOneWidget);
      await tap(tester, 'figure-plan-start');
      expect(r.state.uri.toString(), '/taxonomy/occupation/47-2111.00');
    });

    testWidgets('a job page starts at what you need help with', (tester) async {
      await pump(
        tester,
        at: FigureItOutStart.route(
          jobCode: '29-1141.00',
          title: 'Registered Nurses',
        ),
      );
      expect(find.text('What do you need help with?'), findsOneWidget);
      await tap(tester, 'figure-answer-what_it_takes');
      await tap(tester, 'figure-answer-brand_new');
      expect(find.text('Registered Nurses'), findsOneWidget);
    });
  });
}
