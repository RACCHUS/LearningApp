import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/people/people_screen.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';

import '../../support/fake_people_server.dart';

/// Answers the site switch snapshot from a script: `null` is a read that
/// cannot reach the server (an expired sign-in being refreshed on a cold
/// start), anything else is the server's answer.
class _ScriptedSwitches extends SiteFeatureService {
  _ScriptedSwitches(this.script);

  final List<Map<String, SiteFeatureSetting>?> script;
  int reads = 0;
  bool _failed = false;

  @override
  bool get lastPublicSnapshotFailed => _failed;

  @override
  Future<Map<String, SiteFeatureSetting>> loadPublicSnapshot() async {
    final answer = script[reads < script.length ? reads : script.length - 1];
    reads += 1;
    _failed = answer == null;
    return answer ?? const {};
  }
}

const _on = {
  SiteFeatureKeys.peopleManagerMode:
      SiteFeatureSetting(enabled: true, maturity: 'experimental', revision: 1),
};

/// Manager mode read straight from the snapshot, as in a release build (the
/// test build keeps the runtime source off, so the real provider is fixed).
final _switchFromSnapshot = peopleFeatureEnabledProvider.overrideWith((ref) =>
    ref
        .watch(siteFeatureSnapshotProvider)
        .valueOrNull?[SiteFeatureKeys.peopleManagerMode]
        ?.enabled ??
    false);

Widget _app(_ScriptedSwitches switches) {
  final server =
      FakePeopleServer({'get_my_people': (_) => {'age': 'adult', 'groups': [], 'notes': []}});
  return peopleApp([
    ...peopleOverrides(server, enabledOverride: _switchFromSnapshot),
    siteFeatureServiceProvider.overrideWithValue(switches),
  ], const PeopleScreen());
}

void main() {
  testWidgets(
      'a failed first switch read is tried again, and People opens without a refresh',
      (tester) async {
    final switches = _ScriptedSwitches([null, _on]);
    await tester.pumpWidget(_app(switches));
    await tester.pump();

    // The first read failed: not "isn't available", but a wait.
    expect(find.byKey(const ValueKey('people-off')), findsNothing);
    expect(find.byKey(const ValueKey('people-switches-loading')), findsOneWidget);

    await tester.pump(siteFeatureSnapshotRetryDelays.first);
    await tester.pumpAndSettle();
    expect(switches.reads, 2);
    expect(find.byKey(const ValueKey('people-switches-loading')), findsNothing);
    expect(find.byKey(const ValueKey('people-off')), findsNothing);
    expect(find.byKey(const ValueKey('people-start-group')), findsOneWidget);
  });

  testWidgets('People waits while the first switch read is still on its way',
      (tester) async {
    final switches = _ScriptedSwitches([_on]);
    await tester.pumpWidget(_app(switches));
    // First frame, before the read has answered.
    expect(find.byKey(const ValueKey('people-off')), findsNothing);
    expect(find.byKey(const ValueKey('people-switches-loading')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('people-start-group')), findsOneWidget);
  });

  testWidgets('a switch that is really off still says so', (tester) async {
    final switches = _ScriptedSwitches([const {}]);
    await tester.pumpWidget(_app(switches));
    await tester.pumpAndSettle();
    expect(switches.reads, 1);
    expect(find.byKey(const ValueKey('people-off')), findsOneWidget);
  });

  testWidgets('when every retry fails, People says it is not available',
      (tester) async {
    final switches = _ScriptedSwitches([null]);
    await tester.pumpWidget(_app(switches));
    await tester.pump();
    for (final delay in siteFeatureSnapshotRetryDelays) {
      expect(find.byKey(const ValueKey('people-switches-loading')), findsOneWidget);
      await tester.pump(delay);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(switches.reads, siteFeatureSnapshotRetryDelays.length + 1);
    expect(find.byKey(const ValueKey('people-off')), findsOneWidget);
    // No more reads are scheduled.
    await tester.pump(const Duration(minutes: 5));
    expect(switches.reads, siteFeatureSnapshotRetryDelays.length + 1);
  });

  test('a read that reaches the server resets the retries', () async {
    final switches = _ScriptedSwitches([null, _on]);
    final container = ProviderContainer(overrides: [
      siteFeatureServiceProvider.overrideWithValue(switches),
    ]);
    addTearDown(container.dispose);
    final sub = container.listen(siteFeatureSnapshotProvider, (_, __) {});
    addTearDown(sub.close);
    expect(await container.read(siteFeatureSnapshotProvider.future), isEmpty);
    expect(container.read(siteFeatureSnapshotPendingProvider), isTrue);
    expect(container.read(siteFeatureSnapshotRetriesProvider).made, 1);
    await Future<void>.delayed(
        siteFeatureSnapshotRetryDelays.first + const Duration(milliseconds: 50));
    final snapshot = await container.read(siteFeatureSnapshotProvider.future);
    expect(snapshot[SiteFeatureKeys.peopleManagerMode]?.enabled, isTrue);
    expect(container.read(siteFeatureSnapshotPendingProvider), isFalse);
    expect(container.read(siteFeatureSnapshotRetriesProvider).made, 0);
  });
}
