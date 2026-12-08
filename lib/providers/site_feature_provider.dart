import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/governance/site_feature_service.dart';

final siteFeatureServiceProvider = Provider<SiteFeatureService>(
  (ref) => SiteFeatureService(),
);

/// How long to wait before each new try after a snapshot read fails. A cold
/// start with an expired sign-in can fail the first read while the token is
/// refreshed; without a retry every switch read as off until the app was
/// next brought back to the front.
const siteFeatureSnapshotRetryDelays = <Duration>[
  Duration(seconds: 1),
  Duration(seconds: 3),
  Duration(seconds: 8),
  Duration(seconds: 20),
];

/// Retries made since the last read that reached the server.
class SiteFeatureSnapshotRetries {
  int made = 0;

  /// A failed read with a retry still to come: the switches are not known yet.
  bool pending = false;
}

final siteFeatureSnapshotRetriesProvider = Provider<SiteFeatureSnapshotRetries>(
  (ref) => SiteFeatureSnapshotRetries(),
);

/// A single low-cost snapshot read when the owner enables the runtime source.
/// A read that cannot reach the server answers "all off" at once and is tried
/// again a few times ([siteFeatureSnapshotRetryDelays]); a reload keeps the
/// last answer on screen until the new one arrives.
final siteFeatureSnapshotProvider =
    FutureProvider<Map<String, SiteFeatureSetting>>((ref) async {
      final service = ref.watch(siteFeatureServiceProvider);
      final retries = ref.read(siteFeatureSnapshotRetriesProvider);
      final snapshot = await service.loadPublicSnapshot();
      if (!service.lastPublicSnapshotFailed) {
        retries
          ..made = 0
          ..pending = false;
        return snapshot;
      }
      if (retries.made >= siteFeatureSnapshotRetryDelays.length) {
        retries.pending = false;
        return snapshot;
      }
      final delay = siteFeatureSnapshotRetryDelays[retries.made];
      retries
        ..made += 1
        ..pending = true;
      final timer = Timer(delay, ref.invalidateSelf);
      ref.onDispose(timer.cancel);
      return snapshot;
    });

/// True while the switches are not known yet: the first read has not answered,
/// or it failed and a retry is still due. Screens show a spinner rather than
/// "isn't available" until it is false.
final siteFeatureSnapshotPendingProvider = Provider<bool>((ref) {
  final snapshot = ref.watch(siteFeatureSnapshotProvider);
  if (!snapshot.hasValue) return !snapshot.hasError;
  return ref.read(siteFeatureSnapshotRetriesProvider).pending;
});

bool isSiteFeatureExperimental(
  Map<String, SiteFeatureSetting>? snapshot,
  String key,
) => snapshot?[key]?.maturity != 'verified';

/// Before the one-time migration/runtime bootstrap, preserve an explicitly
/// reviewed legacy default. AFTER activation, an unreachable or absent flag
/// must be treated as OFF. Never re-enable a killed feature on RPC failure.
bool isSiteFeatureEnabled(
  Map<String, SiteFeatureSetting>? snapshot,
  String key, {
  required bool runtimeReady,
  bool preBootstrapDefault = false,
}) {
  if (!runtimeReady) return preBootstrapDefault;
  return snapshot?[key]?.enabled ?? false;
}
