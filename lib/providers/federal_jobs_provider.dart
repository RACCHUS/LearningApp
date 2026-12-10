import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/governance/site_feature_keys.dart';
import '../models/pathways/federal_jobs.dart';
import '../services/governance/site_feature_service.dart';
import '../services/pathways/federal_jobs_service.dart';
import 'child_profile_provider.dart';
import 'site_feature_provider.dart';

/// `content.federal_jobs` (NS-8), default OFF, never on a child's profile. A
/// UI hint only: the Edge Function checks the switch on every call.
final federalJobsEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.contentFederalJobs,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      ) &&
      !ref.watch(isChildProfileProvider);
});

final federalJobsServiceProvider = Provider<FederalJobsService>((ref) => FederalJobsService());

/// Open federal jobs for a career name.
final federalJobsProvider = FutureProvider.autoDispose.family<FederalJobsAnswer, String>((ref, keyword) {
  return ref.watch(federalJobsServiceProvider).search(keyword);
});
