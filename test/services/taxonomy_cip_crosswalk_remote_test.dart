import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:learning_pwa/services/taxonomy/taxonomy_crosswalk_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The occupation page's "Crosswalked Educational Programs" card and the CIP
/// sheet's occupation list read the CIP-to-SOC base tables. They used to ask
/// `v_field_occupation_mappings` for a `classification_title` column that the
/// view never had (PostgREST 400), then showed the offline sample "Computer
/// Science 11.0701" for every occupation.
void main() {
  late List<Uri> requests;

  TaxonomyCrosswalkService serviceAnswering(int status, Object body) {
    requests = [];
    final client = SupabaseClient(
      'http://localhost:9',
      'anon-key',
      httpClient: MockClient((req) async {
        requests.add(req.url);
        return http.Response(
          jsonEncode(body),
          status,
          headers: {'content-type': 'application/json'},
          request: req,
        );
      }),
    );
    return TaxonomyCrosswalkService(supabaseClient: client);
  }

  Map<String, Object?> row(
    String cip,
    String cipTitle, {
    String occ = '29-1141',
    String occTitle = 'Registered Nurses',
  }) => {
    'mapping_kind': 'official_qualitative',
    'classification': {'code': cip, 'title': cipTitle, 'system': 'cip'},
    'occupation': {
      'id': 'occ-$occ',
      'code': occ,
      'title': occTitle,
      'level': 'detailed_occupation',
      'job_zone': 3,
    },
  };

  group('getCipCrosswalksForOccupation (live client)', () {
    test(
      'reads the base tables with real CIP titles, never the view',
      () async {
        final service = serviceAnswering(200, [
          row('51.3801', 'Registered Nursing/Registered Nurse.'),
          row('51.3808', 'Nursing Science.'),
          row('51.3801', 'Registered Nursing/Registered Nurse.'),
        ]);

        final cips = await service.getCipCrosswalksForOccupation('29-1141.00');

        expect(cips.map((c) => c.code), ['51.3801', '51.3808']);
        expect(cips.first.title, 'Registered Nursing/Registered Nurse');
        expect(cips.any((c) => c.code == '11.0701'), isFalse);

        final uri = requests.single;
        expect(
          uri.path,
          '/rest/v1/external_classification_occupation_mappings',
        );
        expect(uri.toString(), isNot(contains('v_field_occupation_mappings')));
        expect(uri.toString(), isNot(contains('classification_title')));
        expect(
          uri.queryParameters['select'],
          TaxonomyCrosswalkService.cipOccupationMappingSelect.replaceAll(
            ' ',
            '',
          ),
        );
        expect(
          uri.queryParameters['occupation.code'],
          'in.("29-1141.00","29-1141")',
        );
        expect(uri.queryParameters['classification.system'], 'eq.cip');
      },
    );

    test('an empty answer stays empty (no Computer Science sample)', () async {
      final service = serviceAnswering(200, []);
      expect(await service.getCipCrosswalksForOccupation('29-1141'), isEmpty);
    });

    test('a failed request is an error, not the offline sample', () async {
      final service = serviceAnswering(400, {
        'code': '42703',
        'message': 'column does not exist',
      });
      await expectLater(
        service.getCipCrosswalksForOccupation('29-1141'),
        throwsA(isA<PostgrestException>()),
      );
    });
  });

  group('getOccupationsForCip (live client)', () {
    test('filters on the embedded CIP code and dedupes occupations', () async {
      final service = serviceAnswering(200, [
        row('51.3801', 'Registered Nursing/Registered Nurse.'),
        row('51.3801', 'Registered Nursing/Registered Nurse.'),
        row(
          '51.3801',
          'Registered Nursing/Registered Nurse.',
          occ: '25-1072',
          occTitle: 'Nursing Instructors and Teachers, Postsecondary',
        ),
      ]);

      final occs = await service.getOccupationsForCip('51.3801');

      expect(occs.map((o) => o.occupationCode), ['25-1072', '29-1141']);
      expect(
        occs.last.classificationTitle,
        'Registered Nursing/Registered Nurse',
      );
      expect(occs.last.jobZone, 3);
      final uri = requests.single;
      expect(uri.path, '/rest/v1/external_classification_occupation_mappings');
      expect(uri.queryParameters['classification.code'], 'eq.51.3801');
    });

    test('a failed request is an error, not the offline sample', () async {
      final service = serviceAnswering(500, {'message': 'boom'});
      await expectLater(
        service.getOccupationsForCip('51.3801'),
        throwsA(isA<PostgrestException>()),
      );
    });
  });

  group('offline samples', () {
    final offline = TaxonomyCrosswalkService(supabaseClient: null);

    test('an occupation outside the samples gets no programs', () async {
      expect(await offline.getCipCrosswalksForOccupation('29-1141'), isEmpty);
    });

    test('a CIP code outside the samples gets no occupations', () async {
      expect(await offline.getOccupationsForCip('51.3801'), isEmpty);
    });
  });
}
