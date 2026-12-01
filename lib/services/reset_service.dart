import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/data_snapshot.dart';
import 'hive_service.dart';

/// Calls the server reset RPCs (ANA-011, migration `20261201010000`).
///
/// A reset runs in one server transaction and records what it changed in
/// server-only tables, so revert never trusts client data. It clears lesson
/// completion and study time (the canonical `learner_activity_progress`),
/// course progress, skill attempts and career path enrolments in scope.
/// Graded answers, the review schedule, concept state and readiness are kept.
class ResetService {
  final SupabaseClient _supabase;

  /// Number of days a reset can be reverted (server default).
  static const int snapshotExpiryDays = 30;

  ResetService({SupabaseClient? supabase})
    : _supabase = supabase ?? Supabase.instance.client;

  Future<String> resetSkill(String skillId, {String? reason}) =>
      _reset('skill', skillId, reason);

  Future<String> resetCareerPath(String pathId, {String? reason}) =>
      _reset('career_path', pathId, reason);

  Future<String> resetCourse(String courseId, {String? reason}) =>
      _reset('course', courseId, reason);

  Future<String> resetLearningTarget(String targetId, {String? reason}) async {
    final id = await _reset('target', targetId, reason);
    await _clearLocalResumePointers(targetId);
    return id;
  }

  Future<String> resetAllProgress({String? reason}) =>
      _reset('all', null, reason);

  /// Returns the reset id, which is also the revert handle.
  Future<String> _reset(String scope, String? targetId, String? reason) async {
    final result = await _supabase.rpc(
      'reset_my_progress',
      params: {'p_scope': scope, 'p_target_id': targetId, 'p_reason': reason},
    );
    final id = (result as Map<String, dynamic>)['reset_id'] as String?;
    if (id == null) throw StateError('Reset returned no id');
    debugPrint('Progress reset ($scope): $id');
    return id;
  }

  /// Resume pointers for the goal live on this device only.
  Future<void> _clearLocalResumePointers(String targetId) async {
    try {
      final hive = HiveService();
      await hive.init();
      final keys = hive.resumePointerBox.keys.where((k) {
        return hive.resumePointerBox.get(k)?.contextId == targetId;
      }).toList();
      for (final k in keys) {
        await hive.resumePointerBox.delete(k);
      }
    } catch (error) {
      debugPrint('Local resume pointers not cleared: $error');
    }
  }

  /// Revert restores everything the reset changed. [scope] and
  /// [specificAttemptId] are accepted for compatibility; the server always
  /// reverts the whole reset (the old partial options did the same).
  Future<void> revertFromSnapshot(
    String snapshotId, {
    RevertScope scope = RevertScope.full,
    String? specificAttemptId,
  }) async {
    await _supabase.rpc('revert_my_reset', params: {'p_reset_id': snapshotId});
  }

  Future<List<UserDataSnapshot>> getAvailableReverts() async {
    final all = await getAllSnapshots();
    return all.where((s) => s.canRevert).toList();
  }

  Future<List<UserDataSnapshot>> getAllSnapshots({int limit = 50}) async {
    if (_supabase.auth.currentUser == null) return const [];
    final result = await _supabase.rpc(
      'list_my_progress_resets',
      params: {'p_limit': limit},
    );
    return (result as List)
        .cast<Map<String, dynamic>>()
        .map(snapshotFromResetRow)
        .toList();
  }

  Future<RevertStats> getRevertStats() async {
    return RevertStats.fromSnapshots(await getAllSnapshots());
  }
}

/// Maps a `list_my_progress_resets` row onto the Reset Center's model.
UserDataSnapshot snapshotFromResetRow(Map<String, dynamic> row) {
  final type = switch (row['scope']) {
    'skill' => SnapshotType.skillReset,
    'career_path' => SnapshotType.careerReset,
    'course' => SnapshotType.courseReset,
    'target' => SnapshotType.targetReset,
    _ => SnapshotType.fullReset,
  };
  return UserDataSnapshot.fromJson({
    'id': row['id'],
    'user_id': row['user_id'],
    'snapshot_type': type.value,
    'target_id': row['target_id'],
    'target_name': row['target_name'],
    'snapshot_data':
        (row['summary'] as Map?)?.cast<String, dynamic>() ??
        <String, dynamic>{},
    'reason': row['reason'],
    'revert_scope': RevertScope.full.value,
    'created_at': row['created_at'],
    'expires_at': row['expires_at'],
    'is_reverted': row['reverted_at'] != null,
  });
}
