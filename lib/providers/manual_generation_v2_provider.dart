import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/lesson_ai_provenance.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/available_lessons_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/learning_support_controller_provider.dart';
import 'package:learning_pwa/providers/lesson_ai_provenance_provider.dart';
import 'package:learning_pwa/providers/lesson_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/content_generation/manual_job_store.dart';
import 'package:learning_pwa/services/content_generation/open_content_index.dart';
import 'package:learning_pwa/services/content_generation/reuse_gate.dart';
import 'package:learning_pwa/services/content_generation/model_capability_store.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';

/// `ai.manual_generation_v2` (master plan v2.6 §15.0). Default OFF and
/// fails closed. It only hides the new slot-based generator; the V1
/// Quick Generate / AI-Guided / JSON Import / Manual Builder routes never
/// read it.
final manualGenerationV2EnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.aiManualGenerationV2,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// Imports personal-lesson JSON as the signed-in learner's private lesson
/// through the existing validated importer, returning the new lesson ID.
/// [sources] are the AI replies that filled it; the server copies their
/// receipts onto the lesson (provider, model and date come from there).
typedef ManualDraftImporter =
    Future<String> Function(String lessonJson, {LessonAiSources sources});

final manualDraftImporterProvider = Provider<ManualDraftImporter>((ref) {
  return (lessonJson, {sources = LessonAiSources.none}) async {
    final auth = ref.read(authProvider);
    final userId = auth is AuthSuccess ? auth.user.id : '';
    final lesson = await ref
        .read(lessonServiceProvider)
        .importLessonFromJson(lessonJson, userId);
    if (!sources.isEmpty) {
      try {
        await ref
            .read(lessonAiProvenanceApiProvider)
            .record(lesson.id, sources);
      } catch (e) {
        // The lesson is saved either way; without these rows it says its
        // details were not recorded.
        debugPrint('Recording AI provenance failed: $e');
      }
    }
    ref.invalidate(availableLessonsCatalogProvider);
    ref.invalidate(remoteCatalogLessonsProvider);
    return lesson.id;
  };
});

/// What the Reuse Gate searches: lessons this learner may already read (the
/// catalog is filtered by RLS) and the bundled Bridge Library. Any failure
/// gives an empty list, so the gate never blocks planning.
final reuseSourcesProvider = FutureProvider.autoDispose<List<ReuseSource>>((
  ref,
) async {
  final out = <ReuseSource>[];
  try {
    final catalog = await ref.watch(availableLessonsCatalogProvider.future);
    for (final l in catalog.lessons) {
      out.add(
        ReuseSource(
          kind: ReuseSourceKind.lesson,
          id: l.id,
          title: l.title,
          text: l.description ?? '',
          tags: l.tags,
        ),
      );
    }
  } catch (_) {}
  try {
    final bridges = await ref.watch(bridgeLibraryProvider.future);
    for (final b in bridges.bridges) {
      out.add(
        ReuseSource(
          kind: ReuseSourceKind.bridge,
          id: b.bridgeId,
          title: b.title,
          text: '${b.objectiveStatement} ${b.conceptId.replaceAll('-', ' ')}',
        ),
      );
    }
  } catch (_) {}
  // Sections of approved open textbooks (bundled; no network).
  out.addAll(await ref.watch(openContentSourcesProvider.future));
  return out;
});

final openContentSourcesProvider = FutureProvider<List<ReuseSource>>(
  (ref) => OpenContentIndex.load(rootBundle),
);

/// One store per app instance, so each tab has its own editor ID.
final manualJobStoreProvider = Provider<ManualJobStore>(
  (ref) => ManualJobStore(),
);

/// Device-local AI capability profiles (master plan v2.6 §5.3).
final modelCapabilityStoreProvider = Provider<ModelCapabilityStore>(
  (ref) => ModelCapabilityStore(),
);

/// Owner scope for saved generator progress: the learner ID, or `guest`.
final manualJobOwnerProvider = Provider<String>((ref) {
  try {
    return supportOwnerScope(ref.watch(learnerIdProvider));
  } catch (_) {
    return 'guest';
  }
});
