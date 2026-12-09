import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/governance/site_feature_keys.dart';
import '../models/put_to_use/learned_item.dart';
import '../services/governance/site_feature_service.dart';
import '../services/put_to_use/learned_item_store.dart';
import 'auth_provider.dart';
import 'resume_provider.dart';
import 'site_feature_provider.dart';

/// `learning.put_it_to_use` (next steps plan NS-9). Default OFF and fails
/// closed: no page, no Learn link, no Library row, and the server leaves the
/// new directory topics out. Never on a child's profile; while that is not
/// yet known it stays hidden (as the résumé does).
final putItToUseEnabledProvider = Provider<bool>((ref) {
  final on = isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningPutItToUse,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
  return on && ref.watch(resumeIsChildProvider) == false;
});

/// `learning.learned_items` (NS-10), shown only where Put it to use is.
/// The server refuses writes while it is off; saved rows are kept.
final learnedItemsEnabledProvider = Provider<bool>((ref) {
  if (!ref.watch(putItToUseEnabledProvider)) return false;
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningLearnedItems,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// Signed in with an account (not a guest): the list lives in the account.
final learnedItemsUseAccountProvider = Provider<bool>((ref) {
  final auth = ref.watch(authProvider);
  return auth is AuthSuccess && !auth.user.isAnonymous;
});

/// The one entry this browser keeps for a guest. Not the guest sign-in's ID:
/// that changes when a guest logs into an existing account, and the list
/// would be left behind.
const learnedItemsDeviceOwner = 'guest';

final learnedItemStoreProvider = Provider<LearnedItemStore>((ref) {
  return ref.watch(learnedItemsUseAccountProvider)
      ? AccountLearnedItemStore()
      : DeviceLearnedItemStore(learnedItemsDeviceOwner);
});

/// The learner's list. Empty while the switch is off: nothing is read.
class LearnedItemsNotifier extends AsyncNotifier<List<LearnedItem>> {
  @override
  Future<List<LearnedItem>> build() async {
    if (!ref.watch(learnedItemsEnabledProvider)) return const [];
    return ref.watch(learnedItemStoreProvider).list();
  }

  Future<void> save(LearnedItem item) async {
    await ref.read(learnedItemStoreProvider).save(item);
    ref.invalidateSelf();
    ref.invalidate(learnedItemsLeftInBrowserProvider);
    await future;
  }

  Future<void> delete(String id) async {
    await ref.read(learnedItemStoreProvider).delete(id);
    ref.invalidateSelf();
    await future;
  }

  /// Signed in: moves what this browser kept from before sign-in into the
  /// account, one item at a time (each leaves the browser once it is saved,
  /// so a failure part-way never copies anything twice). Returns how many.
  Future<int> moveFromBrowser() async {
    if (!ref.read(learnedItemsUseAccountProvider)) return 0;
    final account = ref.read(learnedItemStoreProvider);
    final device = DeviceLearnedItemStore(learnedItemsDeviceOwner);
    var moved = 0;
    try {
      for (final item in await device.list()) {
        await account.save(item.copyWith(id: ''));
        await device.delete(item.id);
        moved++;
      }
    } finally {
      ref.invalidateSelf();
      ref.invalidate(learnedItemsLeftInBrowserProvider);
    }
    await future;
    return moved;
  }
}

final learnedItemsProvider =
    AsyncNotifierProvider<LearnedItemsNotifier, List<LearnedItem>>(
      LearnedItemsNotifier.new,
    );

/// Signed in: how many items this browser still keeps from before sign-in.
final learnedItemsLeftInBrowserProvider = FutureProvider<int>((ref) async {
  if (!ref.watch(learnedItemsEnabledProvider) ||
      !ref.watch(learnedItemsUseAccountProvider)) {
    return 0;
  }
  return (await DeviceLearnedItemStore(learnedItemsDeviceOwner).list()).length;
});
