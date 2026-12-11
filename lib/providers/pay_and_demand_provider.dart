import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/governance/site_feature_keys.dart';
import '../models/pathways/pay_and_demand.dart';
import '../services/governance/site_feature_service.dart';
import '../services/pathways/pay_and_demand_service.dart';
import 'auth_provider.dart';
import 'child_profile_provider.dart';
import 'site_feature_provider.dart';

/// The switch `content.pay_and_demand` (GJ-4). Default OFF and fails closed.
final payAndDemandSwitchProvider = Provider<bool>(
  (ref) => isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.contentPayAndDemand,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  ),
);

/// Pay and openings show: the switch is on and this is not a child's
/// profile. For a stated age under 18 the server leaves pay out.
final payAndDemandEnabledProvider = Provider<bool>(
  (ref) =>
      ref.watch(payAndDemandSwitchProvider) &&
      !ref.watch(isChildProfileProvider),
);

/// One service (and its cache) per signed-in person: a teen who signs in
/// after an adult on the same device never sees the adult's answers.
final payAndDemandServiceProvider = Provider<PayAndDemandService>((ref) {
  ref.watch(
    authProvider.select((auth) => auth is AuthSuccess ? auth.user.id : null),
  );
  return PayAndDemandService();
});

/// The facts for one job, or null while the switch is off.
final payFactsProvider = FutureProvider.autoDispose.family<PayFacts?, String>((
  ref,
  code,
) async {
  if (!ref.watch(payAndDemandEnabledProvider)) return null;
  return ref.watch(payAndDemandServiceProvider).lookup(code);
});
