import 'package:learning_pwa/models/lesson_ai_provenance.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Reads and records who wrote a lesson saved from AI (content builder plan
/// P1c). The provider, model and date always come from the server's
/// receipts; the app only says which replies filled the lesson.
abstract class LessonAiProvenanceApi {
  /// The owner's recorded sources for [lessonId]; empty when none were
  /// recorded. Throws when the read fails.
  Future<List<LessonAiProvenance>> forLesson(String lessonId);

  /// Copies the receipts (and own-key models) in [sources] onto the
  /// learner's own lesson. Returns the number of rows added.
  Future<int> record(String lessonId, LessonAiSources sources);
}

class SupabaseLessonAiProvenanceApi implements LessonAiProvenanceApi {
  SupabaseLessonAiProvenanceApi(this._client);

  final SupabaseClient _client;

  @override
  Future<List<LessonAiProvenance>> forLesson(String lessonId) async {
    final rows = await _client
        .from('lesson_ai_provenance')
        .select('provider, model, prompt_version, generated_at')
        .eq('lesson_id', lessonId)
        .order('generated_at', ascending: true);
    return [
      for (final row in rows)
        if (LessonAiProvenance.fromJson(row) case final p?) p,
    ];
  }

  @override
  Future<int> record(String lessonId, LessonAiSources sources) async {
    if (sources.isEmpty) return 0;
    final added = await _client.rpc(
      'lesson_record_ai_provenance',
      params: {
        'p_lesson_id': lessonId,
        'p_receipt_ids': sources.receiptIds,
        'p_own_key_models': sources.ownKeyModels,
      },
    );
    return added is num ? added.toInt() : 0;
  }
}
