import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../models/learning_event.dart';
import '../models/spaced_repetition.dart';
import '../models/user_concept_state.dart';

/// Implements the Evidence Propagation Contract per Learning Architecture v2 §8.2.
///
/// Every completed learning activity produces a normalized evidenceValue ∈ [0.0, 1.0]:
/// - MCQ / TrueFalse correct: 1.0, incorrect: 0.0
/// - SM-2 Recall Grade: grade >= 3 => 1.0, else 0.0
/// - Rubric / Partial credit: fractional value (0.0 ... 1.0)
///
/// Propagates evidence to all concepts mapped to the content item. The
/// projection in `user_concept_state` is written by the server only
/// (20261107050000 revoked client writes): each mapped concept is sent as a
/// `concept_evidence` learning event through `record_events`, which updates
/// the projection. The direct client upsert this replaced was refused (42501),
/// so no evidence reached a learner's concept model (found 2026-11-30).
class ConceptEvidenceService {
  final SupabaseClient? _supabaseClient;

  ConceptEvidenceService({SupabaseClient? supabase})
      : _supabaseClient = supabase;

  SupabaseClient get _supabase => _supabaseClient ?? Supabase.instance.client;

  /// Signed-out learners use the placeholder id `local-user`, which is not a
  /// real account. Their progress lives only on the device, so the server is
  /// never asked (it would reject the id with a 400).
  static bool _hasAccount(String userId) =>
      userId.isNotEmpty && userId != 'local-user';

  /// Records retrieval evidence asynchronously for an item without blocking SM-2 or UI.
  Future<void> recordEvidence({
    required String userId,
    required String contentId,
    required ReviewableContentType contentType,
    required double evidenceValue,
    String? lessonId,
  }) async {
    if (!_hasAccount(userId) || contentId.isEmpty) return;

    try {
      final normalizedEvidence = evidenceValue.clamp(0.0, 1.0);
      final mappedConcepts = await _resolveMappedConcepts(
        contentId: contentId,
        contentType: contentType,
        lessonId: lessonId,
      );

      if (mappedConcepts.isEmpty) return;

      await _applyMappedEvidence(
        userId: userId,
        evidenceValue: normalizedEvidence,
        mappedConcepts: mappedConcepts,
        itemType: contentType.dbValue,
        itemId: contentId,
        contextId: lessonId,
      );
    } catch (e) {
      debugPrint('⚠️ Error propagating concept evidence for content $contentId: $e');
    }
  }

  /// Records evidence produced by a canonical v2 assessment item.
  ///
  /// Returns true only when at least one canonical assessment_item_concepts
  /// mapping was resolved and all concept-state upserts completed. Diagnostic
  /// and exam flows can use this to distinguish a report computed in memory
  /// from evidence that actually reached the learner's concept model.
  Future<bool> recordAssessmentItemEvidence({
    required String userId,
    required String assessmentItemId,
    required double evidenceValue,
  }) async {
    if (!_hasAccount(userId) || assessmentItemId.isEmpty) return false;

    try {
      final res = await _supabase
          .from('assessment_item_concepts')
          .select('concept_id, weight')
          .eq('assessment_item_id', assessmentItemId);

      final mappedConcepts = <({String conceptId, double weight})>[];
      for (final row in res as List) {
        mappedConcepts.add((
          conceptId: row['concept_id'] as String,
          weight: (row['weight'] as num?)?.toDouble() ?? 1.0,
        ));
      }

      if (mappedConcepts.isEmpty) return false;

      return await _applyMappedEvidence(
        userId: userId,
        evidenceValue: evidenceValue.clamp(0.0, 1.0),
        mappedConcepts: mappedConcepts,
        itemType: 'assessment_item',
        itemId: assessmentItemId,
      );
    } catch (e) {
      debugPrint(
        '⚠️ Error propagating assessment-item evidence for '
        '$assessmentItemId: $e',
      );
      return false;
    }
  }

  /// Sends one `concept_evidence` event per mapped concept to the server,
  /// which updates `user_concept_state`. Returns true when every event was
  /// accepted (or was already recorded).
  Future<bool> _applyMappedEvidence({
    required String userId,
    required double evidenceValue,
    required List<({String conceptId, double weight})> mappedConcepts,
    required String itemType,
    required String itemId,
    String? contextId,
  }) async {
    if (mappedConcepts.isEmpty) return false;
    // One session per call with explicit sequence numbers: without them the
    // server gives every event of the call the same number and keeps only
    // one ("sequence_conflict").
    final sessionId = const Uuid().v4();
    final events = [
      for (final (i, mapping) in mappedConcepts.indexed)
        LearningEvent(
          userId: userId,
          sessionId: sessionId,
          clientSeq: i + 1,
          eventType: 'concept_evidence',
          itemType: itemType,
          itemId: itemId,
          contextId: contextId,
          score: evidenceValue,
          metadata: {
            'concept_id': mapping.conceptId,
            'weight': mapping.weight.clamp(0.0, 1.0),
          },
        ).toJson(),
    ];
    final res = await _supabase.rpc('record_events', params: {'p_events': events});
    final results = (res is Map ? res['results'] : null) as List?;
    if (results == null) return false;
    return results.every((r) {
      final status = (r as Map?)?['status'];
      return status == 'accepted' || status == 'duplicate_noop';
    });
  }

  /// Resolves mapped concepts and their weights for an item.
  Future<List<({String conceptId, double weight})>> _resolveMappedConcepts({
    required String contentId,
    required ReviewableContentType contentType,
    String? lessonId,
  }) async {
    final results = <({String conceptId, double weight})>[];

    try {
      switch (contentType) {
        case ReviewableContentType.term:
          final res = await _supabase
              .from('term_concepts')
              .select('concept_id, weight')
              .eq('term_id', contentId);
          for (final row in res as List) {
            results.add((
              conceptId: row['concept_id'] as String,
              weight: (row['weight'] as num?)?.toDouble() ?? 1.0,
            ));
          }
          break;

        case ReviewableContentType.question:
        case ReviewableContentType.multipleChoice:
        case ReviewableContentType.trueFalse:
        case ReviewableContentType.fillInBlank:
        case ReviewableContentType.matching:
          final res = await _supabase
              .from('question_concepts')
              .select('concept_id, weight')
              .eq('question_id', contentId);
          for (final row in res as List) {
            results.add((
              conceptId: row['concept_id'] as String,
              weight: (row['weight'] as num?)?.toDouble() ?? 1.0,
            ));
          }
          break;

        case ReviewableContentType.flashcard:
          final res = await _supabase
              .from('flashcard_concepts')
              .select('concept_id, weight')
              .eq('flashcard_id', contentId);
          for (final row in res as List) {
            results.add((
              conceptId: row['concept_id'] as String,
              weight: (row['weight'] as num?)?.toDouble() ?? 1.0,
            ));
          }
          break;

        case ReviewableContentType.wordSkill:
          // Word form retrieval is not the same as canonical concept evidence.
          break;
        case ReviewableContentType.concept:
          results.add((conceptId: contentId, weight: 1.0));
          break;
      }

      // If no direct item mappings and lessonId exists, fallback to lesson concepts
      if (results.isEmpty && lessonId != null) {
        final lessonRes = await _supabase
            .from('lesson_concepts')
            .select('concept_id, weight')
            .eq('lesson_id', lessonId);
        for (final row in lessonRes as List) {
          results.add((
            conceptId: row['concept_id'] as String,
            weight: (row['weight'] as num?)?.toDouble() ?? 1.0,
          ));
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error querying concept mappings for $contentId: $e');
    }

    return results;
  }

  /// Get user concept states for a given set of concepts (or all concepts if null)
  Future<Map<String, UserConceptState>> getUserConceptStates(
    String userId, {
    List<String>? conceptIds,
  }) async {
    if (!_hasAccount(userId)) return {};

    try {
      var query = _supabase.from('user_concept_state').select().eq('user_id', userId);

      if (conceptIds != null && conceptIds.isNotEmpty) {
        query = query.filter('concept_id', 'in', conceptIds);
      }

      final res = await query;
      final map = <String, UserConceptState>{};
      for (final row in res as List) {
        final state = UserConceptState.fromJson(row as Map<String, dynamic>);
        map[state.conceptId] = state;
      }
      return map;
    } catch (e) {
      debugPrint('⚠️ Error fetching user concept states: $e');
      return {};
    }
  }
}
