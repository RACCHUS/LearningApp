import 'dart:convert';
import 'dart:math';

import 'package:learning_pwa/models/goal_finder/saved_plan.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Your plans (figure-it-out plan §14), in this browser only: one
/// SharedPreferences key per owner (the account, or "guest" with no
/// account). There is no server table and no sync. [keyPrefix] is listed in
/// `LocalAccountData`, so Delete my account removes them.
class SavedPlanStore {
  SavedPlanStore(this.owner, {SharedPreferences? prefs}) : _prefs = prefs;

  static const keyPrefix = 'goal_finder_plans_v1.';

  /// The owner when nobody is signed in.
  static const guestOwner = 'guest';

  /// Plenty for trying a few ideas; the oldest go first past it.
  static const maxPlans = 20;

  final String owner;
  final SharedPreferences? _prefs;
  static final _random = Random();

  static String storageKey(String owner) => '$keyPrefix$owner';

  Future<SharedPreferences> _get() async =>
      _prefs ?? await SharedPreferences.getInstance();

  /// Newest first. Unreadable entries are left out.
  Future<List<SavedPlan>> list() async {
    try {
      final raw = (await _get()).getString(storageKey(owner));
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final plans = [
        for (final p in decoded)
          if (SavedPlan.fromJson(p) case final plan?) plan,
      ]..sort((a, b) => b.savedAt.compareTo(a.savedAt));
      return plans;
    } catch (_) {
      return const [];
    }
  }

  Future<SavedPlan?> get(String id) async {
    for (final p in await list()) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> _write(List<SavedPlan> plans) async {
    final prefs = await _get();
    if (plans.isEmpty) {
      await prefs.remove(storageKey(owner));
    } else {
      await prefs.setString(
        storageKey(owner),
        jsonEncode([for (final p in plans) p.toJson()]),
      );
    }
  }

  /// Adds [plan] (empty id) or replaces the one with its id. Returns the id.
  Future<String> save(SavedPlan plan) async {
    final plans = [...await list()];
    final id = plan.id.isEmpty ? _newId() : plan.id;
    final stored = plan.id.isEmpty ? plan.withId(id) : plan;
    final at = plans.indexWhere((p) => p.id == id);
    if (at < 0) {
      plans.insert(0, stored);
    } else {
      plans[at] = stored;
    }
    plans.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    await _write(plans.take(maxPlans).toList());
    return id;
  }

  Future<void> delete(String id) async =>
      _write([...await list()]..removeWhere((p) => p.id == id));

  static String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${_random.nextInt(1 << 30).toRadixString(36)}';
}
