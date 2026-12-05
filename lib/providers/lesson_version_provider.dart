import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/lesson_block.dart';
import 'package:learning_pwa/providers/product_telemetry_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The blocks of the other version of a lesson, when this person is to see it.
/// Null: show the published lesson.
typedef OtherLessonVersion = Future<List<LessonBlock>?> Function(
  String lessonId,
);

/// What `open_lesson_version` answered. Throws on anything unexpected, and the
/// published lesson is shown.
List<LessonBlock>? otherLessonVersion(Object? answer, String lessonId) {
  if (answer == null) return null;
  final map = Map<String, dynamic>.from(answer as Map);
  if (map['version'] == 'published') return null;
  if (map['version'] != 'other') throw const FormatException('version');
  final blocks = [
    for (final row in map['blocks'] as List)
      LessonBlock.fromJson(Map<String, dynamic>.from(row as Map)),
  ];
  if (blocks.isEmpty || blocks.any((b) => b.lessonId != lessonId)) {
    throw const FormatException('blocks');
  }
  return blocks;
}

final lessonVersionRpcProvider =
    Provider<Future<dynamic> Function(String lessonId)>(
      (_) => (lessonId) => Supabase.instance.client.rpc(
        'open_lesson_version',
        params: {'p_lesson_id': lessonId},
      ),
    );

/// Lesson comparisons (ANA-205). The server picks the version and checks the
/// switch, the opt-in and whether the lesson is new to this person. The app asks
/// only when the switch is on and the person opted in, so that for everyone else
/// a lesson opens without one more request.
final otherLessonVersionProvider = Provider<OtherLessonVersion>((ref) {
  Future<List<LessonBlock>?> ask(String lessonId) async {
    if (!SiteFeatureRuntime.snapshotEnabled) return null;
    final switches = await ref.read(siteFeatureSnapshotProvider.future);
    if (!isSiteFeatureEnabled(
          switches,
          SiteFeatureKeys.learningLessonComparisons,
          runtimeReady: true,
        ) ||
        !await ref.read(productTelemetryProvider).mayCollect()) {
      return null;
    }
    return otherLessonVersion(
      await ref.read(lessonVersionRpcProvider)(lessonId),
      lessonId,
    );
  }

  return (lessonId) async {
    try {
      // A lesson never waits long for this.
      return await ask(lessonId).timeout(const Duration(seconds: 3));
    } catch (_) {
      return null;
    }
  };
});
