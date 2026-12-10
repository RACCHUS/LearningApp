import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/canonical_taxonomy_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/job_finder_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/screens/learn/figure_it_out_screen.dart';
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
  schoolsProgramsEnabledProvider.overrideWithValue(false),
  pathwayDirectoryEnabledProvider.overrideWithValue(false),
];

/// Help me figure it out as an interview (figure-it-out plan §3, FIO-2),
/// behind learning.goal_finder.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  GoRouter router() => GoRouter(
    initialLocation: '/figure-it-out',
    routes: [
      GoRoute(
        path: '/learn',
        builder: (context, state) => const Scaffold(body: Text('Learn page')),
      ),
      GoRoute(
        path: '/figure-it-out',
        builder: (context, state) => const FigureItOutScreen(),
      ),
      for (final path in [
        '/library',
        '/target/:id',
        '/taxonomy/occupation/:code',
        '/literacy/who',
        '/literacy',
        '/create-lesson',
      ])
        GoRoute(
          path: path,
          builder: (context, state) =>
              Scaffold(body: Text('Opened ${state.uri}')),
        ),
    ],
  );

  Future<GoRouter> pump(WidgetTester tester, {bool on = true}) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = router();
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
    await tap(tester, 'figure-not-sure');
    expect(find.text('What do you want from it?'), findsOneWidget);
    await tap(tester, 'figure-not-sure');
    expect(find.byKey(const Key('figure-plan-no-lessons')), findsOneWidget);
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
}
