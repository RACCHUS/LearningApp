import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/goal_finder/question_map.dart';
import 'package:learning_pwa/models/goal_finder/saved_plan.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/canonical_taxonomy_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/library/catalog_source.dart';
import 'package:learning_pwa/services/goal_finder/saved_plan_store.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';

/// `learning.goal_finder` (figure-it-out plan FIO-2). Seeded OFF, on since
/// 2026-12-11; fails closed: today's Help me figure it out screen stays. Nothing reaches the
/// server either way; the switch only decides which screen is shown.
final goalFinderEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningGoalFinder,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

const questionMapAsset = 'content/figure_it_out/question_map.json';

/// Reads the question map. Replaced in tests.
final questionMapLoaderProvider = Provider<Future<String> Function()>(
  (ref) =>
      () => rootBundle.loadString(questionMapAsset),
);

final questionMapProvider = FutureProvider<QuestionMap>((ref) async {
  final raw = await ref.watch(questionMapLoaderProvider)();
  return QuestionMap.fromJson(jsonDecode(raw) as Map<String, dynamic>);
});

/// Goals with something to study in the given catalog clusters (comma-
/// separated slugs), from the same trusted catalog Library shows.
final areaGoalsProvider = FutureProvider.family<List<LearningTarget>, String>((
  ref,
  slugs,
) async {
  final wanted = slugs.split(',').where((s) => s.isNotEmpty).toSet();
  if (wanted.isEmpty) return const [];
  final clusters = await ref.watch(catalogClustersProvider.future);
  final withContent = await ref.watch(targetIdsWithContentProvider.future);
  final seen = <String>{};
  final goals = <LearningTarget>[];
  for (final cluster in clusters.where((c) => wanted.contains(c.slug))) {
    final targets = await ref.watch(clusterTargetsProvider(cluster.id).future);
    for (final t in targets) {
      if (!CatalogSource.trusted.shows(t, userId: null)) continue;
      if (withContent != null && !withContent.contains(t.id)) continue;
      if (seen.add(t.id)) goals.add(t);
    }
  }
  return goals;
});

/// Whose plans this browser shows: the signed-in account (guest sign-ins
/// included), or one shared "no account" list.
final savedPlanOwnerProvider = Provider<String>((ref) {
  final auth = ref.watch(authProvider);
  return auth is AuthSuccess ? auth.user.id : SavedPlanStore.guestOwner;
});

/// Your plans, on this device (plan §14). Replaced in tests.
final savedPlanStoreProvider = Provider<SavedPlanStore>(
  (ref) => SavedPlanStore(ref.watch(savedPlanOwnerProvider)),
);

/// Bumped whenever a plan is saved, renamed or deleted.
final savedPlansRevisionProvider = StateProvider<int>((ref) => 0);

/// Your plans, newest first. Empty while the switch is off.
final savedPlansProvider = FutureProvider<List<SavedPlan>>((ref) async {
  ref.watch(savedPlansRevisionProvider);
  if (!ref.watch(goalFinderEnabledProvider)) return const [];
  return ref.watch(savedPlanStoreProvider).list();
});
