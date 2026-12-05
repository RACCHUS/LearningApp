import 'dart:developer';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:learning_pwa/models/answer_key.dart';
import 'package:learning_pwa/models/lesson.dart';
import 'package:learning_pwa/models/lesson_block.dart';
import 'package:learning_pwa/models/assessment_item.dart';
import 'package:learning_pwa/models/assessment_stimulus.dart';
import 'package:learning_pwa/models/knowledge_concept.dart';
import 'package:learning_pwa/models/content_provenance.dart';
import 'package:learning_pwa/models/unified_lesson.dart';
import 'package:learning_pwa/models/lesson_content.dart';
import 'package:learning_pwa/models/term_content.dart';
import 'package:learning_pwa/models/question_content.dart';
import 'package:learning_pwa/models/concept_content.dart';
import 'package:learning_pwa/models/term.dart';
import 'package:learning_pwa/models/question.dart';
import 'package:learning_pwa/models/concept.dart';

/// Unified Content-Loading Service for Phase D
/// 
/// Coordinates high-efficiency loading of the polymorphic V2 content primitives:
/// - Lesson metadata
/// - Ordered `lesson_blocks` (Markdown, Callout, Code, Table, Formula, Example, Practice Prompt)
/// - Extensible `assessment_items` with linked `assessment_stimuli` and concept junctions
/// - Canonical `knowledge_concepts`
/// - Authoritative `content_source_mappings` (provenance & citations)
/// - Graceful fallback to legacy terms/questions/concepts when blocks are not yet authored
class ContentLoadingService {
  final SupabaseClient _supabase;

  /// The other version of a lesson, for someone in a comparison (ANA-205).
  final Future<List<LessonBlock>?> Function(String lessonId)? _otherVersion;

  ContentLoadingService({
    SupabaseClient? supabase,
    Future<List<LessonBlock>?> Function(String lessonId)? otherVersion,
  })  : _supabase = supabase ?? Supabase.instance.client,
        _otherVersion = otherVersion;

  /// Loads the complete, unified lesson document graph for a given lessonId
  Future<UnifiedLesson> loadUnifiedLesson(String lessonId) async {
    log('📚 ContentLoadingService: Loading unified lesson for ID: $lessonId', name: 'ContentLoadingService');

    // 1. Fetch lesson core row
    final lessonData = await _supabase
        .from('lessons')
        .select('*')
        .eq('id', lessonId)
        .single();

    final lesson = Lesson(
      id: lessonData['id'] as String,
      title: lessonData['title'] as String,
      description: lessonData['description'] as String?,
      tags: lessonData['tags'] != null ? List<String>.from(lessonData['tags']) : <String>[],
      createdAt: DateTime.parse(lessonData['created_at'] as String),
      updatedAt: DateTime.parse(lessonData['updated_at'] as String),
      userId: lessonData['user_id'] as String? ?? '',
      visibility: lessonData['visibility'] as String? ?? 'public',
      terms: <Term>[],
      questions: <Question>[],
      concepts: <Concept>[],
    );

    // These three content branches are independent once the lesson row is known.
    // Fetch them concurrently to reduce lesson-open latency on high-latency networks.
    final contentResults = await Future.wait<Object?>([
      _loadLessonBlocks(lessonId),
      _loadAssessmentItems(lessonId),
      _loadLessonConcepts(lessonId),
      ?_otherVersion?.call(lessonId),
    ]);
    final published = contentResults[0] as List<LessonBlock>;
    final other = contentResults.elementAtOrNull(3) as List<LessonBlock>?;
    // Without its published text the lesson is not the one that was compared.
    final blocks = published.isEmpty ? published : other ?? published;
    final assessmentItems = contentResults[1] as List<AssessmentItem>;
    final concepts = contentResults[2] as List<KnowledgeConcept>;

    // 5. Fetch provenance & blueprint citations
    List<ContentSourceMapping> provenance = [];
    try {
      final List<String> entityIds = [
        lessonId,
        ...blocks.map((b) => b.id),
        ...assessmentItems.map((a) => a.id),
      ];

      final List<dynamic> provenanceRaw = await _supabase
          .from('content_source_mappings')
          .select('*, content_source_releases(*)')
          .inFilter('entity_id', entityIds);

      provenance = provenanceRaw
          .map((p) => ContentSourceMapping.fromJson((p as Map).cast<String, dynamic>()))
          .toList();
      log('✅ Loaded ${provenance.length} provenance citations', name: 'ContentLoadingService');
    } catch (e) {
      log('⚠️ Could not load content_source_mappings: $e', name: 'ContentLoadingService');
    }

    // 6. Load legacy content: everything for fallback synthesis when no rich
    // blocks exist, otherwise only legacy questions (appended as practice).
    List<LessonContent> legacyContent = [];
    if (blocks.isEmpty) {
      log('ℹ️ Lesson has no lesson_blocks; loading legacy terms/questions/concepts', name: 'ContentLoadingService');
      legacyContent = await _loadLegacyContent(lessonId, lesson);
    } else {
      legacyContent =
          await _loadLegacyContent(lessonId, lesson, questionsOnly: true);
    }

    return UnifiedLesson(
      lesson: lesson,
      blocks: blocks,
      assessmentItems: assessmentItems,
      concepts: concepts,
      provenance: provenance,
      legacyContent: legacyContent,
    );
  }

  Future<List<LessonBlock>> _loadLessonBlocks(String lessonId) async {
    try {
      final rows = await _supabase
          .from('lesson_blocks')
          .select('*')
          .eq('lesson_id', lessonId)
          .order('sort_order', ascending: true);
      final blocks = rows
          .map((row) => LessonBlock.fromJson((row as Map).cast<String, dynamic>()))
          .toList();
      log('✅ Loaded ${blocks.length} lesson_blocks', name: 'ContentLoadingService');
      return blocks;
    } catch (error) {
      log('⚠️ Could not load lesson_blocks: $error', name: 'ContentLoadingService');
      return [];
    }
  }

  Future<List<AssessmentItem>> _loadAssessmentItems(String lessonId) async {
    try {
      final rows = await _supabase
          .from('assessment_items')
          .select(
            '${AssessmentItem.clientReadableColumns}, '
            'assessment_stimuli(*), concepts:assessment_item_concepts(*)',
          )
          .eq('lesson_id', lessonId)
          .order('created_at', ascending: true);
      return rows.map((raw) {
        final map = (raw as Map).cast<String, dynamic>();
        AssessmentStimulus? stimulus;
        if (map['assessment_stimuli'] is Map) {
          stimulus = AssessmentStimulus.fromJson(
            (map['assessment_stimuli'] as Map).cast<String, dynamic>(),
          );
        }
        final item = AssessmentItem.fromJson(map);
        return stimulus != null ? item.copyWith(stimulus: stimulus) : item;
      }).where((item) {
        // Enforce strict question-bank separation: protected simulation items
        // are NEVER returned in formative lesson reading.
        final meta = item.metadata;
        final isProtected = meta['is_protected'] == true || meta['is_protected'] == 'true';
        final isSimBank = meta['bank'] == 'simulation_exam';
        final isTimedOnly = meta['exposure'] == 'timed_exam_only';
        return !isProtected && !isSimBank && !isTimedOnly;
      }).toList();
    } catch (error) {
      log('⚠️ Could not load assessment_items: $error', name: 'ContentLoadingService');
      return [];
    }
  }

  Future<List<KnowledgeConcept>> _loadLessonConcepts(String lessonId) async {
    try {
      final rows = await _supabase
          .from('lesson_concepts')
          .select('knowledge_concepts(*)')
          .eq('lesson_id', lessonId);
      final concepts = <KnowledgeConcept>[];
      for (final row in rows) {
        if (row['knowledge_concepts'] is Map) {
          concepts.add(KnowledgeConcept.fromJson(
            (row['knowledge_concepts'] as Map).cast<String, dynamic>(),
          ));
        }
      }
      log('✅ Loaded ${concepts.length} linked knowledge_concepts', name: 'ContentLoadingService');
      return concepts;
    } catch (error) {
      log('⚠️ Could not load lesson_concepts: $error', name: 'ContentLoadingService');
      return [];
    }
  }

  Future<List<LessonContent>> _loadLegacyContent(
    String lessonId,
    Lesson lesson, {
    bool questionsOnly = false,
  }) async {
    final legacyItems = <LessonContent>[];
    var order = 0;

    // Load terms
    if (!questionsOnly) {
      try {
        final List<dynamic> termsRaw = await _supabase
            .from('terms')
            .select('*')
            .eq('lesson_id', lessonId)
            .order('created_at', ascending: true);

        for (final t in termsRaw) {
          if (t is Map<String, dynamic>) {
            legacyItems.add(TermContent(
              id: t['id']?.toString() ?? '',
              lessonId: lessonId,
              order: (t['order_index'] as int?) ?? order++,
              term: t['term']?.toString() ?? '',
              definition: t['definition']?.toString() ?? '',
              example: t['example']?.toString() ?? '',
              createdAt: t['created_at'] != null ? DateTime.tryParse(t['created_at']) ?? DateTime.now() : DateTime.now(),
              updatedAt: t['updated_at'] != null ? DateTime.tryParse(t['updated_at']) ?? DateTime.now() : DateTime.now(),
            ));
          }
        }
      } catch (e) {
        log('Could not load legacy terms: $e', name: 'ContentLoadingService');
      }
    }

    // Load questions
    try {
      final List<dynamic> questionsRaw = await _supabase
          .from('questions')
          .select('*')
          .eq('lesson_id', lessonId)
          .order('created_at', ascending: true);

      for (final q in questionsRaw) {
        if (q is Map<String, dynamic>) {
          legacyItems.add(QuestionContent(
            id: q['id']?.toString() ?? '',
            lessonId: lessonId,
            order: (q['order_index'] as int?) ?? (1000 + order++),
            questionText: q['question_text']?.toString() ?? '',
            options: q['options'] is List
                ? List<String>.from((q['options'] as List).map((o) => o?.toString() ?? ''))
                : <String>[],
            // Invalid stored keys become unscorable, never option 0.
            correctAnswer: AnswerKey.storedIndexOrUnscorable(
              q['correct_answer'],
              q['options'] is List
                  ? (q['options'] as List).map((o) => o?.toString() ?? '').toList()
                  : const <String>[],
            ),
            questionType: q['type']?.toString(),
            acceptedAnswers: (q['accepted_answers'] as List?)?.map((a) => a.toString()).toList(),
            gradingMethod: q['grading_method']?.toString(),
            numericTolerance: (q['numeric_tolerance'] as num?)?.toDouble(),
            explanation: q['explanation']?.toString() ?? '',
            createdAt: q['created_at'] != null ? DateTime.tryParse(q['created_at']) ?? DateTime.now() : DateTime.now(),
            updatedAt: q['updated_at'] != null ? DateTime.tryParse(q['updated_at']) ?? DateTime.now() : DateTime.now(),
          ));
        }
      }
    } catch (e) {
      log('Could not load legacy questions: $e', name: 'ContentLoadingService');
    }

    // Load concepts
    if (!questionsOnly) {
      try {
        final List<dynamic> conceptsRaw = await _supabase
            .from('concepts')
            .select('*')
            .eq('lesson_id', lessonId)
            .order('created_at', ascending: true);

        for (final c in conceptsRaw) {
          if (c is Map<String, dynamic>) {
            legacyItems.add(ConceptContent(
              id: c['id']?.toString() ?? '',
              lessonId: lessonId,
              order: (c['order_index'] as int?) ?? (500 + order++),
              conceptText: c['concept_text']?.toString() ?? '',
              exampleText: c['example_text']?.toString() ?? '',
              keyPoints: c['key_points'] is List
                  ? List<String>.from((c['key_points'] as List).map((k) => k?.toString() ?? ''))
                  : null,
              createdAt: c['created_at'] != null ? DateTime.tryParse(c['created_at']) ?? DateTime.now() : DateTime.now(),
              updatedAt: c['updated_at'] != null ? DateTime.tryParse(c['updated_at']) ?? DateTime.now() : DateTime.now(),
            ));
          }
        }
      } catch (e) {
        log('Could not load legacy concepts: $e', name: 'ContentLoadingService');
      }
    }

    legacyItems.sort((a, b) => a.order.compareTo(b.order));
    return legacyItems;
  }
}
