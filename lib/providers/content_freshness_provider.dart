import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/data/seed_faqs_catalog.dart';
import 'package:learning_pwa/models/content/content_freshness.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// `content.freshness_labels` (FR-3). Default OFF and fails closed: while it
/// is off learners see today's screens and the server read returns nothing.
final contentFreshnessLabelsEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.contentFreshnessLabels,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// `content.freshness_reports` (FR-5). Default OFF: the "This looks out of
/// date" button is hidden and the server refuses reports.
final contentFreshnessReportsEnabledProvider = Provider<bool>((ref) {
  return isSiteFeatureEnabled(
    ref.watch(siteFeatureSnapshotProvider).valueOrNull,
    SiteFeatureKeys.contentFreshnessReports,
    runtimeReady: SiteFeatureRuntime.snapshotEnabled,
  );
});

/// Signed in with an account (not a guest): only then may a report carry a
/// note and a link. The server checks the same.
final freshnessReportCanAddNoteProvider = Provider<bool>((ref) {
  final auth = ref.watch(authProvider);
  return auth is AuthSuccess && !auth.user.isAnonymous;
});

/// Reads `get_content_freshness` for one kind of item and sends
/// `report_content_out_of_date`.
class ContentFreshnessService {
  ContentFreshnessService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  Future<FreshnessReportOutcome> report(
    FreshnessReportTarget target,
    FreshnessReportReason reason, {
    String? note,
    String? link,
  }) async {
    try {
      final res = await (_client ?? Supabase.instance.client).rpc('report_content_out_of_date', params: {
        'p_item_kind': target.kind,
        'p_item_key': target.key,
        'p_reason': reason.wireName,
        'p_note': note,
        'p_link': link,
      });
      return res is Map && res['status'] == 'already_sent'
          ? FreshnessReportOutcome.alreadySent
          : FreshnessReportOutcome.sent;
    } on PostgrestException catch (e) {
      return e.code == '54000' ? FreshnessReportOutcome.rateLimited : FreshnessReportOutcome.failed;
    } catch (_) {
      return FreshnessReportOutcome.failed;
    }
  }

  Future<Map<String, ContentFreshness>> load(
    FreshnessItemKind kind,
    List<String> keys,
  ) async {
    if (keys.isEmpty) return const {};
    final client = _client ?? Supabase.instance.client;
    final rows = await client.rpc('get_content_freshness', params: {
      'p_item_kind': kind.wireName,
      'p_item_keys': keys.take(100).toList(),
    });
    return {
      for (final row in (rows as List? ?? const []))
        if (row is Map)
          '${row['item_key']}':
              ContentFreshness.fromJson(Map<String, dynamic>.from(row)),
    };
  }
}

final contentFreshnessServiceProvider =
    Provider<ContentFreshnessService>((ref) => ContentFreshnessService());

/// Today's date for freshness states; tests override it.
final freshnessTodayProvider = Provider<DateTime>((ref) => DateTime.now());

/// The freshness of one server-dated item, or null when the switch is off,
/// the item is not public or the read fails. A failed read shows nothing
/// rather than a false "current".
final contentFreshnessProvider = FutureProvider.autoDispose
    .family<ContentFreshness?, ({FreshnessItemKind kind, String key})>(
        (ref, item) async {
  if (!ref.watch(contentFreshnessLabelsEnabledProvider)) return null;
  try {
    final rows = await ref
        .watch(contentFreshnessServiceProvider)
        .load(item.kind, [item.key]);
    return rows[item.key];
  } catch (_) {
    return null;
  }
});

/// A built-in FAQ answer's freshness, from the catalog shipped in the app.
final seedFaqFreshnessProvider =
    Provider.family<ContentFreshness?, String>((ref, seedKey) {
  if (!ref.watch(contentFreshnessLabelsEnabledProvider)) return null;
  final f = SeedFaqsCatalog.freshness[seedKey];
  if (f == null) return null;
  return ContentFreshness.fromSeedFaq(f, today: ref.watch(freshnessTodayProvider));
});
