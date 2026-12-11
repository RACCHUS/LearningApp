import 'dart:convert';

import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// What this browser remembers about Ask us to add this, per owner (the
/// account, or "guest" with no account): which needs were asked from here,
/// so the button says "Asked", and which answers were already told.
/// [keyPrefix] is listed in `LocalAccountData`, so Delete my account
/// removes it. Nothing here goes to the server.
class GoalRequestStore {
  GoalRequestStore(this.owner, {SharedPreferences? prefs}) : _prefs = prefs;

  static const keyPrefix = 'goal_finder_requests_v1.';
  static const maxEntries = 100;

  final String owner;
  final SharedPreferences? _prefs;

  static String storageKey(String owner) => '$keyPrefix$owner';

  Future<SharedPreferences> _get() async =>
      _prefs ?? await SharedPreferences.getInstance();

  Future<({List<String> asked, List<String> told})> _read() async {
    try {
      final raw = (await _get()).getString(storageKey(owner));
      if (raw == null || raw.isEmpty) {
        return (asked: <String>[], told: <String>[]);
      }
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return (
        asked: [for (final a in (j['asked'] as List? ?? const [])) '$a'],
        told: [for (final t in (j['told'] as List? ?? const [])) '$t'],
      );
    } catch (_) {
      return (asked: <String>[], told: <String>[]);
    }
  }

  Future<void> _write(List<String> asked, List<String> told) async {
    try {
      await (await _get()).setString(
        storageKey(owner),
        jsonEncode({
          'asked': asked.take(maxEntries).toList(),
          'told': told.take(maxEntries).toList(),
        }),
      );
    } catch (_) {}
  }

  Future<Set<String>> asked() async => (await _read()).asked.toSet();

  Future<void> rememberAsked(String needId) async {
    final s = await _read();
    await _write([needId, ...s.asked.where((a) => a != needId)], s.told);
  }

  Future<Set<String>> told() async => (await _read()).told.toSet();

  Future<void> markTold(Iterable<String> keys) async {
    final s = await _read();
    final fresh = keys.toSet();
    await _write(s.asked, [
      ...fresh,
      ...s.told.where((t) => !fresh.contains(t)),
    ]);
  }
}

/// Calls the four learner-facing RPCs of migration 20261213520000. Every
/// one is gated on the server by `content.goal_finder_requests`; the app
/// also skips the calls while the switch is off.
class GoalRequestService {
  GoalRequestService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  SupabaseClient get _db => _client ?? Supabase.instance.client;

  Future<GoalRequestOutcome> ask(GoalNeed need) async {
    if (!need.sendable) return GoalRequestOutcome.failed;
    try {
      final res = await _db.rpc(
        'ask_us_to_add_this',
        params: {
          'p_words': need.words,
          'p_need_kind': need.kind.wire,
          'p_need_key': need.key,
          'p_path': need.path,
        },
      );
      return res is Map && res['status'] == 'already_sent'
          ? GoalRequestOutcome.alreadySent
          : GoalRequestOutcome.sent;
    } on PostgrestException catch (e) {
      if (e.code == '54000') return GoalRequestOutcome.rateLimited;
      if (e.code == '42501') return GoalRequestOutcome.off;
      return GoalRequestOutcome.failed;
    } catch (_) {
      return GoalRequestOutcome.failed;
    }
  }

  Future<List<MyGoalRequest>> mine() async {
    final rows = await _db.rpc('get_my_goal_finder_requests');
    return [
      for (final row in (rows as List? ?? const []))
        if (row is Map) MyGoalRequest.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  Future<List<GoalMadeLink>> madeFor(GoalNeed need) async {
    final rows = await _db.rpc(
      'get_goal_finder_made_for',
      params: {
        'p_need_kind': need.kind.wire,
        'p_need_key': need.key,
        'p_words': need.kind == GoalNeedKind.search ? need.words : null,
      },
    );
    return GoalMadeLink.listFromJson(rows);
  }

  // Owner (admin) only; the server checks the role.

  Future<List<GoalNeedReview>> review() async {
    final rows = await _db.rpc('get_goal_finder_request_review');
    return [
      for (final row in (rows as List? ?? const []))
        if (row is Map) GoalNeedReview.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  Future<void> decide(String needId, GoalRequestStatus status) => _db.rpc(
    'decide_goal_finder_need',
    params: {'p_need_id': needId, 'p_status': status.wire},
  );

  Future<void> link(String needId, String kind, String ref) => _db.rpc(
    'link_goal_finder_need',
    params: {'p_need_id': needId, 'p_link_kind': kind, 'p_link_ref': ref},
  );

  Future<void> unlink(String linkId) =>
      _db.rpc('unlink_goal_finder_need', params: {'p_link_id': linkId});
}
