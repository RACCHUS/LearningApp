import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/simulation_activity.dart';
import 'package:learning_pwa/services/analytics/feature_failures.dart';
import 'package:learning_pwa/services/analytics/product_analytics_privacy_service.dart';
import 'package:learning_pwa/services/analytics/product_event.dart';
import 'package:learning_pwa/widgets/analytics/official_link.dart';

/// The newest migration whose text contains [marker].
String _latestMigrationWith(String marker) {
  final files = Directory('supabase/migrations')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.sql'))
      .toList()
    ..sort((a, b) => b.path.compareTo(a.path));
  for (final file in files) {
    final sql = file.readAsStringSync();
    if (sql.contains(marker)) return sql;
  }
  throw StateError('No migration contains "$marker"');
}

void main() {
  test('the app and the server accept the same events, keys and values', () {
    final sql = _latestMigrationWith(
        'FUNCTION analytics.product_event_value_allowed(');
    final server = <String, Set<String>>{};
    // WHEN 'event.key' THEN  p_value = ANY (ARRAY['a', 'b'])  or a pattern.
    final rule = RegExp(r"WHEN '([a-z_]+\.[a-z_]+)' THEN\s+p_value ([^\n]+)");
    for (final match in rule.allMatches(sql)) {
      final body = match[2]!;
      server[match[1]!] = body.startsWith('~')
          ? ProductEvent.anyResourceId
          : RegExp(r"'([^']+)'").allMatches(body).map((m) => m[1]!).toSet();
    }
    final client = {
      for (final MapEntry(key: kind, value: keys)
          in ProductEvent.allowedValues.entries)
        for (final MapEntry(:key, value: values) in keys.entries)
          '${kind.wireName}.$key': values,
    };
    expect(server, client);
    expect(ProductEvent.allowedValues.keys.toSet(),
        ProductEventKind.values.toSet());
  });

  test('the app shows the notice version the server approves', () {
    final sql = _latestMigrationWith('SET approved_policy_version =');
    final approved =
        RegExp(r"SET approved_policy_version = '([^']+)'").firstMatch(sql)![1];
    expect(productAnalyticsNoticeVersion, approved);
  });

  test('every link kind and feature name is an accepted value', () {
    expect(
      OfficialLinkKind.values.map((k) => k.wireName).toSet(),
      ProductEvent.allowedValues[ProductEventKind.externalResourceClicked]![
          'provider_category'],
    );
    expect(
      ObservedFeature.values.map((f) => f.wireName).toSet(),
      ProductEvent
          .allowedValues[ProductEventKind.featureErrorObserved]!['feature'],
    );
  });

  test('every simulation in the app can be recorded, and no other', () {
    for (final kind in [
      ProductEventKind.simulationStarted,
      ProductEventKind.simulationEnded,
    ]) {
      expect(
        ProductEvent.allowedValues[kind]!['simulation_id'],
        SimulationActivityRegistry.activities.keys.toSet(),
      );
    }
  });

  test('a typed word or a missing key is refused before it is stored', () {
    ProductEvent make(ProductEventKind kind, Map<String, String> dimensions) =>
        ProductEvent(
          eventId: 'a1060000-0000-4000-8000-000000000001',
          sessionId: 'a1060000-0000-4000-8000-000000000002',
          kind: kind,
          occurredAt: DateTime.utc(2026),
          dimensions: dimensions,
        );
    const search = ProductEventKind.resourceSearchSubmitted;
    make(search, {'source_type': 'library', 'result_band': 'none'});
    expect(() => make(search, {'source_type': 'library', 'result_band': 'sad'}),
        throwsArgumentError);
    expect(() => make(search, {'source_type': 'library'}), throwsArgumentError);
    expect(
        () => make(ProductEventKind.externalResourceClicked, {
              'resource_id': 'https://example.org/page?x=1',
              'provider_category': 'issuer',
            }),
        throwsArgumentError);
  });
}
