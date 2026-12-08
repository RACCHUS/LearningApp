import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/assessment/diagnostic_assessment.dart';
import 'package:learning_pwa/models/assessment_item.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/diagnostic_assessment_provider.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/screens/assessment/diagnostic_assessment_screen.dart';
import 'package:learning_pwa/services/assessment/diagnostic_assessment_service.dart';
import '../../test_helpers/fake_supabase_client.dart';

void main() {
  testWidgets(
    'uses exact target version, canonical renderer, and reaches report',
    (tester) async {
      final target = LearningTarget(
        id: 'target-1',
        targetType: TargetType.certification,
        title: 'Security Fundamentals',
        slug: 'security-fundamentals',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final items = [
        _item('item-1', 'Concept One'),
        _item('item-2', 'Concept Two'),
      ];
      final service = _FakeDiagnosticService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            targetDetailProvider('target-1')
                .overrideWith((ref) => Future.value(target)),
            diagnosticItemsProvider((
              targetId: 'target-1',
              targetVersionId: 'version-1',
            )).overrideWith((ref) => Future.value(items)),
            diagnosticAssessmentServiceProvider.overrideWithValue(service),
            learnerIdProvider.overrideWith((ref) => 'user-1'),
          ],
          child: const MaterialApp(
            home: DiagnosticAssessmentScreen(
              targetId: 'target-1',
              targetVersionId: 'version-1',
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Question 1 of 2'), findsOneWidget);
      expect(find.text('Canonical prompt item-1'), findsOneWidget);
      expect(find.text('Concept One'), findsOneWidget);

      await tester.tap(find.text('Answer A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      expect(find.text('Question 2 of 2'), findsOneWidget);
      expect(find.text('Canonical prompt item-2'), findsOneWidget);

      await tester.tap(find.text('Answer A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Complete Diagnostic'));
      await tester.pumpAndSettle();

      expect(find.text('Diagnostic Results'), findsOneWidget);
      expect(service.lastTargetVersionId, 'version-1');
      expect(service.lastItemIds, ['item-1', 'item-2']);
    },
  );

  testWidgets(
    'choosing "I do not know yet" moves on and is sent as not known',
    (tester) async {
      final target = LearningTarget(
        id: 'target-1',
        targetType: TargetType.certification,
        title: 'Security Fundamentals',
        slug: 'security-fundamentals',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final items = [
        _item('item-1', 'Concept One'),
        _item('item-2', 'Concept Two'),
      ];
      final service = _FakeDiagnosticService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            targetDetailProvider('target-1')
                .overrideWith((ref) => Future.value(target)),
            diagnosticItemsProvider((
              targetId: 'target-1',
              targetVersionId: 'version-1',
            )).overrideWith((ref) => Future.value(items)),
            diagnosticAssessmentServiceProvider.overrideWithValue(service),
            learnerIdProvider.overrideWith((ref) => 'user-1'),
          ],
          child: const MaterialApp(
            home: DiagnosticAssessmentScreen(
              targetId: 'target-1',
              targetVersionId: 'version-1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('diagnostic-start-note')), findsOneWidget);
      await tester.tap(find.text("I don't know yet"));
      await tester.pumpAndSettle();

      expect(find.text('Question 2 of 2'), findsOneWidget);
      expect(find.byKey(const Key('diagnostic-start-note')), findsNothing);

      await tester.tap(find.text('Previous'));
      await tester.pumpAndSettle();
      expect(find.text('Marked: not known yet'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Answer A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Complete Diagnostic'));
      await tester.pumpAndSettle();

      expect(find.text('Diagnostic Results'), findsOneWidget);
      expect(service.lastSubmissions.map((s) => s.itemId), ['item-1', 'item-2']);
      expect(service.lastSubmissions.first.response, DiagnosticDontKnow.instance);
      expect(service.lastSubmissions.last.response, isNot(DiagnosticDontKnow.instance));
    },
  );

  group('opened through the app router', () {
    late int itemLoads;

    Future<void> pumpTargetPage(WidgetTester tester) async {
      itemLoads = 0;
      final target = LearningTarget(
        id: 'target-1',
        targetType: TargetType.certification,
        title: 'Security Fundamentals',
        slug: 'security-fundamentals',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final router = GoRouter(
        initialLocation: '/target/target-1',
        routes: [
          GoRoute(
            path: '/target/:targetId',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    context.push('/target/target-1/diagnostic/version-1'),
                child: const Text('Take Diagnostic'),
              ),
            ),
          ),
          GoRoute(
            path: '/target/:targetId/diagnostic/:targetVersionId',
            builder: (_, state) => DiagnosticAssessmentScreen(
              targetId: state.pathParameters['targetId']!,
              targetVersionId: state.pathParameters['targetVersionId']!,
            ),
          ),
          GoRoute(
            path: '/target/:targetId/outline',
            builder: (_, __) => Scaffold(
              appBar: AppBar(),
              body: const Text('OUTLINE DESTINATION'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            targetDetailProvider('target-1')
                .overrideWith((ref) => Future.value(target)),
            // Each sitting gets its own questions, as for a returning learner.
            diagnosticItemsProvider((
              targetId: 'target-1',
              targetVersionId: 'version-1',
            )).overrideWith((ref) {
              itemLoads++;
              return Future.value([
                _item('sitting-$itemLoads-a', 'Concept One'),
                _item('sitting-$itemLoads-b', 'Concept Two'),
              ]);
            }),
            diagnosticAssessmentServiceProvider
                .overrideWithValue(_FakeDiagnosticService()),
            learnerIdProvider.overrideWith((ref) => 'user-1'),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> takeDiagnostic(WidgetTester tester, int sitting) async {
      await tester.tap(find.text('Take Diagnostic'));
      await tester.pumpAndSettle();
      expect(find.text('Question 1 of 2'), findsOneWidget);
      expect(find.text('Canonical prompt sitting-$sitting-a'), findsOneWidget);
      await tester.tap(find.text('Answer A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Answer A'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Complete Diagnostic'));
      await tester.pumpAndSettle();
      expect(find.text('Diagnostic Results'), findsOneWidget);
    }

    testWidgets('closing the report returns to the target page every time',
        (tester) async {
      await pumpTargetPage(tester);
      for (var sitting = 1; sitting <= 3; sitting++) {
        await takeDiagnostic(tester, sitting);
        await tester.tap(find.byTooltip('Close report'));
        await tester.pumpAndSettle();
        expect(
          find.text('Take Diagnostic'),
          findsOneWidget,
          reason: 'after sitting $sitting',
        );
        expect(find.textContaining('Question '), findsNothing);
      }
    });

    testWidgets('the outline opened from the report leads back to the report',
        (tester) async {
      await pumpTargetPage(tester);
      await takeDiagnostic(tester, 1);
      await tester.tap(find.text('View Target Outline'));
      await tester.pumpAndSettle();
      expect(find.text('OUTLINE DESTINATION'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Diagnostic Results'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Take Diagnostic'), findsOneWidget);
    });
  });

  testWidgets('explicit exam part never invokes raw legacy item loader',
      (tester) async {
    var unsafeLoads=0;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith((ref)=>_ScreenAuth(AuthInitial())),
        examPartDiagnosticItemsProvider((
          targetId:'target-1',targetVersionId:'version-1',examPartKey:'part_a',
        )).overrideWith((ref) async {
          unsafeLoads++;
          throw StateError('Protected raw item read should never run');
        }),
      ],
      child: const MaterialApp(
        home: DiagnosticAssessmentScreen(
          targetId:'target-1',targetVersionId:'version-1',
          examPartKey:'part_a',
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sign in with a permanent account'),findsOneWidget);
    expect(unsafeLoads,0);
    expect(find.text('Complete Diagnostic'),findsNothing);
  });

}

DiagnosticAssessmentItem _item(String id, String conceptName) {
  return DiagnosticAssessmentItem(
    item: AssessmentItem(
      id: id,
      interactionType: AssessmentInteractionType.singleChoice,
      prompt: 'Canonical prompt $id',
      responseSpec: const {
        'options': ['Answer A', 'Answer B'],
      },
      scoringSpec: const {'correct_index': 0},
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
    concepts: [
      DiagnosticConceptRef(
        conceptId: 'concept-$id',
        conceptName: conceptName,
      ),
    ],
  );
}

class _FakeDiagnosticService extends DiagnosticAssessmentService {
  _FakeDiagnosticService() : super(supabase: FakeSupabaseClient());

  String? lastTargetVersionId;
  List<String> lastItemIds = const [];
  List<DiagnosticAnswerSubmission> lastSubmissions = const [];
  String? lastExamPartKey;

  @override
  Future<DiagnosticAssessmentReport> evaluateDiagnosticSession({
    required String userId,
    required String targetId,
    required String targetTitle,
    required String targetVersionId,
    required List<DiagnosticAssessmentItem> items,
    required List<DiagnosticAnswerSubmission> submissions,
  }) async {
    lastTargetVersionId = targetVersionId;
    lastItemIds = items.map((entry) => entry.item.id).toList();
    lastSubmissions = submissions;
    return DiagnosticAssessmentReport(
      id: 'report-1',
      targetId: targetId,
      targetTitle: targetTitle,
      targetVersionId: targetVersionId,
      completedAt: DateTime(2026),
      totalQuestions: items.length,
      correctQuestions: items.length,
      partialQuestions: 0,
      overallEvidenceScore: 1.0,
      evidenceBand: DiagnosticEvidenceBand.strongEvidence,
      conceptEvaluations: const [],
      reinforcementPriorities: const [],
      strongEvidenceConcepts: const [],
      evidencePersisted: true,
    );
  }

  @override
  Future<DiagnosticAssessmentReport> evaluatePartDiagnosticSession({
    required String userId,
    required String targetId,
    required String targetTitle,
    required String targetVersionId,
    required String examPartKey,
    required List<DiagnosticAssessmentItem> items,
    required List<DiagnosticAnswerSubmission> submissions,
  }) async {
    lastExamPartKey = examPartKey;
    final result = await evaluateDiagnosticSession(
      userId: userId,
      targetId: targetId,
      targetTitle: targetTitle,
      targetVersionId: targetVersionId,
      items: items,
      submissions: submissions,
    );
    return result.copyWith(
      examPartKey: examPartKey,
      curriculumRootNodeId: 'root-a',
      learnerId: userId,
    );
  }

}

class _ScreenAuth extends StateNotifier<AuthState> implements AuthNotifier {
  _ScreenAuth(super.initial);
  @override
  dynamic noSuchMethod(Invocation invocation)=>super.noSuchMethod(invocation);
}
