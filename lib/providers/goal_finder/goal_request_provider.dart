import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/goal_finder/goal_request_service.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';

/// `content.goal_finder_requests` (figure-it-out plan FIO-6). Default OFF
/// and fails closed: the button says "Not available yet" where it is shown
/// at all, and no request, read or made-for lookup reaches the server.
final goalFinderRequestsEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.contentGoalFinderRequests,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// Signed in with an account (not a guest): only they hear back (§5.4).
final goalRequestHearsBackProvider = Provider<bool>((ref) {
  final auth = ref.watch(authProvider);
  return auth is AuthSuccess && !auth.user.isAnonymous;
});

final goalRequestServiceProvider = Provider<GoalRequestService>(
  (ref) => GoalRequestService(),
);

/// Per owner, like Your plans. Replaced in tests.
final goalRequestStoreProvider = Provider<GoalRequestStore>(
  (ref) => GoalRequestStore(ref.watch(savedPlanOwnerProvider)),
);

/// Bumped after a request is sent from this device.
final goalRequestRevisionProvider = StateProvider<int>((ref) => 0);

/// Needs asked from this browser (ids from [GoalNeed.id]).
final goalRequestsAskedHereProvider = FutureProvider<Set<String>>((ref) async {
  ref.watch(goalRequestRevisionProvider);
  if (!ref.watch(goalFinderRequestsEnabledProvider)) return const {};
  return ref.watch(goalRequestStoreProvider).asked();
});

/// Things you asked for: a signed-in learner's own requests, newest first.
/// No call while the switch is off or for visitors and guests.
final myGoalRequestsProvider = FutureProvider.autoDispose<List<MyGoalRequest>>((
  ref,
) async {
  ref.watch(goalRequestRevisionProvider);
  if (!ref.watch(goalFinderRequestsEnabledProvider)) return const [];
  if (!ref.watch(goalRequestHearsBackProvider)) return const [];
  return ref.watch(goalRequestServiceProvider).mine();
});

/// What was made for a need (§5.3), for the page it came from. Empty while
/// the switch is off (no call) or when the read fails.
final goalMadeForProvider = FutureProvider.autoDispose
    .family<List<GoalMadeLink>, GoalNeed>((ref, need) async {
      if (!ref.watch(goalFinderRequestsEnabledProvider)) return const [];
      try {
        return await ref.watch(goalRequestServiceProvider).madeFor(need);
      } catch (_) {
        return const [];
      }
    });
