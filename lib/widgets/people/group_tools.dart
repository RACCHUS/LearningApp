import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/people/people_group_models.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';
import 'package:learning_pwa/widgets/people/suggest_dialogs.dart';

/// Manager mode Phase 3 on a group's card in People: suggest to everyone, the
/// group view, roles, a parent's one-step approval, deleting the group, and a
/// team's limits. Every action is checked again on the server.

void _snack(BuildContext context, String text) => ScaffoldMessenger.maybeOf(
  context,
)?.showSnackBar(SnackBar(content: Text(text)));

String _join(List<String> names) {
  if (names.length <= 1) return names.join();
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
}

/// "Part of Acme (workplace). Shares only: Excel basics."
class TeamLimitsLine extends StatelessWidget {
  const TeamLimitsLine({super.key, required this.details});

  final GroupDetails details;

  @override
  Widget build(BuildContext context) {
    final org = details.organisation;
    if (org == null) return const SizedBox.shrink();
    final courses = details.courses.map((c) => c.title).join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: DesignTokens.space2),
      child: Text(
        'Part of ${org.name} (${organisationKindLabel(org.kind)}). '
        'Shares only: $courses.',
        key: ValueKey('people-team-limits-${details.groupId}'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

/// Buttons under a group card for helpers, owners and parents.
class GroupToolsRow extends ConsumerWidget {
  const GroupToolsRow({super.key, required this.group, this.details});

  final PeopleGroup group;
  final GroupDetails? details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tools = ref.watch(peopleGroupToolsEnabledProvider);
    final myTeens = group.others.where((m) => m.isMyTeen).toList();
    final othersThan = group.others.length;
    return Wrap(
      spacing: DesignTokens.space2,
      runSpacing: DesignTokens.space2,
      children: [
        if (tools && group.iManage) ...[
          OutlinedButton.icon(
            key: ValueKey('people-suggest-everyone-${group.id}'),
            onPressed: () => showDialog<bool>(
              context: context,
              builder: (_) => SuggestDialog.toEveryone(
                groupId: group.id,
                groupName: group.name,
                onlyItems: details?.isTeam == true ? details!.courses : null,
              ),
            ).then((_) => ref.invalidate(groupSuggestionsProvider(group.id))),
            icon: const Icon(Icons.campaign_outlined),
            label: const Text('Suggest to everyone'),
          ),
          TextButton(
            key: ValueKey('people-group-suggestions-${group.id}'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => GroupSuggestionsDialog(group: group),
            ),
            child: const Text('Group suggestions'),
          ),
        ],
        if (tools && othersThan > 1)
          for (final teen in myTeens)
            TextButton(
              key: ValueKey('people-approve-all-${group.id}-${teen.userId}'),
              onPressed: () => _approveAll(context, ref, teen),
              child: Text(
                "Let everyone here see ${teen.displayName}'s progress",
              ),
            ),
        if (details?.canDelete == true)
          TextButton(
            key: ValueKey('people-delete-group-${group.id}'),
            onPressed: () => _delete(context, ref),
            child: const Text('Delete group'),
          ),
      ],
    );
  }

  Future<void> _approveAll(
    BuildContext context,
    WidgetRef ref,
    PeopleMember teen,
  ) async {
    final names = group.others
        .where((m) => m.userId != teen.userId && !m.isMyGuardian)
        .map((m) => m.displayName)
        .toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Let everyone here see ${teen.displayName}'s progress?"),
        content: Text(
          '${_join(names)} will see what ${teen.displayName} shares here and can '
          "suggest what to study. People who join later won't, unless you let "
          'them. You can change this at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Let them'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(peopleServiceProvider)
          .approveGroupForTeen(
            groupId: group.id,
            minorId: teen.userId,
            approve: true,
          );
      refreshPeopleGroups(ref);
    } catch (e) {
      if (context.mounted) _snack(context, peopleProblemText(e));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${group.name}?'),
        content: const Text(
          'Everyone leaves the group. What people shared here, and the '
          "suggestions and notes in it, are deleted. Nobody's own progress "
          'is touched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('people-delete-group-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(peopleServiceProvider).deleteGroup(group.id);
      refreshPeopleGroups(ref);
    } catch (e) {
      if (context.mounted) _snack(context, peopleProblemText(e));
    }
  }
}

String groupSuggestionStatusLabel(String status) => switch (status) {
  'done' => 'Done',
  'started' => 'Started',
  'not_shared' => 'Not shared with you',
  _ => 'Not started',
};

/// The group view: each suggestion made to everyone, and where it stands for
/// each person you can see. Name order; no totals or rankings.
class GroupSuggestionsDialog extends ConsumerWidget {
  const GroupSuggestionsDialog({super.key, required this.group});

  final PeopleGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(groupSuggestionsProvider(group.id));
    final dates = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text('Suggestions to everyone in ${group.name}'),
      content: SizedBox(
        width: DesignTokens.maxCardWidth,
        child: list.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text(peopleProblemText(e)),
          data: (items) => items.isEmpty
              ? const Text(
                  'No suggestions to everyone yet.',
                  key: ValueKey('people-group-suggestions-empty'),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in items)
                      Padding(
                        key: ValueKey('people-group-suggestion-${s.id}'),
                        padding: const EdgeInsets.only(
                          bottom: DesignTokens.space3,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.item.title,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              [
                                'From ${s.mine ? 'you' : s.fromName}',
                                if (s.dueOn != null)
                                  'for ${dates.formatMediumDate(s.dueOn!)}',
                              ].join(' · '),
                            ),
                            if (s.note != null) Text(s.note!),
                            for (final p in s.people)
                              Text(
                                '${p.displayName}: ${groupSuggestionStatusLabel(p.status)}',
                              ),
                            if (s.mine)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: () => _withdraw(context, ref, s),
                                  child: const Text('Withdraw for everyone'),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Future<void> _withdraw(
    BuildContext context,
    WidgetRef ref,
    GroupSuggestion s,
  ) async {
    try {
      await ref.read(peopleServiceProvider).withdrawGroupSuggestion(s.id);
      ref.invalidate(groupSuggestionsProvider(group.id));
    } catch (e) {
      if (context.mounted) _snack(context, peopleProblemText(e));
    }
  }
}

enum _RoleAction { coOwner, notCoOwner, helps, stopsHelping }

/// An owner's menu on a member: co-owner and helper roles.
class MemberRolesMenu extends ConsumerWidget {
  const MemberRolesMenu({
    super.key,
    required this.group,
    required this.member,
    this.isTeam = false,
  });

  final PeopleGroup group;
  final PeopleMember member;
  final bool isTeam;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adult = !member.isTeen;
    return PopupMenuButton<_RoleAction>(
      key: ValueKey('people-roles-${group.id}-${member.userId}'),
      tooltip: 'Roles for ${member.displayName}',
      onSelected: (a) => _apply(context, ref, a),
      itemBuilder: (_) => [
        if (adult && !member.isOwner)
          const PopupMenuItem(
            value: _RoleAction.coOwner,
            child: Text('Make co-owner'),
          ),
        if (member.isOwner)
          const PopupMenuItem(
            value: _RoleAction.notCoOwner,
            child: Text('No longer an owner'),
          ),
        if (adult && !member.manages && !isTeam)
          const PopupMenuItem(
            value: _RoleAction.helps,
            child: Text('Let them help'),
          ),
        if (member.manages && member.learns)
          const PopupMenuItem(
            value: _RoleAction.stopsHelping,
            child: Text('Stop helping'),
          ),
      ],
    );
  }

  Future<void> _apply(
    BuildContext context,
    WidgetRef ref,
    _RoleAction a,
  ) async {
    try {
      await ref
          .read(peopleServiceProvider)
          .setMemberRoles(
            groupId: group.id,
            memberId: member.userId,
            coOwner: switch (a) {
              _RoleAction.coOwner => true,
              _RoleAction.notCoOwner => false,
              _ => null,
            },
            helps: switch (a) {
              _RoleAction.helps => true,
              _RoleAction.stopsHelping => false,
              _ => null,
            },
          );
      refreshPeopleGroups(ref);
    } catch (e) {
      if (!context.mounted) return;
      _snack(
        context,
        e is PeopleProblem && e.code == 'guardian_link'
            ? 'A parent keeps helping while their teenager is in the group.'
            : peopleProblemText(e),
      );
    }
  }
}

/// In a team: one box per course it covers. People share only the ones they
/// tick, never "everything" (workplace limits, enforced on the server).
class TeamShareChoice extends StatelessWidget {
  const TeamShareChoice({
    super.key,
    required this.courses,
    required this.value,
    required this.onChanged,
  });

  final List<PeopleItem> courses;
  final ShareChoiceValue value;
  final ValueChanged<ShareChoiceValue> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final c in courses)
        CheckboxListTile(
          key: ValueKey('people-team-course-${c.id}'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: value.courses.contains(c),
          title: Text(c.title),
          onChanged: (on) {
            final next = {...value.courses};
            on == true ? next.add(c) : next.remove(c);
            onChanged(
              ShareChoiceValue(share: true, everything: false, courses: next),
            );
          },
        ),
    ],
  );
}
