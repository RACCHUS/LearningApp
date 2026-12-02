import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/account/account_deletion_service.dart';
import 'package:learning_pwa/services/account/app_restart_stub.dart'
    if (dart.library.js_interop) 'package:learning_pwa/services/account/app_restart_web.dart'
    as platform;
import 'package:learning_pwa/services/account/local_account_data.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/hive_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `account.self_service_deletion`. Default OFF and fails closed. A UI hint
/// only: `delete_my_account` checks it again.
final accountDeletionEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.accountSelfServiceDeletion,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

final accountDeletionServiceProvider = Provider<AccountDeletionService>(
  (ref) => AccountDeletionService(
    client: Supabase.instance.client,
    localData: LocalAccountData(hive: ref.watch(hiveServiceProvider)),
  ),
);

/// Restarts the app; false where that is not possible.
final appRestartProvider = Provider<bool Function()>(
  (ref) => platform.restartApp,
);
