import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/screens/learn/figure_it_out_screen.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/learn/zero_state.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_entry_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  }) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(r.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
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

    testWidgets('reading card Start is no taller than the main choices', (
      tester,
    ) async {
      await pump(tester, router());
      final main = tester.getSize(
        find.byKey(const Key('zero-explore-learning-btn')),
      );
      final start = tester.getSize(
        find.byKey(const Key('pre-reader-open-button')),
      );
      expect(start.height, lessThanOrEqualTo(main.height));
    });

    testWidgets('minHeight lifts the block off the top; 0 keeps it there', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      Future<double> headingTop(double minHeight) async {
        await tester.pumpWidget(
          ProviderScope(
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
      final centred = await headingTop(1000);
      expect(top, lessThan(80));
      expect(centred, greaterThan(top + 100));
      // Above the middle, not below it.
      final blockHeight = tester
          .getSize(find.byKey(const Key('learn-zero-state')))
          .height;
      expect(blockHeight, 1000);
      expect(centred, lessThan(500));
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
      await pump(tester, router(initial: '/figure-it-out'));
      await tester.tap(find.byKey(const Key('figure-unsure-choice')));
      await tester.pumpAndSettle();
      expect(find.text('What would help you most?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('figure-option-exam')));
      await tester.pumpAndSettle();
      expect(find.text('Library type=exam'), findsOneWidget);
    });

    testWidgets('Back returns to the first question, then leaves', (
      tester,
    ) async {
      await pump(tester, router());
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
    expect(find.text('Learn to read and write'), findsOneWidget);
    expect(find.text('Start with pictures'), findsOneWidget);
    expect(find.byKey(const Key('pre-reader-listen-button')), findsOneWidget);
    expect(find.byIcon(Icons.abc_rounded), findsNothing);
    final open = tester.getSize(
      find.byKey(const Key('pre-reader-open-button')),
    );
    expect(open.height, greaterThanOrEqualTo(48));
  });
}
