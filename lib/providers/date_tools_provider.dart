import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/governance/site_feature_keys.dart';
import '../services/governance/site_feature_service.dart';
import '../services/resume/resume_files.dart';
import 'site_feature_provider.dart';

/// `learning.date_tools`, default OFF (next steps plan §16). On: dated facts
/// show *Add to calendar* to everyone and *Remind me* to those who can keep
/// dates ([deadlineRemindersEnabledProvider]); saved dates can repeat and
/// remind 2 or 3 months before. A UI hint only: the server refuses repeats
/// and long lead times while it is off.
final dateToolsEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.learningDateTools,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// Saves calendar files as browser downloads (nothing is uploaded).
final dateFilesProvider = Provider<ResumeFiles>((ref) => const BrowserResumeFiles());

/// Today, for hiding dates that have passed (overridden in tests).
final dateToolsTodayProvider = Provider<DateTime Function()>((ref) => DateTime.now);
