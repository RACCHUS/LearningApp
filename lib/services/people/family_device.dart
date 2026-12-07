import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:learning_pwa/services/people/child_profile_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A step of family-device sign-in that did not work.
class FamilyDeviceProblem implements Exception {
  const FamilyDeviceProblem(this.code);

  /// `not_on_this_device`, `sign_in_lost` or `no_session`.
  final String code;

  @override
  String toString() => 'FamilyDeviceProblem($code)';
}

/// What family-device sign-in needs from Supabase Auth, so tests run without
/// a server.
abstract class FamilyAuth {
  String? get currentUserId;
  String? get currentRefreshToken;

  /// Fires whenever the session or its tokens change.
  Stream<void> get changes;

  /// Ends the current session on the server.
  Future<void> signOut();

  /// Starts a new guest sign-in and returns its account id.
  Future<String> signInAnonymously();

  /// Restores a stored sign-in from its refresh token.
  Future<void> restore(String refreshToken);
}

class SupabaseFamilyAuth implements FamilyAuth {
  SupabaseFamilyAuth(this._auth);

  final GoTrueClient _auth;

  @override
  String? get currentUserId => _auth.currentUser?.id;

  @override
  String? get currentRefreshToken => _auth.currentSession?.refreshToken;

  @override
  Stream<void> get changes => _auth.onAuthStateChange.map((_) {});

  @override
  Future<void> signOut() => _auth.signOut(scope: SignOutScope.local);

  @override
  Future<String> signInAnonymously() async {
    final res = await _auth.signInAnonymously();
    final id = res.user?.id;
    if (id == null) throw const FamilyDeviceProblem('no_session');
    return id;
  }

  @override
  Future<void> restore(String refreshToken) async {
    await _auth.setSession(refreshToken);
  }
}

/// A child's sign-in kept on this device.
@immutable
class StoredChild {
  const StoredChild({required this.childId, required this.name});

  final String childId;
  final String name;
}

/// Children's profiles on a family device (plan CP-1 §6).
///
/// The device keeps each child's sign-in (their own refresh token), one key
/// per child, current on every token refresh. Nothing about the parent's
/// sign-in is stored here: a parent gets back only by signing in again, so a
/// child cannot reach the parent's account or a sibling's profile.
class FamilyDevice {
  FamilyDevice({
    required FamilyAuth auth,
    required ChildProfileService service,
    Future<SharedPreferences> Function() preferences =
        SharedPreferences.getInstance,
  })  : _auth = auth,
        _service = service,
        _preferences = preferences;

  /// Followed by the child's account id. Listed in
  /// `LocalAccountData.accountKeyPrefixes`, so deleting one account removes
  /// only its own key.
  static const keyPrefix = 'family_device_child_v1.';

  final FamilyAuth _auth;
  final ChildProfileService _service;
  final Future<SharedPreferences> Function() _preferences;

  Future<Map<String, dynamic>?> _read(String childId) async {
    final prefs = await _preferences();
    final raw = prefs.getString('$keyPrefix$childId');
    if (raw == null) return null;
    try {
      final v = jsonDecode(raw);
      return v is Map ? Map<String, dynamic>.from(v) : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<StoredChild>> storedChildren() async {
    final prefs = await _preferences();
    final out = <StoredChild>[];
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(keyPrefix)) continue;
      final id = key.substring(keyPrefix.length);
      final v = await _read(id);
      if (v != null) out.add(StoredChild(childId: id, name: '${v['name'] ?? ''}'));
    }
    return out;
  }

  Future<bool> holds(String? childId) async =>
      childId != null && await _read(childId) != null;

  Future<void> _remember(String childId, String name, String token) async {
    final prefs = await _preferences();
    await prefs.setString('$keyPrefix$childId',
        jsonEncode({'name': name, 'refresh_token': token}));
  }

  Future<void> forget(String childId) async {
    final prefs = await _preferences();
    await prefs.remove('$keyPrefix$childId');
  }

  /// Saves the newest refresh token of a child signed in here. Called on every
  /// sign-in change; a stored token that was already used would fail later.
  Future<void> saveCurrent() async {
    final id = _auth.currentUserId;
    final token = _auth.currentRefreshToken;
    if (id == null || token == null) return;
    final v = await _read(id);
    if (v == null || v['refresh_token'] == token) return;
    await _remember(id, '${v['name'] ?? ''}', token);
  }

  StreamSubscription<void> keepCurrent() =>
      _auth.changes.listen((_) => unawaited(saveCurrent()));

  /// After a parent created a profile: signs the parent out, starts a guest
  /// sign-in, links it to the profile with the one-time code, and keeps it.
  /// On failure the new guest is signed out again.
  Future<void> startProfile({required String code, required String name}) async {
    await _auth.signOut();
    final childId = await _auth.signInAnonymously();
    try {
      final shown = await _service.claim(code);
      final token = _auth.currentRefreshToken;
      if (token == null) throw const FamilyDeviceProblem('no_session');
      await _remember(childId, shown.isEmpty ? name : shown, token);
    } catch (_) {
      await _auth.signOut();
      rethrow;
    }
  }

  /// Signs the parent out and restores the child's stored sign-in.
  Future<void> openProfile(String childId) async {
    final stored = await _read(childId);
    final token = stored?['refresh_token'];
    if (token is! String) throw const FamilyDeviceProblem('not_on_this_device');
    await _auth.signOut();
    try {
      await _auth.restore(token);
    } catch (_) {
      await forget(childId);
      throw const FamilyDeviceProblem('sign_in_lost');
    }
    await saveCurrent();
  }
}
