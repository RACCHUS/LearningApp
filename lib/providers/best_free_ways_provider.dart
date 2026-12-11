import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/companion/best_free_ways.dart';
import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/learner_resource_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/providers/target_coverage_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/widgets/companion/ways_to_study_card.dart'
    show resourceCatalogProvider;

/// Switch `content.free_first_ranking` (figure-it-out plan FIO-9, seeded
/// OFF, on since 2026-12-10): "Best free ways to learn this" on a goal. A client feature reading
/// public catalog data; off, "Other ways to study this" stays.
final freeFirstRankingEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.contentFreeFirstRanking,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// The ranked free ways for one goal; null while the switch is off. Our
/// own lessons are scored from the goal's published Coverage Matrix; when
/// it can't be read they are left out of the ranking, not guessed.
final bestFreeWaysProvider = FutureProvider.family<BestFreeWays?, GoalRef>((
  ref,
  goal,
) async {
  if (!ref.watch(freeFirstRankingEnabledProvider)) return null;
  return _rank(ref, goal, null);
});

/// The same list for a goal known only by id, for the plan card. [age] is
/// set on the under-13 path, so courses for 13 and older are left out.
final bestFreeWaysForTargetProvider =
    FutureProvider.family<BestFreeWays?, ({String targetId, int? age})>((
      ref,
      key,
    ) async {
      if (!ref.watch(freeFirstRankingEnabledProvider)) return null;
      final target = await ref.watch(targetDetailProvider(key.targetId).future);
      final version = await ref.watch(
        targetVersionProvider(key.targetId).future,
      );
      if (target == null || version == null) return null;
      return _rank(ref, (
        targetId: target.id,
        targetVersionId: version.id,
        targetSlug: target.slug,
      ), key.age);
    });

Future<BestFreeWays> _rank(Ref ref, GoalRef goal, int? age) async {
  final catalogFuture = ref.watch(resourceCatalogProvider.future);
  final nodesFuture = ref.watch(
    targetCurriculumNodesProvider(goal.targetVersionId).future,
  );
  final coverageFuture = ref.watch(
    targetCoverageProvider(goal.targetSlug).future,
  );
  final catalog = await catalogFuture;
  final nodes = await nodesFuture;
  OurLessons? ours;
  try {
    ours = OurLessons.fromRows((await coverageFuture).rows);
  } catch (_) {
    ours = null;
  }
  return bestFreeWays(
    targetSlug: goal.targetSlug,
    outline: ResourceOutline.fromNodes(nodes),
    catalog: catalog,
    ours: ours,
    age: age,
  );
}
