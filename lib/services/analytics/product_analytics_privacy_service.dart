import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Version of the notice this build shows (the opt-in dialog, the Learn card
/// and the Product analytics privacy screen). Change it together with that
/// text and with `analytics.product_release_gate.approved_policy_version`.
/// When the two differ, the app neither offers the opt-in nor records.
const String productAnalyticsNoticeVersion = 'basic-2026-12-05';

/// Part of that notice, in the owner's approved words (2026-12-05).
const String searchesLinksAndFailuresNotice =
    'We also record whether a search found anything, which official links we '
    'show you and which you open, which simulations you start and whether you '
    'finish, leave or hit a fault, the type of goal you choose and when '
    'something fails. In groups of five or more people, we count how many come '
    'back to study after opening a link. We never record the words you search '
    'for.';

/// Part of that notice, in the owner's approved words (2026-12-03). It covers
/// `private.item_response_log` and the first-steps report (MKT-104).
const String firstAnswersNotice =
    'When we score a question, we also keep your first answer to it: whether '
    'it was right and, for multiple choice, which option you picked. We use '
    'this to find faulty questions and, in groups of five or more people, to '
    'see whether scores go up after studying. We keep it until you opt out or '
    'delete your account. In groups of five or more people, we also count how '
    'many study or answer a question in the week after choosing their first '
    'goal.';

/// Part of that notice, in the owner's approved words (2026-12-05). It covers
/// lesson comparisons (ANA-205).
const String lessonComparisonsNotice =
    'We may show you one of two reviewed versions of a lesson, picked at '
    'random, and compare how each group does. We only show results for groups '
    'of 20 or more people.';

/// Trusted server state, never a browser authorization claim.
class ProductAnalyticsPrivacyStatus {
  final bool eligible;
  final bool consented;
  final bool isAnonymous;
  final bool collectionActive;
  final bool policyReady;

  /// The notice the server has approved, or null when it names none.
  final String? policyVersion;
  final DateTime? changedAt;

  const ProductAnalyticsPrivacyStatus({
    required this.eligible,
    required this.consented,
    required this.isAnonymous,
    required this.collectionActive,
    required this.policyReady,
    this.policyVersion,
    this.changedAt,
  });

  /// True when the notice shown by this build is the approved one.
  bool get noticeMatches => policyVersion == productAnalyticsNoticeVersion;

  bool get canCollect => canOptIn && consented;

  bool get canOptIn =>
      eligible && !isAnonymous && policyReady && collectionActive &&
      noticeMatches;

  factory ProductAnalyticsPrivacyStatus.fromJson(Map<String, dynamic> json) {
    if (json['schema_version'] != 1 ||
        json['eligible'] is! bool ||
        json['consented'] is! bool ||
        json['is_anonymous'] is! bool ||
        json['collection_active'] is! bool) {
      throw const FormatException('Unrecognized product privacy status');
    }
    final changed = json['changed_at'];
    final parsed = changed == null
        ? null
        : DateTime.tryParse(changed.toString());
    if (changed != null && parsed == null) {
      throw const FormatException('Invalid privacy status timestamp');
    }
    return ProductAnalyticsPrivacyStatus(
      eligible: json['eligible'] as bool,
      consented: json['consented'] as bool,
      isAnonymous: json['is_anonymous'] as bool,
      collectionActive: json['collection_active'] as bool,
      // The server does not yet signal approved disclosures. An absent value
      // is FALSE, never permission to begin telemetry or solicit opt-in.
      policyReady: json['policy_ready'] == true,
      policyVersion: json['policy_version'] as String?,
      changedAt: parsed?.toUtc(),
    );
  }
}

typedef ProductPrivacyRpc = Future<dynamic> Function(
    String functionName, Map<String, dynamic>? params);

/// Explicit privacy controls. No caller-supplied user id is passed to an RPC.
/// Failures must be displayed, never interpreted as a withdrawn opt-in.
class ProductAnalyticsPrivacyService {
  final ProductPrivacyRpc _rpc;
  final String? Function() _currentUserId;

  ProductAnalyticsPrivacyService({
    SupabaseClient? supabase,
    ProductPrivacyRpc? rpc,
    String? Function()? currentUserId,
  }) : _rpc = rpc ?? ((name, params) =>
            (supabase ?? Supabase.instance.client)
                .rpc(name, params: params)),
       _currentUserId = currentUserId ??
            (() => (supabase ?? Supabase.instance.client).auth.currentUser?.id);

  String _requireUser() {
    final id = _currentUserId();
    if (id == null || id.isEmpty) {
      throw StateError('Sign in to manage optional product analytics.');
    }
    return id;
  }

  void _sameUser(String id) {
    if (_requireUser() != id) {
      throw StateError('Account changed during product privacy action.');
    }
  }

  Future<ProductAnalyticsPrivacyStatus> status() async {
    final user = _requireUser();
    final result = await _rpc(
      'get_my_product_analytics_privacy_status', null);
    _sameUser(user);
    if (result is! Map) {
      throw StateError('Product analytics privacy controls unavailable.');
    }
    return ProductAnalyticsPrivacyStatus.fromJson(
      Map<String, dynamic>.from(result));
  }

  /// Opting in tells the server which notice was shown; the server refuses any
  /// but the approved one. Withdrawal needs no version and always works.
  Future<ProductAnalyticsPrivacyStatus> chooseConsent(bool consent) async {
    final user = _requireUser();
    if (consent) {
      final current = await status();
      if (!current.canOptIn) {
        throw StateError('Product analytics enrollment is not available.');
      }
    }
    _sameUser(user);
    final raw = await _rpc('set_product_analytics_consent',
      {
        'p_consent': consent,
        if (consent) 'p_policy_version': productAnalyticsNoticeVersion,
      });
    _sameUser(user);
    if (raw is! Map || raw['consented'] != consent) {
      throw StateError('Privacy consent choice was not acknowledged.');
    }
    final state = await status();
    _sameUser(user);
    if (state.consented != consent) {
      throw StateError('Server privacy status did not confirm the change.');
    }
    return state;
  }

  /// Keyset pagination, no OFFSET gap, and repeated identity checks.
  /// A large export fails visibly instead of pretending 100 rows is complete.
  /// Caller can request individual pages directly for arbitrary record volume.
  Future<String> exportJson({int maximumRecords = 10000}) async {
    if (maximumRecords < 100 || maximumRecords > 100000) {
      throw ArgumentError.value(maximumRecords, 'maximumRecords');
    }
    final user = _requireUser();
    final events = <Map<String, dynamic>>[];
    String? beforeTime;
    String? beforeId;
    final seen = <String>{};

    while (true) {
      _sameUser(user);
      final result = await _rpc('export_my_product_events_page', {
        'p_before_received_at': beforeTime,
        'p_before_event_id': beforeId,
        'p_limit': 100,
      });
      _sameUser(user);
      if (result is! Map) {
        throw StateError('Product analytics export is unavailable.');
      }
      final page = Map<String, dynamic>.from(result);
      final rows = page['events'];
      final more = page['has_more'];
      if (rows is! List || more is! bool || rows.length > 100) {
        throw StateError('Product analytics export page is malformed.');
      }
      for (final item in rows) {
        if (item is! Map) {
          throw StateError('Product analytics export record is malformed.');
        }
        final row = Map<String, dynamic>.from(item);
        final id = row['event_id'];
        if (id is! String || !seen.add(id)) {
          throw StateError('Repeated or unidentifiable export record.');
        }
        events.add(row);
        if (events.length > maximumRecords) {
          throw StateError('Export exceeds in-app limit; use paginated export.');
        }
      }
      if (!more) break;
      final nextTime = page['next_before_received_at'];
      final nextId = page['next_before_event_id'];
      if (nextTime is! String || nextId is! String ||
          (nextTime == beforeTime && nextId == beforeId)) {
        throw StateError('Incomplete or repeated export cursor.');
      }
      beforeTime = nextTime;
      beforeId = nextId;
    }
    _sameUser(user);
    // The first answers the notice names. An export without them is not whole,
    // so a failure here fails the export.
    final answers = await _rpc('export_my_scored_answers', null);
    _sameUser(user);
    if (answers is! List) {
      throw StateError('Scored answers export is unavailable.');
    }
    final versions = await _rpc('export_my_lesson_versions', null);
    _sameUser(user);
    if (versions is! List) {
      throw StateError('Lesson versions export is unavailable.');
    }
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'learningapp-product-analytics-export',
      'schema_version': 3,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'events': events,
      'first_answers': answers,
      'lesson_versions': versions,
    });
  }
}
