import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/readiness/readiness_checklist.dart';

/// Reads the published readiness checklists (`get_readiness_checklists`).
/// The server returns an empty list while `learning.readiness_checklists`
/// is off.
class ReadinessChecklistService {
  ReadinessChecklistService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  Future<List<ReadinessChecklist>> load() async {
    final rows = await (_client ?? Supabase.instance.client).rpc('get_readiness_checklists');
    return [
      for (final row in (rows as List? ?? const []))
        if (row is Map) ReadinessChecklist.fromJson(Map<String, dynamic>.from(row)),
    ];
  }
}

/// Keeps a learner's checklist choices and ticks on this device only, per
/// account and goal. Nothing is sent to the server. Deleting an account
/// removes its keys ([keyPrefix] is listed in `LocalAccountData`).
class ReadinessChecklistStore {
  ReadinessChecklistStore({SharedPreferences? prefs}) : _prefs = prefs;

  static const keyPrefix = 'readiness_checklist_v1.';

  final SharedPreferences? _prefs;

  Future<SharedPreferences> _get() async => _prefs ?? await SharedPreferences.getInstance();

  static String storageKey(String learnerId, String targetId) => '$keyPrefix$learnerId.$targetId';

  Future<GoalChecklistState> load(String learnerId, String targetId) async {
    try {
      final raw = (await _get()).getString(storageKey(learnerId, targetId));
      if (raw == null || raw.isEmpty) return GoalChecklistState.empty;
      final decoded = jsonDecode(raw);
      if (decoded is Map) return GoalChecklistState.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {}
    return GoalChecklistState.empty;
  }

  Future<void> save(String learnerId, String targetId, GoalChecklistState state) async {
    try {
      await (await _get()).setString(storageKey(learnerId, targetId), jsonEncode(state.toJson()));
    } catch (_) {}
  }
}
