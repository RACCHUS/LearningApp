import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/people/school_models.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/people/school_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `people.schools` (Manager mode Phase 7). Needs Manager mode. Default OFF,
/// and the server refuses to turn it on until a lawyer's review is recorded.
/// The server checks the switch, the review and each school's signed
/// agreement on every call whatever this says.
final peopleSchoolsEnabledProvider = Provider<bool>((ref) {
  return ref.watch(peopleFeatureEnabledProvider) &&
      isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.peopleSchools,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      );
});

final schoolServiceProvider = Provider<SchoolService>(
  (ref) => SchoolService(Supabase.instance.client),
);

/// My schools and classes. Asked whatever the switch says, so someone with a
/// class or a school can always leave it or end it; a failure shows nothing.
final mySchoolsProvider = FutureProvider<MySchools>((ref) async {
  if (!ref.watch(peopleFeatureEnabledProvider) ||
      !ref.watch(peopleAccountReadyProvider)) {
    return MySchools.empty;
  }
  try {
    return await ref.read(schoolServiceProvider).loadMine();
  } catch (_) {
    return MySchools.empty;
  }
});

/// The class groups People's generic lists leave out: a class is shown only
/// through the school cards and screens.
final schoolClassIdsProvider = Provider<Set<String>>(
  (ref) => ref.watch(mySchoolsProvider).valueOrNull?.classIds ?? const {},
);

final schoolClassProvider = FutureProvider.autoDispose
    .family<SchoolClassView, String>((ref, classId) async {
  return ref.read(schoolServiceProvider).loadClass(classId);
});

typedef SchoolStudentKey = ({String classId, String studentId});

final schoolStudentProvider = FutureProvider.autoDispose
    .family<SchoolStudentSummary, SchoolStudentKey>((ref, key) async {
  return ref.read(schoolServiceProvider).loadStudent(key.classId, key.studentId);
});

/// After a change to a school or class: reload People's school cards.
void refreshSchools(WidgetRef ref) {
  ref.invalidate(mySchoolsProvider);
  ref.invalidate(peopleOverviewProvider);
}
