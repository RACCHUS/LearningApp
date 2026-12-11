import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/goal_finder/deep_dive.dart';
import 'package:learning_pwa/models/goal_finder/pending_hand_off.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/services/goal_finder/pending_hand_off_store.dart';
import 'package:url_launcher/url_launcher.dart';

/// The deep dives and hand-off cards (figure-it-out plan §4, FIO-4), from
/// the same question map file as the questions.
final deepDiveMapProvider = FutureProvider<DeepDiveMap>((ref) async {
  final raw = await ref.watch(questionMapLoaderProvider)();
  return DeepDiveMap.fromJson(jsonDecode(raw) as Map<String, dynamic>);
});

/// Opens a hand-off's site in a new tab (plan §4.2: our tab stays on "I'm
/// back"). Replaced in tests.
final handOffLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) =>
      (uri) => launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      ),
);

/// The pending hand-off, on this device (plan §4.3). Replaced in tests.
final pendingHandOffStoreProvider = Provider<PendingHandOffStore>(
  (ref) => PendingHandOffStore(ref.watch(savedPlanOwnerProvider)),
);

/// Bumped whenever the pending hand-off is written or cleared.
final pendingHandOffRevisionProvider = StateProvider<int>((ref) => 0);

/// The pending hand-off, or null (always null while the switch is off).
///
/// "What did you find?" is asked once (plan §4.3): the first read after a
/// trip out marks it asked on the device and keeps it unasked for this
/// visit, so Learn and Your plans show it now and not on later visits. It
/// stays reachable from the interview until the learner comes back, says
/// it didn't help, or dismisses it.
final pendingHandOffProvider = FutureProvider<PendingHandOff?>((ref) async {
  ref.watch(pendingHandOffRevisionProvider);
  if (!ref.watch(goalFinderEnabledProvider)) return null;
  final store = ref.watch(pendingHandOffStoreProvider);
  final pending = await store.read();
  if (pending != null && !pending.asked) {
    await store.write(pending.copyWith(asked: true));
  }
  return pending;
});
