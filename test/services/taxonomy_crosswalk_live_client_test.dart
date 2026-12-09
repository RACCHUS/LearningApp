import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learning_pwa/services/taxonomy/taxonomy_crosswalk_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// With a live client the taxonomy lookups never substitute offline samples.
/// They used to: on live, an Electricians page (47-2111) with no linked goals
/// listed "B.S. in Computer Science" and "Software Engineer Career Path", and
/// a failed request looked like real data.
void main() {
  TaxonomyCrosswalkService serviceAnswering(int status, Object? body) {
    final client = SupabaseClient(
      'http://localhost:9',
      'anon-key',
      httpClient: MockClient(
        (req) async => http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json'},
          request: req,
        ),
      ),
    );
    return TaxonomyCrosswalkService(supabaseClient: client);
  }

  // Every lookup that used to fall back to samples, plus the two single-row
  // lookups that used to turn a failure into "not found".
  final lookups = <String, Future<Object?> Function(TaxonomyCrosswalkService)>{
    'getCatalogClusters': (s) => s.getCatalogClusters(),
    'getFields': (s) => s.getFields(),
    'getExternalClassificationNodes': (s) => s.getExternalClassificationNodes(),
    'getExternalClassificationByCode': (s) =>
        s.getExternalClassificationByCode('11.0701'),
    'getOccupationNodes': (s) => s.getOccupationNodes(),
    'getOccupationByCode': (s) => s.getOccupationByCode('15-1252'),
    'getFieldBySlug': (s) => s.getFieldBySlug('computer-sciences'),
    'getTargetOccupations': (s) => s.getTargetOccupations('t-1'),
    'getTargetsForOccupation': (s) => s.getTargetsForOccupation('47-2111'),
    'getCipCrosswalksForOccupation': (s) =>
        s.getCipCrosswalksForOccupation('47-2111'),
    'getOccupationsForCip': (s) => s.getOccupationsForCip('11.0701'),
  };

  group('an empty live answer stays empty (no samples)', () {
    for (final entry in lookups.entries) {
      test(entry.key, () async {
        final single =
            entry.key.endsWith('ByCode') || entry.key.endsWith('BySlug');
        // maybeSingle() asks for one object and gets 406/empty for no row;
        // PostgREST answers a list for the others.
        final service = single
            ? serviceAnswering(200, null)
            : serviceAnswering(200, <Object>[]);
        final result = await entry.value(service);
        if (single) {
          expect(result, isNull);
        } else {
          expect(result, isA<List<Object?>>());
          expect(result as List<Object?>, isEmpty);
        }
      });
    }
  });

  group('a failed live request is an error, not sample data', () {
    for (final entry in lookups.entries) {
      test(entry.key, () async {
        final service = serviceAnswering(500, {'message': 'boom'});
        await expectLater(
          entry.value(service),
          throwsA(isA<PostgrestException>()),
        );
      });
    }

    test('searchTaxonomy surfaces the failure', () async {
      final service = serviceAnswering(500, {'message': 'boom'});
      await expectLater(
        service.searchTaxonomy(query: 'nurse'),
        throwsA(isA<PostgrestException>()),
      );
    });
  });

  group('offline samples (no client) are still served', () {
    final offline = TaxonomyCrosswalkService(supabaseClient: null);

    test('targets for a sample occupation', () async {
      final targets = await offline.getTargetsForOccupation('15-1252');
      expect(targets.map((t) => t.targetSlug), contains('bs-computer-science'));
    });

    test('an occupation outside the samples gets no targets', () async {
      expect(await offline.getTargetsForOccupation('47-2111'), isEmpty);
    });

    test('clusters and CIP nodes', () async {
      expect(await offline.getCatalogClusters(), isNotEmpty);
      expect(await offline.getExternalClassificationNodes(), isNotEmpty);
    });
  });
}
