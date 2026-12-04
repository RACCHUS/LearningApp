import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/skill.dart';
import 'package:learning_pwa/providers/skill_stats_provider.dart';
import 'package:learning_pwa/screens/skills/skills_profile_screen.dart';
import 'package:learning_pwa/services/skill_assessment_service.dart';

class _FakeUserSkillStatsNotifier extends StateNotifier<AsyncValue<List<UserSkillStats>>>
    implements UserSkillStatsNotifier {
  _FakeUserSkillStatsNotifier(List<UserSkillStats> stats)
      : super(AsyncValue.data(stats));

  @override
  bool get signedIn => true;

  @override
  Future<void> refresh() async {}

  @override
  UserSkillStats? getStatsForSkill(String skillId) => null;

  @override
  List<UserSkillStats> getTopSkills({int limit = 5}) => [];

  @override
  List<UserSkillStats> getNeedsPractice({int limit = 5}) => [];
}

/// Answers like the real service: refuses without a user.
class _FakeService implements SkillAssessmentService {
  String? userId;
  int calls = 0;
  Completer<void>? hold;

  @override
  Future<List<UserSkillStats>> getUserSkillStats() async {
    calls++;
    final user = userId;
    if (user == null) throw Exception('User must be authenticated');
    await hold?.future;
    final now = DateTime(2026);
    return [
      UserSkillStats(
        id: 'stat-$user',
        userId: user,
        skillId: 'skill-$user',
        level: 80,
        isVerified: true,
        createdAt: now,
        updatedAt: now,
        skill: Skill(
          id: 'skill-$user',
          name: 'Skill of $user',
          slug: 'skill-$user',
          createdAt: now,
        ),
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _testUser = StateProvider<String?>((ref) => null);

void main() {
  group('SkillsProfileScreen and signing in', () {
    late _FakeService service;

    Future<ProviderContainer> pump(WidgetTester tester) async {
      service = _FakeService();
      final container = ProviderContainer(overrides: [
        skillAssessmentServiceProvider.overrideWithValue(service),
        skillStatsUserIdProvider.overrideWith((ref) => ref.watch(_testUser)),
        skillsProvider.overrideWith((ref) async => []),
      ]);
      addTearDown(container.dispose);
      final router = GoRouter(
        initialLocation: '/skills',
        routes: [
          GoRoute(path: '/skills', builder: (_, __) => const SkillsProfileScreen()),
          GoRoute(path: '/login', builder: (_, __) => const Scaffold(body: Text('LOGIN'))),
        ],
      );
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();
      return container;
    }

    void signIn(ProviderContainer container, String? user) {
      service.userId = user;
      container.read(_testUser.notifier).state = user;
    }

    testWidgets('signed out it asks to log in and shows no error', (tester) async {
      await pump(tester);

      expect(find.textContaining('Error'), findsNothing);
      expect(find.textContaining('authenticated'), findsNothing);
      expect(find.text('Log in to see your skills'), findsOneWidget);
      expect(service.calls, 0);

      await tester.tap(find.byKey(const Key('skills-log-in')));
      await tester.pumpAndSettle();
      expect(find.text('LOGIN'), findsOneWidget);
    });

    testWidgets('signing in, switching account and signing out show the right results', (tester) async {
      final container = await pump(tester);

      signIn(container, 'a');
      await tester.pumpAndSettle();
      expect(find.text('Skill of a'), findsOneWidget);
      expect(find.text('Log in to see your skills'), findsNothing);

      signIn(container, 'b');
      await tester.pumpAndSettle();
      expect(find.text('Skill of b'), findsOneWidget);
      expect(find.text('Skill of a'), findsNothing);

      signIn(container, null);
      await tester.pumpAndSettle();
      expect(find.text('Skill of b'), findsNothing);
      expect(find.text('Log in to see your skills'), findsOneWidget);
    });

    testWidgets('results that arrive after signing out are dropped', (tester) async {
      final container = await pump(tester);

      final hold = service.hold = Completer<void>();
      signIn(container, 'a');
      await tester.pump();
      signIn(container, null);
      await tester.pump();
      hold.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Skill of a'), findsNothing);
      expect(container.read(userSkillStatsProvider).value, isEmpty);
    });
  });

  group('SkillsProfileScreen & SkillsSummaryCard verification isolation', () {
    testWidgets('excludes unverified/practice skills from verified average level calculation', (tester) async {
      final now = DateTime.now();
      final stats = [
        UserSkillStats(
          id: 'stat-1',
          userId: 'user-1',
          skillId: 'skill-verified',
          level: 80,
          isVerified: true,
          createdAt: now,
          updatedAt: now,
          skill: Skill(
            id: 'skill-verified',
            name: 'Verified Dart',
            slug: 'verified-dart',
            createdAt: now,
          ),
        ),
        UserSkillStats(
          id: 'stat-2',
          userId: 'user-1',
          skillId: 'skill-unverified',
          level: 20, // Low unverified score should NOT pull down the 80 verified level
          isVerified: false,
          createdAt: now,
          updatedAt: now,
          skill: Skill(
            id: 'skill-unverified',
            name: 'Practice Python',
            slug: 'practice-python',
            createdAt: now,
          ),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            skillStatsUserIdProvider.overrideWithValue('user-1'),
            userSkillStatsProvider.overrideWith((ref) => _FakeUserSkillStatsNotifier(stats)),
            skillsProvider.overrideWith((ref) async => []),
          ],
          child: const MaterialApp(
            home: SkillsProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Total skills should report 2
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Total Skills'), findsOneWidget);

      // Verified Level should be 80 in summary card and 80 in the stat card
      expect(find.text('80'), findsNWidgets(2));
      expect(find.text('Verified Level'), findsOneWidget);

      // Verified count should be 1
      expect(find.text('1'), findsOneWidget);
      expect(find.text('Verified'), findsOneWidget);

      // Exclusion note should be visible
      expect(find.text('1 practice/unverified skill excluded from verified level'), findsOneWidget);

      // Overall verified level label should be visible
      expect(find.text('Overall Verified Skill Level'), findsOneWidget);

      // The unverified card should render the Practice badge
      expect(find.text('Practice'), findsOneWidget);
    });

    testWidgets('displays practice mode state when all user skill assessments are unverified', (tester) async {
      final now = DateTime.now();
      final stats = [
        UserSkillStats(
          id: 'stat-1',
          userId: 'user-1',
          skillId: 'skill-1',
          level: 90,
          isVerified: false,
          createdAt: now,
          updatedAt: now,
          skill: Skill(
            id: 'skill-1',
            name: 'Legacy Practice Skill',
            slug: 'legacy-practice-skill',
            createdAt: now,
          ),
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            skillStatsUserIdProvider.overrideWithValue('user-1'),
            userSkillStatsProvider.overrideWith((ref) => _FakeUserSkillStatsNotifier(stats)),
            skillsProvider.overrideWith((ref) async => []),
          ],
          child: const MaterialApp(
            home: SkillsProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verified level should be 0 because 0 verified skills exist
      expect(find.text('0'), findsNWidgets(2)); // Verified Level 0 and Verified count 0
      expect(find.text('No verified skill assessments yet (Practice mode)'), findsOneWidget);
      expect(find.text('1 practice/unverified skill excluded from verified level'), findsOneWidget);
      expect(find.text('Practice'), findsOneWidget);
    });
  });
}