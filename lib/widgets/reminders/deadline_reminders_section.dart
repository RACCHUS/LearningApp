import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/deadline_reminders_provider.dart';
import '../../providers/study_reminders_provider.dart';
import '../../services/reminders/deadline_reminder_service.dart';
import '../../theme/design_tokens.dart';

/// Settings › Reminders → **Dates to remember** (`learning.deadline_reminders`).
/// Opt-in: a learner adds a date (an application, the FAFSA, an exam) and
/// picks which days before it to hear about it. Neutral wording, no urgency.
class DeadlineRemindersSection extends ConsumerStatefulWidget {
  const DeadlineRemindersSection({super.key, required this.browserOn});

  /// Whether this browser receives reminders (set above, for study reminders).
  final bool browserOn;

  @override
  ConsumerState<DeadlineRemindersSection> createState() => _DeadlineRemindersSectionState();
}

class _DeadlineRemindersSectionState extends ConsumerState<DeadlineRemindersSection> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String failure) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(failure)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([DeadlineReminder? existing]) async {
    final draft = await showDialog<_DateDraft>(
      context: context,
      builder: (_) => _DateDialog(existing: existing),
    );
    if (draft == null) return;
    final timeZone = ref.read(webPushClientProvider).timeZone ?? 'UTC';
    await _run(() async {
      await ref.read(deadlineReminderServiceProvider).save(
            id: existing?.id,
            title: draft.title,
            dueOn: draft.dueOn,
            remindDays: draft.days,
            timezone: timeZone,
          );
      ref.invalidate(deadlineRemindersProvider);
    }, 'Could not save the date.');
  }

  Future<void> _delete(DeadlineReminder r) => _run(() async {
        await ref.read(deadlineReminderServiceProvider).delete(r.id);
        ref.invalidate(deadlineRemindersProvider);
      }, 'Could not delete the date.');

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(deadlineRemindersEnabledProvider)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final dates = ref.watch(deadlineRemindersProvider);
    final list = dates.valueOrNull ?? const <DeadlineReminder>[];
    return Column(
      key: const Key('deadline-reminders'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: DesignTokens.space5),
        Text('Dates to remember', style: theme.textTheme.titleMedium),
        const SizedBox(height: DesignTokens.space1),
        Text(
          'Add a date you don\'t want to miss, like an application, the FAFSA or an exam. '
          'You get a notification at 9 a.m. on the days you pick. It doesn\'t say which date, '
          'so it stays private on your screen. Check the real date on the official site.',
          style: muted,
        ),
        const SizedBox(height: DesignTokens.space2),
        if (dates.isLoading)
          const Center(child: CircularProgressIndicator())
        else if (dates.hasError)
          Text('Your dates are unavailable right now.', style: muted)
        else if (list.isEmpty)
          Text('No dates yet.', style: muted)
        else
          for (final r in list)
            Card(
              child: ListTile(
                key: ValueKey('deadline-${r.id}'),
                title: Text(r.title),
                subtitle: Text('${DeadlineReminder.dateLabel(r.dueOn)}\n'
                    '${r.finished ? 'All reminders sent' : r.remindLabel}'),
                isThreeLine: true,
                onTap: _busy ? null : () => _edit(r),
                trailing: IconButton(
                  tooltip: 'Delete date',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _busy ? null : () => _delete(r),
                ),
              ),
            ),
        const SizedBox(height: DesignTokens.space3),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('deadline-add'),
            onPressed: _busy || list.length >= DeadlineReminder.maxReminders ? null : () => _edit(),
            icon: const Icon(Icons.event_outlined),
            label: const Text('Add a date'),
          ),
        ),
        if (list.length >= DeadlineReminder.maxReminders)
          Padding(
            padding: const EdgeInsets.only(top: DesignTokens.space2),
            child: Text('You can have up to 20 dates.', style: muted),
          ),
        if (!widget.browserOn && list.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: DesignTokens.space3),
            child: Text('Turn reminders on for this browser to receive them here.', style: muted),
          ),
        Padding(
          padding: const EdgeInsets.only(top: DesignTokens.space2),
          child: Text('A date is removed 30 days after it passes.', style: muted),
        ),
      ],
    );
  }
}

class _DateDraft {
  const _DateDraft(this.title, this.dueOn, this.days);
  final String title;
  final DateTime dueOn;
  final List<int> days;
}

class _DateDialog extends StatefulWidget {
  const _DateDialog({this.existing});
  final DeadlineReminder? existing;

  @override
  State<_DateDialog> createState() => _DateDialogState();
}

class _DateDialogState extends State<_DateDialog> {
  late final TextEditingController _title;
  DateTime? _dueOn;
  late Set<int> _days;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _title = TextEditingController(text: e?.title ?? '');
    _dueOn = e?.dueOn;
    _days = (e?.remindDays ?? DeadlineReminder.defaultDays).toSet();
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  bool get _valid => _title.text.trim().length >= 2 && _dueOn != null && _days.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add a date' : 'Edit date'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('deadline-title'),
              controller: _title,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'What is it?', hintText: 'For example, FAFSA'),
              onChanged: (_) => setState(() {}),
            ),
            OutlinedButton.icon(
              key: const Key('deadline-date'),
              icon: const Icon(Icons.event),
              label: Text(_dueOn == null ? 'Pick the date' : DeadlineReminder.dateLabel(_dueOn!)),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dueOn ?? today.add(const Duration(days: 30)),
                  firstDate: today,
                  lastDate: today.add(const Duration(days: 1095)),
                );
                if (picked != null) setState(() => _dueOn = picked);
              },
            ),
            const SizedBox(height: DesignTokens.space3),
            const Text('Remind me'),
            const SizedBox(height: DesignTokens.space1),
            Wrap(
              spacing: DesignTokens.space1,
              runSpacing: DesignTokens.space1,
              children: [
                for (final d in DeadlineReminder.choices)
                  FilterChip(
                    label: Text(DeadlineReminder.dayChoiceLabel(d)),
                    selected: _days.contains(d),
                    onSelected: (on) => setState(() => on ? _days.add(d) : _days.remove(d)),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('deadline-save'),
          onPressed: _valid
              ? () => Navigator.pop(context, _DateDraft(_title.text.trim(), _dueOn!, _days.toList()..sort()))
              : null,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
