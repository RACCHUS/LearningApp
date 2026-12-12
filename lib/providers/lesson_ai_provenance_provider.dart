import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/lesson_ai_provenance.dart';
import 'package:learning_pwa/services/lesson/lesson_ai_provenance_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final lessonAiProvenanceApiProvider = Provider<LessonAiProvenanceApi>(
  (_) => SupabaseLessonAiProvenanceApi(Supabase.instance.client),
);

/// The owner's recorded AI sources for one lesson (empty when none).
final lessonAiProvenanceProvider = FutureProvider.autoDispose
    .family<List<LessonAiProvenance>, String>(
      (ref, lessonId) =>
          ref.read(lessonAiProvenanceApiProvider).forLesson(lessonId),
    );
