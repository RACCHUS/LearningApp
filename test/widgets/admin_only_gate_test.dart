import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/services/governance/moderation_service.dart';
import 'package:learning_pwa/widgets/governance/admin_only_gate.dart';

import '../test_helpers/fake_supabase_client.dart';

/// Stands in for an admin screen: counts how many times it was built, which
/// is when its own data requests would start.
class _Probe extends StatefulWidget {
  const _Probe({required this.onBuilt});

  final VoidCallback onBuilt;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> {
  @override
  void initState() {
    super.initState();
    widget.onBuilt();
  }

  @override
  Widget build(BuildContext context) =>
      const Text('admin screen', key: Key('probe_screen'));
}

/// A moderation service whose admin answer the test controls.
class _FakeAdmin extends ModerationService {
  _FakeAdmin(this._answer);

  final Future<bool> Function() _answer;

  @override
  Future<bool> isAdmin() => _answer();
}

void main() {
  Future<int> pump(
    WidgetTester tester, {
    required ModerationService moderation,
  }) async {
    var built = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AdminOnlyGate(
          title: 'Coverage matrix',
          moderation: moderation,
          child: _Probe(onBuilt: () => built++),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return built;
  }

  testWidgets(
    'a guest makes no is_admin call, is refused and the screen is not built',
    (tester) async {
      // No user is signed in, so the service must answer without the server.
      final client = FakeSupabaseClient();
      var adminCalls = 0;
      client.rpcHandler = (fn, {params}) {
        if (fn == 'is_admin') adminCalls++;
        return true;
      };
      final built = await pump(
        tester,
        moderation: ModerationService(supabase: client),
      );
      expect(adminCalls, 0, reason: 'a guest must not reach is_admin');
      expect(built, 0, reason: 'no data request may start for a guest');
      expect(find.byKey(const Key('admin_gate_denied')), findsOneWidget);
      expect(find.text('Admins only.'), findsOneWidget);
      expect(find.byKey(const Key('probe_screen')), findsNothing);
      expect(find.text('Coverage matrix'), findsOneWidget);
    },
  );

  testWidgets('a failed access check counts as not admin', (tester) async {
    final built = await pump(
      tester,
      moderation: _FakeAdmin(() => Future.error(StateError('offline'))),
    );
    expect(built, 0);
    expect(find.byKey(const Key('admin_gate_denied')), findsOneWidget);
  });

  testWidgets('while the check is pending, nothing is built', (tester) async {
    final answer = Completer<bool>();
    var built = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AdminOnlyGate(
          title: 'Schools',
          moderation: _FakeAdmin(() => answer.future),
          child: _Probe(onBuilt: () => built++),
        ),
      ),
    );
    await tester.pump();
    expect(built, 0);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    answer.complete(false);
    await tester.pumpAndSettle();
    expect(built, 0);
    expect(find.text('Admins only.'), findsOneWidget);
  });

  testWidgets('an admin gets the screen, built once', (tester) async {
    final built = await pump(
      tester,
      moderation: _FakeAdmin(() => Future.value(true)),
    );
    expect(built, 1);
    expect(find.byKey(const Key('probe_screen')), findsOneWidget);
    expect(find.byKey(const Key('admin_gate_denied')), findsNothing);
  });
}
