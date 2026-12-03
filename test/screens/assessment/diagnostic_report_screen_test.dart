import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/assessment/diagnostic_assessment.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/user_concept_state.dart';
import 'package:learning_pwa/providers/diagnostic_assessment_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/screens/assessment/diagnostic_report_screen.dart';
import 'package:learning_pwa/services/assessment/diagnostic_assessment_service.dart';
import '../../test_helpers/fake_supabase_client.dart';

const _account = '11111111-2222-3333-4444-555555555555';
const _logIn = 'Log in before a diagnostic to save its results.';

void main() {
  Future<void> pumpUnsaved(WidgetTester tester, String learner) =>
      tester.pumpWidget(
        ProviderScope(
          overrides: [learnerIdProvider.overrideWith((ref) => learner)],
          child: MaterialApp(
            home: DiagnosticReportScreen(
              report: _report(evidencePersisted: false),
            ),
          ),
        ),
      );

  // Both placeholders the app uses when nobody is logged in.
  for (final guest in ['local-user', '']) {
    testWidgets('a guest ("$guest") is told to log in, not shown an error',
        (tester) async {
      await pumpUnsaved(tester, guest);
      expect(find.text(_logIn), findsOneWidget);
      expect(find.textContaining('could not be saved'), findsNothing);
      // Making a study set needs an account, so it could only fail.
      expect(
        find.byKey(const Key('generate-remedial-set-button')),
        findsNothing,
      );
      expect(find.text('Gap Concept'), findsWidgets);
    });
  }

  testWidgets('a logged-in learner still sees that saving failed',
      (tester) async {
    await pumpUnsaved(tester, _account);
    expect(find.textContaining('could not be saved'), findsOneWidget);
    expect(find.text(_logIn), findsNothing);
    expect(
      find.byKey(const Key('generate-remedial-set-button')),
      findsOneWidget,
    );
  });

  testWidgets('remedial persistence failure is surfaced and never reports success',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          diagnosticAssessmentServiceProvider.overrideWithValue(
            _FailingDiagnosticService(),
          ),
          learnerIdProvider.overrideWith((ref) => _account),
        ],
        child: MaterialApp(
          home: DiagnosticReportScreen(report: _report()),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('generate-remedial-set-button')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Could not create the study set'),
      findsOneWidget,
    );
    expect(find.textContaining('Study set created:'), findsNothing);
  });

  testWidgets('Start Curriculum creates the target context before navigating',
      (tester) async {
    final contexts = _CapturingContextsNotifier();
    final router = GoRouter(
      initialLocation: '/report',
      routes: [
        GoRoute(
          path: '/report',
          builder: (_, __) => DiagnosticReportScreen(report: _report()),
        ),
        GoRoute(
          path: '/learn',
          builder: (_, __) => const Scaffold(body: Text('LEARN DESTINATION')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          learningContextsProvider.overrideWith((ref) => contexts),
          learnerIdProvider.overrideWith((ref) => 'user-1'),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    await tester.tap(
      find.byKey(const Key('diagnostic-start-curriculum-button')),
    );
    await tester.pumpAndSettle();

    expect(contexts.lastRootId, 'target-1');
    expect(contexts.lastTargetVersionId, 'version-1');
    expect(contexts.lastRootType, ContextRootType.target);
    expect(find.text('LEARN DESTINATION'), findsOneWidget);
  });

  testWidgets('account switch hides scoped report and its private concepts',
      (tester) async {
    final owner = StateProvider<String>((ref) => 'learner-a');
    final scopedReport = _report().copyWith(
      examPartKey: 'part_a',
      curriculumRootNodeId: 'root-a',
      learnerId: 'learner-a',
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        learnerIdProvider.overrideWith((ref) => ref.watch(owner)),
      ],
      child: MaterialApp(
        home: DiagnosticReportScreen(report: scopedReport),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Practice part: part_a'), findsOneWidget);
    expect(find.text('Gap Concept'), findsWidgets);

    final element = tester.element(find.byType(DiagnosticReportScreen));
    final container = ProviderScope.containerOf(element);
    container.read(owner.notifier).state = 'learner-b';
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('diagnostic-account-changed')), findsOneWidget);
    expect(find.text('Gap Concept'), findsNothing);
    expect(find.text('Practice part: part_a'), findsNothing);
    expect(find.byKey(const Key('generate-remedial-set-button')), findsNothing);
  });
}

DiagnosticAssessmentReport _report({bool evidencePersisted = true}) {
  const gap = DiagnosticConceptEvaluation(
    conceptId: 'concept-gap',
    conceptName: 'Gap Concept',
    testedItemsCount: 2,
    weightedEvidenceEarned: 0.5,
    weightedEvidencePossible: 2.0,
    evidenceRatio: 0.25,
    evidenceBand: DiagnosticEvidenceBand.needsReinforcement,
    confidence: ConceptConfidence.medium,
    isReinforcementPriority: true,
  );
  return DiagnosticAssessmentReport(
    id: 'report-1',
    targetId: 'target-1',
    targetTitle: 'Target One',
    targetVersionId: 'version-1',
    completedAt: DateTime(2026),
    totalQuestions: 6,
    correctQuestions: 2,
    partialQuestions: 1,
    overallEvidenceScore: 0.4,
    evidenceBand: DiagnosticEvidenceBand.needsReinforcement,
    conceptEvaluations: const [gap],
    reinforcementPriorities: const [gap],
    strongEvidenceConcepts: const [],
    evidencePersisted: evidencePersisted,
  );
}

class _FailingDiagnosticService extends DiagnosticAssessmentService {
  _FailingDiagnosticService() : super(supabase: FakeSupabaseClient());

  @override
  Future<DiagnosticAssessmentReport> generateRemedialStudySet({
    required DiagnosticAssessmentReport report,
  }) async {
    throw StateError('database unavailable');
  }
}

class _CapturingContextsNotifier extends LearningContextsNotifier {
  _CapturingContextsNotifier()
      : super.stub(const LearningContextsState());

  String? lastRootId;
  String? lastTargetVersionId;
  ContextRootType? lastRootType;

  @override
  Future<LearningContext?> createOrSwitch({
    required String userId,
    required String label,
    required ContextRootType rootType,
    required String rootId,
    String? emoji,
    String? targetVersionId,
    String? activeFocusType,
    String? activeFocusId,
    ScopeMode scopeMode = ScopeMode.coreAndPrerequisites,
    Map<String, dynamic> scopeConfig = const {},
  }) async {
    lastRootId = rootId;
    lastTargetVersionId = targetVersionId;
    lastRootType = rootType;
    return LearningContext(
      id: 'context-1',
      userId: userId,
      label: label,
      rootType: rootType,
      rootId: rootId,
      targetVersionId: targetVersionId,
      lastActiveAt: DateTime(2026),
    );
  }
}
