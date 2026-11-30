import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/companion/learner_resource.dart';
import 'package:learning_pwa/providers/learner_resource_provider.dart';
import 'package:learning_pwa/providers/study_reminders_provider.dart';
import 'package:learning_pwa/services/companion/companion_reminder.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

final companionReminderApiProvider = Provider<CompanionReminderApi>((ref) => SupabaseCompanionReminderApi());

/// A reminder can be offered only to a learner with an account, while both
/// outside resources and study reminders are switched on. The server checks
/// the same again on every request.
final companionReminderAvailableProvider = Provider<bool>((ref) {
  return ref.watch(learnerResourcesEnabledProvider) &&
      ref.watch(studyRemindersEnabledProvider) &&
      ref.watch(learnerResourcesUseAccountProvider);
});

/// When the learner's pending reminder is due, or null.
final companionReminderProvider = FutureProvider<DateTime?>((ref) async {
  if (!ref.watch(companionReminderAvailableProvider)) return null;
  try {
    return await ref.watch(companionReminderApiProvider).pending();
  } catch (_) {
    return null;
  }
});

/// Under the part the learner is on, when it has a time estimate: "Remind me
/// in 25 min, even if LearningApp is closed". Takes no space where a
/// reminder cannot be offered. It never asks for notification permission:
/// a learner without a registered browser is pointed to Settings.
class CompanionPartReminder extends ConsumerWidget {
  const CompanionPartReminder({super.key, required this.minutes});

  /// The learner's own estimate for this part.
  final int minutes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(companionReminderAvailableProvider)) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final due = ref.watch(companionReminderProvider).valueOrNull;
    final api = ref.read(companionReminderApiProvider);

    Future<void> set() async {
      final messenger = ScaffoldMessenger.of(context);
      final router = GoRouter.maybeOf(context);
      try {
        await api.set(minutes);
      } on NoReminderDeviceException {
        messenger.showSnackBar(
          SnackBar(
            content: const Text('Reminders are not turned on for this browser yet.'),
            action: router == null
                ? null
                : SnackBarAction(label: 'Open reminder settings', onPressed: () => router.push('/settings/reminders')),
          ),
        );
      } catch (_) {
        messenger.showSnackBar(
          const SnackBar(content: Text("Couldn't set the reminder. Check your connection and try again.")),
        );
      }
      ref.invalidate(companionReminderProvider);
    }

    Future<void> cancel() async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await api.cancel();
      } catch (_) {
        messenger.showSnackBar(const SnackBar(content: Text("Couldn't cancel the reminder. Try again.")));
      }
      ref.invalidate(companionReminderProvider);
    }

    if (due != null) {
      return Padding(
        padding: const EdgeInsets.only(top: DesignTokens.space1),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: DesignTokens.space2,
          children: [
            Text(
              'Reminder set for ${TimeOfDay.fromDateTime(due.toLocal()).format(context)}. '
              'It arrives even if LearningApp is closed.',
              key: const Key('companion_reminder_set'),
              style: theme.textTheme.bodySmall,
            ),
            TextButton(
              key: const Key('companion_reminder_cancel'),
              onPressed: cancel,
              child: const Text('Cancel reminder'),
            ),
          ],
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const Key('companion_reminder_offer'),
        onPressed: set,
        icon: const Icon(Icons.notifications_none, size: 18),
        label: Text('Remind me in ${formatStudyMinutes(minutes)}, even if LearningApp is closed'),
      ),
    );
  }
}
