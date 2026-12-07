import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/people/people_group_models.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/models/people/people_reply_models.dart';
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

/// `people.note_replies`: replies, report and block in People. Needs Manager
/// mode as well. Default OFF; the server refuses every call while it is off.
final peopleRepliesEnabledProvider = Provider<bool>((ref) {
  return ref.watch(peopleFeatureEnabledProvider) &&
      isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.peopleNoteReplies,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      );
});

bool _repliesReady(Ref ref) =>
    ref.watch(peopleRepliesEnabledProvider) &&
    ref.watch(peopleAccountReadyProvider);

/// The learner's replies and options per note. Empty while replies are off;
/// a failure leaves the Phase 2 notes as they were.
final myNoteThreadsProvider =
    FutureProvider.autoDispose<Map<String, MyNoteThread>>((ref) async {
  if (!_repliesReady(ref)) return const {};
  try {
    return await ref.read(peopleServiceProvider).loadMyNoteThreads();
  } catch (_) {
    return const {};
  }
});

/// Replies to me not yet opened, per group and person ("New reply").
final unseenRepliesProvider =
    FutureProvider.autoDispose<List<UnseenReplies>>((ref) async {
  if (!_repliesReady(ref)) return const [];
  try {
    return await ref.read(peopleServiceProvider).loadUnseenReplyCounts();
  } catch (_) {
    return const [];
  }
});

final myBlocksProvider =
    FutureProvider.autoDispose<List<BlockedPerson>>((ref) async {
  if (!_repliesReady(ref)) return const [];
  return ref.read(peopleServiceProvider).loadMyBlocks();
});

/// On a person's screen: their replies to my notes (and, for a parent, all of
/// their teenager's replies in that group). Key: (group id, learner id).
final repliesForPersonProvider = FutureProvider.autoDispose
    .family<List<NoteReply>, (String, String)>((ref, key) async {
  if (!_repliesReady(ref)) return const [];
  return ref.read(peopleServiceProvider).loadRepliesFor(key.$1, key.$2);
});

/// `people.group_tools`: suggest to everyone, the group view, co-owners and
/// helpers, a parent's one-step approval, deleting a group. Needs Manager
/// mode. Default OFF; the server refuses every call while it is off.
final peopleGroupToolsEnabledProvider = Provider<bool>((ref) {
  return ref.watch(peopleFeatureEnabledProvider) &&
      isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.peopleGroupTools,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      );
});

/// `people.organisations`: organisations, their staff and teams. Needs
/// Manager mode. Default OFF. Workplace limits hold on the server whatever
/// this says.
final peopleOrganisationsEnabledProvider = Provider<bool>((ref) {
  return ref.watch(peopleFeatureEnabledProvider) &&
      isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.peopleOrganisations,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      );
});

/// Per group id: its organisation, course list and what I may do there.
/// Empty while both Phase 3 switches are off; a failure leaves People as
/// Phase 2 showed it.
final groupDetailsProvider =
    FutureProvider<Map<String, GroupDetails>>((ref) async {
  if (!(ref.watch(peopleGroupToolsEnabledProvider) ||
          ref.watch(peopleOrganisationsEnabledProvider)) ||
      !ref.watch(peopleAccountReadyProvider)) {
    return const {};
  }
  try {
    return await ref.read(peopleServiceProvider).loadGroupDetails();
  } catch (_) {
    return const {};
  }
});

/// The group view of suggestions made to everyone, for one group.
final groupSuggestionsProvider = FutureProvider.autoDispose
    .family<List<GroupSuggestion>, String>((ref, groupId) async {
  if (!ref.watch(peopleGroupToolsEnabledProvider) ||
      !ref.watch(peopleAccountReadyProvider)) {
    return const [];
  }
  return ref.read(peopleServiceProvider).loadGroupSuggestions(groupId);
});

/// My organisations, as staff. Empty while the switch is off.
final myOrganisationsProvider =
    FutureProvider<List<Organisation>>((ref) async {
  if (!ref.watch(peopleOrganisationsEnabledProvider) ||
      !ref.watch(peopleAccountReadyProvider)) {
    return const [];
  }
  return ref.read(peopleServiceProvider).loadOrganisations();
});

/// After a change in People: reload what Phase 3 shows as well.
void refreshPeopleGroups(WidgetRef ref) {
  ref.invalidate(peopleOverviewProvider);
  ref.invalidate(groupDetailsProvider);
  ref.invalidate(myOrganisationsProvider);
}
