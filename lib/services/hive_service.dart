import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:learning_pwa/models/concept.dart';
import 'package:learning_pwa/models/concept_adapter.dart' as concept_adapter;
import 'package:learning_pwa/models/lesson.dart';
import 'package:learning_pwa/models/mcq.dart';
import 'package:learning_pwa/models/term_content.dart';
import 'package:learning_pwa/models/question_content.dart';
import 'package:learning_pwa/models/concept_content.dart';
import 'package:learning_pwa/models/lesson_progress.dart';
import 'package:learning_pwa/models/audio_settings.dart';
import 'package:learning_pwa/models/local_lesson.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/scope.dart';
import 'package:learning_pwa/core/hive_type_ids.dart';
import 'package:learning_pwa/utils/account_owner.dart';

// Register Hive adapters for all models
void registerHiveAdapters() {
  // Register adapters if not already registered.
  // Type ids are centralized in HiveTypeIds to avoid collisions.
  if (!Hive.isAdapterRegistered(HiveTypeIds.lesson)) {
    Hive.registerAdapter(LessonAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.concept)) {
    Hive.registerAdapter(concept_adapter.ConceptAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.mcq)) {
    Hive.registerAdapter(McqAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.termContent)) {
    Hive.registerAdapter(TermContentAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.questionContent)) {
    Hive.registerAdapter(QuestionContentAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.conceptContent)) {
    Hive.registerAdapter(ConceptContentAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.localLesson)) {
    Hive.registerAdapter(LocalLessonAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.audioSettings)) {
    Hive.registerAdapter(AudioSettingsAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.learningContext)) {
    Hive.registerAdapter(LearningContextAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.resumePointer)) {
    Hive.registerAdapter(ResumePointerAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.resolvedScopeCache)) {
    Hive.registerAdapter(ResolvedScopeAdapter());
  }
  if (!Hive.isAdapterRegistered(HiveTypeIds.contextCurriculumSnapshot)) {
    Hive.registerAdapter(ContextCurriculumSnapshotAdapter());
  }
  // Local learner progress (offline queue and guest history). Without this,
  // every progress write failed with "unknown type" and nothing was kept.
  if (!Hive.isAdapterRegistered(HiveTypeIds.userProgress)) {
    Hive.registerAdapter(UserProgressAdapter());
  }
}

// Global instance to be initialized in main.dart
late final HiveService hiveService;

final hiveServiceProvider = Provider<HiveService>((ref) {
  return hiveService;
});

class HiveService {
  static const String _lessonsBox = 'lessons';
  static const String _localLessonsBox = 'local_lessons';
  static const String _conceptsBox = 'concepts';
  static const String _mcqsBox = 'mcqs';
  static const String _progressBox = 'progress';
  static const String _learningContextsBox = 'learning_contexts';
  static const String _resumePointersBox = 'resume_pointers';
  static const String _resolvedScopesBox = 'resolved_scopes';
  static const String _contextSnapshotsBox = 'context_snapshots';
  
  bool _isInitialized = false;
  
  late final Box<Lesson> _lessonBox;
  late final Box<LocalLesson> _localLessonBox;
  late final Box<Concept> _conceptBox;
  late final Box<Mcq> _mcqBox;
  late final Box<UserProgress> _progressBoxInstance;
  late final Box<LearningContext> _learningContextBox;
  late final Box<ResumePointer> _resumePointerBox;
  late final Box<ResolvedScope> _resolvedScopeBox;
  late final Box<ContextCurriculumSnapshot> _contextSnapshotBox;

  /// Contexts the learner is pursuing. See `UI_ARCHITECTURE_LOCKED.md` §4.2.
  Box<LearningContext> get learningContextBox => _learningContextBox;

  /// Where the learner stopped, one entry per context.
  Box<ResumePointer> get resumePointerBox => _resumePointerBox;

  /// Lesson completions and measured study time, per owner.
  Box<UserProgress> get progressBox => _progressBoxInstance;

  /// Offline cache of resolved scopes for active contexts (§7.4).
  Box<ResolvedScope> get resolvedScopeBox => _resolvedScopeBox;

  /// Lightweight curriculum outline snapshots for instant offline rendering (§7.4).
  Box<ContextCurriculumSnapshot> get contextSnapshotBox => _contextSnapshotBox;
  
  /// Check if HiveService is initialized
  bool get isInitialized => _isInitialized;
  
  /// Guard to ensure initialization before operations
  void _ensureInitialized() {
    if (!_isInitialized) {
      throw StateError('HiveService not initialized. Call init() first.');
    }
  }
  
  Future<void> init() async {
    if (_isInitialized) {
      debugPrint('ℹ️ HiveService already initialized');
      return;
    }
    
    try {
      // Try to initialize Hive if not already initialized (e.g., in tests)
      try {
        await Hive.initFlutter();
      } catch (e) {
        // Hive already initialized, continue
        debugPrint('ℹ️ Hive already initialized, skipping initFlutter');
      }
      
      // Open all boxes
      _lessonBox = await Hive.openBox<Lesson>(_lessonsBox);
      _localLessonBox = await Hive.openBox<LocalLesson>(_localLessonsBox);
      _conceptBox = await Hive.openBox<Concept>(_conceptsBox);
      _mcqBox = await Hive.openBox<Mcq>(_mcqsBox);
      _progressBoxInstance = await Hive.openBox<UserProgress>(_progressBox);
      _learningContextBox =
          await Hive.openBox<LearningContext>(_learningContextsBox);
      _resumePointerBox =
          await Hive.openBox<ResumePointer>(_resumePointersBox);
      _resolvedScopeBox =
          await Hive.openBox<ResolvedScope>(_resolvedScopesBox);
      _contextSnapshotBox =
          await Hive.openBox<ContextCurriculumSnapshot>(_contextSnapshotsBox);
      
      _isInitialized = true;
      debugPrint('✅ HiveService initialized successfully');
    } catch (e, stackTrace) {
      debugPrint('❌ CRITICAL: Failed to initialize HiveService - $e');
      debugPrint('Stack trace: $stackTrace');
      _isInitialized = false;
      rethrow;
    }
  }

  // Lesson methods
  Future<void> cacheLesson(Lesson lesson) async {
    _ensureInitialized();
    try {
      await _lessonBox.put(lesson.id, lesson);
    } catch (e, stackTrace) {
      debugPrint('Failed to cache lesson: ${lesson.title} - $e');
      debugPrint('Stack trace: $stackTrace');
      rethrow;
    }
  }

  Future<List<Lesson>> getOfflineLessons(String userId) async {
    _ensureInitialized();
    return _lessonBox.values
        .where((lesson) => lesson.userId == userId)
        .toList();
  }

  Future<bool> isLessonOffline(String lessonId) async {
    _ensureInitialized();
    return _lessonBox.containsKey(lessonId);
  }

  Future<void> deleteLessonOffline(String lessonId) async {
    _ensureInitialized();
    await _lessonBox.delete(lessonId);
  }

  Future<void> clearOfflineLessons() async {
    _ensureInitialized();
    await _lessonBox.clear();
  }
  
  Future<void> cacheLessons(List<Lesson> lessons) async {
    _ensureInitialized();
    await _lessonBox.putAll(Map.fromEntries(
      lessons.map((lesson) => MapEntry(lesson.id, lesson)),
    ));
  }
  
  Future<Lesson?> getLesson(String lessonId) async {
    _ensureInitialized();
    try {
      return _lessonBox.get(lessonId);
    } catch (e, stackTrace) {
      debugPrint('Failed to get lesson: $lessonId - $e');
      debugPrint('Stack trace: $stackTrace');
      return null;
    }
  }
  
  Future<List<Lesson>> getAllLessons() async {
    _ensureInitialized();
    return _lessonBox.values.toList();
  }
  
  Future<List<Lesson>> searchLessons(String query) async {
    _ensureInitialized();
    final normalizedQuery = query.toLowerCase();
    return _lessonBox.values
        .where((lesson) => 
          lesson.title.toLowerCase().contains(normalizedQuery) ||
          (lesson.description?.toLowerCase().contains(normalizedQuery) ?? false) ||
          lesson.tags.any((tag) => tag.toLowerCase().contains(normalizedQuery)))
        .toList();
  }

  Future<void> saveLesson(Lesson lesson) async {
    _ensureInitialized();
    await _lessonBox.put(lesson.id, lesson);
  }

  // LocalLesson methods
  Future<void> cacheLocalLesson(LocalLesson lesson) async {
    _ensureInitialized();
    await _localLessonBox.put(lesson.id, lesson);
  }

  Future<List<LocalLesson>> getLocalLessons(String userId) async {
    _ensureInitialized();
    return _localLessonBox.values
        .where((lesson) => lesson.userId == userId)
        .toList();
  }

  Future<LocalLesson?> getLocalLesson(String lessonId) async {
    _ensureInitialized();
    return _localLessonBox.get(lessonId);
  }

  Future<void> deleteLocalLesson(String lessonId) async {
    _ensureInitialized();
    await _localLessonBox.delete(lessonId);
  }

  Future<void> saveProgress(UserProgress progress) async {
    _ensureInitialized();
    await _progressBoxInstance.put(progress.id, progress);
  }

  // Concept methods
  Future<void> cacheConcept(Concept concept) async {
    _ensureInitialized();
    await _conceptBox.put(concept.id, concept);
  }
  
  Future<void> cacheConcepts(List<Concept> concepts) async {
    _ensureInitialized();
    await _conceptBox.putAll(Map.fromEntries(
      concepts.map((concept) => MapEntry(concept.id, concept)),
    ));
  }
  
  Future<Concept?> getConcept(String conceptId) async {
    _ensureInitialized();
    return _conceptBox.get(conceptId);
  }
  
  Future<List<Concept>> getConceptsByLesson(String lessonId) async {
    _ensureInitialized();
    final concepts = _conceptBox.values.toList();
    return concepts.where((concept) => concept.lessonId == lessonId).toList();
  }
  
  // MCQ methods
  Future<void> cacheMcq(Mcq mcq) async {
    _ensureInitialized();
    await _mcqBox.put(mcq.id, mcq);
  }
  
  Future<void> cacheMcqs(List<Mcq> mcqs) async {
    _ensureInitialized();
    await _mcqBox.putAll(Map.fromEntries(
      mcqs.map((mcq) => MapEntry(mcq.id, mcq)),
    ));
  }
  
  Future<Mcq?> getMcq(String mcqId) async {
    _ensureInitialized();
    return _mcqBox.get(mcqId);
  }
  
  Future<List<Mcq>> getMcqsByLesson(String lessonId) async {
    _ensureInitialized();
    final mcqs = _mcqBox.values.toList();
    return mcqs.where((mcq) => mcq.lessonId == lessonId).toList();
  }
  
  // Progress methods
  Future<void> cacheProgress(UserProgress progress) async {
    _ensureInitialized();
    if (progress.id.isEmpty) {
      throw ArgumentError('Local progress event ID must be non-empty');
    }
    try {
      // A local ID identifies one snapshot/action. Retrying the same write
      // replaces it exactly; additive merging here inflated seconds and
      // correctness counters whenever a save was retried.
      final existing = _progressBoxInstance.get(progress.id);
      if (existing != null && existing.userId != progress.userId) {
        throw StateError('Cross-account progress ID collision');
      }
      await _progressBoxInstance.put(progress.id, progress);
    } catch (e, stackTrace) {
      debugPrint('Failed to cache progress for lesson: ${progress.lessonId} - $e');
      debugPrint('Stack trace: $stackTrace');
      rethrow;
    }
  }

  /// Replace an authoritative server projection exactly. Re-downloading a
  /// cumulative count must never pass through the additive local cache merge,
  /// or the same measured seconds would be counted more than once.
  Future<void> cacheRemoteProgress(UserProgress progress) async {
    _ensureInitialized();
    if (!progress.isSynced ||
        progress.metadata?['remote_projection'] != true) {
      throw ArgumentError('Only acknowledged remote projections can replace cache');
    }
    final previous = _progressBoxInstance.get(progress.id);
    if (previous != null && previous.userId != progress.userId) {
      throw StateError('Cross-account progress ID collision');
    }
    await _progressBoxInstance.put(progress.id, progress);
  }

  // Progress methods
  Future<List<UserProgress>> getProgress() async {
    _ensureInitialized();
    try {
      return _progressBoxInstance.values.toList();
    } catch (e, stackTrace) {
      debugPrint('Failed to get progress - $e');
      debugPrint('Stack trace: $stackTrace');
      return [];
    }
  }

  Future<List<UserProgress>> getUnsyncedProgress() async {
    _ensureInitialized();
    try {
      final progress = _progressBoxInstance.values.toList();
      return progress.where((p) => !p.isSynced).toList();
    } catch (e, stackTrace) {
      debugPrint('Failed to get unsynced progress - $e');
      debugPrint('Stack trace: $stackTrace');
      return [];
    }
  }

  Future<void> markProgressAsSynced(List<String> progressIds) async {
    _ensureInitialized();
    if (progressIds.isEmpty) return;
    
    try {
      await _progressBoxInstance.putAll(
        Map.fromEntries(
          await Future.wait(
            progressIds.map((id) async {
              final progress = _progressBoxInstance.get(id);
              if (progress != null) {
                return MapEntry(id, progress.copyWith(isSynced: true));
              }
              return MapEntry(id, null);
            }),
          ).then((entries) => entries.where((e) => e.value != null).cast<MapEntry<String, UserProgress>>()),
        ),
      );
      
      debugPrint('✅ Marked ${progressIds.length} progress records as synced');
    } catch (e, stackTrace) {
      debugPrint('Failed to mark progress as synced - $e');
      debugPrint('Stack trace: $stackTrace');
      rethrow;
    }
  }

  // Clear methods
  Future<void> clearAllData() async {
    _ensureInitialized();
    await Future.wait([
      _lessonBox.clear(),
      _localLessonBox.clear(),
      _conceptBox.clear(),
      _mcqBox.clear(),
      _progressBoxInstance.clear(),
    ]);
  }
  
  /// Removes what a deleted account leaves on this device. Cached content is
  /// dropped whoever it came from; work stored under another account's ID
  /// stays.
  Future<void> clearAccountData(String userId) async {
    _ensureInitialized();
    bool keep(String owner) => isAnotherAccount(owner, userId);
    final keptContexts = {
      for (final c in _learningContextBox.values)
        if (keep(c.userId)) c.id,
    };
    Future<void> prune<T>(Box<T> box, bool Function(T value) keepValue) async {
      for (final entry in box.toMap().entries) {
        if (!keepValue(entry.value)) await box.delete(entry.key);
      }
    }

    await _lessonBox.clear();
    await _conceptBox.clear();
    await _mcqBox.clear();
    await prune(_localLessonBox, (l) => keep(l.userId));
    await prune(_progressBoxInstance, (p) => keep(p.userId));
    await prune(_learningContextBox, (c) => keep(c.userId));
    await prune(_resumePointerBox, (p) => keptContexts.contains(p.contextId));
    await prune(_resolvedScopeBox, (s) => keptContexts.contains(s.contextId));
    await prune(_contextSnapshotBox, (s) => keptContexts.contains(s.contextId));
  }

  Future<void> clearProgress() {
    _ensureInitialized();
    return _progressBoxInstance.clear();
  }
  
  // Close all boxes when done
  Future<void> close() async {
    if (!_isInitialized) return;
    
    await Future.wait([
      _lessonBox.close(),
      _localLessonBox.close(),
      _conceptBox.close(),
      _mcqBox.close(),
      _progressBoxInstance.close(),
    ]);
    
    _isInitialized = false;
  }
  

}

class LessonAdapter extends TypeAdapter<Lesson> {
  @override
  final int typeId = 0;

  @override
  Lesson read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return Lesson(
      id: fields[0] as String,
      title: fields[1] as String,
      description: fields[2] as String?,
      tags: (fields[3] as List).cast<String>(),
      createdAt: fields[4] as DateTime,
      updatedAt: fields[5] as DateTime,
      userId: fields[6] as String,
      terms: [],
      questions: [],
      concepts: [],
    );
  }

  @override
  void write(BinaryWriter writer, Lesson obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.title)
      ..writeByte(2)
      ..write(obj.description)
      ..writeByte(3)
      ..write(obj.tags)
      ..writeByte(4)
      ..write(obj.createdAt)
      ..writeByte(5)
      ..write(obj.updatedAt)
      ..writeByte(6)
      ..write(obj.userId);
  }
}

class UserProgressAdapter extends TypeAdapter<UserProgress> {
  @override
  final int typeId = 1;

  @override
  UserProgress read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return UserProgress(
      id: fields[0] as String,
      userId: fields[1] as String,
      lessonId: fields[2] as String,
      contentId: fields[3] as String?,
      studyMode: fields[4] != null 
          ? StudyMode.values.firstWhere(
              (e) => e.toString() == 'StudyMode.${fields[4]}',
              orElse: () => StudyMode.lesson,
            )
          : StudyMode.lesson,
      date: fields[5] as DateTime,
      questionsAnswered: fields[6] as int? ?? 0,
      correctCount: fields[7] as int? ?? 0,
      lessonCompleted: fields[8] as bool? ?? false,
      studyTimeSeconds: fields[9] as int? ?? 0,
      isSynced: fields[10] as bool? ?? false,
      // Hive returns Map<dynamic, dynamic>; a direct cast would throw.
      metadata: fields[11] is Map
          ? Map<String, dynamic>.from(fields[11] as Map)
          : null,
      lastPosition: fields[12] as int?,
    );
  }

  @override
  void write(BinaryWriter writer, UserProgress obj) {
    writer
      ..writeByte(13) // Number of fields
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.userId)
      ..writeByte(2)
      ..write(obj.lessonId)
      ..writeByte(3)
      ..write(obj.contentId)
      ..writeByte(4)
      ..write(obj.studyMode.toString().split('.').last)
      ..writeByte(5)
      ..write(obj.date)
      ..writeByte(6)
      ..write(obj.questionsAnswered)
      ..writeByte(7)
      ..write(obj.correctCount)
      ..writeByte(8)
      ..write(obj.lessonCompleted)
      ..writeByte(9)
      ..write(obj.studyTimeSeconds)
      ..writeByte(10)
      ..write(obj.isSynced)
      ..writeByte(11)
      ..write(obj.metadata)
      ..writeByte(12)
      ..write(obj.lastPosition);
  }
}
