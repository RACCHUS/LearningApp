import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/data/seed_faqs_catalog.dart';
import 'package:learning_pwa/models/content/content_freshness.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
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

/// The reports sent from this device (FR-6), kept in the browser so a
/// visitor with no account can still hear back: the server stores nothing
/// about who they are. Also remembers which answers were already told.
class FreshnessReportStore {
  static const _idsKey = 'freshness_report_ids_v1';
  static const _toldKey = 'freshness_report_told_v1';
  static const maxIds = 50;

  Future<List<String>> ids() async {
    try {
      return (await SharedPreferences.getInstance()).getStringList(_idsKey) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  Future<void> remember(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ids = [id, ...?prefs.getStringList(_idsKey)?.where((e) => e != id)];
      await prefs.setStringList(_idsKey, ids.take(maxIds).toList());
    } catch (_) {}
  }

  Future<Set<String>> told() async {
    try {
      return {...?(await SharedPreferences.getInstance()).getStringList(_toldKey)};
    } catch (_) {
      return const {};
    }
  }

  Future<void> markTold(Iterable<String> keys) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final all = [...keys, ...?prefs.getStringList(_toldKey)?.where((k) => !keys.contains(k))];
      await prefs.setStringList(_toldKey, all.take(200).toList());
    } catch (_) {}
  }
}

final freshnessReportStoreProvider = Provider<FreshnessReportStore>((ref) => FreshnessReportStore());

/// Reads `get_content_freshness` for one kind of item, sends
/// `report_content_out_of_date` and reads `get_my_content_reports`.
class ContentFreshnessService {
  ContentFreshnessService({SupabaseClient? client, FreshnessReportStore? store})
      : _client = client,
        _store = store;

  final SupabaseClient? _client;
  final FreshnessReportStore? _store;

  /// The caller's own reports: by account for guests and signed-in
  /// learners, and by the ids this device kept.
  Future<List<MyFreshnessReport>> myReports(List<String> ids) async {
    final rows = await (_client ?? Supabase.instance.client).rpc('get_my_content_reports', params: {
      'p_report_ids': ids.take(FreshnessReportStore.maxIds).toList(),
    });
    return [
      for (final row in (rows as List? ?? const []))
        if (row is Map) MyFreshnessReport.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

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
      final id = res is Map ? res['report_id'] : null;
      if (id != null) await _store?.remember('$id');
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

final contentFreshnessServiceProvider = Provider<ContentFreshnessService>(
    (ref) => ContentFreshnessService(store: ref.watch(freshnessReportStoreProvider)));

/// The learner's own reports and what happened to them (FR-6), newest
/// first. Empty while `content.freshness_reports` is off, and with no call
/// at all for a visitor who has sent nothing from this device.
final myFreshnessReportsProvider = FutureProvider.autoDispose<List<MyFreshnessReport>>((ref) async {
  if (!ref.watch(contentFreshnessReportsEnabledProvider)) return const [];
  final auth = ref.watch(authProvider);
  final ids = await ref.watch(freshnessReportStoreProvider).ids();
  if (auth is! AuthSuccess && ids.isEmpty) return const [];
  return ref.watch(contentFreshnessServiceProvider).myReports(ids);
});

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
