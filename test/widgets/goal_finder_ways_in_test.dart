import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/data/help_topics.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/available_lessons_provider.dart';
import 'package:learning_pwa/providers/canonical_taxonomy_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/put_it_to_use_provider.dart';
import 'package:learning_pwa/providers/resume_provider.dart';
import 'package:learning_pwa/providers/scope_resolver_provider.dart';
import 'package:learning_pwa/screens/library/library_screen.dart';
import 'package:learning_pwa/screens/targets/target_detail_screen.dart';
import 'package:learning_pwa/screens/taxonomy/occupation_detail_screen.dart';
import 'package:learning_pwa/services/learning_target_service.dart';
import 'package:learning_pwa/widgets/learn/context_switcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/resume_fakes.dart';

class _NoTargetsService implements LearningTargetService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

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

/// The ways into Help me figure it out (figure-it-out plan §14, FIO-3):
/// each shows only while learning.goal_finder is on.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final on in [true, false]) {
    final shown = on ? findsOneWidget : findsNothing;
    final label = on ? 'switch on' : 'switch off';

    testWidgets('Library: Your plans row and Help me choose card ($label)', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            goalFinderEnabledProvider.overrideWithValue(on),
            authProvider.overrideWith((ref) => FakeAuth(GuestMode())),
            resumeBuilderEnabledProvider.overrideWithValue(false),
            putItToUseEnabledProvider.overrideWithValue(false),
            learningContextsProvider.overrideWith(
              (ref) =>
                  LearningContextsNotifier.stub(const LearningContextsState()),
            ),
            activeResolvedScopeProvider.overrideWith(
              (ref) => Future.value(null),
            ),
            catalogClustersProvider.overrideWith(
              (ref) => Future.value(const []),
            ),
            assetLessonsProvider.overrideWith((ref) => Future.value(const [])),
            remoteCatalogLessonsProvider.overrideWith(
              (ref) => Future.value(const []),
            ),
            offlineCatalogLessonsProvider.overrideWith(
              (ref) => Future.value(const []),
            ),
            learningTargetServiceProvider.overrideWithValue(
              _NoTargetsService(),
            ),
            targetsListProvider((
              type: null,
              types: null,
              search: null,
            )).overrideWith((ref) => Future.value(const <LearningTarget>[])),
          ],
          child: const MaterialApp(home: LibraryScreen()),
        ),
      );
      await _settle(tester);
      expect(find.byKey(const Key('library-your-plans')), shown);
      expect(find.byKey(const Key('library-help-me-choose')), shown);
      if (on) {
        expect(
          find.text('Plans you save from Help me figure it out'),
          findsOneWidget,
        );
      }
    });

    testWidgets('Learn: + Help me choose something in the switcher ($label)', (
      tester,
    ) async {
      LearningContext ctx(String id, String name) => LearningContext(
        id: id,
        userId: 'u1',
        label: name,
        rootType: ContextRootType.target,
        rootId: 'target-$id',
        lastActiveAt: DateTime(2026, 1, 1),
      );
      final state = LearningContextsState(
        contexts: [ctx('1', 'Algebra'), ctx('2', 'Spanish')],
        activeId: '1',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            goalFinderEnabledProvider.overrideWithValue(on),
            learningContextsProvider.overrideWith(
              (ref) => LearningContextsNotifier.stub(state),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              appBar: AppBar(title: ContextSwitcher(state: state)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('context-switcher')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-something')), findsOneWidget);
      expect(find.byKey(const Key('help-me-choose-something')), shown);
    });

    testWidgets('a goal page: Is this right for me? and What does this lead '
        'to? ($label)', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            goalFinderEnabledProvider.overrideWithValue(on),
            targetIdsWithContentProvider.overrideWith(
              (ref) => Future.value(null),
            ),
            authProvider.overrideWith((ref) => FakeAuth(GuestMode())),
            targetDetailProvider(
              _goal.id,
            ).overrideWith((ref) => Future.value(_goal)),
            targetVersionProvider(
              _goal.id,
            ).overrideWith((ref) => Future.value(null)),
          ],
          child: MaterialApp(home: TargetDetailScreen(targetId: _goal.id)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('target-right-for-me')), shown);
      expect(find.byKey(const Key('target-leads-to')), shown);
    });

    testWidgets('a job page: Help me choose ($label)', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            goalFinderEnabledProvider.overrideWithValue(on),
            targetIdsWithContentProvider.overrideWith((ref) async => null),
          ],
          child: const MaterialApp(
            home: OccupationDetailScreen(occupationCode: '15-1252'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('occupation-help-me-choose')), shown);
    });
  }

  test('Help: "Choosing what to learn" shows only while the switch is on', () {
    final topic = helpTopics.firstWhere(
      (t) => t.id == 'choosing-what-to-learn',
    );
    expect(topic.featureKey, SiteFeatureKeys.learningGoalFinder);
    expect(topic.actionRoute, '/figure-it-out');
  });
}
