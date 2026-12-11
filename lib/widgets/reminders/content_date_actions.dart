import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/reminders/content_date.dart';
import '../../models/reminders/date_tools_texts.dart';
import '../../providers/date_tools_provider.dart';
import '../../providers/deadline_reminders_provider.dart';
import '../../services/reminders/deadline_reminder_service.dart';
import '../../theme/design_tokens.dart';
import 'deadline_reminders_section.dart';

/// Checked dates on a directory entry or checklist item, each with *Add to
/// calendar* (everyone) and *Remind me* (when the learner can keep dates).
/// Nothing while `learning.date_tools` is off; past dates are left out.
class ContentDateActions extends ConsumerWidget {
  const ContentDateActions({super.key, required this.dates, required this.keyPrefix});

  final List<ContentDate> dates;

  /// Prefix for widget keys, e.g. `pathway-florida-aid-florida-fafsa-deadline`.
  final String keyPrefix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (dates.isEmpty || !ref.watch(dateToolsEnabledProvider)) return const SizedBox.shrink();
    final now = ref.watch(dateToolsTodayProvider)();
    final ahead = [for (final d in dates) if (d.isAhead(now)) d];
    if (ahead.isEmpty) return const SizedBox.shrink();
    final canRemind = ref.watch(deadlineRemindersEnabledProvider);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: DesignTokens.space1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, d) in ahead.indexed)
            Column(
              key: Key('$keyPrefix-date-$i'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1, right: DesignTokens.space1),
                      child: Icon(Icons.event_outlined, size: 16, color: theme.colorScheme.onSurfaceVariant),
                    ),
                    Expanded(
                      child: Text('${DeadlineReminder.dateLabel(d.date)} · ${d.title}',
                          style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                Wrap(
                  spacing: DesignTokens.space1,
                  children: [
                    if (canRemind)
                      TextButton.icon(
                        key: Key('$keyPrefix-remind-$i'),
                        icon: const Icon(Icons.notifications_none, size: 16),
                        label: const Text(DateToolsTexts.remindMe),
                        onPressed: () => showDeadlineReminderDialog(context, ref, title: d.title, dueOn: d.date),
                      ),
                    TextButton.icon(
                      key: Key('$keyPrefix-calendar-$i'),
                      icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                      label: const Text(DateToolsTexts.addToCalendar),
                      onPressed: () => saveDateToCalendar(context, ref, title: d.title, date: d.date),
                    ),
                  ],
                ),
              ],
            ),
          Text(DateToolsTexts.checkOfficial,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}
