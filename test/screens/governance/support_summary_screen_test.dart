import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/screens/governance/support_summary_screen.dart';

void main() {
  Map<String, dynamic> summary({bool empty = false, bool on = true}) => {
    'switch_on': on,
    'payment_page_set': on,
    'months': empty
        ? <Map<String, dynamic>>[]
        : [
            {
              'month': '2026-11',
              'currency': 'usd',
              'payments': 2,
              'gross_minor': 3500,
              'refunded_minor': 700,
              'dispute_withdrawn_minor': 2500,
              'dispute_reinstated_minor': 2500,
              'net_before_fees_minor': 2800,
            },
            {
              'month': '2026-11',
              'currency': 'jpy',
              'payments': 1,
              'gross_minor': 500,
              'refunded_minor': 0,
              'dispute_withdrawn_minor': 0,
              'dispute_reinstated_minor': 0,
              'net_before_fees_minor': 500,
            },
          ],
    'costs': empty
        ? <Map<String, dynamic>>[]
        : [
            {'month': '2026-11', 'currency': 'usd', 'cost_minor': 1200},
            {'month': '2026-10', 'currency': 'usd', 'cost_minor': 4000},
          ],
    'recurring': {'started': empty ? 0 : 3, 'cancelled': empty ? 0 : 1},
    'test_events': empty ? 0 : 4,
    'last_event_at': empty ? null : '2026-11-28T12:00:00+00:00',
    'not_recorded': [
      {'measure': 'Processor fees', 'reason': 'not in the provider events'},
    ],
  };

  Future<List<String>> pump(
    WidgetTester tester, {
    bool empty = false,
    bool on = true,
    bool fails = false,
  }) async {
    final calls = <String>[];
    // Tall enough for every section: the list builds only what is on screen.
    tester.view.physicalSize = const Size(900, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: SupportSummaryScreen(
          rpc: (fn, [params]) async {
            calls.add(fn);
            if (fails) throw StateError('forbidden');
            if (fn == 'admin_list_operating_costs') {
              return {'entries': <dynamic>[], 'total': 0, 'removed': 0};
            }
            return summary(empty: empty, on: on);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return calls;
  }

  testWidgets('shows a month with refunds, disputes, costs and what is left', (
    tester,
  ) async {
    final calls = await pump(tester);
    expect(calls, ['admin_support_summary', 'admin_list_operating_costs']);
    expect(find.text('2026-11 · USD'), findsOneWidget);
    expect(find.text('Payments: 2, USD 35.00'), findsOneWidget);
    expect(find.text('Refunded: USD 7.00'), findsOneWidget);
    expect(
      find.text('Disputes: USD 25.00 taken back, USD 25.00 returned'),
      findsOneWidget,
    );
    expect(find.text('Net before fees: USD 28.00'), findsOneWidget);
    expect(find.text('Recorded costs: USD 12.00'), findsOneWidget);
    expect(
      find.text('Net before fees, less recorded costs: USD 16.00'),
      findsOneWidget,
    );
  });

  testWidgets('keeps currencies apart and shows whole-unit currencies whole', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('2026-11 · JPY'), findsOneWidget);
    expect(find.text('Payments: 1, JPY 500'), findsOneWidget);
  });

  testWidgets('a month with only costs shows a loss, not nothing', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('2026-10 · USD'), findsOneWidget);
    expect(
      find.text('Net before fees, less recorded costs: USD -40.00'),
      findsOneWidget,
    );
  });

  testWidgets('says fees are missing and counts test events apart', (
    tester,
  ) async {
    await pump(tester);
    expect(
      find.textContaining('no figure here is what reached the bank'),
      findsOneWidget,
    );
    expect(
      find.text('Processor fees: not in the provider events'),
      findsOneWidget,
    );
    expect(
      find.text('Test-mode events (never counted as money): 4'),
      findsOneWidget,
    );
    expect(find.text('Started: 3'), findsOneWidget);
    expect(find.text('Cancelled: 1'), findsOneWidget);
    expect(find.textContaining('does not cancel anyone'), findsOneWidget);
  });

  testWidgets('switched off with nothing recorded says exactly that', (
    tester,
  ) async {
    await pump(tester, empty: true, on: false);
    expect(
      find.textContaining('Voluntary support is switched off'),
      findsOneWidget,
    );
    expect(find.text('No payment page is set.'), findsOneWidget);
    expect(find.text('No live event has been recorded.'), findsOneWidget);
    expect(find.text('Nothing has been recorded.'), findsOneWidget);
    expect(find.textContaining('Test-mode events'), findsNothing);
  });

  testWidgets(
    'recording a cost reloads the totals without blanking the screen',
    (tester) async {
      final calls = await pump(tester);
      await tester.tap(find.byKey(const Key('support-add-cost')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('cost-amount')), '12');
      await tester.tap(find.byKey(const Key('cost-save')));
      // One frame after the save: the totals are reloading behind the page.
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
      expect(calls.sublist(2), [
        'admin_record_operating_cost',
        'admin_list_operating_costs',
        'admin_support_summary',
      ]);
      expect(find.text('2026-11 · USD'), findsOneWidget);
    },
  );

  testWidgets('a refusal from the server says who may read it', (tester) async {
    await pump(tester, fails: true);
    expect(find.textContaining('Admins only'), findsOneWidget);
  });

  test('money formats minor units', () {
    expect(formatMinorAmount(2800, 'usd'), 'USD 28.00');
    expect(formatMinorAmount(5, 'eur'), 'EUR 0.05');
    expect(formatMinorAmount(-4000, 'usd'), 'USD -40.00');
    expect(formatMinorAmount(500, 'JPY'), 'JPY 500');
  });
}
