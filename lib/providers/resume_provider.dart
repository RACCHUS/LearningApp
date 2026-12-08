import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/resume/resume_store.dart';

/// `learning.resume_builder` (NS-3). Default OFF and fails closed.
///
/// There is no server gate because nothing reaches the server: the résumé
/// stays in this browser (pgTAP `resume_builder_device_only_test`). Guests
/// and teens may use it. Children's profiles never see it, whether or not
/// `people.child_profiles` is on; while that is not yet known (a guest
/// sign-in whose status is still loading), it stays hidden.
final resumeBuilderEnabledProvider = Provider<bool>((ref) {
  if (!ref.watch(resumeBuilderSwitchProvider)) return false;
  return ref.watch(resumeIsChildProvider) == false;
});

/// The switch alone.
final resumeBuilderSwitchProvider = Provider<bool>(
  (ref) => isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningResumeBuilder,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  ),
);

/// Whether this session is a child's profile: true, false, or null while
/// unknown. Registered accounts and signed-out visitors are never children.
final resumeIsChildProvider = Provider<bool?>((ref) {
  final auth = ref.watch(authProvider);
  if (auth is! AuthSuccess || !auth.user.isAnonymous) return false;
  return ref
      .watch(myChildStatusProvider)
      .whenOrNull(
        data: (status) => status.isChild,
        // Unreachable server and no stored child sign-in: treat as unknown.
        error: (_, __) => null,
      );
});

/// Whose résumé this browser shows: the signed-in account (guest sign-ins
/// included), or one shared "no account" entry.
final resumeOwnerProvider = Provider<String>((ref) {
  final auth = ref.watch(authProvider);
  return auth is AuthSuccess ? auth.user.id : ResumeStore.guestOwner;
});

final resumeStoreProvider = Provider<ResumeStore>((ref) => const ResumeStore());

/// Bumped whenever a résumé is saved or deleted, so [savedResumeProvider]
/// is read again.
final resumeRevisionProvider = StateProvider<int>((ref) => 0);

/// Whether this browser keeps a résumé for the current owner. Read by
/// Settings (delete, switch on or off) and at sign-out (the reminder).
/// Never true on a child's profile.
final savedResumeProvider = FutureProvider<bool>((ref) async {
  ref.watch(resumeRevisionProvider);
  if (ref.watch(resumeIsChildProvider) == true) return false;
  final owner = ref.watch(resumeOwnerProvider);
  final store = ref.read(resumeStoreProvider);
  if (!store.ready) return false;
  try {
    return await store.has(owner);
  } catch (_) {
    return false;
  }
});

/// A teenager by stated age (Manager mode). Unknown for guests and while
/// Manager mode is off; the tips are still offered, folded.
final resumeTeenProvider = Provider<bool>(
  (ref) => ref.watch(peopleOverviewProvider).valueOrNull?.age == AgeBand.teen,
);
