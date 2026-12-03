import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/assessment_engine_provider.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/screens/assessment/mock_exam_screen.dart';
import 'package:learning_pwa/screens/targets/target_simulation_screen.dart';
import 'package:learning_pwa/services/assessment/clep_simulation_service.dart';
import 'package:learning_pwa/services/assessment/exam_evaluation_service.dart';
import 'package:learning_pwa/services/assessment/exam_practice_elapsed_clock.dart';
import 'package:learning_pwa/widgets/targets/simulation_exam_launch_card.dart';

class _MockAuthNotifier extends StateNotifier<AuthState> implements AuthNotifier {
  _MockAuthNotifier(super.initial);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ManualClock implements ExamPracticeElapsedClock {
  @override
  Duration elapsed = Duration.zero;
  @override
  void start() {}
  @override
  void stop() {}
  @override
  void reset() => elapsed = Duration.zero;
}

void main() {
  group('SimulationExamLaunchCard & TargetSimulationScreen Widget Tests', () {
    final now = DateTime.now();

    final testCollegeAlgebraVersion = TargetVersion(
      id: 'tv-clep-alg-2026',
      targetId: 'target-clep-alg',
      versionCode: '2026',
      title: 'CLEP College Algebra (2026)',
      status: TargetVersionStatus.published,
      metadata: const {
        'role': 'blueprint_authority',
        'exam_code': 'CLEP-ALG',
        'total_domains': 4,
        'passing_score': 50,
        'scale': '20-80',
        'time_limit_minutes': 90,
        'question_count_approx': 60,
        'default_question_count': 60,
        'allowed_tools': ['calculator'],
        'bank': 'simulation_exam',
      },
      createdAt: now,
      updatedAt: now,
    );

    final mockAuthenticatedUser = User(
      id: 'learner-user-1234',
      appMetadata: const {},
      userMetadata: const {'display_name': 'College Student'},
      aud: 'authenticated',
      createdAt: now.toIso8601String(),
    );

    testWidgets('SimulationExamLaunchCard renders exam specifications, tools, and single-attempt security policy', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith((ref) => _MockAuthNotifier(GuestMode())),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SimulationExamLaunchCard(
                targetVersion: testCollegeAlgebraVersion,
                targetId: 'target-clep-alg',
                targetTitle: 'CLEP College Algebra',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verify card and header
      expect(find.byKey(const Key('simulation-exam-launch-card')), findsOneWidget);
      expect(find.text('Full-length practice exam'), findsOneWidget);
      expect(find.text('CLEP-ALG'), findsOneWidget);

      // 2. Verify specifications chips
      expect(find.text('60 Questions'), findsOneWidget);
      expect(find.text('90 Minutes'), findsOneWidget);
      expect(find.text('Calculator included'), findsOneWidget);
      expect(find.text('Real exam credit score: 50'), findsOneWidget);

      // 3. Verify single-attempt security warning
      expect(find.textContaining('You can take this exam only once'), findsOneWidget);

      // 4. Verify start simulation action button
      expect(find.byKey(const Key('start-simulation-exam-button')), findsOneWidget);
      expect(find.text('Take practice exam (90 min)'), findsOneWidget);
    });

    // Our own practice exam was called official, and Psychology's page listed
    // College Algebra's topics (found 2026-12-03).
    final psychologyVersion = TargetVersion(
      id: 'tv-clep-psyc',
      targetId: 'target-clep-psyc',
      versionCode: '2026-R4',
      title: 'CLEP Introductory Psychology',
      status: TargetVersionStatus.published,
      metadata: const {
        'role': 'blueprint_authority',
        'exam_code': 'CLEP-PSYC',
        'total_domains': 13,
        'passing_score': 50,
        'recommended_credits': 3,
        'time_limit_minutes': 90,
        'default_question_count': 95,
        'bank': 'simulation_exam',
      },
      createdAt: now,
      updatedAt: now,
    );

    void expectNoOfficialClaim(WidgetTester tester) {
      final claims = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '')
          .where((t) => RegExp('official|psychometric', caseSensitive: false)
              .hasMatch(t.replaceAll('Not an official exam.', '')));
      expect(claims, isEmpty);
      expect(find.textContaining('Not an official exam.'), findsOneWidget);
    }

    for (final width in [320.0, 375.0]) {
      testWidgets('the card fits a $width px phone and does not claim to be official',
          (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(ProviderScope(
          overrides: [
            authProvider.overrideWith((ref) => _MockAuthNotifier(GuestMode())),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SimulationExamLaunchCard(
                  targetVersion: psychologyVersion,
                  targetId: 'target-clep-psyc',
                  targetTitle: 'CLEP Introductory Psychology',
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expectNoOfficialClaim(tester);
      });
    }

    testWidgets('each exam describes its own topics, and a second try is explained',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          authProvider.overrideWith(
              (ref) => _MockAuthNotifier(AuthSuccess(mockAuthenticatedUser))),
          clepSimulationServiceProvider.overrideWithValue(
            ClepSimulationService(transport: (rpcName, params) async {
              if (rpcName == 'clep_get_active_simulation_attempt') {
                return {'has_active_attempt': false};
              }
              throw const ClepSimulationException(
                'Simulation attempt already exists for this exam version',
                code: '23505',
              );
            }),
          ),
          targetDetailProvider('target-clep-psyc')
              .overrideWith((ref) async => null),
          targetVersionProvider('target-clep-psyc')
              .overrideWith((ref) async => psychologyVersion),
        ],
        child: const MaterialApp(
          home: TargetSimulationScreen(
            targetId: 'target-clep-psyc',
            targetVersionId: 'tv-clep-psyc',
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('All 13 topic areas of the exam'), findsOneWidget);
      expect(find.textContaining('Algebraic'), findsNothing);
      expect(find.textContaining('3 credits for a score of 50'), findsOneWidget);
      expectNoOfficialClaim(tester);

      await tester.tap(find.byKey(const Key('confirm-start-simulation-button')));
      await tester.pumpAndSettle();
      expect(find.textContaining('You have already taken this practice exam'),
          findsOneWidget);
    });

    testWidgets('Unauthenticated learner tapping start simulation sees authentication required dialog', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith((ref) => _MockAuthNotifier(GuestMode())),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SimulationExamLaunchCard(
                targetVersion: testCollegeAlgebraVersion,
                targetId: 'target-clep-alg',
                targetTitle: 'CLEP College Algebra',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('start-simulation-exam-button')));
      await tester.pumpAndSettle();

      // Verify authentication dialog pops up
      expect(find.text('Sign In Required'), findsOneWidget);
      expect(find.byKey(const Key('simulation-auth-sign-in-button')), findsOneWidget);
      expect(find.textContaining('You can take this practice exam only once'), findsOneWidget);
    });

    testWidgets('SimulationExamLaunchCard detects active attempt and renders resume button with remaining time', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<dynamic> mockTransport(String rpcName, Map<String, dynamic> params) async {
        if (rpcName == 'clep_get_active_simulation_attempt') {
          return {
            'has_active_attempt': true,
            'attempt_id': 'att-active-42',
            'seconds_remaining': 3450, // 3450 / 60 = 57.5 -> 58 min
            'total_questions': 60,
            'issued_at': now.toIso8601String(),
            'expires_at': now.add(const Duration(minutes: 57, seconds: 30)).toIso8601String(),
          };
        }
        throw UnimplementedError('Unexpected RPC $rpcName');
      }

      final mockClepService = ClepSimulationService(transport: mockTransport);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith((ref) => _MockAuthNotifier(AuthSuccess(mockAuthenticatedUser))),
            clepSimulationServiceProvider.overrideWithValue(mockClepService),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SimulationExamLaunchCard(
                targetVersion: testCollegeAlgebraVersion,
                targetId: 'target-clep-alg',
                targetTitle: 'CLEP College Algebra',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify active attempt indicator and resume button
      expect(find.text('Practice exam in progress'), findsOneWidget);
      expect(find.byKey(const Key('resume-simulation-exam-button')), findsOneWidget);
      expect(find.textContaining('Resume practice exam (58 min left)'), findsOneWidget);
    });

    testWidgets('SimulationExamLaunchCard renders SizedBox.shrink if target version is not simulation exam eligible', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final nonEligibleVersion = TargetVersion(
        id: 'tv-generic',
        targetId: 'target-generic',
        versionCode: '2026',
        title: 'Generic Exam',
        status: TargetVersionStatus.published,
        metadata: const {
          'role': 'blueprint_authority',
          'exam_code': 'GEN-101',
          // Missing bank: 'simulation_exam'
        },
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith((ref) => _MockAuthNotifier(AuthSuccess(mockAuthenticatedUser))),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SimulationExamLaunchCard(
                targetVersion: nonEligibleVersion,
                targetId: 'target-generic',
                targetTitle: 'Generic Exam',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('simulation-exam-launch-card')), findsNothing);
    });

    testWidgets('TargetSimulationScreen provides full briefing and launches into 60-question MockExamScreen with calculator tool', (tester) async {
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<dynamic> mockTransport(String rpcName, Map<String, dynamic> params) async {
        if (rpcName == 'clep_issue_simulation_exam') {
          return {
            'attempt_id': 'att-sim-101',
            'target_version_id': 'tv-clep-alg-2026',
            'total_questions': 60,
            'time_limit_minutes': 90,
            'issued_at': now.toIso8601String(),
            'expires_at': now.add(const Duration(minutes: 95)).toIso8601String(),
            'domains': [
              {'id': 'd1', 'code': '1.0', 'title': 'Algebraic operations', 'weight': 0.25},
              {'id': 'd2', 'code': '2.0', 'title': 'Equations and inequalities', 'weight': 0.25},
              {'id': 'd3', 'code': '3.0', 'title': 'Functions and their properties', 'weight': 0.30},
              {'id': 'd4', 'code': '4.0', 'title': 'Number systems and operations', 'weight': 0.20},
            ],
            'questions': [
              {
                'id': 'alg-sim-item-1',
                'interaction_type': 'single_choice',
                'prompt': 'Solve the linear inequality 3x - 5 > 7.',
                'domain_code': '2.0',
                'response_spec': {
                  'options': ['x > 4', 'x < 4', 'x > 2/3', 'x < 2/3'],
                },
                'metadata': {
                  'bank': 'simulation_exam',
                  'item_role': 'summative_simulation',
                  'domain_code': '2.0',
                },
                'concept_ids': ['alg-linear-inequalities'],
              },
            ],
          };
        }
        throw UnimplementedError('Unexpected RPC $rpcName');
      }

      final mockClepService = ClepSimulationService(transport: mockTransport);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith((ref) => _MockAuthNotifier(AuthSuccess(mockAuthenticatedUser))),
            clepSimulationServiceProvider.overrideWithValue(mockClepService),
            targetDetailProvider('target-clep-alg').overrideWith(
              (ref) async => LearningTarget(
                id: 'target-clep-alg',
                slug: 'clep-college-algebra',
                title: 'CLEP College Algebra',
                targetType: TargetType.certification,
                status: TargetStatus.published,
                isPublic: true,
                createdAt: now,
                updatedAt: now,
              ),
            ),
            targetVersionProvider('target-clep-alg').overrideWith(
              (ref) async => testCollegeAlgebraVersion,
            ),
          ],
          child: const MaterialApp(
            home: TargetSimulationScreen(
              targetId: 'target-clep-alg',
              targetVersionId: 'tv-clep-alg-2026',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Verify Briefing Screen Details
      expect(find.text('Practice exam'), findsOneWidget);
      expect(find.text('About this exam'), findsOneWidget);
      expect(find.textContaining('Algebraic operations 25% · Equations and inequalities 25%'), findsOneWidget);
      expect(find.textContaining('A scientific calculator is built in'), findsOneWidget);

      // 2. Start Simulation Exam
      expect(find.byKey(const Key('confirm-start-simulation-button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-start-simulation-button')));
      await tester.pumpAndSettle();

      // 3. Verify MockExamScreen loaded with calculator button and issued item
      expect(find.byType(MockExamScreen), findsOneWidget);
      expect(find.byKey(const Key('exam_calculator_button')), findsOneWidget);
      expect(find.text('Solve the linear inequality 3x - 5 > 7.'), findsOneWidget);
      expect(find.text('x > 4'), findsOneWidget);
    });

    group('opened through the app router', () {
      late _ManualClock clock;
      late List<String> rpcCalls;

      Future<void> startExam(WidgetTester tester) async {
        tester.view.physicalSize = const Size(1200, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        clock = _ManualClock();
        rpcCalls = [];

        final service = ClepSimulationService(transport: (rpcName, params) async {
          rpcCalls.add(rpcName);
          return switch (rpcName) {
            'clep_issue_simulation_exam' => {
                'attempt_id': 'att-router',
                'target_version_id': 'tv-clep-alg-2026',
                'total_questions': 1,
                'time_limit_minutes': 90,
                'issued_at': now.toIso8601String(),
                'expires_at':
                    now.add(const Duration(minutes: 95)).toIso8601String(),
                'domains': [
                  {'id': 'd1', 'code': '1.0', 'title': 'Algebra', 'weight': 1.0},
                ],
                'questions': [
                  {
                    'id': 'item-1',
                    'interaction_type': 'single_choice',
                    'prompt': 'Solve 2x + 6 = 14.',
                    'domain_code': '1.0',
                    'response_spec': {
                      'options': ['x = 4', 'x = 5', 'x = 3', 'x = 10'],
                    },
                    'metadata': {'bank': 'simulation_exam', 'domain_code': '1.0'},
                    'concept_ids': ['concept-1'],
                  },
                ],
              },
            'clep_submit_simulation_exam' => {
                'attempt_id': params['p_attempt_id'],
                'target_version_id': 'tv-clep-alg-2026',
                'raw_score': 1,
                'total_questions': 1,
                'accuracy_percentage': 100.0,
                'time_spent_seconds': 120,
                'readiness_indicator': 'Ready',
                'is_calibrated_clep_score': false,
                'scoring_disclaimer': 'Estimate only.',
                'results': [
                  {
                    'id': 'item-1',
                    'answered': true,
                    'is_correct': true,
                    'user_answer': 0,
                    'concept_ids': ['concept-1'],
                  },
                ],
              },
            _ => throw UnimplementedError('Unexpected RPC $rpcName'),
          };
        });

        final router = GoRouter(
          initialLocation: '/target/target-clep-alg',
          routes: [
            GoRoute(
              path: '/target/:targetId',
              builder: (context, _) => Scaffold(
                body: Column(
                  children: [
                    const Text('TARGET PAGE'),
                    TextButton(
                      onPressed: () => context.push(
                          '/target/target-clep-alg/simulation/tv-clep-alg-2026'),
                      child: const Text('Open exam'),
                    ),
                    TextButton(
                      onPressed: () =>
                          context.push('/target/target-clep-alg/outline'),
                      child: const Text('Open outline'),
                    ),
                  ],
                ),
              ),
            ),
            GoRoute(
              path: '/target/:targetId/simulation/:targetVersionId',
              builder: (_, state) => TargetSimulationScreen(
                targetId: state.pathParameters['targetId']!,
                targetVersionId: state.pathParameters['targetVersionId']!,
              ),
            ),
            GoRoute(
              path: '/target/:targetId/outline',
              builder: (_, __) =>
                  Scaffold(appBar: AppBar(), body: const Text('OUTLINE PAGE')),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(
                  (ref) => _MockAuthNotifier(AuthSuccess(mockAuthenticatedUser))),
              clepSimulationServiceProvider.overrideWithValue(service),
              examSessionProvider.overrideWith((ref) => ExamSessionNotifier(
                    ExamEvaluationService(),
                    clock: clock,
                    clepSimulationService: service,
                  )),
              targetDetailProvider('target-clep-alg')
                  .overrideWith((ref) async => null),
              targetVersionProvider('target-clep-alg')
                  .overrideWith((ref) async => testCollegeAlgebraVersion),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open exam'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm-start-simulation-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('x = 4'));
        await tester.pumpAndSettle();
      }

      Future<void> expectReportClosesToTargetPage(WidgetTester tester) async {
        expect(find.text('Practice Results'), findsOneWidget);
        await tester.tap(find.byTooltip('Done'));
        await tester.pumpAndSettle();
        expect(find.text('TARGET PAGE'), findsOneWidget);

        await tester.tap(find.text('Open outline'));
        await tester.pumpAndSettle();
        expect(find.text('OUTLINE PAGE'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(TargetSimulationScreen), findsNothing);
        expect(find.text('TARGET PAGE'), findsOneWidget);
        expect(rpcCalls.where((c) => c == 'clep_issue_simulation_exam'),
            hasLength(1));
        expect(rpcCalls.where((c) => c == 'clep_submit_simulation_exam'),
            hasLength(1));
      }

      testWidgets('a finished exam does not come back after the next page',
          (tester) async {
        await startExam(tester);
        await tester.tap(find.text('Finish Exam'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Submit Practice'));
        await tester.pumpAndSettle();
        await expectReportClosesToTargetPage(tester);
      });

      testWidgets('time running out with the calculator open leads to the report',
          (tester) async {
        await startExam(tester);
        await tester.tap(find.byKey(const Key('exam_calculator_button')));
        await tester.pumpAndSettle();

        clock.elapsed = const Duration(minutes: 90);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        final closeCalculator =
            find.byKey(const Key('close_calculator_sheet_button'));
        if (closeCalculator.evaluate().isNotEmpty) {
          await tester.tap(closeCalculator);
          await tester.pumpAndSettle();
        }
        await expectReportClosesToTargetPage(tester);
      });
    });
  });
}
