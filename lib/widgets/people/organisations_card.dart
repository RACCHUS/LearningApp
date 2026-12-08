import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/people/people_group_models.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/display_name_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';

/// People › Organisations (`people.organisations`): the organisations I am
/// staff of, and Start an organisation. Adults only; hidden while the switch
/// is off. Nobody's progress is shown here.
class OrganisationsCard extends ConsumerWidget {
  const OrganisationsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(peopleOrganisationsEnabledProvider)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final orgs = ref.watch(myOrganisationsProvider);
    return Padding(
      key: const ValueKey('people-organisations'),
      padding: const EdgeInsets.only(top: DesignTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Organisations',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('people-start-organisation'),
                onPressed: () => _start(context, ref),
                icon: const Icon(Icons.domain_add_outlined),
                label: const Text('Start an organisation'),
              ),
            ],
          ),
          const SizedBox(height: DesignTokens.space1),
          Text(
            'A workplace or volunteer group can run teams that learn together. '
            'Its teams see only the courses they cover.',
            style: theme.textTheme.bodySmall,
          ),
          orgs.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(DesignTokens.space2),
              child: LinearProgressIndicator(),
            ),
            error: (e, _) => Text(peopleProblemText(e)),
            data: (list) => Card(
              child: Column(
                children: [
                  // A school has its own card (people.schools).
                  for (final o in list.where((o) => o.kind != 'school'))
                    ListTile(
                      key: ValueKey('people-org-${o.id}'),
                      leading: const Icon(Icons.domain_outlined),
                      title: Text(o.name),
                      subtitle: Text(o.iOwn ? 'You own it' : 'You help run it'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/progress/people/org/${o.id}'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => const StartOrganisationDialog(),
    );
    if (id == null) return;
    ref.invalidate(myOrganisationsProvider);
    if (context.mounted) context.push('/progress/people/org/$id');
  }
}

/// Name, kind, your name, and the agreement that progress is not for
/// grading, hiring or discipline.
class StartOrganisationDialog extends ConsumerStatefulWidget {
  const StartOrganisationDialog({super.key});

  @override
  ConsumerState<StartOrganisationDialog> createState() =>
      _StartOrganisationDialogState();
}

class _StartOrganisationDialogState
    extends ConsumerState<StartOrganisationDialog> {
  final _name = TextEditingController();
  final _me = TextEditingController();
  String _kind = 'workplace';
  bool _agree = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.listenManual<AsyncValue<String?>>(displayNameProvider, (_, next) {
      final name = next.valueOrNull;
      if (name != null && _me.text.isEmpty) _me.text = name;
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _name.dispose();
    _me.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty || _me.text.trim().isEmpty) {
      setState(() => _error = 'Give it a name and say what to call you.');
      return;
    }
    if (!_agree) {
      setState(
        () => _error = peopleProblemText(
          const PeopleProblem('agree_limits_needed'),
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(peopleServiceProvider)
          .createOrganisation(
            name: _name.text.trim(),
            kind: _kind,
            displayName: _me.text.trim(),
            agreeLimits: _agree,
          );
      if (mounted) Navigator.of(context).pop(id);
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
    return AlertDialog(
      title: const Text('Start an organisation'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('people-org-name'),
              controller: _name,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Name of the organisation',
              ),
            ),
            DropdownButtonFormField<String>(
              key: const ValueKey('people-org-kind'),
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'What kind'),
              items: const [
                DropdownMenuItem(value: 'workplace', child: Text('Workplace')),
                DropdownMenuItem(
                  value: 'volunteer',
                  child: Text('Volunteer group'),
                ),
                DropdownMenuItem(value: 'other', child: Text('Something else')),
              ],
              onChanged: (v) => setState(() => _kind = v ?? 'workplace'),
            ),
            TextField(
              key: const ValueKey('people-org-me'),
              controller: _me,
              maxLength: 40,
              decoration: const InputDecoration(labelText: 'Your name in it'),
            ),
            CheckboxListTile(
              key: const ValueKey('people-org-agree'),
              contentPadding: EdgeInsets.zero,
              value: _agree,
              onChanged: (v) => setState(() => _agree = v ?? false),
              title: const Text(
                "I agree that what people share here is to help them learn. It isn't "
                'for grading, hiring or discipline.',
              ),
            ),
            const Text(
              'People join only by accepting an invitation, choose which courses '
              'to share, and can leave at any time.',
            ),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('people-org-create'),
          onPressed: _busy ? null : _create,
          child: const Text('Start'),
        ),
      ],
    );
  }
}

/// A staff invitation link. Routed in the URL fragment, like group
/// invitations, so the code is never sent to a server with the page request.
String organisationInviteLink(String code, [Uri? base]) {
  final b = base ?? Uri.base;
  return '${b.scheme}://${b.authority}${b.path}'
      '#/progress/people/org-join?code=${Uri.encodeQueryComponent(code)}';
}

class OrganisationInviteDialog extends ConsumerStatefulWidget {
  const OrganisationInviteDialog({super.key, required this.organisation});

  final Organisation organisation;

  @override
  ConsumerState<OrganisationInviteDialog> createState() =>
      _OrganisationInviteDialogState();
}

class _OrganisationInviteDialogState
    extends ConsumerState<OrganisationInviteDialog> {
  bool _busy = false;
  String? _link;
  String? _error;

  Future<void> _make() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final code = await ref
          .read(peopleServiceProvider)
          .createOrganisationInvite(widget.organisation.id);
      if (mounted) setState(() => _link = organisationInviteLink(code));
    } catch (e) {
      if (mounted) setState(() => _error = peopleProblemText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = _link;
    return AlertDialog(
      title: Text('Invite someone to help run ${widget.organisation.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'They join as a manager: they can start teams and help in the teams '
              "they're added to. They don't see anyone's progress until they help in a team.",
            ),
            if (link != null) ...[
              const SizedBox(height: DesignTokens.space3),
              SelectableText(
                link,
                key: const ValueKey('people-org-invite-link'),
              ),
              const SizedBox(height: DesignTokens.space2),
              const Text(
                'Send this link only to the person you mean. It works once, for 7 days.',
              ),
            ],
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(link != null),
          child: Text(link == null ? 'Cancel' : 'Done'),
        ),
        if (link == null)
          FilledButton(
            onPressed: _busy ? null : _make,
            child: const Text('Make a link'),
          )
        else
          FilledButton.tonal(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: link));
              if (context.mounted) {
                ScaffoldMessenger.maybeOf(
                  context,
                )?.showSnackBar(const SnackBar(content: Text('Link copied')));
              }
            },
            child: const Text('Copy link'),
          ),
      ],
    );
  }
}

/// A new team (name, your name, courses) or a team's course list.
class TeamDialog extends ConsumerStatefulWidget {
  const TeamDialog.create({super.key, required this.organisation})
    : team = null;
  const TeamDialog.courses({
    super.key,
    required this.organisation,
    required OrgTeam this.team,
  });

  final Organisation organisation;
  final OrgTeam? team;

  @override
  ConsumerState<TeamDialog> createState() => _TeamDialogState();
}

class _TeamDialogState extends ConsumerState<TeamDialog> {
  final _name = TextEditingController();
  final _me = TextEditingController();
  late Set<PeopleItem> _chosen;
  bool _busy = false;
  String? _error;

  bool get _creating => widget.team == null;

  @override
  void initState() {
    super.initState();
    _chosen = {...?widget.team?.courses};
    _me.text = widget.organisation.myDisplayName;
  }

  @override
  void dispose() {
    _name.dispose();
    _me.dispose();
    super.dispose();
  }

  List<PeopleItem> _choices() {
    final out = <PeopleItem>[...?widget.team?.courses];
    for (final i in shareableItems(
      ref.read(learningContextsProvider).contexts,
    )) {
      if (!out.contains(i)) out.add(i);
    }
    return out;
  }

  Future<void> _save() async {
    if (_chosen.isEmpty) {
      setState(
        () => _error = peopleProblemText(
          const PeopleProblem('choose_one_to_twenty_courses'),
        ),
      );
      return;
    }
    if (_creating && (_name.text.trim().isEmpty || _me.text.trim().isEmpty)) {
      setState(() => _error = 'Give the team a name and say what to call you.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final service = ref.read(peopleServiceProvider);
      if (_creating) {
        await service.createTeam(
          organisationId: widget.organisation.id,
          name: _name.text.trim(),
          displayName: _me.text.trim(),
          courses: _chosen.toList(),
        );
      } else {
        await service.setTeamCourses(widget.team!.id, _chosen.toList());
      }
      if (mounted) Navigator.of(context).pop(true);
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
    final choices = _choices();
    return AlertDialog(
      title: Text(_creating ? 'New team' : 'Courses for ${widget.team!.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_creating) ...[
              TextField(
                key: const ValueKey('people-team-name'),
                controller: _name,
                maxLength: 60,
                decoration: const InputDecoration(labelText: 'Team name'),
              ),
              TextField(
                key: const ValueKey('people-team-me'),
                controller: _me,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: 'Your name in the team',
                ),
              ),
            ],
            const Text(
              "People in the team can share only these courses, and only the ones they choose.",
            ),
            if (choices.isEmpty)
              const Text(
                'Start the goal or course yourself first, then choose it here.',
              )
            else
              for (final c in choices)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _chosen.contains(c),
                  title: Text(c.title),
                  onChanged: (on) => setState(() {
                    on == true ? _chosen.add(c) : _chosen.remove(c);
                  }),
                ),
            if (!_creating)
              const Text(
                "A course you take off leaves everyone's sharing at once.",
              ),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('people-team-save'),
          onPressed: _busy ? null : _save,
          child: Text(_creating ? 'Make the team' : 'Save'),
        ),
      ],
    );
  }
}
