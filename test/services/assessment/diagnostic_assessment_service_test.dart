import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/assessment/diagnostic_assessment.dart';
import 'package:learning_pwa/models/assessment_item.dart';
import 'package:learning_pwa/models/user_concept_state.dart';
import 'package:learning_pwa/services/assessment/assessment_grading_service.dart';
import 'package:learning_pwa/services/assessment/diagnostic_assessment_service.dart';
import 'package:learning_pwa/services/concept_evidence_service.dart';
import 'package:learning_pwa/services/saved_study_set_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;
import '../../test_helpers/fake_supabase_client.dart';

void main() {
  group('DiagnosticAssessmentService canonical content', () {
    test('selects only persisted canonical items and never fabricates fallback questions',
        () async {
      final fake = _canonicalDiagnosticClient(itemCount: 6);
      final service = DiagnosticAssessmentService(supabase: fake);

      final items = await service.generatePreAssessment(
        targetId: 'target-1',
        targetVersionId: 'version-1',
      );

      expect(items, hasLength(6));
      expect(
        items.map((entry) => entry.item.id),
        everyElement(startsWith('item-')),
      );
      expect(
        items.map((entry) => entry.item.prompt),
        everyElement(startsWith('Canonical question')),
      );
      expect(
        items.map((entry) => entry.primaryConcept.conceptId).toSet(),
        hasLength(3),
      );
    });

    test('excludes malformed multi-select items from diagnostic coverage',
        () async {
      final fake = _canonicalDiagnosticClient(itemCount: 6);
      fake.setTableData(
        'assessment_items',
        List.generate(6, (index) {
          if (index == 0) {
            return {
              'id': 'item-1',
              'origin_target_version_id': 'version-1',
              'interaction_type': 'multi_select',
              'prompt': 'Malformed multi-select',
              'response_spec': {
                'options': ['A', 'B', 'C'],
              },
              'scoring_spec': {
                'correct_indices': [0, 4],
                'scoring_method': 'all_or_nothing',
              },
              'difficulty': 'intermediate',
            };
          }
          return {
            'id': 'item-${index + 1}',
            'origin_target_version_id': 'version-1',
            'interaction_type': 'single_choice',
            'prompt': 'Canonical question ${index + 1}',
            'response_spec': {
              'options': ['Correct', 'Distractor'],
            },
            'scoring_spec': {'correct_index': 0},
            'difficulty': 'intermediate',
          };
        }),
      );

      final service = DiagnosticAssessmentService(supabase: fake);
      final availability = await service.getAvailability(
        targetId: 'target-1',
        targetVersionId: 'version-1',
      );

      expect(availability.availableItemCount, 5);
      expect(availability.isAvailable, isFalse);
      expect(
        () => service.generatePreAssessment(
          targetId: 'target-1',
          targetVersionId: 'version-1',
        ),
        throwsA(isA<DiagnosticUnavailableException>()),
      );
    });

    test('fails closed when canonical assessment coverage is insufficient',
        () async {
      final fake = _canonicalDiagnosticClient(itemCount: 5);
      final service = DiagnosticAssessmentService(supabase: fake);

      expect(
        () => service.generatePreAssessment(targetId: 'target-1', targetVersionId: 'version-1'),
        throwsA(isA<DiagnosticUnavailableException>()),
      );
    });

    test('fails closed when the version belongs to a different target', () async {
      final fake = _canonicalDiagnosticClient(itemCount: 6);
      final service = DiagnosticAssessmentService(supabase: fake);

      final availability = await service.getAvailability(
        targetId: 'target-other',
        targetVersionId: 'version-1',
      );

      expect(availability.isAvailable, isFalse);
      expect(availability.isPublishedVersion, isFalse);
      expect(
        () => service.generatePreAssessment(
          targetId: 'target-other',
          targetVersionId: 'version-1',
        ),
        throwsA(isA<DiagnosticUnavailableException>()),
      );
    });

    test('fails closed for a draft target version', () async {
      final fake = _canonicalDiagnosticClient(
        itemCount: 6,
        versionStatus: 'draft',
      );
      final service = DiagnosticAssessmentService(supabase: fake);

      final availability = await service.getAvailability(targetId: 'target-1', targetVersionId: 'version-1');
      expect(availability.isAvailable, isFalse);
      expect(availability.isPublishedVersion, isFalse);

      expect(
        () => service.generatePreAssessment(targetId: 'target-1', targetVersionId: 'version-1'),
        throwsA(isA<DiagnosticUnavailableException>()),
      );
    });

    test('scores with canonical evaluator and records assessment-item evidence',
        () async {
      final evidence = _CapturingEvidenceService();
      final service = DiagnosticAssessmentService(
        supabase: FakeSupabaseClient(),
        evidenceService: evidence,
      );
      final items = [
        _diagnosticItem(
          id: 'item-a',
          conceptId: 'concept-a',
          conceptName: 'Concept A',
          correctIndex: 0,
        ),
        _diagnosticItem(
          id: 'item-b',
          conceptId: 'concept-b',
          conceptName: 'Concept B',
          correctIndex: 1,
        ),
      ];

      final report = await service.evaluateDiagnosticSession(
        userId: 'user-1',
        targetId: 'target-1',
        targetTitle: 'Target',
        targetVersionId: 'version-1',
        items: items,
        submissions: const [
          DiagnosticAnswerSubmission(itemId: 'item-a', response: 0),
          DiagnosticAnswerSubmission(itemId: 'item-b', response: 0),
        ],
      );

      expect(report.correctQuestions, 1);
      expect(report.overallEvidenceScore, 0.5);
      expect(report.evidenceBand, DiagnosticEvidenceBand.needsReinforcement);
      expect(report.evidencePersisted, isTrue);
      expect(evidence.itemIds, ['item-a', 'item-b']);
      expect(evidence.values, [1.0, 0.0]);
    });

    test('"I do not know yet" scores zero and is never sent to the grader',
        () async {
      final evidence = _CapturingEvidenceService();
      final graderCalls = <List<Map<String, dynamic>>>[];
      final service = DiagnosticAssessmentService(
        supabase: FakeSupabaseClient(),
        evidenceService: evidence,
        gradingService: AssessmentGradingService(
          transport: (payload) async {
            graderCalls.add(payload);
            throw StateError('A not-known answer must not be graded.');
          },
        ),
      );
      final hiddenKey = _diagnosticItem(
        id: 'item-hidden',
        conceptId: 'concept-a',
        conceptName: 'Concept A',
        correctIndex: 0,
      );
      final items = [
        DiagnosticAssessmentItem(
          item: AssessmentItem(
            id: hiddenKey.item.id,
            interactionType: hiddenKey.item.interactionType,
            prompt: hiddenKey.item.prompt,
            responseSpec: hiddenKey.item.responseSpec,
            scoringSpec: const {},
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
          concepts: hiddenKey.concepts,
        ),
        _diagnosticItem(
          id: 'item-b',
          conceptId: 'concept-b',
          conceptName: 'Concept B',
          correctIndex: 1,
        ),
      ];

      final report = await service.evaluateDiagnosticSession(
        userId: 'user-1',
        targetId: 'target-1',
        targetTitle: 'Target',
        targetVersionId: 'version-1',
        items: items,
        submissions: const [
          DiagnosticAnswerSubmission(
            itemId: 'item-hidden',
            response: DiagnosticDontKnow.instance,
          ),
          DiagnosticAnswerSubmission(itemId: 'item-b', response: 1),
        ],
      );

      expect(graderCalls, isEmpty);
      expect(report.correctQuestions, 1);
      expect(report.partialQuestions, 0);
      expect(evidence.itemIds, ['item-hidden', 'item-b']);
      expect(evidence.values, [0.0, 1.0]);
    });

    test('remedial creation propagates persistence failure instead of faking success',
        () async {
      final service = DiagnosticAssessmentService(
        supabase: FakeSupabaseClient(),
        studySetService: _FailingStudySetService(),
      );

      expect(
        () => service.generateRemedialStudySet(
          report: _reportWithGap(),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('remedial success returns the persisted study set id', () async {
      final service = DiagnosticAssessmentService(
        supabase: FakeSupabaseClient(),
        studySetService: _SuccessfulStudySetService(),
      );

      final report = await service.generateRemedialStudySet(
        report: _reportWithGap(),
      );

      expect(report.remedialSetCreated, isTrue);
      expect(report.remedialSetId, 'saved-set-1');
      expect(report.remedialItemCount, 1);
    });
  });

  group('a repeated diagnostic', () {
    // Objective 1 has concepts 1 and 2, objective 2 has concept 3. Letters are
    // the labels: questions with the same letter are alike.
    const kinds = {
      'c1-a': ('concept-1', 'a'),
      'c1-b': ('concept-1', 'b'),
      'c2-a': ('concept-2', 'a'),
      'c2-c': ('concept-2', 'c'),
      'c3-a': ('concept-3', 'a'),
      'c3-d': ('concept-3', 'd'),
      'c3-e': ('concept-3', 'e'),
    };

    Future<List<String>> ask(
      List<String> answered, {
      int count = 3,
      User? user = _signedIn,
    }) async {
      final fake = FakeSupabaseClient(currentUser: user)
        ..setTableData('target_versions', [
          {'id': 'version-1', 'target_id': 'target-1', 'status': 'published'},
        ])
        ..setTableData('curriculum_nodes', [
          {'id': 'node-1', 'target_version_id': 'version-1'},
          {'id': 'node-2', 'target_version_id': 'version-1'},
        ])
        ..setTableData('curriculum_node_concepts', [
          for (final (n, c) in [(1, 1), (1, 2), (2, 3)])
            {
              'curriculum_node_id': 'node-$n',
              'concept_id': 'concept-$c',
              'weight': 1.0,
              'relevance': 'core',
            },
        ])
        ..setTableData('assessment_items', [
          for (final MapEntry(key: id, value: (_, kind)) in kinds.entries)
            {
              'id': id,
              'origin_target_version_id': 'version-1',
              'interaction_type': kind == 'e' ? 'multi_select' : 'single_choice',
              'prompt': id,
              'response_spec': {
                'options': ['A', 'B'],
              },
              'difficulty': kind == 'b' ? 'advanced' : 'beginner',
              'cognitive_level': switch (kind) {
                'c' => 'recall',
                'd' => 'analysis',
                _ => 'application',
              },
            },
        ])
        ..setTableData('assessment_item_concepts', [
          for (final MapEntry(key: id, value: (concept, _)) in kinds.entries)
            {
              'assessment_item_id': id,
              'concept_id': concept,
              'role': 'primary',
              'weight': 1.0,
            },
        ])
        ..setTableData('knowledge_concepts', [
          for (final n in [1, 2, 3]) {'id': 'concept-$n', 'name': 'Concept $n'},
        ])
        ..setTableData('learning_events', [
          for (final id in answered)
            {'item_type': 'assessment_item', 'item_id': id},
          // Something else with the same id is not an answer to the question.
          {'item_type': 'lesson', 'item_id': 'c2-a'},
        ]);
      final items = await DiagnosticAssessmentService(
        supabase: fake,
        shuffle: _keepOrder,
      ).generatePreAssessment(
        targetId: 'target-1',
        targetVersionId: 'version-1',
        itemCount: count,
      );
      return [for (final entry in items) entry.item.id];
    }

    test('a first sitting asks each objective before a second concept of one',
        () async {
      // node-1 holds concepts 1 and 2, node-2 holds concept 3.
      expect(await ask([]), ['c1-a', 'c3-a', 'c2-a']);
    });

    test('asks a question like an earlier one of the same objective first, and '
        'none again', () async {
      // Like c1-a: c2-a (another concept of the objective), not c3-a (another
      // objective), not c1-b (harder).
      expect((await ask(['c1-a'])).first, 'c2-a');
      // Then new questions, starting with concepts this sitting lacks.
      expect(await ask(['c1-a', 'c3-a']), ['c2-a', 'c1-b', 'c3-d']);
      expect(
        await ask(['c1-a', 'c2-a', 'c3-a'], count: 4),
        unorderedEquals(['c1-b', 'c2-c', 'c3-d', 'c3-e']),
      );
    });

    test('old questions come back only when the new ones run out', () async {
      final asked = await ask(
        ['c1-a', 'c2-a', 'c3-a', 'c1-b', 'c2-c'],
        count: 4,
      );
      expect(asked.take(2), ['c3-d', 'c3-e']);
      expect(asked, hasLength(4));
      expect(asked.toSet(), hasLength(4));
    });

    test('a signed-out visitor has no earlier answers to read', () async {
      expect(await ask(['c1-a'], user: null), ['c1-a', 'c3-a', 'c2-a']);
    });
  });

  group('a course larger than one sitting', () {
    Future<List<String>> sit(DiagnosticShuffle shuffle) async {
      final items = await DiagnosticAssessmentService(
        supabase: _wideCourseClient(),
        shuffle: shuffle,
      ).generatePreAssessment(targetId: 'target-1', targetVersionId: 'version-1');
      return [for (final entry in items) entry.primaryConcept.conceptId];
    }

    String objective(String conceptId) => conceptId.split('-')[1];

    test('one sitting asks eight different objectives', () async {
      final concepts = await sit(_keepOrder);
      expect(concepts, hasLength(8));
      expect(concepts.map(objective).toSet(), hasLength(8));
    });

    test('sittings sample the whole course, not the same eight concepts',
        () async {
      final seen = <String>{};
      final sittings = <String>{};
      for (var seed = 0; seed < 20; seed++) {
        final random = math.Random(seed);
        final concepts = await sit(<T>(List<T> list) => list.shuffle(random));
        expect(concepts.map(objective).toSet(), hasLength(8),
            reason: 'every sitting still spreads over objectives');
        seen.addAll(concepts);
        sittings.add((concepts.toList()..sort()).join(','));
      }
      // 20 concepts in the course; 8 per sitting.
      expect(seen.length, greaterThan(16));
      expect(sittings.length, greaterThan(10));
    });
  });

  test('assessment-item evidence goes to the server as concept events', () async {
    // user_concept_state is written by the server only (client writes are
    // revoked); evidence is sent through record_events (found 2026-11-30).
    final fake = FakeSupabaseClient();
    fake.setTableData('assessment_item_concepts', [
      {
        'assessment_item_id': 'item-1',
        'concept_id': 'concept-1',
        'weight': 0.75,
      },
    ]);
    final sent = <Map<String, dynamic>>[];
    fake.rpcHandler = (fn, {params}) {
      expect(fn, 'record_events');
      final events = (params!['p_events'] as List).cast<Map<String, dynamic>>();
      sent.addAll(events);
      return {
        'results': [
          for (final e in events)
            {'idempotency_key': e['idempotency_key'], 'status': 'accepted'},
        ],
      };
    };

    final recorded = await ConceptEvidenceService(supabase: fake)
        .recordAssessmentItemEvidence(
      userId: 'user-1',
      assessmentItemId: 'item-1',
      evidenceValue: 1.0,
    );

    expect(recorded, isTrue);
    expect(sent, hasLength(1));
    expect(sent.single['event_type'], 'concept_evidence');
    expect(sent.single['item_type'], 'assessment_item');
    expect(sent.single['item_id'], 'item-1');
    expect(sent.single['score'], 1.0);
    expect(sent.single['metadata'], containsPair('concept_id', 'concept-1'));
    expect(sent.single['client_seq'], 1);
    expect(sent.single['session_id'], isNotEmpty);
    expect(fake.insertedRecords, isEmpty);
  });

  test('a refused event means the evidence was not saved', () async {
    final fake = FakeSupabaseClient()
      ..setTableData('assessment_item_concepts', [
        {'assessment_item_id': 'item-1', 'concept_id': 'concept-1', 'weight': 1.0},
      ])
      ..rpcHandler = (fn, {params}) => {
            'results': [
              {'status': 'rejected_missing_idempotency_key'},
            ],
          };
    expect(
      await ConceptEvidenceService(supabase: fake).recordAssessmentItemEvidence(
        userId: 'user-1',
        assessmentItemId: 'item-1',
        evidenceValue: 0.0,
      ),
      isFalse,
    );
  });
}

void _keepOrder<T>(List<T> list) {}

/// Ten objectives, two concepts each, two questions per concept.
FakeSupabaseClient _wideCourseClient() {
  String concept(int o, int c) => 'concept-$o-$c';
  return FakeSupabaseClient()
    ..setTableData('target_versions', [
      {'id': 'version-1', 'target_id': 'target-1', 'status': 'published'},
    ])
    ..setTableData('curriculum_nodes', [
      for (var o = 0; o < 10; o++)
        {'id': 'node-$o', 'target_version_id': 'version-1'},
    ])
    ..setTableData('curriculum_node_concepts', [
      for (var o = 0; o < 10; o++)
        for (var c = 0; c < 2; c++)
          {
            'curriculum_node_id': 'node-$o',
            'concept_id': concept(o, c),
            'weight': 1.0,
            'relevance': 'core',
          },
    ])
    ..setTableData('assessment_items', [
      for (var o = 0; o < 10; o++)
        for (var c = 0; c < 2; c++)
          for (var q = 0; q < 2; q++)
            {
              'id': 'item-$o-$c-$q',
              'origin_target_version_id': 'version-1',
              'interaction_type': 'single_choice',
              'prompt': 'Question $o-$c-$q',
              'response_spec': {
                'options': ['A', 'B'],
              },
              'difficulty': 'beginner',
            },
    ])
    ..setTableData('assessment_item_concepts', [
      for (var o = 0; o < 10; o++)
        for (var c = 0; c < 2; c++)
          for (var q = 0; q < 2; q++)
            {
              'assessment_item_id': 'item-$o-$c-$q',
              'concept_id': concept(o, c),
              'role': 'primary',
              'weight': 1.0,
            },
    ])
    ..setTableData('knowledge_concepts', [
      for (var o = 0; o < 10; o++)
        for (var c = 0; c < 2; c++) {'id': concept(o, c), 'name': concept(o, c)},
    ]);
}

const _signedIn = User(
  id: 'user-1',
  appMetadata: {},
  userMetadata: {},
  aud: 'authenticated',
  createdAt: '2026-01-01T00:00:00Z',
);

FakeSupabaseClient _canonicalDiagnosticClient({
  required int itemCount,
  String versionStatus = 'published',
}) {
  final fake = FakeSupabaseClient();
  fake.setTableData('target_versions', [
    {'id': 'version-1', 'target_id': 'target-1', 'status': versionStatus},
  ]);
  fake.setTableData('curriculum_nodes', [
    {'id': 'node-1', 'target_version_id': 'version-1'},
    {'id': 'node-2', 'target_version_id': 'version-1'},
    {'id': 'node-3', 'target_version_id': 'version-1'},
  ]);
  fake.setTableData('curriculum_node_concepts', [
    {
      'curriculum_node_id': 'node-1',
      'concept_id': 'concept-1',
      'weight': 1.0,
      'relevance': 'core',
    },
    {
      'curriculum_node_id': 'node-2',
      'concept_id': 'concept-2',
      'weight': 1.0,
      'relevance': 'core',
    },
    {
      'curriculum_node_id': 'node-3',
      'concept_id': 'concept-3',
      'weight': 1.0,
      'relevance': 'core',
    },
  ]);
  fake.setTableData(
    'assessment_items',
    List.generate(itemCount, (index) {
      return {
        'id': 'item-${index + 1}',
        'origin_target_version_id': 'version-1',
        'interaction_type': 'single_choice',
        'prompt': 'Canonical question ${index + 1}',
        'response_spec': {
          'options': ['Correct', 'Distractor'],
        },
        'scoring_spec': {'correct_index': 0},
        'difficulty': index % 2 == 0 ? 'beginner' : 'intermediate',
      };
    }),
  );
  fake.setTableData(
    'assessment_item_concepts',
    List.generate(itemCount, (index) {
      return {
        'assessment_item_id': 'item-${index + 1}',
        'concept_id': 'concept-${(index % 3) + 1}',
        'role': 'primary',
        'weight': 1.0,
      };
    }),
  );
  fake.setTableData('knowledge_concepts', [
    {'id': 'concept-1', 'name': 'Concept One'},
    {'id': 'concept-2', 'name': 'Concept Two'},
    {'id': 'concept-3', 'name': 'Concept Three'},
  ]);
  return fake;
}

DiagnosticAssessmentItem _diagnosticItem({
  required String id,
  required String conceptId,
  required String conceptName,
  required int correctIndex,
}) {
  return DiagnosticAssessmentItem(
    item: AssessmentItem(
      id: id,
      interactionType: AssessmentInteractionType.singleChoice,
      prompt: 'Question $id',
      responseSpec: const {
        'options': ['Option A', 'Option B'],
      },
      scoringSpec: {'correct_index': correctIndex},
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
    concepts: [
      DiagnosticConceptRef(
        conceptId: conceptId,
        conceptName: conceptName,
      ),
    ],
  );
}

DiagnosticAssessmentReport _reportWithGap() {
  const gap = DiagnosticConceptEvaluation(
    conceptId: 'concept-gap',
    conceptName: 'Gap Concept',
    testedItemsCount: 2,
    weightedEvidenceEarned: 0.0,
    weightedEvidencePossible: 2.0,
    evidenceRatio: 0.0,
    evidenceBand: DiagnosticEvidenceBand.needsReinforcement,
    confidence: ConceptConfidence.medium,
    isReinforcementPriority: true,
  );

  return DiagnosticAssessmentReport(
    id: 'report-1',
    targetId: 'target-1',
    targetTitle: 'Target',
    targetVersionId: 'version-1',
    completedAt: DateTime(2026),
    totalQuestions: 6,
    correctQuestions: 2,
    partialQuestions: 0,
    overallEvidenceScore: 1 / 3,
    evidenceBand: DiagnosticEvidenceBand.needsReinforcement,
    conceptEvaluations: const [gap],
    reinforcementPriorities: const [gap],
    strongEvidenceConcepts: const [],
    evidencePersisted: true,
  );
}

class _CapturingEvidenceService extends ConceptEvidenceService {
  _CapturingEvidenceService() : super(supabase: FakeSupabaseClient());

  final List<String> itemIds = [];
  final List<double> values = [];

  @override
  Future<bool> recordAssessmentItemEvidence({
    required String userId,
    required String assessmentItemId,
    required double evidenceValue,
  }) async {
    itemIds.add(assessmentItemId);
    values.add(evidenceValue);
    return true;
  }
}

class _FailingStudySetService extends SavedStudySetService {
  _FailingStudySetService() : super(supabase: FakeSupabaseClient());

  @override
  Future<SavedStudySet> createStudySet({
    required String title,
    String? description,
    List<String> lessonIds = const [],
    List<String> questionIds = const [],
    List<String> termIds = const [],
    List<String> conceptIds = const [],
    List<String> tags = const [],
  }) async {
    throw StateError('persistence failed');
  }
}

class _SuccessfulStudySetService extends SavedStudySetService {
  _SuccessfulStudySetService() : super(supabase: FakeSupabaseClient());

  @override
  Future<SavedStudySet> createStudySet({
    required String title,
    String? description,
    List<String> lessonIds = const [],
    List<String> questionIds = const [],
    List<String> termIds = const [],
    List<String> conceptIds = const [],
    List<String> tags = const [],
  }) async {
    return SavedStudySet(
      id: 'saved-set-1',
      userId: 'user-1',
      title: title,
      description: description,
      conceptIds: conceptIds,
      tags: tags,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
  }
}
