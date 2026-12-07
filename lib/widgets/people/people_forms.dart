import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

/// Plain words for a refusal from the server.
String peopleProblemText(Object error) {
  final code = error is PeopleProblem ? error.code : '';
  return switch (code) {
    'needs_parent' =>
      'A parent or guardian of yours needs to be in this group first. Ask them to invite you.',
    'share_with_parent' =>
      "In a group with your parent, you share your progress with it.",
    'ask_parent' => 'Ask your parent or guardian if you want to change this.',
    'age_fixed_in_group' =>
      "Your birth month can't be changed while you're in a group.",
    'invalid_invite' =>
      'This invitation has ended or was already used. Ask for a new link.',
    'already_member' => "You're already in this group.",
    'own_invite' => 'This is your own invitation. Send the link to someone else.',
    'adults_only' => 'Only people 18 and over can do this.',
    'age_needed' => 'Say when you were born first.',
    'group_full' => 'This group is full.',
    'too_many_groups' => "You're in as many groups as one person can be.",
    'feature_disabled' => "People isn't available right now.",
    'not_shared' => "This person isn't sharing their progress with you here.",
    'blocked' => "This can't be sent: one of you has blocked the other.",
    'guardian_link' =>
      "You can't block your parent or guardian, or your own teenager. You can report a note instead.",
    'too_many_replies' => "You've replied to this note as many times as you can.",
    'too_many_replies_today' =>
      "You've sent a lot of replies today. Try again tomorrow.",
    'invalid_reply' => 'Keep it to 280 characters or fewer.',
    'rate_limited' => "You've sent a lot of reports this hour. Try again later.",
    'already_reported' => "You've already reported this.",
    'not_found' => 'This has already been removed.',
    'too_many_blocks' => "You've blocked as many people as you can.",
    'nobody_to_suggest' =>
      "Nobody here shares their progress with you yet, so there's nobody to suggest it to.",
    'course_not_in_group' => 'Choose one of the courses this team covers.',
    'courses_only' => 'In a team you share chosen courses, not everything.',
    'staff_only' => "Only the organisation's staff can help in its teams.",
    'last_owner' => 'Make someone else an owner first.',
    'needs_a_role' =>
      'They need to learn or help here. To take them out of the group, use Remove.',
    'too_many_suggestions' =>
      "You've made as many suggestions to everyone here as you can. Withdraw one first.",
    'schools_later' => "Schools aren't available yet.",
    'agree_limits_needed' => 'Tick the box to agree first.',
    'hand_over_first' =>
      'Hand the organisation to someone else first, or delete it.',
    'name_mismatch' => "Type the organisation's name exactly to delete it.",
    'organisation_full' =>
      'This organisation has as many staff or open invitations as it can.',
    'too_many_organisations' =>
      "You're in as many organisations as one person can be.",
    'invalid_organisation' => 'Give it a name and choose what kind it is.',
    'choose_one_to_twenty_courses' => 'Choose between 1 and 20 courses.',
    'invalid_course' =>
      'Only published goals, courses and lessons can be chosen.',
    _ => "That didn't work. Check your connection and try again.",
  };
}

/// The one age question (plan §3): month and year of birth, stated, not
/// verified. Under 13 stores nothing.
class AgeQuestionCard extends ConsumerStatefulWidget {
  const AgeQuestionCard({super.key, this.onSaved});

  final ValueChanged<AgeBand>? onSaved;

  @override
  ConsumerState<AgeQuestionCard> createState() => _AgeQuestionCardState();
}

class _AgeQuestionCardState extends ConsumerState<AgeQuestionCard> {
  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];
  int? _month;
  final _year = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _year.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final year = int.tryParse(_year.text.trim());
    final now = DateTime.now();
    if (_month == null || year == null || year < 1900 || year > now.year) {
      setState(() => _message = 'Choose a month and type the year, like 1990.');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final band = await ref
          .read(peopleServiceProvider)
          .stateBirthMonth(year: year, month: _month!);
      if (!mounted) return;
      if (band == AgeBand.tooYoung) {
        setState(() => _message =
            "LearningApp accounts are for people 13 and over, so People isn't available.");
      } else {
        ref.invalidate(peopleOverviewProvider);
        widget.onSaved?.call(band);
      }
    } catch (e) {
      if (mounted) setState(() => _message = peopleProblemText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('people-age-question'),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('When were you born?', style: theme.textTheme.titleMedium),
            const SizedBox(height: DesignTokens.space2),
            Text(
              'We keep only the month and year. People under 18 share with a '
              'parent or guardian, and LearningApp accounts are for people 13 '
              'and over.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: DesignTokens.space3),
            Wrap(
              spacing: DesignTokens.space3,
              runSpacing: DesignTokens.space3,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 180,
                  child: DropdownButtonFormField<int>(
                    key: const ValueKey('people-age-month'),
                    initialValue: _month,
                    decoration: const InputDecoration(labelText: 'Month'),
                    items: [
                      for (var i = 0; i < 12; i++)
                        DropdownMenuItem(value: i + 1, child: Text(_months[i])),
                    ],
                    onChanged: (v) => setState(() => _month = v),
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: TextField(
                    key: const ValueKey('people-age-year'),
                    controller: _year,
                    decoration: const InputDecoration(labelText: 'Year'),
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                  ),
                ),
                FilledButton(
                  key: const ValueKey('people-age-save'),
                  onPressed: _busy ? null : _save,
                  child: const Text('Save'),
                ),
              ],
            ),
            if (_message != null) ...[
              const SizedBox(height: DesignTokens.space2),
              Semantics(liveRegion: true, child: Text(_message!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// The learner's own goals and courses that can be shared one by one.
List<PeopleItem> shareableItems(List<LearningContext> contexts) {
  final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
      caseSensitive: false);
  final out = <PeopleItem>[];
  for (final c in contexts) {
    final kind = switch (c.rootType) {
      ContextRootType.target => 'target',
      ContextRootType.course => 'course',
      ContextRootType.lesson => 'lesson',
      _ => null,
    };
    if (kind == null || !uuid.hasMatch(c.rootId)) continue;
    final item = PeopleItem(kind: kind, id: c.rootId, title: c.label);
    if (!out.contains(item)) out.add(item);
  }
  return out;
}

/// What to share: everything, chosen goals and courses, or not yet.
@immutable
class ShareChoiceValue {
  const ShareChoiceValue({
    required this.share,
    this.everything = true,
    this.courses = const {},
  });

  final bool share;
  final bool everything;
  final Set<PeopleItem> courses;

  bool get isComplete => !share || everything || courses.isNotEmpty;
}

class ShareChoice extends ConsumerWidget {
  const ShareChoice({
    super.key,
    required this.value,
    required this.onChanged,
    this.allowNotYet = true,
    this.onlyEverything = false,
  });

  final ShareChoiceValue value;
  final ValueChanged<ShareChoiceValue> onChanged;
  final bool allowNotYet;

  /// A teenager in a group with their parent shares everything there.
  final bool onlyEverything;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items =
        shareableItems(ref.watch(learningContextsProvider).contexts);
    final mode = !value.share ? 0 : (value.everything ? 1 : 2);
    void pick(int? m) {
      if (m == null) return;
      onChanged(ShareChoiceValue(
        share: m != 0,
        everything: m == 1,
        courses: value.courses,
      ));
    }

    if (onlyEverything) {
      return const Text(
          'You share your progress with this group, because your parent is in it.');
    }
    return RadioGroup<int>(
      groupValue: mode,
      onChanged: pick,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const RadioListTile<int>(
            key: ValueKey('people-share-everything'),
            value: 1,
            title: Text('Share everything'),
          ),
          RadioListTile<int>(
            key: const ValueKey('people-share-chosen'),
            value: 2,
            enabled: items.isNotEmpty,
            title: const Text('Share chosen goals and courses'),
            subtitle: items.isEmpty
                ? const Text('Start a goal or course first.')
                : null,
          ),
          if (mode == 2)
            Padding(
              padding: const EdgeInsets.only(left: DesignTokens.space6),
              child: Column(
                children: [
                  for (final item in items)
                    CheckboxListTile(
                      value: value.courses.contains(item),
                      title: Text(item.title),
                      dense: true,
                      onChanged: (on) {
                        final next = {...value.courses};
                        on == true ? next.add(item) : next.remove(item);
                        onChanged(ShareChoiceValue(
                            share: true, everything: false, courses: next));
                      },
                    ),
                ],
              ),
            ),
          if (allowNotYet)
            const RadioListTile<int>(
              key: ValueKey('people-share-not-yet'),
              value: 0,
              title: Text('Not yet'),
            ),
        ],
      ),
    );
  }
}

/// Start a group: a name, what you're called in it, and how it shares.
class StartGroupDialog extends ConsumerStatefulWidget {
  const StartGroupDialog({super.key, this.suggestedName = ''});

  final String suggestedName;

  @override
  ConsumerState<StartGroupDialog> createState() => _StartGroupDialogState();
}

class _StartGroupDialogState extends ConsumerState<StartGroupDialog> {
  final _name = TextEditingController();
  late final _me = TextEditingController(text: widget.suggestedName);
  GroupStyle _style = GroupStyle.together;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _me.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty || _me.text.trim().isEmpty) {
      setState(() => _error = 'Give the group a name and say what to call you.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(peopleServiceProvider).createGroup(
            name: _name.text.trim(),
            style: _style,
            displayName: _me.text.trim(),
          );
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
    return AlertDialog(
      title: const Text('Start a group'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('people-group-name'),
              controller: _name,
              maxLength: 60,
              decoration: const InputDecoration(
                labelText: 'Group name',
                hintText: 'Family, Study friends',
              ),
            ),
            TextField(
              key: const ValueKey('people-my-name'),
              controller: _me,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: 'Your name in this group',
                hintText: 'Mum, Sam',
              ),
            ),
            RadioGroup<GroupStyle>(
              groupValue: _style,
              onChanged: (s) => setState(() => _style = s ?? _style),
              child: const Column(
                children: [
                  RadioListTile<GroupStyle>(
                    value: GroupStyle.together,
                    title: Text('Learn together'),
                    subtitle: Text('Everyone shares and helps each other'),
                  ),
                  RadioListTile<GroupStyle>(
                    value: GroupStyle.helping,
                    title: Text('Help someone'),
                    subtitle: Text('You see the progress of the people you invite'),
                  ),
                  RadioListTile<GroupStyle>(
                    value: GroupStyle.helped,
                    title: Text('Get help'),
                    subtitle: Text('The people you invite see your progress'),
                  ),
                ],
              ),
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
          onPressed: _busy ? null : _create,
          child: const Text('Start'),
        ),
      ],
    );
  }
}

/// The invitation link. The app routes in the URL fragment, so the code
/// stays in the browser and is never sent to a server with the page request.
String peopleInviteLink(String code, [Uri? base]) {
  final b = base ?? Uri.base;
  return '${b.scheme}://${b.authority}${b.path}'
      '#/progress/people/join?code=${Uri.encodeQueryComponent(code)}';
}

/// Makes a one-use invitation link for a group and shows it.
class InviteDialog extends ConsumerStatefulWidget {
  const InviteDialog({super.key, required this.group, this.forTeam = false});

  final PeopleGroup group;

  /// A team in an organisation: adults only, so no parent's invitation.
  final bool forTeam;

  @override
  ConsumerState<InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends ConsumerState<InviteDialog> {
  bool _asParent = false;
  bool _busy = false;
  String? _link;
  String? _error;

  /// What the invited person does here, from the group's style.
  ({bool manages, bool learns}) get _offer => switch (widget.group.style) {
        GroupStyle.together => (manages: true, learns: true),
        GroupStyle.helping => (manages: false, learns: true),
        GroupStyle.helped => (manages: true, learns: false),
      };

  Future<void> _make() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final code = await ref.read(peopleServiceProvider).createInvite(
            groupId: widget.group.id,
            offersManages: _offer.manages,
            offersLearns: _offer.learns,
            fromGuardian: _asParent && _offer.learns,
          );
      if (mounted) setState(() => _link = peopleInviteLink(code));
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
      title: Text('Invite someone to ${widget.group.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.forTeam
                ? "They choose which of the team's courses to share with its helpers."
                : switch (widget.group.style) {
              GroupStyle.together =>
                'They can share their progress with the group and see the progress others share.',
              GroupStyle.helping =>
                "They can share their progress with you. You'll see it and can suggest what to study.",
              GroupStyle.helped =>
                'They will see the progress you share and can suggest what to study.',
              }),
            if (_offer.learns && link == null && !widget.forTeam)
              CheckboxListTile(
                key: const ValueKey('people-invite-as-parent'),
                contentPadding: EdgeInsets.zero,
                value: _asParent,
                onChanged: (v) => setState(() => _asParent = v ?? false),
                title: const Text("I'm their parent or guardian"),
                subtitle: const Text('Needed to invite someone under 18.'),
              ),
            if (link != null) ...[
              const SizedBox(height: DesignTokens.space3),
              SelectableText(link, key: const ValueKey('people-invite-link')),
              const SizedBox(height: DesignTokens.space2),
              const Text('Send this link only to the person you mean. It works once, for 7 days.'),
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
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                    const SnackBar(content: Text('Link copied')));
              }
            },
            child: const Text('Copy link'),
          ),
      ],
    );
  }
}
