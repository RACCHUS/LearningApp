import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:learning_pwa/config/supabase_config.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/account/outside_assistant_service.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Whether an outside assistant can be connected (MKT-205): all three switches
/// on, as `mcp_personal_call` requires. Null while the answer is loading.
/// Default OFF and fails closed. A UI hint only: the database checks again.
final outsideAssistantsEnabledProvider = Provider<bool?>((ref) {
  final snapshot = ref.watch(siteFeatureSnapshotProvider);
  if (snapshot.isLoading && !snapshot.hasValue) return null;
  return const [
    SiteFeatureKeys.aiExternalMcp,
    SiteFeatureKeys.mcpRemote,
    SiteFeatureKeys.mcpPersonalRead,
  ].every(
    (key) => isSiteFeatureEnabled(
      snapshot.valueOrNull,
      key,
      runtimeReady: SiteFeatureRuntime.snapshotEnabled,
    ),
  );
});

final outsideAssistantServiceProvider = Provider<OutsideAssistantService>((
  ref,
) {
  final client = http.Client();
  ref.onDispose(client.close);
  return OutsideAssistantService(
    authUrl: '${SupabaseConfig.url}/auth/v1',
    apiKey: SupabaseConfig.anonKey,
    client: client,
    accessToken: () async {
      final auth = Supabase.instance.client.auth;
      try {
        if (auth.currentSession?.isExpired ?? false) {
          await auth.refreshSession();
        }
      } on AuthRetryableFetchException {
        // Offline is not the same as signed out.
        throw const OutsideAssistantException(
          OutsideAssistantProblem.unconfirmed,
        );
      } on AuthException {
        return null;
      }
      return auth.currentSession?.accessToken;
    },
  );
});

/// Leaves this page for an address the sign-in server gave; false on failure.
final outsideAssistantReturnProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) async {
    try {
      return await launchUrl(uri, webOnlyWindowName: '_self');
    } catch (_) {
      return false;
    }
  },
);
