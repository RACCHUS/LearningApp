import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/pathways/pay_and_demand.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/pay_and_demand_provider.dart';
import 'package:learning_pwa/services/pathways/pay_and_demand_service.dart';
import 'package:learning_pwa/widgets/pathways/pay_and_demand_card.dart';

const _wages = {
  'release_id': 7,
  'label': 'May 2025',
  'reference_year': 2025,
  'released_on': '2026-05-15',
  'check_by': '2027-04-08',
  'source_url': 'https://www.bls.gov/oes/current/oes_nat.htm',
};
const _projections = {
  'release_id': 8,
  'label': '2025-35',
  'released_on': '2026-08-27',
  'check_by': '2027-09-01',
  'source_url': 'https://www.bls.gov/emp/',
};

/// Answers like `get_pay_and_demand`, recording each call.
class FakePay {
  FakePay({this.payHidden = false});

  final bool payHidden;
  final calls = <List<String>>[];

  Future<PayPage> call(List<String> codes) async {
    calls.add(codes);
    return PayPage.fromJson({
      'wages': payHidden ? null : _wages,
      'projections': _projections,
      'pay_hidden': payHidden,
      'items': [
        for (final c in codes)
          if (c == '15-1252')
            {
              'code': c,
              'annual_median': payHidden ? null : 135980,
              'pay_group_code': null,
              'openings_thousands': 129.2,
            }
          else if (c == '31-1122')
            {
              'code': c,
              'annual_median': payHidden ? null : 34900,
              'pay_group_code': payHidden ? null : '31-1120',
              'openings_thousands': null,
            }
          else if (c == '45-3031')
            {
              'code': c,
              'annual_median': null,
              'pay_group_code': null,
              'openings_thousands': 0.0,
            },
      ],
    });
  }
}

Future<void> pump(
  WidgetTester tester,
  Widget child, {
  bool on = true,
  bool childProfile = false,
  FakePay? fake,
}) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final service = PayAndDemandService(fetch: (fake ?? FakePay()).call);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        payAndDemandSwitchProvider.overrideWithValue(on),
        contentFreshnessLabelsEnabledProvider.overrideWithValue(false),
        isChildProfileProvider.overrideWithValue(childProfile),
        payAndDemandServiceProvider.overrideWithValue(service),
      ],
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('the words', () {
    test('the fixed sentence is the plan\'s, word for word', () {
      expect(
        PayTexts.notAPromise,
        'What employers list and what the job usually pays. Not a promise of a job or a wage.',
      );
    });

    test('a figure says what it is, where, the year and the source', () {
      final r = PayRelease.fromJson(_wages)!;
      expect(
        PayTexts.payWhat(r),
        'National median wage, United States, May 2025.',
      );
      expect(
        PayTexts.paySource(r),
        'Source: U.S. Bureau of Labor Statistics, Occupational Employment and Wage Statistics. '
        'As of May 2025, published 15 May 2026.',
      );
      expect(
        PayTexts.payLine(135980, r),
        'Typical pay: \$135,980 a year (US median, May 2025, BLS)',
      );
      final p = PayRelease.fromJson(_projections)!;
      expect(
        PayTexts.openingsWhat(p),
        'Projected average openings a year, United States, 2025–35.',
      );
      expect(
        PayTexts.openingsLine(10.5, p),
        'Job openings: about 10,500 a year (US projection, 2025–35, BLS)',
      );
      expect(PayTexts.openingsValue(0), 'Fewer than 50 a year');
    });

    test('no word says what a learner will earn', () {
      final r = PayRelease.fromJson(_wages)!;
      final p = PayRelease.fromJson(_projections)!;
      final all = [
        PayTexts.heading,
        PayTexts.notAPromise,
        PayTexts.payLabel,
        PayTexts.openingsLabel,
        PayTexts.payNone,
        PayTexts.payWhat(r),
        PayTexts.paySource(r),
        PayTexts.payLine(1, r),
        PayTexts.payGroup('31-1120'),
        PayTexts.openingsWhat(p),
        PayTexts.openingsSource(p),
        PayTexts.openingsLine(1, p),
      ].join(' ').toLowerCase();
      for (final word in [
        'you will',
        "you'll",
        'will earn',
        'you earn',
        'your pay',
        'guarantee',
      ]) {
        expect(all.contains(word), isFalse, reason: word);
      }
    });

    test('a page hides pay when the server says so', () {
      final page = PayPage.fromJson({
        'wages': _wages,
        'projections': _projections,
        'pay_hidden': true,
        'items': [
          {
            'code': '15-1252',
            'annual_median': 135980,
            'openings_thousands': 129.2,
          },
        ],
      });
      final facts = page.factsFor('15-1252.00');
      expect(facts.code, '15-1252');
      expect(facts.hasPay, isFalse);
      expect(facts.annualMedian, isNull);
      expect(facts.wages, isNull);
      expect(facts.hasOpenings, isTrue);
    });
  });

  group('the service', () {
    test(
      'lookups in one frame go together, 50 at most, each job once',
      () async {
        final fake = FakePay();
        final service = PayAndDemandService(fetch: fake.call);
        final codes = [
          for (var i = 0; i < 60; i++) '11-${(1000 + i).toString()}',
        ];
        final results = await Future.wait([
          for (final c in codes) service.lookup(c),
          service.lookup('11-1000.00'),
        ]);
        expect(results, hasLength(61));
        expect(fake.calls.map((c) => c.length), [50, 10]);
        await service.lookup('11-1001');
        expect(fake.calls, hasLength(2), reason: 'answers are kept');
      },
    );

    test('a failed call is asked again next time', () async {
      var fail = true;
      final service = PayAndDemandService(
        fetch: (codes) async {
          if (fail) throw Exception('offline');
          return PayPage.empty;
        },
      );
      await expectLater(service.lookup('15-1252'), throwsException);
      fail = false;
      expect((await service.lookup('15-1252')).isEmpty, isTrue);
    });
  });

  group('the job page card', () {
    testWidgets(
      'shows pay and openings, each with what, source and the fixed sentence',
      (tester) async {
        await pump(
          tester,
          const PayAndDemandCard(occupationCode: '15-1252.00'),
        );
        expect(find.text(PayTexts.heading), findsOneWidget);
        expect(find.text('\$135,980 a year'), findsOneWidget);
        expect(
          find.text('National median wage, United States, May 2025.'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Occupational Employment and Wage Statistics. As of May 2025',
          ),
          findsOneWidget,
        );
        expect(find.text('About 129,200 a year'), findsOneWidget);
        expect(
          find.textContaining('Employment Projections 2025–35'),
          findsOneWidget,
        );
        expect(find.text(PayTexts.notAPromise), findsOneWidget);
      },
    );

    testWidgets('a job BLS reports in a group says so', (tester) async {
      await pump(tester, const PayAndDemandCard(occupationCode: '31-1122'));
      expect(find.text('\$34,900 a year'), findsOneWidget);
      expect(find.text(PayTexts.payGroup('31-1120')), findsOneWidget);
      expect(find.text(PayTexts.openingsLabel), findsNothing);
    });

    testWidgets('a job with no pay figure says BLS publishes none', (
      tester,
    ) async {
      await pump(tester, const PayAndDemandCard(occupationCode: '45-3031'));
      expect(find.text(PayTexts.payNone), findsOneWidget);
      expect(find.text('Fewer than 50 a year'), findsOneWidget);
    });

    testWidgets('never under 18: a teen sees openings and no pay at all', (
      tester,
    ) async {
      await pump(
        tester,
        const PayAndDemandCard(occupationCode: '15-1252'),
        fake: FakePay(payHidden: true),
      );
      expect(find.text('About 129,200 a year'), findsOneWidget);
      expect(find.textContaining('\$'), findsNothing);
      expect(find.text(PayTexts.payLabel), findsNothing);
      expect(
        find.text(PayTexts.payNone),
        findsNothing,
        reason: 'hidden pay is not "no figure"',
      );
    });

    testWidgets('off: nothing shows and nothing is asked', (tester) async {
      final fake = FakePay();
      await pump(
        tester,
        const PayAndDemandCard(occupationCode: '15-1252'),
        on: false,
        fake: fake,
      );
      expect(find.byKey(const Key('pay-and-demand-card')), findsNothing);
      expect(fake.calls, isEmpty, reason: 'off costs nothing');
    });

    testWidgets('a child\'s profile: nothing shows and nothing is asked', (
      tester,
    ) async {
      final fake = FakePay();
      await pump(
        tester,
        const PayAndDemandCard(occupationCode: '15-1252'),
        childProfile: true,
        fake: fake,
      );
      expect(find.byKey(const Key('pay-and-demand-card')), findsNothing);
      expect(fake.calls, isEmpty);
    });
  });

  group('the job card lines', () {
    testWidgets('name what, year and source, then the fixed sentence', (
      tester,
    ) async {
      final fake = FakePay();
      await pump(
        tester,
        const Column(
          children: [
            PayAndDemandLines(occupationCode: '15-1252.00'),
            PayAndDemandLines(occupationCode: '31-1122'),
            PayAndDemandLines(occupationCode: '99-9999'),
          ],
        ),
        fake: fake,
      );
      expect(
        find.text('Typical pay: \$135,980 a year (US median, May 2025, BLS)'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Job openings: about 129,200 a year (US projection, 2025–35, BLS)',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Typical pay: \$34,900 a year (US median, May 2025, BLS)'),
        findsOneWidget,
      );
      expect(
        find.text(PayTexts.notAPromise),
        findsNWidgets(2),
        reason: 'a job with no figure shows nothing',
      );
      expect(fake.calls, hasLength(1), reason: 'one call for the whole list');
    });

    testWidgets('a teen sees no pay line', (tester) async {
      await pump(
        tester,
        const PayAndDemandLines(occupationCode: '15-1252'),
        fake: FakePay(payHidden: true),
      );
      expect(find.textContaining('Typical pay'), findsNothing);
      expect(find.textContaining('Job openings'), findsOneWidget);
    });
  });
}
