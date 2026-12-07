import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/people/people_group_models.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/display_name_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/people/organisations_card.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';

/// `/progress/people/org/:id` (`people.organisations`): an organisation's
/// staff and teams. Never anyone's progress: helpers see that in People, for
/// the teams they help in. Every action is checked again on the server.
class OrganisationScreen extends ConsumerStatefulWidget {
  const OrganisationScreen({super.key, required this.organisationId});

  final String organisationId;

  @override
  ConsumerState<OrganisationScreen> createState() => _OrganisationScreenState();
}

class _OrganisationScreenState extends ConsumerState<OrganisationScreen> {
  @override
  void initState() {
    super.initState();
    // Staff join and teams change elsewhere: always show the current list.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.invalidate(myOrganisationsProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final organisationId = widget.organisationId;
    final enabled = ref.watch(peopleOrganisationsEnabledProvider);
    final orgs = ref.watch(myOrganisationsProvider);
    Organisation? org;
    for (final o in orgs.valueOrNull ?? const <Organisation>[]) {
      if (o.id == organisationId) org = o;
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(org?.name ?? 'Organisation'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(myOrganisationsProvider),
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
              constraints: const BoxConstraints(
                maxWidth: DesignTokens.maxCardWidth,
              ),
              child: !enabled
                  ? const Text(
                      "Organisations aren't available right now.",
                      key: ValueKey('people-org-off'),
                    )
                  : orgs.isLoading && org == null
                  ? const Center(child: CircularProgressIndicator())
                  : org == null
                  ? const Text(
                      "You're not part of this organisation.",
                      key: ValueKey('people-org-missing'),
                    )
                  : _OrgBody(org: org),
            ),
          ),
        ],
      ),
    );
  }
}

void _snack(BuildContext context, String text) => ScaffoldMessenger.maybeOf(
  context,
)?.showSnackBar(SnackBar(content: Text(text)));

Future<bool> _confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok == true;
}

class _OrgBody extends ConsumerWidget {
  const _OrgBody({required this.org});

  final Organisation org;

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function() f,
  ) async {
    try {
      await f();
      refreshPeopleGroups(ref);
    } catch (e) {
      if (context.mounted) _snack(context, peopleProblemText(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final service = ref.read(peopleServiceProvider);
    final dates = MaterialLocalizations.of(context);
    return Column(
      key: ValueKey('people-org-body-${org.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'A ${organisationKindLabel(org.kind)}. What people share in its teams is '
          "to help them learn. It isn't for grading, hiring or discipline.",
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: DesignTokens.space4),
        Row(
          children: [
            Expanded(child: Text('Teams', style: theme.textTheme.titleMedium)),
            FilledButton.icon(
              key: const ValueKey('people-org-new-team'),
              onPressed: () async {
                final made = await showDialog<bool>(
                  context: context,
                  builder: (_) => TeamDialog.create(organisation: org),
                );
                if (made == true) refreshPeopleGroups(ref);
              },
              icon: const Icon(Icons.group_add_outlined),
              label: const Text('New team'),
            ),
          ],
        ),
        if (org.teams.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: DesignTokens.space2),
            child: Text('No teams yet.'),
          ),
        for (final t in org.teams)
          Card(
            key: ValueKey('people-org-team-${t.id}'),
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.name, style: theme.textTheme.titleSmall),
                  Text('Courses: ${t.courses.map((c) => c.title).join(', ')}'),
                  Text(
                    t.helpers.isEmpty
                        ? 'Helpers: nobody yet'
                        : 'Helpers: ${t.helpers.map((h) => h.displayName).join(', ')}',
                  ),
                  Text(
                    t.learnerCount == 1
                        ? '1 person learning'
                        : '${t.learnerCount} people learning',
                  ),
                  if (t.iAmIn)
                    const Text(
                      'Open People to invite people and see who shares with you.',
                    ),
                  Wrap(
                    spacing: DesignTokens.space2,
                    children: [
                      if (org.iOwn || t.iOwn)
                        TextButton(
                          onPressed: () async {
                            final saved = await showDialog<bool>(
                              context: context,
                              builder: (_) => TeamDialog.courses(
                                organisation: org,
                                team: t,
                              ),
                            );
                            if (saved == true) refreshPeopleGroups(ref);
                          },
                          child: const Text('Courses'),
                        ),
                      if (org.iOwn &&
                          org.staff.any(
                            (s) => !t.helpers.any((h) => h.userId == s.userId),
                          ))
                        MenuAnchor(
                          menuChildren: [
                            for (final s in org.staff)
                              if (!t.helpers.any((h) => h.userId == s.userId))
                                MenuItemButton(
                                  onPressed: () => _run(
                                    context,
                                    ref,
                                    () =>
                                        service.addStaffToTeam(t.id, s.userId),
                                  ),
                                  child: Text(s.displayName),
                                ),
                          ],
                          builder: (context, menu, _) => TextButton(
                            key: ValueKey('people-org-add-helper-${t.id}'),
                            onPressed: () =>
                                menu.isOpen ? menu.close() : menu.open(),
                            child: const Text('Add a helper'),
                          ),
                        ),
                      if (org.iOwn)
                        TextButton(
                          onPressed: () async {
                            if (await _confirm(
                                  context,
                                  'Delete ${t.name}?',
                                  'Everyone leaves the team. What they shared there, and the '
                                      "suggestions and notes in it, are deleted. Nobody's own "
                                      'progress is touched.',
                                  'Delete',
                                ) &&
                                context.mounted) {
                              await _run(
                                context,
                                ref,
                                () => service.deleteGroup(t.id),
                              );
                            }
                          },
                          child: const Text('Delete team'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: DesignTokens.space4),
        Row(
          children: [
            Expanded(child: Text('Staff', style: theme.textTheme.titleMedium)),
            if (org.iOwn)
              OutlinedButton.icon(
                key: const ValueKey('people-org-invite'),
                onPressed: () async {
                  await showDialog<bool>(
                    context: context,
                    builder: (_) => OrganisationInviteDialog(organisation: org),
                  );
                  refreshPeopleGroups(ref);
                },
                icon: const Icon(Icons.person_add_alt),
                label: const Text('Invite staff'),
              ),
          ],
        ),
        Card(
          child: Column(
            children: [
              for (final s in org.staff)
                ListTile(
                  key: ValueKey('people-org-staff-${s.userId}'),
                  dense: true,
                  title: Text(
                    s.isMe ? '${s.displayName} (you)' : s.displayName,
                  ),
                  subtitle: Text(s.isOwner ? 'Owner' : 'Manager'),
                  trailing: org.iOwn && !s.isMe
                      ? PopupMenuButton<String>(
                          tooltip: 'Change ${s.displayName}',
                          onSelected: (a) async {
                            switch (a) {
                              case 'owner':
                                await _run(
                                  context,
                                  ref,
                                  () => service.setOrganisationRole(
                                    organisationId: org.id,
                                    memberId: s.userId,
                                    owner: true,
                                  ),
                                );
                              case 'manager':
                                await _run(
                                  context,
                                  ref,
                                  () => service.setOrganisationRole(
                                    organisationId: org.id,
                                    memberId: s.userId,
                                    owner: false,
                                  ),
                                );
                              case 'hand_over':
                                if (await _confirm(
                                      context,
                                      'Hand ${org.name} to ${s.displayName}?',
                                      "${s.displayName} becomes its owner and you become a manager.",
                                      'Hand over',
                                    ) &&
                                    context.mounted) {
                                  await _run(
                                    context,
                                    ref,
                                    () => service.handOverOrganisation(
                                      org.id,
                                      s.userId,
                                    ),
                                  );
                                }
                              case 'remove':
                                if (await _confirm(
                                      context,
                                      'Remove ${s.displayName}?',
                                      'They leave the staff and every team of ${org.name}.',
                                      'Remove',
                                    ) &&
                                    context.mounted) {
                                  await _run(
                                    context,
                                    ref,
                                    () => service.removeOrganisationMember(
                                      org.id,
                                      s.userId,
                                    ),
                                  );
                                }
                            }
                          },
                          itemBuilder: (_) => [
                            if (!s.isOwner)
                              const PopupMenuItem(
                                value: 'owner',
                                child: Text('Make an owner'),
                              ),
                            if (s.isOwner)
                              const PopupMenuItem(
                                value: 'manager',
                                child: Text('Make a manager'),
                              ),
                            const PopupMenuItem(
                              value: 'hand_over',
                              child: Text('Hand over to them'),
                            ),
                            const PopupMenuItem(
                              value: 'remove',
                              child: Text('Remove'),
                            ),
                          ],
                        )
                      : null,
                ),
              for (final i in org.openInvites)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.link),
                  title: const Text('Invitation link not used yet'),
                  subtitle: i.expiresAt == null
                      ? null
                      : Text(
                          'Ends ${dates.formatMediumDate(i.expiresAt!.toLocal())}',
                        ),
                  trailing: TextButton(
                    onPressed: () => _run(
                      context,
                      ref,
                      () => service.revokeOrganisationInvite(i.id),
                    ),
                    child: const Text('Withdraw'),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: DesignTokens.space4),
        Wrap(
          spacing: DesignTokens.space2,
          children: [
            TextButton(
              key: const ValueKey('people-org-leave'),
              onPressed: () async {
                if (await _confirm(
                      context,
                      'Leave ${org.name}?',
                      'You leave its staff and every one of its teams.',
                      'Leave',
                    ) &&
                    context.mounted) {
                  try {
                    await service.leaveOrganisation(org.id);
                    refreshPeopleGroups(ref);
                    if (context.mounted) context.go('/progress/people');
                  } catch (e) {
                    if (context.mounted) _snack(context, peopleProblemText(e));
                  }
                }
              },
              child: const Text('Leave'),
            ),
            if (org.iOwn)
              TextButton(
                key: const ValueKey('people-org-delete'),
                onPressed: () => _delete(context, ref),
                child: const Text('Delete organisation'),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _DeleteOrganisationDialog(name: org.name),
    );
    if (name == null || !context.mounted) return;
    try {
      await ref.read(peopleServiceProvider).deleteOrganisation(org.id, name);
      refreshPeopleGroups(ref);
      if (context.mounted) context.go('/progress/people');
    } catch (e) {
      if (context.mounted) _snack(context, peopleProblemText(e));
    }
  }
}

/// Asks for the organisation's name to be typed; pops with what was typed.
/// The server checks it (case and spaces at the ends aside).
class _DeleteOrganisationDialog extends StatefulWidget {
  const _DeleteOrganisationDialog({required this.name});

  final String name;

  @override
  State<_DeleteOrganisationDialog> createState() =>
      _DeleteOrganisationDialogState();
}

class _DeleteOrganisationDialogState extends State<_DeleteOrganisationDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Delete ${widget.name}?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Every team in it is deleted and their sharing ends. Nobody's own "
          'progress is touched. Type its name to confirm.',
        ),
        TextField(
          key: const ValueKey('people-org-delete-name'),
          controller: _typed,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('people-org-delete-confirm'),
        onPressed: () => Navigator.pop(context, _typed.text),
        child: const Text('Delete'),
      ),
    ],
  );
}

final _orgInvitePreviewProvider = FutureProvider.autoDispose
    .family<OrgInvitePreview?, String>((ref, code) async {
      if (!ref.watch(peopleOrganisationsEnabledProvider) ||
          !ref.watch(peopleAccountReadyProvider)) {
        return null;
      }
      return ref.read(peopleServiceProvider).previewOrganisationInvite(code);
    });

/// `/progress/people/org-join?code=…`: an invitation to an organisation's
/// staff, and the person's yes.
class JoinOrganisationScreen extends ConsumerStatefulWidget {
  const JoinOrganisationScreen({super.key, required this.code});

  final String? code;

  @override
  ConsumerState<JoinOrganisationScreen> createState() =>
      _JoinOrganisationScreenState();
}

class _JoinOrganisationScreenState
    extends ConsumerState<JoinOrganisationScreen> {
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<String?>>(displayNameProvider, (_, next) {
      final name = next.valueOrNull;
      if (name != null && _name.text.isEmpty) _name.text = name;
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _join(String code) async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Say what to call you in it.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(peopleServiceProvider)
          .acceptOrganisationInvite(code: code, displayName: _name.text.trim());
      refreshPeopleGroups(ref);
      if (mounted) context.go('/progress/people/org/$id');
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = peopleProblemText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(peopleOrganisationsEnabledProvider);
    final hasAccount = ref.watch(peopleAccountReadyProvider);
    final code = widget.code?.trim() ?? '';
    Widget body;
    if (!enabled) {
      body = const Text(
        "Organisations aren't available right now.",
        key: ValueKey('people-org-off'),
      );
    } else if (!hasAccount) {
      body = const Text(
        'Sign in, then open the invitation link again. A guest account '
        "can't join an organisation.",
      );
    } else if (code.isEmpty) {
      body = Text(peopleProblemText(Exception()));
    } else {
      body = ref
          .watch(_orgInvitePreviewProvider(code))
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text(peopleProblemText(e)),
            data: (p) => p == null
                ? const SizedBox.shrink()
                : _preview(context, code, p),
          );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Join an organisation'),
        actions: const [HelpAction()],
      ),
      body: ListView(
        padding: const EdgeInsets.all(DesignTokens.space4),
        children: [
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: DesignTokens.maxCardWidth,
              ),
              child: body,
            ),
          ),
        ],
      ),
    );
  }

  Widget _preview(BuildContext context, String code, OrgInvitePreview p) {
    switch (p.status) {
      case 'invalid':
        return const Text(
          'This invitation has ended or was already used. Ask for a new link.',
          key: ValueKey('people-org-join-invalid'),
        );
      case 'own_invite':
        return const Text(
          'This is your own invitation. Send the link to the person you want to invite.',
        );
      case 'already_member':
        return const Text("You're already part of this organisation.");
    }
    if (p.needs == 'age') {
      return AgeQuestionCard(
        onSaved: (_) => ref.invalidate(_orgInvitePreviewProvider(code)),
      );
    }
    if (p.needs == 'adult' || p.age != AgeBand.adult) {
      return const Text(
        'Only people 18 and over can help run an organisation.',
        key: ValueKey('people-org-join-adults'),
      );
    }
    return Column(
      key: const ValueKey('people-org-join-form'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${p.inviterName} invites you to help run ${p.organisationName}.',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: DesignTokens.space2),
        const Text(
          "You'll be a manager: you can start teams and help in the teams you're added to. "
          "What people share in a team is to help them learn. It isn't for grading, "
          'hiring or discipline.',
        ),
        const SizedBox(height: DesignTokens.space3),
        TextField(
          key: const ValueKey('people-org-join-name'),
          controller: _name,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'Your name in it'),
        ),
        const Text('You can leave at any time.'),
        if (_error != null) ...[
          const SizedBox(height: DesignTokens.space2),
          Semantics(liveRegion: true, child: Text(_error!)),
        ],
        const SizedBox(height: DesignTokens.space3),
        FilledButton(
          key: const ValueKey('people-org-join-button'),
          onPressed: _busy ? null : () => _join(code),
          child: const Text('Join'),
        ),
      ],
    );
  }
}
