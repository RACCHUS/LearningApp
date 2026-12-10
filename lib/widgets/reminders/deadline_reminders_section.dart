import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/reminders/date_tools_texts.dart';
import '../../providers/auth_provider.dart';
import '../../providers/child_profile_provider.dart';
import '../../providers/date_tools_provider.dart';
import '../../providers/deadline_reminders_provider.dart';
import '../../providers/study_reminders_provider.dart';
import '../../services/reminders/calendar_file.dart';
import '../../services/reminders/deadline_reminder_service.dart';
import '../../services/resume/resume_files.dart';
import '../../theme/design_tokens.dart';

/// Opens the add/edit dialog and saves the date. Used here and, with the
/// date tools on, from *Remind me* next to checked dates and from What I've
/// learned (a renewal, prefilled). True when a date was saved.
Future<bool> showDeadlineReminderDialog(
  BuildContext context,
  WidgetRef ref, {
  DeadlineReminder? existing,
  String? title,
  DateTime? dueOn,
  List<int>? days,
  int? repeatMonths,
}) async {
  final tools = ref.read(dateToolsEnabledProvider);
  final draft = await showDialog<_DateDraft>(
    context: context,
    builder: (_) => _DateDialog(
      existing: existing,
      tools: tools,
      title: title,
      dueOn: dueOn,
      days: days,
      repeatMonths: repeatMonths,
      files: ref.read(dateFilesProvider),
    ),
  );
  if (draft == null) return false;
  final timeZone = ref.read(webPushClientProvider).timeZone ?? 'UTC';
  try {
    await ref
        .read(deadlineReminderServiceProvider)
        .save(
          id: existing?.id,
          title: draft.title,
          dueOn: draft.dueOn,
          remindDays: draft.days,
          timezone: timeZone,
          repeatMonths: tools ? draft.repeatMonths : null,
        );
    ref.invalidate(deadlineRemindersProvider);
    if (existing == null && context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text(DateToolsTexts.reminderSaved)),
      );
    }
    return true;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text(DateToolsTexts.reminderFailed)),
      );
    }
    return false;
  }
}

/// Settings › Reminders, with the date tools on, for those who can't keep
/// dates in LearningApp (guests, or study reminders off): a calendar-only
/// dialog whose file is made on the device. Never on a child's profile.
class CalendarDatesCard extends ConsumerWidget {
  const CalendarDatesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(dateToolsEnabledProvider) ||
        ref.watch(deadlineRemindersEnabledProvider) ||
        ref.watch(isChildProfileProvider)) {
      return const SizedBox.shrink();
    }
    final auth = ref.watch(authProvider);
    final guest = auth is! AuthSuccess || auth.user.isAnonymous;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      key: const Key('calendar-dates'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: DesignTokens.space5),
        Text(
          DateToolsTexts.calendarOnlyTitle,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: DesignTokens.space1),
        Text(DateToolsTexts.calendarOnlyNote, style: muted),
        if (guest) Text(DateToolsTexts.calendarOnlyLogIn, style: muted),
        const SizedBox(height: DesignTokens.space3),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('calendar-add'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => _DateDialog(
                tools: true,
                calendarOnly: true,
                files: ref.read(dateFilesProvider),
              ),
            ),
            icon: const Icon(Icons.edit_calendar_outlined),
            label: const Text(DateToolsTexts.calendarOnlyAdd),
          ),
        ),
      ],
    );
  }
}

/// Saves an .ics file for one date (made on the device, nothing sent) and
/// says how it went.
Future<void> saveDateToCalendar(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required DateTime date,
  List<int> days = DeadlineReminder.defaultDays,
  int? repeatMonths,
}) async {
  var ok = false;
  try {
    ok = await CalendarFile.save(
      ref.read(dateFilesProvider),
      title: title,
      date: date,
      remindDays: days,
      repeatMonths: repeatMonths,
    );
  } catch (_) {}
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(
      content: Text(
        ok ? DateToolsTexts.calendarDone : DateToolsTexts.calendarFailed,
      ),
    ),
  );
}

/// Settings › Reminders → **Dates to remember** (`learning.deadline_reminders`).
/// Opt-in: a learner adds a date (an application, the FAFSA, an exam) and
/// picks which days before it to hear about it. Neutral wording, no urgency.
class DeadlineRemindersSection extends ConsumerStatefulWidget {
  const DeadlineRemindersSection({super.key, required this.browserOn});

  /// Whether this browser receives reminders (set above, for study reminders).
  final bool browserOn;

  @override
  ConsumerState<DeadlineRemindersSection> createState() =>
      _DeadlineRemindersSectionState();
}

class _DeadlineRemindersSectionState
    extends ConsumerState<DeadlineRemindersSection> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String failure) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit([DeadlineReminder? existing]) async {
    setState(() => _busy = true);
    try {
      await showDeadlineReminderDialog(context, ref, existing: existing);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(DeadlineReminder r) => _run(() async {
    await ref.read(deadlineReminderServiceProvider).delete(r.id);
    ref.invalidate(deadlineRemindersProvider);
  }, 'Could not delete the date.');

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(deadlineRemindersEnabledProvider)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final dates = ref.watch(deadlineRemindersProvider);
    final list = dates.valueOrNull ?? const <DeadlineReminder>[];
    final tools = ref.watch(dateToolsEnabledProvider);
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
                subtitle: Text(
                  '${DeadlineReminder.dateLabel(r.dueOn)}'
                  '${r.repeatLabel == null ? '' : ' · ${r.repeatLabel}'}\n'
                  '${r.finished ? 'All reminders sent' : r.remindLabel}',
                ),
                isThreeLine: true,
                onTap: _busy ? null : () => _edit(r),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (tools)
                      IconButton(
                        key: ValueKey('deadline-calendar-${r.id}'),
                        tooltip: DateToolsTexts.addToCalendar,
                        icon: const Icon(Icons.edit_calendar_outlined),
                        onPressed: () => saveDateToCalendar(
                          context,
                          ref,
                          title: r.title,
                          date: r.dueOn,
                          days: r.remindDays,
                          repeatMonths: r.repeatMonths,
                        ),
                      ),
                    IconButton(
                      tooltip: 'Delete date',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: _busy ? null : () => _delete(r),
                    ),
                  ],
                ),
              ),
            ),
        const SizedBox(height: DesignTokens.space3),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const Key('deadline-add'),
            onPressed: _busy || list.length >= DeadlineReminder.maxReminders
                ? null
                : () => _edit(),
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
            child: Text(
              'Turn reminders on for this browser to receive them here.',
              style: muted,
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: DesignTokens.space2),
          child: Text(
            tools
                ? 'A date that doesn\'t repeat is removed 30 days after it passes. '
                      'A repeating date moves to its next time.'
                : 'A date is removed 30 days after it passes.',
            style: muted,
          ),
        ),
      ],
    );
  }
}

class _DateDraft {
  const _DateDraft(this.title, this.dueOn, this.days, this.repeatMonths);
  final String title;
  final DateTime dueOn;
  final List<int> days;
  final int? repeatMonths;
}

class _DateDialog extends StatefulWidget {
  const _DateDialog({
    this.existing,
    required this.tools,
    this.title,
    this.dueOn,
    this.days,
    this.repeatMonths,
    required this.files,
    this.calendarOnly = false,
  });
  final DeadlineReminder? existing;

  /// Only *Add to calendar*: nothing is saved in LearningApp.
  final bool calendarOnly;

  /// `learning.date_tools`: longer lead times, repeats, Add to calendar.
  final bool tools;
  final String? title;
  final DateTime? dueOn;
  final List<int>? days;
  final int? repeatMonths;
  final ResumeFiles files;

  @override
  State<_DateDialog> createState() => _DateDialogState();
}

class _DateDialogState extends State<_DateDialog> {
  late final TextEditingController _title;
  DateTime? _dueOn;
  late Set<int> _days;
  int? _repeat;

  List<int> get _choices => widget.tools
      ? DeadlineReminder.choicesWithTools
      : DeadlineReminder.choices;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _title = TextEditingController(text: e?.title ?? widget.title ?? '');
    _dueOn = e?.dueOn ?? widget.dueOn;
    _days = (e?.remindDays ?? widget.days ?? DeadlineReminder.defaultDays)
        .where(_choices.contains)
        .toSet();
    _repeat = widget.tools ? (e?.repeatMonths ?? widget.repeatMonths) : null;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  bool get _valid =>
      _title.text.trim().length >= 2 &&
      _dueOn != null &&
      _days.isNotEmpty &&
      _days.length <= DeadlineReminder.maxDays;

  _DateDraft get _draft =>
      _DateDraft(_title.text.trim(), _dueOn!, _days.toList()..sort(), _repeat);

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final last = today.add(const Duration(days: 1095));
    return AlertDialog(
      title: Text(
        widget.calendarOnly
            ? DateToolsTexts.calendarOnlyTitle
            : (widget.existing == null ? 'Add a date' : 'Edit date'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('deadline-title'),
              controller: _title,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'What is it?',
                hintText: 'For example, FAFSA',
              ),
              onChanged: (_) => setState(() {}),
            ),
            OutlinedButton.icon(
              key: const Key('deadline-date'),
              icon: const Icon(Icons.event),
              label: Text(
                _dueOn == null
                    ? 'Pick the date'
                    : DeadlineReminder.dateLabel(_dueOn!),
              ),
              onPressed: () async {
                final start = _dueOn ?? today.add(const Duration(days: 30));
                final picked = await showDatePicker(
                  context: context,
                  initialDate: start.isBefore(today)
                      ? today
                      : (start.isAfter(last) ? last : start),
                  firstDate: today,
                  lastDate: last,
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
                for (final d in _choices)
                  FilterChip(
                    key: Key('deadline-day-$d'),
                    label: Text(DeadlineReminder.dayChoiceLabel(d)),
                    selected: _days.contains(d),
                    onSelected: (on) =>
                        setState(() => on ? _days.add(d) : _days.remove(d)),
                  ),
              ],
            ),
            if (_days.length > DeadlineReminder.maxDays)
              Padding(
                padding: const EdgeInsets.only(top: DesignTokens.space1),
                child: Text(
                  'Pick up to ${DeadlineReminder.maxDays} days.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (widget.tools) ...[
              const SizedBox(height: DesignTokens.space3),
              DropdownButtonFormField<int?>(
                key: const Key('deadline-repeat'),
                initialValue: _repeat,
                decoration: const InputDecoration(
                  labelText: DateToolsTexts.repeatLabel,
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text(DateToolsTexts.repeatNone),
                  ),
                  for (final m in DeadlineReminder.repeatChoices)
                    DropdownMenuItem<int?>(
                      value: m,
                      child: Text(DateToolsTexts.repeatEvery(m)),
                    ),
                ],
                onChanged: (v) => setState(() => _repeat = v),
              ),
            ],
          ],
        ),
      ),
      actions: widget.calendarOnly
          ? [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const Key('deadline-calendar'),
                onPressed: _valid
                    ? () async {
                        await _saveCalendar(context);
                        if (context.mounted) Navigator.pop(context);
                      }
                    : null,
                child: const Text(DateToolsTexts.addToCalendar),
              ),
            ]
          : [
              if (widget.tools)
                TextButton(
                  key: const Key('deadline-calendar'),
                  onPressed: _valid ? () => _saveCalendar(context) : null,
                  child: const Text(DateToolsTexts.addToCalendar),
                ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const Key('deadline-save'),
                onPressed: _valid ? () => Navigator.pop(context, _draft) : null,
                child: const Text('Save'),
              ),
            ],
    );
  }

  Future<void> _saveCalendar(BuildContext context) async {
    final d = _draft;
    var ok = false;
    try {
      ok = await CalendarFile.save(
        widget.files,
        title: d.title,
        date: d.dueOn,
        remindDays: d.days,
        repeatMonths: d.repeatMonths,
      );
    } catch (_) {}
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          ok ? DateToolsTexts.calendarDone : DateToolsTexts.calendarFailed,
        ),
      ),
    );
  }
}
