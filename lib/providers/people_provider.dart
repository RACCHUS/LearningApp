import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/next_action_engine.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `people.manager_mode`: the People section in Progress. Default OFF and
/// fails closed. The server refuses every call while it is off, so this only
/// hides the screens.
final peopleFeatureEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.peopleManagerMode,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// `people.assignments_in_learn`: suggestions in Learn's next action. Needs
/// Manager mode as well, since the suggestions are read through it.
final peopleSuggestionsInLearnEnabledProvider = Provider<bool>((ref) {
  return ref.watch(peopleFeatureEnabledProvider) &&
      isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.peopleAssignmentsInLearn,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      );
});

/// Signed in with an account the person can come back to. Guests cannot
/// share: sharing needs an account (doc §2.2).
final peopleAccountReadyProvider = Provider<bool>((ref) {
  final auth = ref.watch(authProvider);
  return auth is AuthSuccess && !auth.user.isAnonymous;
});

final peopleServiceProvider = Provider<PeopleService>(
  (ref) => PeopleService(Supabase.instance.client),
);

/// Null while the switch is off or nobody with an account is signed in;
/// nothing is asked of the server then.
final peopleOverviewProvider = FutureProvider<PeopleOverview?>((ref) async {
  if (!ref.watch(peopleFeatureEnabledProvider) ||
      !ref.watch(peopleAccountReadyProvider)) {
    return null;
  }
  return ref.read(peopleServiceProvider).loadOverview();
});

/// Open suggestions for Learn's next action. Empty unless both switches are
/// on and someone with an account is signed in; a failure leaves Learn as it
/// was, so suggestions can never stop someone studying.
final learnSuggestionsProvider = FutureProvider<List<AssignedItem>>((ref) async {
  if (!ref.watch(peopleSuggestionsInLearnEnabledProvider) ||
      !ref.watch(peopleAccountReadyProvider)) {
    return const [];
  }
  try {
    final mine = await ref.read(peopleServiceProvider).loadMyAssignments();
    return [
      for (final a in mine)
        if (!a.isDone)
          AssignedItem(
            id: a.id,
            kind: a.item.kind,
            itemId: a.item.id,
            title: a.item.title,
            fromName: a.fromName,
            note: a.note,
            dueOn: a.dueOn,
            createdAt: a.createdAt,
            leads: a.leads,
          ),
    ];
  } catch (_) {
    return const [];
  }
});
