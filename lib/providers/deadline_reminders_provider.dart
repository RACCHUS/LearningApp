import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/governance/site_feature_keys.dart';
import '../services/governance/site_feature_service.dart';
import '../services/reminders/deadline_reminder_service.dart';
import 'auth_provider.dart';
import 'child_profile_provider.dart';
import 'site_feature_provider.dart';
import 'study_reminders_provider.dart';

/// `learning.deadline_reminders`, default OFF. Shown only with study
/// reminders on, to a signed-in account (not a guest), never on a child's
/// profile. A UI hint only: saving and sending re-check all of it on the
/// server.
final deadlineRemindersEnabledProvider = Provider<bool>((ref) {
  final on = isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningDeadlineReminders,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
  // Switches first, so nothing else is read while they are off.
  if (!on || !ref.watch(studyRemindersEnabledProvider)) return false;
  final auth = ref.watch(authProvider);
  return auth is AuthSuccess && !auth.user.isAnonymous && !ref.watch(isChildProfileProvider);
});

final deadlineReminderServiceProvider = Provider<DeadlineReminderService>((ref) => DeadlineReminderService());

final deadlineRemindersProvider = FutureProvider.autoDispose<List<DeadlineReminder>>((ref) {
  return ref.watch(deadlineReminderServiceProvider).list();
});
