import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/people/child_profile_models.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/people/child_profile_service.dart';
import 'package:learning_pwa/services/people/family_device.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `people.child_profiles`: new children's profiles. Default OFF, and the
/// server refuses to turn it on until a legal review is recorded. Profiles
/// that already exist stay visible to their parent, and keep every
/// restriction, whether or not it is on.
final childProfilesFeatureEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.peopleChildProfiles,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

final childProfileServiceProvider = Provider<ChildProfileService>(
  (ref) => ChildProfileService(Supabase.instance.client),
);

/// The children's sign-ins kept on this device. Created at start-up so every
/// token refresh of a child's session is saved.
final familyDeviceProvider = Provider<FamilyDevice>((ref) {
  final device = FamilyDevice(
    auth: SupabaseFamilyAuth(Supabase.instance.client.auth),
    service: ref.watch(childProfileServiceProvider),
  );
  final sub = device.keepCurrent();
  ref.onDispose(sub.cancel);
  return device;
});

/// Bumped when this device starts or opens a child's profile. The guest
/// sign-in begins before the profile is claimed, so the status must be asked
/// again once the claim is done.
final childStatusRevisionProvider = StateProvider<int>((ref) => 0);

/// Whether this session is a child's profile. Only guest sign-ins can be;
/// registered accounts are never asked about it.
final myChildStatusProvider = FutureProvider<MyChildStatus>((ref) async {
  ref.watch(childStatusRevisionProvider);
  final auth = ref.watch(authProvider);
  if (auth is! AuthSuccess || !auth.user.isAnonymous) {
    return MyChildStatus.notChild;
  }
  try {
    return await ref.read(childProfileServiceProvider).myStatus();
  } catch (_) {
    // Offline: the device knows which sign-ins are children's.
    try {
      for (final c in await ref.read(familyDeviceProvider).storedChildren()) {
        if (c.childId == auth.user.id) {
          return MyChildStatus(isChild: true, displayName: c.name);
        }
      }
    } catch (_) {}
    return MyChildStatus.notChild;
  }
});

/// True on a child's profile. While unknown, false: the server refuses a
/// child everything this hides.
final isChildProfileProvider = Provider<bool>(
  (ref) => ref.watch(myChildStatusProvider).valueOrNull?.isChild ?? false,
);

/// The parent's children's profiles. Null for guests and signed-out visitors.
final childProfilesOverviewProvider =
    FutureProvider<ChildProfilesOverview?>((ref) async {
  final auth = ref.watch(authProvider);
  if (auth is! AuthSuccess || auth.user.isAnonymous) return null;
  return ref.read(childProfileServiceProvider).loadMine();
});

/// Children whose sign-in this device keeps.
final storedChildrenProvider = FutureProvider<List<StoredChild>>((ref) async {
  ref.watch(authProvider);
  ref.watch(childStatusRevisionProvider);
  return ref.read(familyDeviceProvider).storedChildren();
});
