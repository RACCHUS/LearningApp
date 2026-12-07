import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/people/child_profile_service.dart';
import 'package:learning_pwa/services/people/family_device.dart';
import 'package:learning_pwa/services/people/people_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _parent = 'aaaaaaaa-0000-4000-8000-000000000001';
const _child = 'cccccccc-0000-4000-8000-000000000001';

/// Supabase Auth on one device: one current session at a time.
class FakeFamilyAuth implements FamilyAuth {
  FakeFamilyAuth({this.userId = _parent, this.token = 'parent-1'});

  String? userId;
  String? token;
  final revoked = <String>[];
  final restored = <String>[];
  final _changes = StreamController<void>.broadcast();
  bool failRestore = false;

  @override
  String? get currentUserId => userId;
  @override
  String? get currentRefreshToken => token;
  @override
  Stream<void> get changes => _changes.stream;

  void refresh(String next) {
    token = next;
    _changes.add(null);
  }

  @override
  Future<void> signOut() async {
    if (token != null) revoked.add(token!);
    userId = null;
    token = null;
    _changes.add(null);
  }

  @override
  Future<String> signInAnonymously() async {
    userId = _child;
    token = 'child-1';
    _changes.add(null);
    return _child;
  }

  @override
  Future<void> restore(String refreshToken) async {
    if (failRestore) throw Exception('invalid refresh token');
    restored.add(refreshToken);
    userId = _child;
    token = '$refreshToken+';
    _changes.add(null);
  }
}

void main() {
  late FakeFamilyAuth auth;
  late List<String> claims;
  late FamilyDevice device;

  FamilyDevice build({Object? Function(String code)? claim}) => FamilyDevice(
        auth: auth,
        service: ChildProfileService.withRpc((fn, params) async {
          if (fn != 'claim_child_profile') return null;
          final code = params!['p_code'] as String;
          claims.add(code);
          return claim != null ? claim(code) : {'display_name': 'Ana'};
        }),
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    auth = FakeFamilyAuth();
    claims = [];
    device = build();
  });

  test('starting a profile signs the parent out, claims and keeps only the child',
      () async {
    await device.startProfile(code: 'one-time', name: 'Ana');

    expect(auth.revoked, ['parent-1']);
    expect(claims, ['one-time']);
    expect(auth.currentUserId, _child);
    final stored = await device.storedChildren();
    expect(stored.single.childId, _child);
    expect(stored.single.name, 'Ana');
    final prefs = await SharedPreferences.getInstance();
    final all = prefs.getKeys().map((k) => '$k=${prefs.get(k)}').join(' ');
    expect(all, isNot(contains('parent-1')),
        reason: "the parent's sign-in is never stored");
  });

  test('a refused claim signs the new guest out again and keeps nothing',
      () async {
    device = build(claim: (_) => throw const PeopleProblem('invalid_code'));
    await expectLater(device.startProfile(code: 'bad', name: 'Ana'),
        throwsA(isA<PeopleProblem>()));
    expect(auth.currentUserId, isNull);
    expect(await device.storedChildren(), isEmpty);
  });

  test("every token refresh of a child's session is kept", () async {
    await device.startProfile(code: 'one-time', name: 'Ana');
    final sub = device.keepCurrent();
    auth.refresh('child-2');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('${FamilyDevice.keyPrefix}$_child'), contains('child-2'));
    await sub.cancel();
  });

  test("a parent's session is never saved by the refresh listener", () async {
    final sub = device.keepCurrent();
    auth.refresh('parent-2');
    await Future<void>.delayed(Duration.zero);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
    await sub.cancel();
  });

  test('opening a stored profile signs the parent out and restores the child',
      () async {
    SharedPreferences.setMockInitialValues({
      '${FamilyDevice.keyPrefix}$_child': '{"name":"Ana","refresh_token":"child-7"}',
    });
    await device.openProfile(_child);
    expect(auth.revoked, ['parent-1']);
    expect(auth.restored, ['child-7']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('${FamilyDevice.keyPrefix}$_child'), contains('child-7+'));
  });

  test('a profile that is not on this device cannot be opened', () async {
    await expectLater(device.openProfile(_child),
        throwsA(isA<FamilyDeviceProblem>()
            .having((p) => p.code, 'code', 'not_on_this_device')));
    expect(auth.revoked, isEmpty, reason: 'the parent stays signed in');
  });

  test('a lost sign-in is forgotten', () async {
    SharedPreferences.setMockInitialValues({
      '${FamilyDevice.keyPrefix}$_child': '{"name":"Ana","refresh_token":"old"}',
    });
    auth.failRestore = true;
    await expectLater(device.openProfile(_child),
        throwsA(isA<FamilyDeviceProblem>().having((p) => p.code, 'code', 'sign_in_lost')));
    expect(await device.storedChildren(), isEmpty);
  });
}
