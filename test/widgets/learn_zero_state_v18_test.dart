import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/config/brand_config.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/goal_finder/job_finder_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/put_it_to_use_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/services/pre_reader_audio_service.dart';
import 'package:learning_pwa/screens/learn/figure_it_out_screen.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/learn/zero_state.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_entry_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

class _RecordingSpeech extends PreReaderAudioService {
  final List<String> lines = <String>[];

  @override
  Future<void> speak(
    String text, {
    PreReaderTrack track = PreReaderTrack.adult,
    double? customRate,
  }) async {
    lines.add(text);
  }
}

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AuthState _signedIn() => AuthSuccess(
  User(
    id: 'u1',
    email: 'learner@example.invalid',
    isAnonymous: false,
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-12-01T00:00:00Z',
  ),
);

LearningTarget _goal(
  String id,
  String title, {
  TargetType type = TargetType.standardizedExam,
  bool official = true,
  bool public = true,
}) => LearningTarget(
  id: id,
  targetType: type,
  title: title,
  slug: id,
  isOfficial: official,
  isPublic: public,
  createdAt: DateTime(2026, 12, 6),
  updatedAt: DateTime(2026, 12, 6),
);

/// A small stand-in for the O*NET job words file.
const _jobsJson = '''
{"release": "O*NET 31.0", "credit": "test", "skills": ["Speaking"],
 "jobs": [
  {"code": "29-1141.00", "title": "Registered Nurses", "skills": [0], "tasks": []},
  {"code": "47-2111.00", "title": "Electricians", "skills": [0], "tasks": []}
 ]}
''';

/// A small stand-in for the O*NET job finder file (other names).
const _finderJson = '''
{"release": "O*NET 31.0", "credit": "test",
 "interest_areas": ["Realistic", "Investigative", "Artistic", "Social",
                    "Enterprising", "Conventional"],
 "jobs": [
  {"code": "29-1141.00", "zone": 4, "interests": [2, 4, 1, 6, 2, 4],
   "names": ["Staff Nurse", "RN"]},
  {"code": "47-2111.00", "zone": 3, "interests": [7, 3, 1, 1, 2, 3],
   "names": ["Wireman"]}
 ]}
''';

/// Guest with no example goals unless a test says otherwise.
List<Override> _base({
  AuthState? auth,
  List<LearningTarget> examples = const [],
}) => [
  authProvider.overrideWith((ref) => _Auth(auth ?? AuthInitial())),
  goalsWithContentProvider.overrideWith((ref) async => examples),
  onetJobWordsLoaderProvider.overrideWithValue(() async => _jobsJson),
  jobFinderLoaderProvider.overrideWithValue(() async => _finderJson),
];

/// Library has one CLEP exam with lessons and an empty certification; no
/// courses.
List<Override> _catalog() => [
  targetsListProvider.overrideWith((ref, args) async {
    final all = [
      _goal('clep-algebra', 'CLEP College Algebra'),
      _goal(
        'empty-cert',
        'Cert with nothing yet',
        type: TargetType.certification,
      ),
    ];
    return all.where((t) {
      final q = args.search?.toLowerCase();
      if (q != null && !t.title.toLowerCase().contains(q)) return false;
      if (args.types != null) return args.types!.contains(t.targetType);
      if (args.type != null) return t.targetType == args.type;
      return true;
    }).toList();
  }),
  targetIdsWithContentProvider.overrideWith((ref) async => {'clep-algebra'}),
];

/// Learn zero state v1.8 (docs/ui/learn.md §5.1A) and the optional
/// "Help me figure it out" guided start.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  GoRouter router({String initial = '/learn', bool catalogEmpty = false}) =>
      GoRouter(
        initialLocation: initial,
        routes: [
          GoRoute(
            path: '/learn',
            builder: (context, state) => Scaffold(
              body: SingleChildScrollView(
                child: LearnZeroState(catalogEmpty: catalogEmpty),
              ),
            ),
          ),
          GoRoute(
            path: '/figure-it-out',
            builder: (context, state) => const FigureItOutScreen(),
          ),
          GoRoute(
            path: '/library',
            builder: (context, state) =>
                Scaffold(body: Text('Library ${state.uri.query}')),
          ),
          GoRoute(
            path: '/target/:id',
            builder: (context, state) =>
                Scaffold(body: Text('Target ${state.pathParameters['id']}')),
          ),
        ],
      );

  Future<void> pump(
    WidgetTester tester,
    GoRouter r, {
    List<Override> overrides = const [],
    AuthState? auth,
    List<LearningTarget> examples = const [],
    Size size = const Size(1000, 1400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(r.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._base(auth: auth, examples: examples),
          ...overrides,
        ],
        child: MaterialApp.router(routerConfig: r),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('zero state', () {
    testWidgets('two main choices, one filled, plus two links and the '
        'reading card', (tester) async {
      await pump(tester, router());

      final filled = find.byWidgetPredicate(
        (w) =>
            w is FilledButton &&
            !find
                .descendant(
                  of: find.byKey(const Key('pre-reader-entry-card')),
                  matching: find.byWidget(w),
                )
                .evaluate()
                .isNotEmpty,
      );
      // FilledButton.tonal is also a FilledButton; outside the reading card
      // there are exactly the two main choices.
      expect(filled, findsNWidgets(2));
      expect(
        find.byKey(const Key('zero-explore-learning-btn')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('zero-figure-it-out-btn')), findsOneWidget);
      expect(find.byKey(const Key('zero-create-own-link')), findsOneWidget);
      expect(
        find.byKey(const Key('zero-how-learning-works-link')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('pre-reader-entry-card')), findsOneWidget);

      // Equal size: both main choices have the same width and height.
      final a = tester.getSize(
        find.byKey(const Key('zero-explore-learning-btn')),
      );
      final b = tester.getSize(find.byKey(const Key('zero-figure-it-out-btn')));
      expect(a, b);
    });

    testWidgets('no all-caps words and no "accessible" label', (tester) async {
      await pump(tester, router());
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .where((t) => t.isNotEmpty);
      for (final text in texts) {
        final words = RegExp(
          r'[A-Za-z]{4,}',
        ).allMatches(text).map((m) => m[0]!);
        for (final word in words) {
          expect(word == word.toUpperCase(), isFalse, reason: text);
        }
        expect(text.toLowerCase(), isNot(contains('accessible')));
      }
    });

    testWidgets('subtitle names what the app offers', (tester) async {
      await pump(tester, router());
      expect(
        find.text(
          'Exams, certifications, courses and careers. '
          'Pick one, or let us help you find it.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('reading card: one big picture button, a speaker and one '
        'short label', (tester) async {
      await pump(tester, router());
      final card = find.byKey(const Key('pre-reader-entry-card'));
      // Research rule 1: no cue labels, no "No reading needed" line.
      final words = tester
          .widgetList<Text>(
            find.descendant(of: card, matching: find.byType(Text)),
          )
          .map((t) => t.data)
          .toList();
      expect(words, [PreReaderEntryBanner.label]);
      // The picture is a big target (research rule 28: main choices at
      // least 64 tall); its colour may not outshout the main button
      // (test/theme/reading_path_colors_test.dart).
      final start = tester.getSize(
        find.byKey(const Key('pre-reader-open-button')),
      );
      expect(start.height, greaterThanOrEqualTo(64));
      final speaker = tester.getSize(
        find.byKey(const Key('pre-reader-listen-button')),
      );
      expect(speaker.width, greaterThanOrEqualTo(48));
      expect(speaker.height, greaterThanOrEqualTo(48));
      expect(
        find.bySemanticsLabel(PreReaderEntryBanner.startName),
        findsOneWidget,
      );
      // Its own node with a tap action, or screen readers can't press it.
      final startNode = tester
          .getSemantics(find.bySemanticsLabel(PreReaderEntryBanner.startName))
          .getSemanticsData();
      expect(startNode.label, PreReaderEntryBanner.startName);
      expect(startNode.hasAction(SemanticsAction.tap), isTrue);
    });

    testWidgets('minHeight lifts the block off the top; 0 keeps it there', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<double> headingTop(double minHeight) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _base(),
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: LearnZeroState(minHeight: minHeight),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester.getTopLeft(find.text('What do you want to learn?')).dy;
      }

      final top = await headingTop(0);
      final centred = await headingTop(1600);
      expect(top, lessThan(80));
      expect(centred, greaterThan(top + 100));
      // Above the middle, not below it.
      final blockHeight = tester
          .getSize(find.byKey(const Key('learn-zero-state')))
          .height;
      expect(blockHeight, 1600);
      expect(centred, lessThan(800));
    });

    testWidgets('one line says how learning works here', (tester) async {
      await pump(tester, router());
      expect(find.text(LearnZeroState.valueLine), findsOneWidget);
      // Never promise a check every goal doesn't have.
      expect(LearnZeroState.valueLine.toLowerCase(), isNot(contains('check')));
    });

    testWidgets('guests see where progress is kept', (tester) async {
      await pump(tester, router());
      expect(find.text(LearnZeroState.guestNote), findsOneWidget);
      // Guest progress moves to an account only if the learner says yes
      // when they log in, so the note offers it ("can keep"), never more.
      final note = LearnZeroState.guestNote.toLowerCase();
      expect(note, contains('can keep'));
      expect(note, isNot(contains('everywhere')));
      // It recommends logging in, in the words of the "Log in" button.
      expect(note, contains('log in'));
      expect(note, isNot(contains('sign in')));
    });

    testWidgets('the guest note can be heard, not only read', (tester) async {
      final speech = _RecordingSpeech();
      await pump(
        tester,
        router(),
        overrides: [preReaderAudioServiceProvider.overrideWithValue(speech)],
      );
      await tester.tap(find.byKey(const Key('zero-guest-note-listen')));
      await tester.pump();
      expect(speech.lines, [LearnZeroState.guestNoteSpoken]);
      expect(LearnZeroState.guestNoteSpoken.toLowerCase(), contains('log in'));
    });

    testWidgets('signed-in learners do not see the guest note', (tester) async {
      await pump(tester, router(), auth: _signedIn());
      expect(find.byKey(const Key('zero-guest-note')), findsNothing);
    });

    testWidgets('examples: one trusted goal per kind, opening its page', (
      tester,
    ) async {
      await pump(
        tester,
        router(),
        examples: [
          _goal('sat', 'SAT'),
          _goal('clep-algebra', 'CLEP College Algebra'),
          _goal('excel', 'Excel Fundamentals', type: TargetType.course),
          _goal(
            'aws',
            'AWS Cloud Practitioner',
            type: TargetType.certification,
          ),
          _goal('nurse', 'Registered Nurse', type: TargetType.career),
          _goal('mine', 'A my-own exam', official: false, public: false),
        ],
      );
      expect(find.text('For example:'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('zero-example-') &&
              w.key != const Key('zero-example-goals'),
        ),
        findsNWidgets(4),
      );
      // First exam by title; the private goal and the second exam are not
      // shown.
      expect(find.text('CLEP College Algebra'), findsOneWidget);
      expect(find.text('SAT'), findsNothing);
      expect(find.text('A my-own exam'), findsNothing);

      await tester.tap(find.byKey(const Key('zero-example-excel')));
      await tester.pumpAndSettle();
      expect(find.text('Target excel'), findsOneWidget);
    });

    testWidgets('no examples row when there are none', (tester) async {
      await pump(tester, router());
      expect(find.byKey(const Key('zero-example-goals')), findsNothing);
      expect(find.text('For example:'), findsNothing);
    });

    testWidgets(
      'phones: card after the choices; examples replace the offer line',
      (tester) async {
        await pump(
          tester,
          router(),
          size: const Size(375, 732),
          examples: [
            _goal('clep-algebra', 'CLEP College Algebra'),
            _goal(
              'excel',
              'Microsoft Excel Fundamentals',
              type: TargetType.course,
            ),
          ],
        );
        expect(find.byKey(const Key('zero-offer-line')), findsNothing);
        expect(find.byKey(const Key('zero-example-goals')), findsOneWidget);
        // The reading card comes straight after the main choices on phones,
        // before the examples and links.
        final card = tester.getRect(
          find.byKey(const Key('pre-reader-entry-card')),
        );
        final choices = tester.getRect(
          find.byKey(const Key('zero-figure-it-out-btn')),
        );
        final examples = tester.getRect(
          find.byKey(const Key('zero-example-goals')),
        );
        expect(card.top, greaterThan(choices.bottom));
        expect(examples.top, greaterThan(card.bottom));
        // Above-the-fold is checked in a real browser (Playwright walk):
        // the test font is far wider than the app's, so heights differ.
      },
    );

    testWidgets('Put it to use: no link while the switch is off', (
      tester,
    ) async {
      await pump(tester, router());
      expect(find.byKey(const Key('zero-put-it-to-use-link')), findsNothing);
    });

    testWidgets(
      'Put it to use: a small link under the choices, before the reading card on phones',
      (tester) async {
        final r = GoRouter(
          initialLocation: '/learn',
          routes: [
            ...router().configuration.routes,
            GoRoute(
              path: '/put-it-to-use',
              builder: (_, __) =>
                  const Scaffold(body: Text('put-it-to-use-page')),
            ),
          ],
        );
        await pump(
          tester,
          r,
          size: const Size(375, 732),
          overrides: [putItToUseEnabledProvider.overrideWithValue(true)],
        );
        final link = find.byKey(const Key('zero-put-it-to-use-link'));
        expect(link, findsOneWidget);
        expect(
          find.text('Already learned something? Put it to use →'),
          findsOneWidget,
        );
        final choices = tester.getRect(
          find.byKey(const Key('zero-figure-it-out-btn')),
        );
        final card = tester.getRect(
          find.byKey(const Key('pre-reader-entry-card')),
        );
        expect(tester.getRect(link).top, greaterThan(choices.bottom));
        expect(tester.getRect(link).bottom, lessThan(card.top));
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.text('put-it-to-use-page'), findsOneWidget);
      },
    );

    testWidgets('phones without examples keep the offer line', (tester) async {
      await pump(tester, router(), size: const Size(375, 732));
      expect(find.byKey(const Key('zero-offer-line')), findsOneWidget);
    });

    testWidgets('the guest note comes after the reading card', (tester) async {
      await pump(tester, router());
      final card = tester.getRect(
        find.byKey(const Key('pre-reader-entry-card')),
      );
      final note = tester.getRect(find.byKey(const Key('zero-guest-note')));
      expect(note.top, greaterThan(card.bottom));
    });

    testWidgets('names the app on narrow screens only (the rail names it)', (
      tester,
    ) async {
      await pump(tester, router(), size: const Size(400, 900));
      expect(find.byKey(const Key('zero-app-name')), findsOneWidget);
      expect(find.text(BrandConfig.appName), findsOneWidget);

      await pump(tester, router(), size: const Size(1000, 1400));
      expect(find.byKey(const Key('zero-app-name')), findsNothing);
    });

    testWidgets('"Help me figure it out" opens the guided start', (
      tester,
    ) async {
      await pump(tester, router());
      await tester.tap(find.byKey(const Key('zero-figure-it-out-btn')));
      await tester.pumpAndSettle();
      expect(find.text('Where are you starting from?'), findsOneWidget);
      // Help stays in the top-right chrome here too (AGENTS.md).
      expect(find.byType(HelpAction), findsOneWidget);
    });

    testWidgets('"How learning works here" opens Help at that topic', (
      tester,
    ) async {
      await pump(tester, router());
      await tester.tap(find.byKey(const Key('zero-how-learning-works-link')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('help-topic-view-how-learning-works')),
        findsOneWidget,
      );
    });

    testWidgets('empty catalog: Create leads and no guided start', (
      tester,
    ) async {
      await pump(tester, router(catalogEmpty: true));
      expect(find.byKey(const Key('zero-create-goal-btn')), findsOneWidget);
      expect(find.byKey(const Key('zero-figure-it-out-btn')), findsNothing);
      expect(find.byKey(const Key('pre-reader-entry-card')), findsOneWidget);
    });
  });

  group('Help me figure it out', () {
    testWidgets('"I don\'t know" leads to Library filtered by the answer', (
      tester,
    ) async {
      await pump(
        tester,
        router(initial: '/figure-it-out'),
        overrides: _catalog(),
      );
      await tester.tap(find.byKey(const Key('figure-unsure-choice')));
      await tester.pumpAndSettle();
      expect(find.text('What would help you most?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('figure-option-exam')));
      await tester.pumpAndSettle();
      expect(find.text('Library type=exam'), findsOneWidget);
    });

    testWidgets('answers whose Library list would be empty are hidden', (
      tester,
    ) async {
      await pump(
        tester,
        router(initial: '/figure-it-out'),
        overrides: _catalog(),
      );
      await tester.tap(find.byKey(const Key('figure-unsure-choice')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('figure-option-exam')), findsOneWidget);
      expect(
        find.byKey(const Key('figure-option-certification')),
        findsNothing,
      );
      expect(find.byKey(const Key('figure-option-course')), findsNothing);
      expect(find.byKey(const Key('figure-option-career')), findsOneWidget);
    });

    testWidgets('answers stay while the catalog cannot be checked', (
      tester,
    ) async {
      await pump(
        tester,
        router(initial: '/figure-it-out'),
        overrides: [
          targetsListProvider.overrideWith((ref, args) async => const []),
          targetIdsWithContentProvider.overrideWith((ref) async => null),
        ],
      );
      await tester.tap(find.byKey(const Key('figure-unsure-choice')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('figure-option-exam')), findsOneWidget);
      expect(
        find.byKey(const Key('figure-option-certification')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('figure-option-course')), findsOneWidget);
    });

    testWidgets('"Prepare for a job" searches jobs and opens the job page', (
      tester,
    ) async {
      final r = GoRouter(
        initialLocation: '/figure-it-out',
        routes: [
          GoRoute(
            path: '/figure-it-out',
            builder: (context, state) => const FigureItOutScreen(),
          ),
          GoRoute(
            path: '/taxonomy/occupation/:code',
            builder: (context, state) =>
                Scaffold(body: Text('Job ${state.pathParameters['code']}')),
          ),
        ],
      );
      await pump(tester, r, overrides: _catalog());
      await tester.tap(find.byKey(const Key('figure-unsure-choice')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('figure-option-career')));
      await tester.pumpAndSettle();
      expect(find.text('Which job?'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('figure-goal-search')),
        'nurse',
      );
      await tester.pumpAndSettle();
      expect(find.text('Registered Nurses'), findsOneWidget);
      expect(find.text('Electricians'), findsNothing);
      expect(find.byKey(const Key('figure-onet-credit')), findsOneWidget);

      await tester.tap(find.byKey(const Key('figure-job-result-29-1141.00')));
      await tester.pumpAndSettle();
      expect(find.text('Job 29-1141.00'), findsOneWidget);
    });

    testWidgets('a job is found by another name, which is shown', (
      tester,
    ) async {
      await pump(
        tester,
        router(initial: '/figure-it-out'),
        overrides: _catalog(),
      );
      await tester.tap(find.byKey(const Key('figure-know-goal-choice')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('figure-goal-search')), 'RN');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('figure-job-result-29-1141.00')),
        findsOneWidget,
      );
      expect(find.text('Also called RN'), findsOneWidget);
    });

    testWidgets('titles are still searched without the other names', (
      tester,
    ) async {
      await pump(
        tester,
        router(initial: '/figure-it-out'),
        overrides: [
          ..._catalog(),
          jobFinderLoaderProvider.overrideWithValue(
            () async => throw Exception('missing'),
          ),
        ],
      );
      await tester.tap(find.byKey(const Key('figure-know-goal-choice')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('figure-goal-search')),
        'electrician',
      );
      await tester.pumpAndSettle();
      expect(find.text('Electricians'), findsOneWidget);
    });

    testWidgets('Back from the job search returns to the question', (
      tester,
    ) async {
      await pump(
        tester,
        router(initial: '/figure-it-out'),
        overrides: _catalog(),
      );
      await tester.tap(find.byKey(const Key('figure-unsure-choice')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('figure-option-career')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('figure-back-button')));
      await tester.pumpAndSettle();
      expect(find.text('What would help you most?'), findsOneWidget);
    });

    testWidgets('a search with no match says so and links to Library', (
      tester,
    ) async {
      await pump(
        tester,
        router(initial: '/figure-it-out'),
        overrides: _catalog(),
      );
      await tester.tap(find.byKey(const Key('figure-know-goal-choice')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('figure-goal-search')),
        'zzzz',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Nothing matches "zzzz"'), findsOneWidget);
      await tester.tap(find.byKey(const Key('figure-goal-browse-link')));
      await tester.pumpAndSettle();
      expect(find.text('Library search=zzzz'), findsOneWidget);
    });

    testWidgets('Back returns to the first question, then leaves', (
      tester,
    ) async {
      await pump(tester, router(), overrides: _catalog());
      await tester.tap(find.byKey(const Key('zero-figure-it-out-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('figure-unsure-choice')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('figure-back-button')));
      await tester.pumpAndSettle();
      expect(find.text('Where are you starting from?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('figure-back-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('zero-figure-it-out-btn')), findsOneWidget);
    });

    testWidgets('"I know my goal" lists only trusted goals with content '
        'and opens the chosen one', (tester) async {
      final now = DateTime(2026, 12, 6);
      LearningTarget target(
        String id,
        String title, {
        bool official = true,
        bool public = true,
      }) => LearningTarget(
        id: id,
        targetType: TargetType.standardizedExam,
        title: title,
        slug: id,
        isOfficial: official,
        isPublic: public,
        createdAt: now,
        updatedAt: now,
      );

      await pump(
        tester,
        router(initial: '/figure-it-out'),
        overrides: [
          targetsListProvider.overrideWith(
            (ref, args) async => [
              target('clep-algebra', 'CLEP College Algebra'),
              target('empty-goal', 'Algebra with nothing yet'),
              target('private-goal', 'My algebra', official: false),
            ],
          ),
          targetIdsWithContentProvider.overrideWith(
            (ref) async => {'clep-algebra', 'private-goal'},
          ),
        ],
      );

      await tester.tap(find.byKey(const Key('figure-know-goal-choice')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('figure-goal-search')),
        'algebra',
      );
      await tester.pumpAndSettle();

      expect(find.text('CLEP College Algebra'), findsOneWidget);
      expect(find.text('Algebra with nothing yet'), findsNothing);
      expect(find.text('My algebra'), findsNothing);
      // No job title holds "algebra", so no Jobs heading.
      expect(find.text('Jobs'), findsNothing);

      await tester.tap(
        find.byKey(const Key('figure-goal-result-clep-algebra')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Target clep-algebra'), findsOneWidget);
    });
  });

  testWidgets('compact reading card (active Learn) keeps start and listen', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: PreReaderEntryBanner(compact: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(PreReaderEntryBanner.label), findsOneWidget);
    expect(
      find.bySemanticsLabel(PreReaderEntryBanner.startName),
      findsOneWidget,
    );
    expect(find.byKey(const Key('pre-reader-listen-button')), findsOneWidget);
    expect(find.byIcon(Icons.abc_rounded), findsNothing);
    final open = tester.getSize(
      find.byKey(const Key('pre-reader-open-button')),
    );
    expect(open.height, greaterThanOrEqualTo(48));
  });
}
