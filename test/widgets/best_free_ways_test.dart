import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/companion/best_free_ways.dart';
import 'package:learning_pwa/models/companion/resource_catalog.dart';
import 'package:learning_pwa/models/learning_support/external_companion.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/best_free_ways_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/screens/targets/target_detail_screen.dart';
import 'package:learning_pwa/widgets/companion/best_free_ways_card.dart';
import 'package:learning_pwa/widgets/companion/ways_to_study_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

const goal = (targetId: 't1', targetVersionId: 'v1', targetSlug: 's1');

const modernStates = FreeWay(
  source: FreeWaySource.outside,
  title: 'College Algebra',
  publisher: 'Modern States Education Alliance',
  url: 'https://modernstates.org/course/college_algebra/',
  access: ExternalAccess.freeWithLogin,
  coverage: 0.9,
  practiceShare: 0,
  trusted: false,
  minAge: 13,
  checkedOn: '2026-12-10',
  reviewerKind: 'ai',
  paysFee: ExamFeeVoucher(
    exam: 'CLEP',
    feeUsd: 97,
    condition: 'pass the course',
    notCovered: 'any test centre or remote proctoring administration fee',
  ),
);

const ours = FreeWay(
  source: FreeWaySource.ours,
  title: 'LearningApp lessons',
  publisher: 'LearningApp',
  access: ExternalAccess.freeNoLogin,
  coverage: 1,
  practiceShare: 1,
  trusted: false,
  madeWith: 'written with AI',
);

Widget card(BestFreeWays? list, {VoidCallback? onStart, bool ours = true}) =>
    ProviderScope(
      overrides: [
        bestFreeWaysProvider(goal).overrideWith((ref) async => list),
        targetCurriculumNodesProvider('v1').overrideWith((ref) async => []),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: BestFreeWaysCard(
              goal: goal,
              onStart: onStart ?? () {},
              hasOurLessons: ours,
            ),
          ),
        ),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Modern States first, with why; Start Learning is on our entry', (
    tester,
  ) async {
    var started = 0;
    await tester.pumpWidget(
      card(const BestFreeWays([modernStates, ours]), onStart: () => started++),
    );
    await tester.pumpAndSettle();

    expect(find.text('Best free ways to learn this'), findsOneWidget);
    final first = tester.getTopLeft(
      find.byKey(const Key('best_way_College Algebra')),
    );
    final second = tester.getTopLeft(find.byKey(const Key('best_way_ours')));
    expect(first.dy, lessThan(second.dy));
    expect(find.text('Best free way'), findsOneWidget);
    expect(
      find.text(
        'free course · pays the \$97 CLEP fee when you pass the course · '
        'any test centre or remote proctoring administration fee not covered · covers about 90% '
        'of this goal · free sign-up, 13+',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Checked 10 Dec 2026 by AI. Not affiliated with Modern States '
        'Education Alliance.',
      ),
      findsOneWidget,
    );
    expect(
      find.text("LearningApp's own lessons, written with AI."),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('best_way_start')));
    expect(started, 1);
  });

  testWidgets('says so when nothing free covers most of it', (tester) async {
    const thin = FreeWay(
      source: FreeWaySource.outside,
      title: 'Short video',
      publisher: 'Pub',
      access: ExternalAccess.freeNoLogin,
      coverage: 0.2,
      practiceShare: 0,
      trusted: false,
    );
    await tester.pumpWidget(card(const BestFreeWays([thin]), ours: false));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('best_free_ways_weak')), findsOneWidget);
    expect(find.byKey(const Key('best_way_start')), findsNothing);
  });

  testWidgets('our lessons stay listed, unscored, when coverage is unknown', (
    tester,
  ) async {
    await tester.pumpWidget(card(const BestFreeWays([])));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('best_way_ours_unscored')), findsOneWidget);
    expect(find.byKey(const Key('best_free_ways_none')), findsNothing);
    expect(find.byKey(const Key('best_way_start')), findsOneWidget);
  });

  testWidgets('nothing free and no lessons: says so', (tester) async {
    await tester.pumpWidget(card(const BestFreeWays([]), ours: false));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('best_free_ways_none')), findsOneWidget);
  });

  testWidgets('switch off: nothing', (tester) async {
    await tester.pumpWidget(card(null));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('best_free_ways_card')), findsNothing);
  });

  group('goal page', () {
    final target = LearningTarget(
      id: 't1',
      targetType: TargetType.certification,
      title: 'CLEP College Algebra',
      slug: 's1',
      isOfficial: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    final version = TargetVersion(
      id: 'v1',
      targetId: 't1',
      versionCode: 'v1',
      status: TargetVersionStatus.published,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    Widget page({required bool on}) => ProviderScope(
      overrides: [
        targetIdsWithContentProvider.overrideWith((ref) async => null),
        authProvider.overrideWith((ref) => _Guest()),
        targetDetailProvider('t1').overrideWith((ref) async => target),
        targetVersionProvider('t1').overrideWith((ref) async => version),
        freeFirstRankingEnabledProvider.overrideWithValue(on),
        targetCurriculumNodesProvider('v1').overrideWith((ref) async => []),
        bestFreeWaysProvider(
          goal,
        ).overrideWith((ref) async => const BestFreeWays([modernStates, ours])),
      ],
      child: const MaterialApp(home: TargetDetailScreen(targetId: 't1')),
    );

    testWidgets('on: the list replaces Start Learning and Other ways', (
      tester,
    ) async {
      await tester.pumpWidget(page(on: true));
      await tester.pumpAndSettle();
      expect(find.byType(BestFreeWaysCard), findsOneWidget);
      expect(
        find.byKey(const Key('target-start-learning-button')),
        findsNothing,
      );
      expect(find.byKey(const Key('best_way_start')), findsOneWidget);
      expect(find.byType(WaysToStudyCard), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('off: today\'s page', (tester) async {
      await tester.pumpWidget(page(on: false));
      await tester.pumpAndSettle();
      expect(find.byType(BestFreeWaysCard), findsNothing);
      expect(
        find.byKey(const Key('target-start-learning-button')),
        findsOneWidget,
      );
      expect(find.byType(WaysToStudyCard), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _Guest extends StateNotifier<AuthState> implements AuthNotifier {
  _Guest() : super(GuestMode());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
