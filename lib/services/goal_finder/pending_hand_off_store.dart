import 'dart:convert';

import 'package:learning_pwa/models/goal_finder/pending_hand_off.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The pending hand-off (figure-it-out plan §4.3), in this browser only:
/// at most one per owner (the account, or "guest" with no account), in one
/// SharedPreferences key. No server table and no sync. [keyPrefix] is
/// listed in `LocalAccountData`, so Delete my account removes it.
class PendingHandOffStore {
  PendingHandOffStore(this.owner, {SharedPreferences? prefs}) : _prefs = prefs;

  static const keyPrefix = 'goal_finder_hand_off_v1.';

  final String owner;
  final SharedPreferences? _prefs;

  static String storageKey(String owner) => '$keyPrefix$owner';

  Future<SharedPreferences> _get() async =>
      _prefs ?? await SharedPreferences.getInstance();

  Future<PendingHandOff?> read() async {
    try {
      final raw = (await _get()).getString(storageKey(owner));
      if (raw == null || raw.isEmpty) return null;
      return PendingHandOff.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  /// Replaces any earlier one: only the latest trip out is remembered.
  Future<void> write(PendingHandOff pending) async =>
      (await _get()).setString(storageKey(owner), jsonEncode(pending.toJson()));

  Future<void> clear() async => (await _get()).remove(storageKey(owner));
}
