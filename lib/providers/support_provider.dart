import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `support.donations` (marketing plan MKT-103). Default OFF and fails
/// closed. A UI hint only: `get_support_link` checks the switch again.
final supportEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.supportDonations,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// Reads the server's answer to `get_support_link`.
final supportLinkFetcherProvider = Provider<Future<dynamic> Function()>(
  (ref) =>
      () => Supabase.instance.client.rpc('get_support_link'),
);

/// The hosted payment page, or null. With the switch OFF nothing is asked of
/// the server. Any failure, or an address that is not one of the payment
/// provider's own pages, also gives null: the entry simply does not appear.
final supportLinkProvider = FutureProvider<Uri?>((ref) async {
  if (!ref.watch(supportEnabledProvider)) return null;
  try {
    final answer = await ref.watch(supportLinkFetcherProvider)();
    if (answer is! Map || answer['enabled'] != true) return null;
    return parseSupportLink(answer['url']);
  } catch (_) {
    return null;
  }
});

/// Accepts only an HTTPS payment-link address on Stripe's own hosts, the same
/// rule the database enforces.
Uri? parseSupportLink(Object? value) {
  if (value is! String) return null;
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https' || uri.hasQuery || uri.hasFragment) {
    return null;
  }
  if (uri.userInfo.isNotEmpty || uri.hasPort) return null;
  const hosts = {'buy.stripe.com', 'donate.stripe.com'};
  if (!hosts.contains(uri.host)) return null;
  if (!RegExp(r'^/[A-Za-z0-9_-]{1,200}$').hasMatch(uri.path)) return null;
  return uri;
}
