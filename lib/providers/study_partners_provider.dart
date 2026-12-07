import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/people/study_partner_models.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/people/study_partner_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `people.study_partners`: the Study partners section in People. Needs
/// Manager mode as well. Default OFF and fails closed; the server refuses
/// every call while either is off, so this only hides the section.
final studyPartnersFeatureEnabledProvider = Provider<bool>((ref) {
  return ref.watch(peopleFeatureEnabledProvider) &&
      isSiteFeatureEnabled(
        ref.watch(siteFeatureSnapshotProvider).valueOrNull,
        SiteFeatureKeys.peopleStudyPartners,
        runtimeReady: SiteFeatureRuntime.snapshotEnabled,
      );
});

final studyPartnerServiceProvider = Provider<StudyPartnerService>(
  (ref) => StudyPartnerService(Supabase.instance.client),
);

/// Null while a switch is off or nobody with an account is signed in;
/// nothing is asked of the server then.
final studyPartnersProvider =
    FutureProvider.autoDispose<StudyPartnersOverview?>((ref) async {
      if (!ref.watch(studyPartnersFeatureEnabledProvider) ||
          !ref.watch(peopleAccountReadyProvider)) {
        return null;
      }
      return ref.read(studyPartnerServiceProvider).load();
    });
