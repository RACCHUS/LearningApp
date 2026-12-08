import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/models/people/people_reply_models.dart';
import 'package:learning_pwa/providers/display_name_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/school_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/providers/study_partners_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/people/child_profiles_card.dart';
import 'package:learning_pwa/widgets/people/for_me_section.dart';
import 'package:learning_pwa/widgets/people/group_tools.dart';
import 'package:learning_pwa/widgets/people/organisations_card.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';
import 'package:learning_pwa/widgets/people/reply_widgets.dart';
import 'package:learning_pwa/widgets/people/schools_card.dart';
import 'package:learning_pwa/widgets/people/study_partners_section.dart';

/// Progress › People (owner decision 11). The manager's side is called
/// Manager mode; the learner's side names the person ("Shared with Mum").
/// Every action is checked again on the server.
class PeopleScreen extends ConsumerStatefulWidget {
  const PeopleScreen({super.key});

  @override
  ConsumerState<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends ConsumerState<PeopleScreen> {
  @override
  void initState() {
    super.initState();
    // The Progress card keeps the overview alive underneath this screen, so
    // reload it on every visit: someone may have joined, shared or written.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      refreshPeopleMessages(ref);
      ref.invalidate(learnSuggestionsProvider);
      ref.invalidate(groupDetailsProvider);
      ref.invalidate(myOrganisationsProvider);
      ref.invalidate(studyPartnersProvider);
      ref.invalidate(mySchoolsProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(peopleFeatureEnabledProvider);
    final switchesPending = ref.watch(siteFeatureSnapshotPendingProvider);
    final isChild = ref.watch(isChildProfileProvider);
    final hasAccount = ref.watch(peopleAccountReadyProvider);
    final overview = ref.watch(peopleOverviewProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('People'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () {
              refreshPeopleMessages(ref);
              ref.invalidate(myAssignmentsProvider);
              ref.invalidate(groupDetailsProvider);
              ref.invalidate(myOrganisationsProvider);
              ref.invalidate(studyPartnersProvider);
              ref.invalidate(mySchoolsProvider);
            },
          ),
          const HelpAction(),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space4),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: DesignTokens.maxCardWidth),
              child: !enabled
                  ? (switchesPending
                      ? const Center(
                          key: ValueKey('people-switches-loading'),
                          child: CircularProgressIndicator())
                      : const Text("People isn't available right now.",
                          key: ValueKey('people-off')))
                  : isChild
                      ? const Text(
                          "People isn't available on a child's profile.",
                          key: ValueKey('people-child'))
                  : !hasAccount
                      ? const PeopleSignInNote()
                      : overview.when(
                          loading: () => const Center(
                              child: CircularProgressIndicator()),
                          error: (e, _) => _Retry(
                            text: peopleProblemText(e),
                            onRetry: () =>
                                ref.invalidate(peopleOverviewProvider),
                          ),
                          data: (o) => o == null
                              ? const SizedBox.shrink()
                              : _PeopleBody(overview: o),
                        ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Guests and signed-out visitors: sharing needs an account.
class PeopleSignInNote extends StatelessWidget {
  const PeopleSignInNote({super.key});

  @override
  Widget build(BuildContext context) => Column(
        key: const ValueKey('people-sign-in'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
              'Sign in to share your learning with people you know. A guest '
              "account can't share."),
          const SizedBox(height: DesignTokens.space3),
          FilledButton(
            onPressed: () => context.push('/login'),
            child: const Text('Sign in'),
          ),
        ],
      );
}

class _Retry extends StatelessWidget {
  const _Retry({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(text)),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      );
}

class _PeopleBody extends ConsumerWidget {
  const _PeopleBody({required this.overview});

  final PeopleOverview overview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    if (overview.age == AgeBand.unknown) return const AgeQuestionCard();
    // A school class shows only through the school cards and screens.
    final classIds = ref.watch(schoolClassIdsProvider);
    final groups =
        overview.groups.where((g) => !classIds.contains(g.id)).toList();
    final helping = overview.peopleIHelp
        .where((p) => !classIds.contains(p.group.id))
        .toList();
    final sharingGroups = groups.where((g) => g.iLearn).toList();
    final replies = ref.watch(peopleRepliesEnabledProvider);
    final unseen = replies
        ? (ref.watch(unseenRepliesProvider).valueOrNull ?? const <UnseenReplies>[])
        : const <UnseenReplies>[];
    bool hasNewReply(String groupId, String userId) => unseen.any(
        (u) => u.groupId == groupId && u.learnerId == userId && u.count > 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Learn with people you know. You choose what they see, and you can '
          'change it at any time.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: DesignTokens.space4),
        ForMeSection(
          notes: overview.notes,
          isTeen: overview.age == AgeBand.teen,
        ),
        const YourClassesCard(),
        if (overview.age == AgeBand.adult) ...[
          const ChildProfilesCard(),
          const SizedBox(height: DesignTokens.space4),
        ],
        if (helping.isNotEmpty) ...[
          Text('Manager mode: people you help', style: theme.textTheme.titleMedium),
          const SizedBox(height: DesignTokens.space1),
          Text(
            "Notice effort and help with what's hard. Checking every answer "
            'tends to backfire.',
            style: theme.textTheme.bodySmall,
          ),
          Card(
            child: Column(
              children: [
                for (final p in helping)
                  ListTile(
                    key: ValueKey('people-helping-${p.group.id}-${p.member.userId}'),
                    leading: const Icon(Icons.person_outline),
                    title: Text(p.member.displayName),
                    subtitle: Text(hasNewReply(p.group.id, p.member.userId)
                        ? '${p.group.name} · New reply'
                        : p.group.name),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(
                        '/progress/people/${p.group.id}/${p.member.userId}'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: DesignTokens.space4),
        ],
        if (sharingGroups.isNotEmpty) ...[
          Text('Who sees your progress', style: theme.textTheme.titleMedium),
          const SizedBox(height: DesignTokens.space2),
          for (final g in sharingGroups) _MySharingCard(group: g),
          const SizedBox(height: DesignTokens.space4),
        ],
        Row(
          children: [
            Expanded(
                child: Text('Your groups', style: theme.textTheme.titleMedium)),
            if (overview.age == AgeBand.adult)
              FilledButton.icon(
                key: const ValueKey('people-start-group'),
                onPressed: () => _startGroup(context, ref),
                icon: const Icon(Icons.group_add_outlined),
                label: const Text('Start a group'),
              ),
          ],
        ),
        const SizedBox(height: DesignTokens.space2),
        if (groups.isEmpty)
          Text(
            overview.age == AgeBand.adult
                ? "You're not in a group yet. Start one, or open an invitation link someone sent you."
                : 'Open the invitation link your parent or guardian sent you.',
          ),
        for (final g in groups)
          _GroupCard(group: g, isAdult: overview.age == AgeBand.adult),
        if (overview.age == AgeBand.adult) const OrganisationsCard(),
        SchoolsCard(isAdult: overview.age == AgeBand.adult),
        if (overview.age == AgeBand.adult) const StudyPartnersSection(),
        if (replies) ...[
          const SizedBox(height: DesignTokens.space4),
          const BlockedPeopleCard(),
        ],
      ],
    );
  }

  Future<void> _startGroup(BuildContext context, WidgetRef ref) async {
    final name = ref.read(displayNameProvider).valueOrNull ?? '';
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => StartGroupDialog(suggestedName: name),
    );
    if (created == true) ref.invalidate(peopleOverviewProvider);
  }
}

String _names(List<PeopleMember> people) {
  final names = people.map((m) => m.displayName).toList();
  if (names.length <= 1) return names.join();
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}

/// "Shared with Mum and Ben", what they see, and the learner's controls.
class _MySharingCard extends ConsumerWidget {
  const _MySharingCard({required this.group});

  final PeopleGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final share = group.myShare;
    final seeing = group.seeingMe;
    final what = share == null
        ? 'Not shared'
        : share.everything
            ? 'Everything'
            : share.courses.map((c) => c.title).join(', ');
    return Card(
      key: ValueKey('people-my-share-${group.id}'),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(group.name, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: DesignTokens.space1),
            Text(share == null || seeing.isEmpty
                ? (share == null ? 'Not shared' : 'Shared, but nobody here can see it yet')
                : 'Shared with ${_names(seeing)}'),
            if (share != null) Text('What they see: $what'),
            const SizedBox(height: DesignTokens.space2),
            if (group.guardianHere)
              const Text('Ask your parent or guardian if you want to change this.')
            else
              Wrap(
                spacing: DesignTokens.space2,
                children: [
                  OutlinedButton(
                    onPressed: () => _change(context, ref),
                    child: Text(share == null ? 'Share' : 'Change'),
                  ),
                  if (share != null)
                    TextButton(
                      key: ValueKey('people-stop-sharing-${group.id}'),
                      onPressed: () => _stop(context, ref),
                      child: const Text('Stop sharing'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _stop(BuildContext context, WidgetRef ref) async {
    try {
      await ref
          .read(peopleServiceProvider)
          .setShare(groupId: group.id, share: false);
      ref.invalidate(peopleOverviewProvider);
    } catch (e) {
      if (context.mounted) _snack(context, peopleProblemText(e));
    }
  }

  Future<void> _change(BuildContext context, WidgetRef ref) async {
    final share = group.myShare;
    var value = ShareChoiceValue(
      share: true,
      everything: share?.everything ?? true,
      courses: {...?share?.courses},
    );
    final team = ref.read(groupDetailsProvider).valueOrNull?[group.id];
    if (team != null && team.isTeam) {
      value = ShareChoiceValue(
        share: true,
        everything: false,
        courses: share == null ? {...team.courses} : {...share.courses},
      );
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('Share with ${group.name}'),
          content: SingleChildScrollView(
            child: team != null && team.isTeam
                ? TeamShareChoice(
                    courses: team.courses,
                    value: value,
                    onChanged: (v) => setState(() => value = v),
                  )
                : ShareChoice(
                    value: value,
                    allowNotYet: false,
                    onChanged: (v) => setState(() => value = v),
                  ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: value.isComplete ? () => Navigator.pop(ctx, true) : null,
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(peopleServiceProvider).setShare(
            groupId: group.id,
            share: true,
            everything: value.everything,
            courses: value.courses.toList(),
          );
      ref.invalidate(peopleOverviewProvider);
    } catch (e) {
      if (context.mounted) _snack(context, peopleProblemText(e));
    }
  }
}

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));

String _role(PeopleMember m) {
  final parts = <String>[
    if (m.isMe) 'you',
    if (m.isOwner) 'started the group',
    if (m.isMyGuardian) 'your parent or guardian',
    if (m.isMyTeen) 'your teenager',
    if (m.manages && m.learns)
      'learns and helps'
    else if (m.manages)
      'helps'
    else if (m.learns)
      'learns',
  ];
  return parts.join(' · ');
}

class _GroupCard extends ConsumerWidget {
  const _GroupCard({required this.group, required this.isAdult});

  final PeopleGroup group;
  final bool isAdult;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final canInvite = isAdult && (group.iOwn || group.iManage);
    final tools = ref.watch(peopleGroupToolsEnabledProvider);
    final details = ref.watch(groupDetailsProvider).valueOrNull?[group.id];
    final isTeam = details?.isTeam ?? false;
    return Card(
      key: ValueKey('people-group-${group.id}'),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(group.name, style: theme.textTheme.titleMedium),
            const SizedBox(height: DesignTokens.space2),
            if (details != null) TeamLimitsLine(details: details),
            if (tools && details != null && details.studyGroup)
              Padding(
                padding: const EdgeInsets.only(bottom: DesignTokens.space2),
                child: Text(
                  'A study group: everyone here can share their progress and help each other.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            for (final m in group.members)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(m.displayName),
                subtitle: Text(_role(m)),
                trailing: group.iOwn && !m.isMe
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (tools)
                            MemberRolesMenu(group: group, member: m, isTeam: isTeam),
                          IconButton(
                            tooltip: 'Remove ${m.displayName} from the group',
                            icon: const Icon(Icons.person_remove_outlined),
                            onPressed: () => _remove(context, ref, m),
                          ),
                        ],
                      )
                    : null,
              ),
            for (final a in group.teenApprovals)
              SwitchListTile(
                key: ValueKey('people-approve-${a.minorId}-${a.memberId}'),
                contentPadding: EdgeInsets.zero,
                value: a.approved,
                title: Text("Let ${a.memberName} see ${a.minorName}'s progress here"),
                subtitle: const Text('Only a parent or guardian can allow this.'),
                onChanged: (v) => _approve(context, ref, a, v),
              ),
            for (final i in group.openInvites)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.link),
                title: const Text('Invitation link not used yet'),
                subtitle: i.expiresAt == null
                    ? null
                    : Text('Ends ${MaterialLocalizations.of(context).formatMediumDate(i.expiresAt!.toLocal())}'),
                trailing: TextButton(
                  onPressed: () => _revoke(context, ref, i),
                  child: const Text('Withdraw'),
                ),
              ),
            const SizedBox(height: DesignTokens.space2),
            Wrap(
              spacing: DesignTokens.space2,
              runSpacing: DesignTokens.space2,
              children: [
                if (canInvite)
                  OutlinedButton.icon(
                    key: ValueKey('people-invite-${group.id}'),
                    onPressed: () => _invite(context, ref),
                    icon: const Icon(Icons.person_add_alt),
                    label: const Text('Invite someone'),
                  ),
                if (!group.guardianHere)
                  TextButton(
                    key: ValueKey('people-leave-${group.id}'),
                    onPressed: () => _leave(context, ref),
                    child: const Text('Leave group'),
                  ),
              ],
            ),
            GroupToolsRow(group: group, details: details),
          ],
        ),
      ),
    );
  }

  Future<void> _invite(BuildContext context, WidgetRef ref) async {
    await showDialog<bool>(
      context: context,
      builder: (_) => InviteDialog(
        group: group,
        forTeam: ref.read(groupDetailsProvider).valueOrNull?[group.id]?.isTeam ?? false,
      ),
    );
    ref.invalidate(peopleOverviewProvider);
  }

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() f) async {
    try {
      await f();
      refreshPeopleGroups(ref);
    } catch (e) {
      if (context.mounted) _snack(context, peopleProblemText(e));
    }
  }

  Future<void> _approve(BuildContext context, WidgetRef ref, TeenApproval a, bool v) =>
      _run(context, ref, () => ref.read(peopleServiceProvider).approveForTeen(
            groupId: group.id,
            minorId: a.minorId,
            memberId: a.memberId,
            approve: v,
          ));

  Future<void> _revoke(BuildContext context, WidgetRef ref, PeopleInvite i) =>
      _run(context, ref, () => ref.read(peopleServiceProvider).revokeInvite(i.id));

  Future<void> _remove(BuildContext context, WidgetRef ref, PeopleMember m) async {
    final ok = await _confirm(
      context,
      'Remove ${m.displayName}?',
      'They leave ${group.name}. What they shared here, and suggestions and '
          'notes between them and the group, are deleted.',
      'Remove',
    );
    if (ok && context.mounted) {
      await _run(context, ref,
          () => ref.read(peopleServiceProvider).removeMember(group.id, m.userId));
    }
  }

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final ok = await _confirm(
      context,
      'Leave ${group.name}?',
      'Nobody in this group will see your progress any more. Suggestions and '
          'notes between you and the group are deleted.',
      'Leave',
    );
    if (ok && context.mounted) {
      await _run(context, ref, () => ref.read(peopleServiceProvider).leaveGroup(group.id));
    }
  }
}

Future<bool> _confirm(BuildContext context, String title, String body, String action) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
      ],
    ),
  );
  return ok == true;
}
