import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/widgets/governance/admin_only_gate.dart';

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

void main() {
  Future<int> pump(
    WidgetTester tester, {
    required Future<bool> Function() check,
  }) async {
    var built = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AdminOnlyGate(
          title: 'Coverage matrix',
          check: check,
          child: _Probe(onBuilt: () => built++),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return built;
  }

  testWidgets('a guest is refused and the admin screen is never built', (
    tester,
  ) async {
    final built = await pump(tester, check: () async => false);
    expect(built, 0, reason: 'no data request may start for a guest');
    expect(find.byKey(const Key('admin_gate_denied')), findsOneWidget);
    expect(find.text('Admins only.'), findsOneWidget);
    expect(find.byKey(const Key('probe_screen')), findsNothing);
    expect(find.text('Coverage matrix'), findsOneWidget);
  });

  testWidgets('a failed access check counts as not admin', (tester) async {
    final built = await pump(
      tester,
      check: () async => throw StateError('offline'),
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
          check: () => answer.future,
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
  });

  testWidgets('an admin gets the screen, built once', (tester) async {
    final built = await pump(tester, check: () async => true);
    expect(built, 1);
    expect(find.byKey(const Key('probe_screen')), findsOneWidget);
    expect(find.byKey(const Key('admin_gate_denied')), findsNothing);
  });
}
