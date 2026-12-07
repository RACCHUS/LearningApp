import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/return_catch_up_policy.dart';
import 'package:learning_pwa/services/spaced_repetition_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// `learning.return_catch_up` (Phase 6). Default OFF and fails closed.
/// UI-only: everything it reads and keeps is on this device.
final returnCatchUpEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningReturnCatchUp,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// Where the start of the current return is kept: this device, per learner.
class ReturnCatchUpStore {
  const ReturnCatchUpStore();

  static String keyFor(String learnerId) =>
      'learning.return_started_at.$learnerId';

  Future<DateTime?> read(String learnerId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyFor(learnerId));
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> write(String learnerId, DateTime? startedAt) async {
    final prefs = await SharedPreferences.getInstance();
    if (startedAt == null) {
      await prefs.remove(keyFor(learnerId));
    } else {
      await prefs.setString(keyFor(learnerId), startedAt.toIso8601String());
    }
  }
}

final returnCatchUpStoreProvider = Provider<ReturnCatchUpStore>(
  (ref) => const ReturnCatchUpStore(),
);

/// Injectable clock for tests.
final returnCatchUpClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Whether the learner is inside a return window: false while the switch
/// is off. Last study is the latest review, resume point or context visit
/// kept on this device, so a guest and an account behave the same.
final returnCatchUpWindowProvider = FutureProvider<bool>((ref) async {
  if (!ref.watch(returnCatchUpEnabledProvider)) return false;
  final learnerId = ref.watch(learnerIdProvider);
  final contexts = ref.watch(learningContextsProvider).contexts;
  final now = ref.watch(returnCatchUpClockProvider)();
  final store = ref.watch(returnCatchUpStoreProvider);
  try {
    final service = ref.read(learningContextServiceProvider);
    final reviews =
        await ref.read(spacedRepetitionServiceProvider).getAllReviewItems();
    final lastStudied = ReturnCatchUpPolicy.latest([
      for (final r in reviews) r.lastReviewedAt,
      for (final c in contexts) c.lastActiveAt,
      for (final c in contexts) service.resumeFor(c.id)?.updatedAt,
    ]);
    final stored = await store.read(learnerId);
    final start = ReturnCatchUpPolicy.returnStartedAt(
      now: now,
      lastStudiedAt: lastStudied,
      storedReturnStart: stored,
    );
    if (start != stored) await store.write(learnerId, start);
    return start != null;
  } catch (_) {
    // Unknown means no catch-up: Learn then behaves exactly as before.
    return false;
  }
});
