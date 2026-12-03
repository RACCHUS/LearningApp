import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/available_lessons_provider.dart';
import 'package:learning_pwa/providers/canonical_taxonomy_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/scope_resolver_provider.dart';
import 'package:learning_pwa/screens/home/home_courses_list.dart';
import 'package:learning_pwa/screens/library/library_screen.dart';
import 'package:learning_pwa/screens/targets/target_detail_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Goals nobody has written lessons for are not offered as if you could
/// start them (learner-facing review, 2026-12-03).
LearningTarget _goal(String id) => LearningTarget(
      id: id,
      title: 'Goal $id',
      slug: id,
      targetType: TargetType.standardizedExam,
      isPublic: true,
      status: TargetStatus.published,
      reviewStatus: TargetReviewStatus.approved,
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );

final _empty = _goal('a-empty');
final _full = _goal('b-full');

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    required Set<String>? withContent,
    List<LearningTarget>? goals,
  }) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith((ref) => _GuestAuthNotifier()),
        learningContextsProvider.overrideWith(
          (ref) => LearningContextsNotifier.stub(const LearningContextsState()),
        ),
        activeResolvedScopeProvider.overrideWith((ref) => Future.value(null)),
        catalogClustersProvider.overrideWith((ref) => Future.value(const [])),
        assetLessonsProvider.overrideWith((ref) => Future.value(const [])),
        remoteCatalogLessonsProvider
            .overrideWith((ref) => Future.value(const [])),
        offlineCatalogLessonsProvider
            .overrideWith((ref) => Future.value(const [])),
        for (final search in [null, 'Goal'])
          targetsListProvider((type: null, types: null, search: search))
              .overrideWith((ref) => Future.value(goals ?? [_empty, _full])),
        targetIdsWithContentProvider
            .overrideWith((ref) => Future.value(withContent)),
        searchConceptsProvider('Goal')
            .overrideWith((ref) => Future.value(const [])),
        searchCoursesProvider('Goal')
            .overrideWith((ref) => Future.value(const [])),
        targetDetailProvider(_empty.id)
            .overrideWith((ref) => Future.value(_empty)),
        targetDetailProvider(_full.id)
            .overrideWith((ref) => Future.value(_full)),
        targetVersionProvider.overrideWith((ref, id) => Future.value(null)),
      ],
      child: MaterialApp(home: screen),
    ));
    await _settle(tester);
  }

  final emptyTile = find.byKey(Key('library-target-${_empty.id}'));
  final fullTile = find.byKey(Key('library-target-${_full.id}'));

  testWidgets('browsing lists only goals with something to study',
      (tester) async {
    await pump(tester, const LibraryScreen(), withContent: {_full.id});
    expect(fullTile, findsOneWidget);
    expect(emptyTile, findsNothing);
  });

  testWidgets('browsing leaves out no goal you can study', (tester) async {
    final goals = [for (var i = 0; i < 9; i++) _goal('full-$i')];
    await pump(tester, const LibraryScreen(),
        goals: goals, withContent: {for (final g in goals) g.id});
    for (final g in goals) {
      expect(find.byKey(Key('library-target-${g.id}')), findsOneWidget);
    }
  });

  testWidgets('a failed check never hides goals', (tester) async {
    await pump(tester, const LibraryScreen(), withContent: null);
    expect(fullTile, findsOneWidget);
    expect(emptyTile, findsOneWidget);
  });

  testWidgets('search still finds an empty goal, labelled and last',
      (tester) async {
    await pump(tester, const LibraryScreen(initialQuery: 'Goal'),
        withContent: {_full.id});
    expect(find.descendant(of: emptyTile, matching: find.textContaining('No lessons yet')),
        findsOneWidget);
    expect(find.descendant(of: fullTile, matching: find.textContaining('No lessons yet')),
        findsNothing);
    expect(tester.getTopLeft(fullTile).dy,
        lessThan(tester.getTopLeft(emptyTile).dy));
  });

  testWidgets('an empty goal offers tracking, not "Start Learning"',
      (tester) async {
    await pump(tester, TargetDetailScreen(targetId: _empty.id),
        withContent: {_full.id});
    expect(find.byKey(const Key('target-no-lessons-note')), findsOneWidget);
    expect(find.text('Track this goal'), findsOneWidget);
    expect(find.text('Start Learning'), findsNothing);
  });

  testWidgets('a goal with lessons offers "Start Learning"', (tester) async {
    await pump(tester, TargetDetailScreen(targetId: _full.id),
        withContent: {_full.id});
    expect(find.byKey(const Key('target-no-lessons-note')), findsNothing);
    expect(find.text('Start Learning'), findsOneWidget);
  });
}

class _GuestAuthNotifier extends StateNotifier<AuthState>
    implements AuthNotifier {
  _GuestAuthNotifier() : super(GuestMode());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
