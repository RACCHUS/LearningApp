import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../models/assessment/diagnostic_assessment.dart';
import '../../models/assessment_item.dart';
import '../../models/user_concept_state.dart';
import '../concept_evidence_service.dart';
import '../saved_study_set_service.dart';
import 'assessment_grading_service.dart';
import 'exam_evaluation_service.dart';
import 'exam_part_curriculum_scope.dart';

class DiagnosticUnavailableException implements Exception {
  final String message;
  const DiagnosticUnavailableException(this.message);

  @override
  String toString() => message;
}

/// Puts a list in a new order in place. Tests pass one that keeps the order.
typedef DiagnosticShuffle = void Function<T>(List<T> list);

void _randomShuffle<T>(List<T> list) => list.shuffle(_random);
final _random = math.Random();

/// Builds diagnostic pre-assessments exclusively from canonical, published
/// v2 assessment content.
///
/// Production diagnostics never invent questions. If a target version does not
/// have enough published assessment coverage, the feature fails closed and the
/// launch affordance stays hidden.
class DiagnosticAssessmentService {
  static const int defaultItemCount = 8;
  static const int minimumItemCount = 6;
  static const int minimumConceptCount = 3;

  final SupabaseClient _supabase;
  final ConceptEvidenceService _evidenceService;
  final SavedStudySetService _studySetService;
  final ExamEvaluationService _evaluationService;
  final AssessmentGradingService _gradingService;
  final DiagnosticShuffle _shuffle;

  DiagnosticAssessmentService({
    SupabaseClient? supabase,
    ConceptEvidenceService? evidenceService,
    SavedStudySetService? studySetService,
    ExamEvaluationService? evaluationService,
    AssessmentGradingService? gradingService,
    DiagnosticShuffle? shuffle,
  })  : _supabase = supabase ?? Supabase.instance.client,
        _shuffle = shuffle ?? _randomShuffle,
        _gradingService =
            gradingService ?? AssessmentGradingService(supabase: supabase),
        _evidenceService = evidenceService ??
            ConceptEvidenceService(supabase: supabase),
        _studySetService =
            studySetService ?? SavedStudySetService(supabase: supabase),
        _evaluationService = evaluationService ?? ExamEvaluationService();

  Future<DiagnosticAvailability> getAvailability({
    required String targetId,
    required String targetVersionId,
    String? examPartKey,
  }) async {
    final snapshot = await _loadCandidateSnapshot(
      targetId: targetId,
      targetVersionId: targetVersionId,
      examPartKey: examPartKey,
    );
    return DiagnosticAvailability(
      targetVersionId: targetVersionId,
      isPublishedVersion: snapshot.isPublishedVersion,
      availableItemCount: snapshot.items.length,
      representedConceptCount: snapshot.representedConceptIds.length,
      minimumItemCount: minimumItemCount,
      minimumConceptCount: minimumConceptCount,
    );
  }

  Future<List<DiagnosticAssessmentItem>> generatePreAssessment({
    required String targetId,
    required String targetVersionId,
    String? examPartKey,
    int itemCount = defaultItemCount,
  }) async {
    if (itemCount <= 0) {
      throw ArgumentError.value(itemCount, 'itemCount', 'Must be positive.');
    }

    final snapshot = await _loadCandidateSnapshot(
      targetId: targetId,
      targetVersionId: targetVersionId,
      examPartKey: examPartKey,
    );
    if (!snapshot.isPublishedVersion) {
      throw const DiagnosticUnavailableException(
        'Diagnostic pre-assessment is available only for published target versions.',
      );
    }
    if (snapshot.items.length < minimumItemCount ||
        snapshot.representedConceptIds.length < minimumConceptCount) {
      throw DiagnosticUnavailableException(
        'Not enough reviewed assessment coverage is available for this target yet.',
      );
    }

    final count = math.min(itemCount, snapshot.items.length);
    return _selectForSitting(
      snapshot,
      count,
      await _answeredBefore(snapshot.items),
    );
  }

  /// The questions this person has answered before, from their own events. When
  /// that cannot be read, they get the questions of a first sitting.
  Future<Set<String>> _answeredBefore(
    List<DiagnosticAssessmentItem> items,
  ) async {
    if (_supabase.auth.currentUser == null) return const {};
    try {
      final rows = await _supabase
          .from('learning_events')
          .select('item_id')
          .eq('item_type', 'assessment_item')
          .inFilter('item_id', [for (final entry in items) entry.item.id]);
      return {for (final row in rows as List) row['item_id'].toString()};
    } catch (e) {
      debugPrint('Earlier diagnostic answers could not be read: $e');
      return const {};
    }
  }

  /// Asking the same questions again would test memory of them. A repeat
  /// therefore asks new ones: first a question
  /// like each earlier one (same objective, difficulty, thinking level and
  /// type), which is also what makes the two sittings comparable
  /// (docs/analytics/ANA_202_LEARNING_CHANGE.md), then any new question. Old
  /// ones come back only when the new ones run out.
  List<DiagnosticAssessmentItem> _selectForSitting(
    _CandidateSnapshot snapshot,
    int count,
    Set<String> answered,
  ) {
    final fresh = <DiagnosticAssessmentItem>[];
    final old = <DiagnosticAssessmentItem>[];
    for (final entry in snapshot.items) {
      (answered.contains(entry.item.id) ? old : fresh).add(entry);
    }
    if (old.isEmpty) {
      return _selectRepresentativeItems(
        fresh,
        count,
        snapshot.objectivesByConcept,
      );
    }

    Set<String> objectives(DiagnosticAssessmentItem entry) => {
      for (final concept in entry.concepts)
        ...?snapshot.objectivesByConcept[concept.conceptId],
    };
    (String, Object?, Object) labels(DiagnosticAssessmentItem entry) => (
      entry.item.difficulty,
      entry.item.cognitiveLevel,
      entry.item.interactionType,
    );

    final selected = <DiagnosticAssessmentItem>[];
    // In the order of a first sitting, so that its questions are matched first.
    for (final earlier in _selectRepresentativeItems(
      old,
      old.length,
      snapshot.objectivesByConcept,
    )) {
      if (selected.length == count) break;
      final where = objectives(earlier);
      for (final entry in fresh) {
        if (labels(entry) == labels(earlier) &&
            objectives(entry).any(where.contains)) {
          selected.add(entry);
          fresh.remove(entry);
          break;
        }
      }
    }
    void fill(Iterable<DiagnosticAssessmentItem> from) => selected.addAll(
      _selectRepresentativeItems(
        from.where((entry) => !selected.contains(entry)).toList(),
        count - selected.length,
        snapshot.objectivesByConcept,
      ),
    );
    final covered = {for (final e in selected) e.primaryConcept.conceptId};
    fill(fresh.where((e) => !covered.contains(e.primaryConcept.conceptId)));
    fill(fresh);
    fill(old);
    return selected;
  }

  Future<DiagnosticAssessmentReport> evaluateDiagnosticSession({
    required String userId,
    required String targetId,
    required String targetTitle,
    required String targetVersionId,
    required List<DiagnosticAssessmentItem> items,
    required List<DiagnosticAnswerSubmission> submissions,
  }) async {
    if (items.isEmpty) {
      throw StateError('Cannot evaluate an empty diagnostic assessment.');
    }

    final submissionByItem = {
      for (final submission in submissions) submission.itemId: submission,
    };
    if (submissionByItem.length != items.length ||
        items.any((entry) => !submissionByItem.containsKey(entry.item.id))) {
      throw StateError(
        'Diagnostic assessment must contain one response for every item.',
      );
    }

    int correct = 0;
    int partial = 0;
    double totalEarned = 0.0;
    bool evidencePersisted = userId.isNotEmpty;

    final conceptTotals = <String, _ConceptAccumulator>{};

    // Answer keys are hidden from clients; the server reveals them only for
    // the submitted responses. Items it cannot grade fail closed (score 0).
    final gradedItems = await _gradingService.revealScoring(
      items.map((entry) => entry.item).toList(),
      {
        for (final submission in submissions)
          if (submission.response is! DiagnosticDontKnow)
            submission.itemId: submission.response,
      },
    );
    final gradedById = {for (final item in gradedItems) item.id: item};

    for (final entry in items) {
      final response = submissionByItem[entry.item.id]!.response;
      final score = response is DiagnosticDontKnow
          ? (isCorrect: false, isPartial: false, scoreEarned: 0.0)
          : _evaluationService.evaluateItemResponse(
              gradedById[entry.item.id] ?? entry.item,
              response,
            );

      if (score.isCorrect) {
        correct++;
      } else if (score.isPartial) {
        partial++;
      }
      totalEarned += score.scoreEarned;

      for (final concept in entry.concepts) {
        final accumulator = conceptTotals.putIfAbsent(
          concept.conceptId,
          () => _ConceptAccumulator(
            conceptId: concept.conceptId,
            conceptName: concept.conceptName,
          ),
        );
        final weight = concept.weight.clamp(0.0, 1.0);
        accumulator.testedItemsCount++;
        accumulator.weightedPossible += weight;
        accumulator.weightedEarned += score.scoreEarned * weight;
      }

      if (userId.isNotEmpty) {
        final persisted = await _evidenceService.recordAssessmentItemEvidence(
          userId: userId,
          assessmentItemId: entry.item.id,
          evidenceValue: score.scoreEarned,
        );
        evidencePersisted = evidencePersisted && persisted;
      }
    }

    final conceptEvaluations = conceptTotals.values.map((accumulator) {
      final ratio = accumulator.weightedPossible > 0
          ? (accumulator.weightedEarned / accumulator.weightedPossible)
              .clamp(0.0, 1.0)
          : 0.0;

      final confidence = accumulator.testedItemsCount >= 5
          ? ConceptConfidence.high
          : accumulator.testedItemsCount >= 2
              ? ConceptConfidence.medium
              : ConceptConfidence.low;

      final band = _conceptEvidenceBand(
        ratio,
        accumulator.testedItemsCount,
      );

      return DiagnosticConceptEvaluation(
        conceptId: accumulator.conceptId,
        conceptName: accumulator.conceptName,
        testedItemsCount: accumulator.testedItemsCount,
        weightedEvidenceEarned: accumulator.weightedEarned,
        weightedEvidencePossible: accumulator.weightedPossible,
        evidenceRatio: ratio,
        evidenceBand: band,
        confidence: confidence,
        isReinforcementPriority:
            band == DiagnosticEvidenceBand.needsReinforcement,
      );
    }).toList()
      ..sort((a, b) => a.conceptName.compareTo(b.conceptName));

    final reinforcementPriorities = conceptEvaluations
        .where((evaluation) => evaluation.isReinforcementPriority)
        .toList()
      ..sort((a, b) => a.evidenceRatio.compareTo(b.evidenceRatio));

    final strongEvidenceConcepts = conceptEvaluations
        .where(
          (evaluation) =>
              evaluation.evidenceBand ==
              DiagnosticEvidenceBand.strongEvidence,
        )
        .toList();

    final overallScore = (totalEarned / items.length).clamp(0.0, 1.0);
    final overallBand = overallScore >= 0.85
        ? DiagnosticEvidenceBand.strongEvidence
        : overallScore >= 0.60
            ? DiagnosticEvidenceBand.developingEvidence
            : DiagnosticEvidenceBand.needsReinforcement;

    return DiagnosticAssessmentReport(
      id: const Uuid().v4(),
      targetId: targetId,
      targetTitle: targetTitle,
      targetVersionId: targetVersionId,
      completedAt: DateTime.now(),
      totalQuestions: items.length,
      correctQuestions: correct,
      partialQuestions: partial,
      overallEvidenceScore: overallScore,
      evidenceBand: overallBand,
      conceptEvaluations: conceptEvaluations,
      reinforcementPriorities: reinforcementPriorities,
      strongEvidenceConcepts: strongEvidenceConcepts,
      evidencePersisted: evidencePersisted,
    );
  }

  /// Validates all part-specific canonical items before recording evidence.
  ///
  /// Unlike a caller-supplied part label, the reviewed candidate snapshot is
  /// independently reconstructed from the selected target/version/part. Any
  /// stale, mixed-part, duplicated, or altered item aborts before evidence
  /// writes. This is educational diagnostic evidence, NOT an official result.
  Future<DiagnosticAssessmentReport> evaluatePartDiagnosticSession({
    required String userId,
    required String targetId,
    required String targetTitle,
    required String targetVersionId,
    required String examPartKey,
    required List<DiagnosticAssessmentItem> items,
    required List<DiagnosticAnswerSubmission> submissions,
  }) async {
    if (examPartKey.isEmpty || items.length < minimumItemCount) {
      throw const DiagnosticUnavailableException(
        'A selected exam part and sufficient reviewed items are required.',
      );
    }

    final scope = await ExamPartCurriculumScopeResolver(client: _supabase)
        .resolve(
          targetVersionId: targetVersionId,
          examPartKey: examPartKey,
        );
    final snapshot = await _loadCandidateSnapshot(
      targetId: targetId,
      targetVersionId: targetVersionId,
      examPartKey: examPartKey,
    );
    if (!snapshot.isPublishedVersion ||
        snapshot.items.length < minimumItemCount ||
        snapshot.representedConceptIds.length < minimumConceptCount) {
      throw const DiagnosticUnavailableException(
        'Reviewed part-specific diagnostic coverage is unavailable.',
      );
    }

    final approvedById = {
      for (final candidate in snapshot.items) candidate.item.id: candidate,
    };
    final ids = items.map((item) => item.item.id).toSet();
    final responseIds = submissions.map((answer) => answer.itemId).toSet();
    if (ids.length != items.length ||
        responseIds.length != submissions.length ||
        submissions.length != items.length ||
        !responseIds.containsAll(ids)) {
      throw StateError('Selected diagnostic item/response IDs are invalid.');
    }

    final canonicalItems = <DiagnosticAssessmentItem>[];
    for (final supplied in items) {
      final canonical = approvedById[supplied.item.id];
      if (canonical == null ||
          canonical.item.prompt != supplied.item.prompt ||
          canonical.item.interactionType != supplied.item.interactionType ||
          jsonEncode(canonical.item.responseSpec) !=
              jsonEncode(supplied.item.responseSpec) ||
          jsonEncode(canonical.item.scoringSpec) !=
              jsonEncode(supplied.item.scoringSpec) ||
          canonical.item.difficulty != supplied.item.difficulty ||
          canonical.item.explanation != supplied.item.explanation ||
          canonical.concepts.length != supplied.concepts.length ||
          canonical.concepts.asMap().entries.any((entry) {
            final other = supplied.concepts[entry.key];
            return entry.value.conceptId != other.conceptId ||
                entry.value.role != other.role ||
                entry.value.weight != other.weight;
          })) {
        throw StateError(
          'The selected part diagnostic contains stale or unapproved items.',
        );
      }
      canonicalItems.add(canonical);
    }

    // Score from the independently loaded canonical version, not mutable
    // caller payloads. Historical item-version pinning remains a future gate.
    final result = await evaluateDiagnosticSession(
      userId: userId,
      targetId: targetId,
      targetTitle: targetTitle,
      targetVersionId: targetVersionId,
      items: canonicalItems,
      submissions: submissions,
    );
    return result.copyWith(
      examPartKey: examPartKey,
      curriculumRootNodeId: scope.rootNodeId,
      learnerId: userId,
    );
  }

  Future<DiagnosticAssessmentReport> generateRemedialStudySet({
    required DiagnosticAssessmentReport report,
  }) async {
    if (report.reinforcementPriorities.isEmpty) {
      throw StateError('No reinforcement priorities were identified.');
    }

    final conceptIds = report.reinforcementPriorities
        .map((gap) => gap.conceptId)
        .toSet()
        .toList();
    final title = '${report.targetTitle} — Diagnostic Reinforcement';

    final studySet = await _studySetService.createStudySet(
      title: title,
      description:
          'Created from diagnostic evidence for ${report.targetTitle}. '
          'Focuses on concepts that need reinforcement.',
      conceptIds: conceptIds,
      tags: const ['diagnostic', 'reinforcement'],
    );

    return report.copyWith(
      remedialSetCreated: true,
      remedialSetId: studySet.id,
      remedialSetTitle: studySet.title,
      remedialItemCount: conceptIds.length,
    );
  }

  Future<_CandidateSnapshot> _loadCandidateSnapshot({
    required String targetId,
    required String targetVersionId,
    String? examPartKey,
  }) async {
    if (targetVersionId.isEmpty && examPartKey != null) {
      throw const DiagnosticUnavailableException('No version for selected exam part.');
    }
    if (targetVersionId.isEmpty) {
      return const _CandidateSnapshot(
        isPublishedVersion: false,
        items: [],
        representedConceptIds: {},
      );
    }

    final version = await _supabase
        .from('target_versions')
        .select('id, target_id, status')
        .eq('id', targetVersionId)
        .maybeSingle();
    final isPublished = version != null &&
        version['target_id'] == targetId &&
        version['status'] == 'published';
    if (!isPublished) {
      return const _CandidateSnapshot(
        isPublishedVersion: false,
        items: [],
        representedConceptIds: {},
      );
    }

    final ExamPartCurriculumScope? partScope = examPartKey == null
        ? null
        : await ExamPartCurriculumScopeResolver(client: _supabase).resolve(
            targetVersionId: targetVersionId,
            examPartKey: examPartKey,
          );
    final List<String> nodeIds;
    if (partScope == null) {
      final nodeRows = await _supabase
          .from('curriculum_nodes')
          .select('id')
          .eq('target_version_id', targetVersionId);
      nodeIds = (nodeRows as List)
          .map((row) => row['id']?.toString())
          .whereType<String>()
          .toList();
    } else {
      nodeIds = partScope.nodeIds.toList();
    }
    if (nodeIds.isEmpty) {
      return const _CandidateSnapshot(
        isPublishedVersion: true,
        items: [],
        representedConceptIds: {},
      );
    }

    final nodeConceptRows = await _supabase
        .from('curriculum_node_concepts')
        .select('curriculum_node_id, concept_id, weight, relevance')
        .inFilter('curriculum_node_id', nodeIds)
        .eq('relevance', 'core');

    final coreConceptWeights = <String, double>{};
    final objectivesByConcept = <String, Set<String>>{};
    for (final row in nodeConceptRows as List) {
      final conceptId = row['concept_id']?.toString();
      if (conceptId == null || conceptId.isEmpty) continue;
      final nodeId = row['curriculum_node_id']?.toString();
      if (nodeId != null) {
        objectivesByConcept.putIfAbsent(conceptId, () => {}).add(nodeId);
      }
      final weight = (row['weight'] as num?)?.toDouble() ?? 1.0;
      final current = coreConceptWeights[conceptId];
      if (current == null || weight > current) {
        coreConceptWeights[conceptId] = weight;
      }
    }
    // A concept shared by another exam part cannot by itself prove an
    // assessment item's part identity. Exclude these ambiguous links from
    // part-specific diagnostic selection until item-to-node review exists.
    // Global knowledge readiness may still reuse this concept legitimately.
    if (partScope != null && partScope.outsideNodeIds.isNotEmpty) {
      final outsideRows = await _supabase
          .from('curriculum_node_concepts')
          .select('concept_id')
          .inFilter('curriculum_node_id', partScope.outsideNodeIds.toList());
      final shared = (outsideRows as List)
          .map((row) => row['concept_id']?.toString())
          .whereType<String>()
          .toSet();
      coreConceptWeights.removeWhere((id, _) => shared.contains(id));
    }

    if (coreConceptWeights.isEmpty) {
      return const _CandidateSnapshot(
        isPublishedVersion: true,
        items: [],
        representedConceptIds: {},
      );
    }

    final itemRows = await _supabase
        .from('assessment_items')
        .select('${AssessmentItem.clientReadableColumns}, assessment_stimuli(*)')
        .eq('origin_target_version_id', targetVersionId);

    final assessmentItems = (itemRows as List)
        .map(
          (row) =>
              AssessmentItem.fromJson((row as Map).cast<String, dynamic>()),
        )
        .where(_isSupportedDiagnosticItem)
        .toList();

    if (assessmentItems.isEmpty) {
      return const _CandidateSnapshot(
        isPublishedVersion: true,
        items: [],
        representedConceptIds: {},
      );
    }

    final itemIds = assessmentItems.map((item) => item.id).toList();
    final itemConceptRows = await _supabase
        .from('assessment_item_concepts')
        .select('assessment_item_id, concept_id, role, weight')
        .inFilter('assessment_item_id', itemIds);

    final conceptIds = <String>{};
    final invalidScopedItemIds = <String>{};
    final rawByItem = <String, List<Map<String, dynamic>>>{};
    for (final raw in itemConceptRows as List) {
      final row = (raw as Map).cast<String, dynamic>();
      final itemId = row['assessment_item_id']?.toString();
      final conceptId = row['concept_id']?.toString();
      if (itemId == null) continue;
      // A mixed A+B or shared-concept assessment is not a safe Part A item
      // simply because one of its mappings happens to be within Part A.
      if (partScope != null &&
          (conceptId == null || !coreConceptWeights.containsKey(conceptId))) {
        invalidScopedItemIds.add(itemId);
        continue;
      }
      if (conceptId == null || !coreConceptWeights.containsKey(conceptId)) {
        continue;
      }
      rawByItem.putIfAbsent(itemId, () => []).add(row);
      conceptIds.add(conceptId);
    }

    if (conceptIds.isEmpty) {
      return const _CandidateSnapshot(
        isPublishedVersion: true,
        items: [],
        representedConceptIds: {},
      );
    }

    final conceptRows = await _supabase
        .from('knowledge_concepts')
        .select('id, name')
        .inFilter('id', conceptIds.toList());
    final conceptNames = <String, String>{
      for (final raw in conceptRows as List)
        if (raw['id'] != null)
          raw['id'].toString():
              (raw['name']?.toString().trim().isNotEmpty ?? false)
                  ? raw['name'].toString()
                  : 'Concept',
    };

    final candidates = <DiagnosticAssessmentItem>[];
    final represented = <String>{};

    for (final item in assessmentItems) {
      if (invalidScopedItemIds.contains(item.id)) continue;
      final mappings = rawByItem[item.id] ?? const [];
      if (mappings.isEmpty) continue;

      final refs = mappings.map((row) {
        final conceptId = row['concept_id'].toString();
        represented.add(conceptId);
        final itemWeight = (row['weight'] as num?)?.toDouble() ?? 1.0;
        final targetWeight = coreConceptWeights[conceptId] ?? 1.0;
        return DiagnosticConceptRef(
          conceptId: conceptId,
          conceptName: conceptNames[conceptId] ?? 'Concept',
          role: row['role']?.toString() ?? 'primary',
          weight: (itemWeight * targetWeight).clamp(0.0, 1.0),
        );
      }).toList()
        ..sort((a, b) {
          if (a.role == b.role) return b.weight.compareTo(a.weight);
          if (a.role == 'primary') return -1;
          if (b.role == 'primary') return 1;
          return 0;
        });

      candidates.add(
        DiagnosticAssessmentItem(
          item: item,
          concepts: refs,
        ),
      );
    }

    candidates.sort((a, b) {
      final conceptCmp =
          a.primaryConcept.conceptName.compareTo(b.primaryConcept.conceptName);
      if (conceptCmp != 0) return conceptCmp;
      final difficultyCmp =
          _difficultyRank(a.item.difficulty).compareTo(
        _difficultyRank(b.item.difficulty),
      );
      if (difficultyCmp != 0) return difficultyCmp;
      return a.item.id.compareTo(b.item.id);
    });

    return _CandidateSnapshot(
      isPublishedVersion: true,
      items: candidates,
      representedConceptIds: represented,
      objectivesByConcept: objectivesByConcept,
    );
  }

  /// Spreads a sitting over the course: one question per objective, then a
  /// different concept of each objective, and only then second questions of
  /// a concept. Objectives, concepts and questions are taken in a new order
  /// each sitting, so a course with more concepts than a sitting holds is
  /// sampled across sittings and learners instead of always the same ones.
  List<DiagnosticAssessmentItem> _selectRepresentativeItems(
    List<DiagnosticAssessmentItem> candidates,
    int count,
    Map<String, Set<String>> objectivesByConcept,
  ) {
    // objective -> concept -> questions.
    final byObjective = <String, Map<String, List<DiagnosticAssessmentItem>>>{};
    for (final item in candidates) {
      final conceptId = item.primaryConcept.conceptId;
      final objectives = (objectivesByConcept[conceptId] ?? const <String>{})
          .toList()
        ..sort();
      // A concept under several objectives counts once, under the first.
      final objective = objectives.isEmpty ? '' : objectives.first;
      byObjective
          .putIfAbsent(objective, () => {})
          .putIfAbsent(conceptId, () => [])
          .add(item);
    }

    final rotations = <List<List<DiagnosticAssessmentItem>>>[];
    final objectiveIds = byObjective.keys.toList()..sort();
    _shuffle(objectiveIds);
    for (final objective in objectiveIds) {
      final concepts = byObjective[objective]!;
      final conceptIds = concepts.keys.toList()..sort();
      _shuffle(conceptIds);
      rotations.add([
        for (final conceptId in conceptIds) _shuffled(concepts[conceptId]!),
      ]);
    }

    final selected = <DiagnosticAssessmentItem>[];
    while (selected.length < count && rotations.isNotEmpty) {
      for (final rotation in [...rotations]) {
        if (selected.length == count) break;
        // Take the next question of the objective's next concept, then move
        // that concept to the back of the objective's rotation.
        final questions = rotation.removeAt(0);
        selected.add(questions.removeAt(0));
        if (questions.isNotEmpty) rotation.add(questions);
        if (rotation.isEmpty) rotations.remove(rotation);
      }
    }
    return selected;
  }

  List<T> _shuffled<T>(List<T> list) {
    final copy = [...list];
    _shuffle(copy);
    return copy;
  }

  bool _isSupportedDiagnosticItem(AssessmentItem item) {
    final type = item.interactionType;
    final supported = type == AssessmentInteractionType.singleChoice ||
        type == AssessmentInteractionType.multiSelect;
    if (!supported) return false;

    // Keys hidden by the server are validated when it grades the response.
    if (!item.hasLocalScoringSpec) {
      final options = item.responseSpec['options'] as List?;
      return options != null && options.length >= 2;
    }

    switch (type) {
      case AssessmentInteractionType.singleChoice:
        final options = item.responseSpec['options'] as List?;
        final correct = item.scoringSpec['correct_index'];
        return options != null &&
            options.length >= 2 &&
            correct is num &&
            correct.toInt() >= 0 &&
            correct.toInt() < options.length;
      case AssessmentInteractionType.multiSelect:
        final options = item.responseSpec['options'] as List?;
        final correct = (item.scoringSpec['correct_indices'] as List? ?? const [])
            .whereType<num>()
            .map((value) => value.toInt())
            .toList();
        final scoringMethod =
            item.scoringSpec['scoring_method']?.toString() ?? 'all_or_nothing';
        final validScoringMethod = scoringMethod == 'all_or_nothing' ||
            scoringMethod == 'partial_credit';
        final uniqueCorrect = correct.toSet();
        return options != null &&
            options.length >= 2 &&
            correct.isNotEmpty &&
            uniqueCorrect.length == correct.length &&
            correct.every((index) => index >= 0 && index < options.length) &&
            validScoringMethod;
      case AssessmentInteractionType.orderedResponse:
        final values = item.responseSpec['items'] as List?;
        final order = item.scoringSpec['correct_order'] as List?;
        return values != null &&
            values.length >= 2 &&
            order != null &&
            order.length == values.length;
      case AssessmentInteractionType.matching:
        final pairs = item.scoringSpec['correct_pairs'] as Map?;
        return pairs != null && pairs.isNotEmpty;
      default:
        return false;
    }
  }

  DiagnosticEvidenceBand _conceptEvidenceBand(double ratio, int itemCount) {
    if (ratio >= 0.85 && itemCount >= 2) {
      return DiagnosticEvidenceBand.strongEvidence;
    }
    if (ratio >= 0.60) {
      return DiagnosticEvidenceBand.developingEvidence;
    }
    return DiagnosticEvidenceBand.needsReinforcement;
  }

  int _difficultyRank(String difficulty) => switch (difficulty.toLowerCase()) {
        'beginner' => 0,
        'intermediate' => 1,
        'advanced' => 2,
        _ => 1,
      };
}

class _ConceptAccumulator {
  final String conceptId;
  final String conceptName;
  int testedItemsCount = 0;
  double weightedEarned = 0.0;
  double weightedPossible = 0.0;

  _ConceptAccumulator({
    required this.conceptId,
    required this.conceptName,
  });
}

class _CandidateSnapshot {
  final bool isPublishedVersion;
  final List<DiagnosticAssessmentItem> items;
  final Set<String> representedConceptIds;
  final Map<String, Set<String>> objectivesByConcept;

  const _CandidateSnapshot({
    required this.isPublishedVersion,
    required this.items,
    required this.representedConceptIds,
    this.objectivesByConcept = const {},
  });
}
