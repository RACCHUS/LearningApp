import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/governance/site_feature_keys.dart';
import '../models/readiness/readiness_checklist.dart';
import '../services/governance/site_feature_service.dart';
import '../services/readiness_checklist_service.dart';
import 'child_profile_provider.dart';
import 'learning_context_provider.dart';
import 'site_feature_provider.dart';

/// `learning.readiness_checklists` (next-steps plan NS-1). Default OFF and
/// fails closed: the goal page is unchanged and the server returns nothing.
final readinessChecklistsSwitchProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningReadinessChecklists,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// The switch, and never on a child's profile: these lists are about jobs,
/// college money and work papers, and are written for teens and adults.
final readinessChecklistsEnabledProvider = Provider<bool>((ref) {
  return ref.watch(readinessChecklistsSwitchProvider) && !ref.watch(isChildProfileProvider);
});

final readinessChecklistServiceProvider =
    Provider<ReadinessChecklistService>((ref) => ReadinessChecklistService());

final readinessChecklistStoreProvider =
    Provider<ReadinessChecklistStore>((ref) => ReadinessChecklistStore());

/// Every published checklist, or an empty list while the switch is off or
/// the read fails (the goal page then shows nothing new).
final readinessChecklistsProvider = FutureProvider<List<ReadinessChecklist>>((ref) async {
  if (!ref.watch(readinessChecklistsEnabledProvider)) return const [];
  try {
    return await ref.watch(readinessChecklistServiceProvider).load();
  } catch (_) {
    return const [];
  }
});

/// What this device keeps for one goal, for the person using the app now.
class GoalChecklistNotifier extends AutoDisposeFamilyAsyncNotifier<GoalChecklistState, String> {
  String get _learnerId => ref.read(learnerIdProvider);

  @override
  Future<GoalChecklistState> build(String targetId) {
    ref.watch(learnerIdProvider);
    return ref.read(readinessChecklistStoreProvider).load(_learnerId, targetId);
  }

  Future<void> _update(GoalChecklistState Function(GoalChecklistState) change) async {
    final next = change(state.valueOrNull ?? GoalChecklistState.empty);
    state = AsyncData(next);
    await ref.read(readinessChecklistStoreProvider).save(_learnerId, arg, next);
  }

  Future<void> toggle(String checklistKey, String itemId) =>
      _update((s) => s.toggle(checklistKey, itemId));

  Future<void> add(String checklistKey) => _update((s) => s.add(checklistKey));

  Future<void> remove(String checklistKey) => _update((s) => s.remove(checklistKey));
}

final goalChecklistProvider =
    AsyncNotifierProvider.autoDispose.family<GoalChecklistNotifier, GoalChecklistState, String>(
        GoalChecklistNotifier.new);
