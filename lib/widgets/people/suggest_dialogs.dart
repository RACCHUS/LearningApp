import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/people/people_models.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/people/people_forms.dart';

/// Suggest a goal, course or lesson with a short "why" and an optional date
/// (Latham et al. 1988: a goal someone else sets works when the reason is
/// given). The choices are what the person shares and what the manager is
/// studying; the server accepts only published items.
class SuggestDialog extends ConsumerStatefulWidget {
  const SuggestDialog({
    super.key,
    required this.groupId,
    required this.learnerId,
    required this.learnerName,
    this.sharedItems = const [],
  })  : toEveryone = false,
        onlyItems = null;

  /// One suggestion to everyone in the group whose progress the helper can
  /// see (`people.group_tools`). In a team, [onlyItems] are its courses.
  const SuggestDialog.toEveryone({
    super.key,
    required this.groupId,
    required String groupName,
    this.onlyItems,
  })  : learnerId = '',
        learnerName = groupName,
        sharedItems = const [],
        toEveryone = true;

  final String groupId;
  final String learnerId;

  /// The person's name, or the group's name when [toEveryone].
  final String learnerName;
  final List<PeopleItem> sharedItems;
  final bool toEveryone;

  /// When set, the only choices (a team's courses).
  final List<PeopleItem>? onlyItems;

  @override
  ConsumerState<SuggestDialog> createState() => _SuggestDialogState();
}

class _SuggestDialogState extends ConsumerState<SuggestDialog> {
  PeopleItem? _item;
  final _note = TextEditingController();
  DateTime? _due;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  List<PeopleItem> _choices() {
    final only = widget.onlyItems;
    if (only != null) return only;
    final mine = shareableItems(ref.read(learningContextsProvider).contexts);
    final all = <PeopleItem>[];
    for (final i in [...widget.sharedItems, ...mine]) {
      if (!all.contains(i)) all.add(i);
    }
    return all;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      initialDate: _due ?? now.add(const Duration(days: 7)),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _send() async {
    final item = _item;
    if (item == null) {
      setState(() => _error = 'Choose what to suggest.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    try {
      if (widget.toEveryone) {
        final count = await ref.read(peopleServiceProvider).suggestToGroup(
              groupId: widget.groupId,
              item: item,
              note: note,
              dueOn: _due,
            );
        if (mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
              content: Text(count == 1
                  ? 'Suggested to 1 person'
                  : 'Suggested to $count people')));
        }
      } else {
        await ref.read(peopleServiceProvider).createAssignment(
              groupId: widget.groupId,
              learnerId: widget.learnerId,
              item: item,
              note: note,
              dueOn: _due,
            );
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString().contains('item_not_available')
              ? "That can't be suggested: only published goals, courses and lessons can."
              : peopleProblemText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final choices = _choices();
    return AlertDialog(
      title: Text(widget.toEveryone
          ? 'Suggest something to everyone in ${widget.learnerName}'
          : 'Suggest something to ${widget.learnerName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.toEveryone) ...[
              const Text(
                  'Everyone here whose progress you can see gets it as a suggestion from you.'),
              const SizedBox(height: DesignTokens.space2),
            ],
            if (choices.isEmpty)
              const Text(
                  'Start the goal or course yourself first, then suggest it here.')
            else
              DropdownButtonFormField<PeopleItem>(
                key: const ValueKey('people-suggest-item'),
                initialValue: _item,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'What to study'),
                items: [
                  for (final c in choices)
                    DropdownMenuItem(value: c, child: Text(c.title, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => setState(() => _item = v),
              ),
            const SizedBox(height: DesignTokens.space2),
            TextField(
              key: const ValueKey('people-suggest-note'),
              controller: _note,
              maxLength: 280,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Why (optional)',
                hintText: 'For your test on Friday',
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(_due == null
                      ? 'No date'
                      : 'For ${MaterialLocalizations.of(context).formatMediumDate(_due!)}'),
                ),
                TextButton(onPressed: _pickDate, child: const Text('Add a date')),
                if (_due != null)
                  TextButton(
                    onPressed: () => setState(() => _due = null),
                    child: const Text('No date'),
                  ),
              ],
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
          onPressed: _busy || choices.isEmpty ? null : _send,
          child: const Text('Suggest'),
        ),
      ],
    );
  }
}

/// A short note the person sees in People. One-way for now (decision 6).
class NoteDialog extends ConsumerStatefulWidget {
  const NoteDialog({
    super.key,
    required this.groupId,
    required this.learnerId,
    required this.learnerName,
  });

  final String groupId;
  final String learnerId;
  final String learnerName;

  @override
  ConsumerState<NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends ConsumerState<NoteDialog> {
  final _body = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_body.text.trim().isEmpty) {
      setState(() => _error = 'Write a few words first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(peopleServiceProvider).addNote(
            groupId: widget.groupId,
            learnerId: widget.learnerId,
            body: _body.text.trim(),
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
  Widget build(BuildContext context) => AlertDialog(
        title: Text('Leave ${widget.learnerName} a note'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('people-note-body'),
              controller: _body,
              maxLength: 500,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Well done on fractions this week',
              ),
            ),
            Text(
              ref.watch(peopleRepliesEnabledProvider)
                  ? '${widget.learnerName} sees it in People and can send a short reply.'
                  : "${widget.learnerName} sees it in People. They can't reply yet.",
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_error != null)
              Semantics(liveRegion: true, child: Text(_error!)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _busy ? null : _send,
            child: const Text('Send'),
          ),
        ],
      );
}
