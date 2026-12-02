import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/widgets/support/minor_amount.dart';
import 'package:learning_pwa/widgets/support/operating_costs_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One recorded call to the server.
typedef Call = ({String fn, Map<String, dynamic>? params});

void main() {
  Map<String, dynamic> entry(int id, {String note = 'yearly renewal'}) => {
    'id': id,
    'month': '2026-11',
    'category': 'domain',
    'amount_minor': 1200,
    'currency': 'usd',
    'note': note,
    'recorded_at': '2026-11-30T10:00:00+00:00',
  };

  /// Pumps the card. [answer] decides what each server call returns.
  Future<({List<Call> calls, List<int> changed})> pump(
    WidgetTester tester, {
    List<Map<String, dynamic>>? entries,
    int? total,
    int removed = 0,
    Future<dynamic> Function(String fn, Map<String, dynamic>? params)? answer,
  }) async {
    final calls = <Call>[];
    final changed = <int>[];
    final listed = entries ?? [entry(7)];
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OperatingCostsCard(
            now: () => DateTime.utc(2026, 12, 2),
            onChanged: () => changed.add(calls.length),
            rpc: (fn, [params]) async {
              calls.add((fn: fn, params: params));
              if (answer != null) {
                final custom = await answer(fn, params);
                if (custom != null) return custom;
              }
              if (fn == 'admin_list_operating_costs') {
                return {
                  'entries': listed,
                  'total': total ?? listed.length,
                  'removed': removed,
                };
              }
              return fn == 'admin_remove_operating_cost' ? true : entry(8);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return (calls: calls, changed: changed);
  }

  testWidgets('lists what was typed in and says nothing checks it', (
    tester,
  ) async {
    final r = await pump(tester, total: 60, removed: 2);
    expect(r.calls.single.fn, 'admin_list_operating_costs');
    expect(
      find.text('2026-11 · Domain · USD 12.00 · yearly renewal'),
      findsOneWidget,
    );
    expect(find.textContaining('Nothing checks these figures'), findsOneWidget);
    expect(find.text('Showing the newest 1 of 60.'), findsOneWidget);
    expect(find.text('Removed entries kept in the record: 2'), findsOneWidget);
    expect(r.changed, isEmpty);
  });

  testWidgets('an empty book says so', (tester) async {
    await pump(tester, entries: []);
    expect(find.text('No cost has been recorded.'), findsOneWidget);
    expect(find.textContaining('Showing the newest'), findsNothing);
    expect(find.textContaining('Removed entries'), findsNothing);
  });

  testWidgets('a refused list says it could not load', (tester) async {
    await pump(tester, answer: (fn, _) async => throw StateError('forbidden'));
    expect(find.text('Could not load recorded costs.'), findsOneWidget);
  });

  testWidgets('adding a cost sends cents, reloads, and tells the screen', (
    tester,
  ) async {
    final r = await pump(tester);
    await tester.tap(find.byKey(const Key('support-add-cost')));
    await tester.pumpAndSettle();
    // The form starts on the current month.
    expect(find.widgetWithText(TextField, '2026-12'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cost-amount')), '12.5');
    await tester.enterText(find.byKey(const Key('cost-currency')), 'eur');
    await tester.enterText(
      find.byKey(const Key('cost-note')),
      ' hosting bill ',
    );
    await tester.tap(find.byKey(const Key('cost-save')));
    await tester.pumpAndSettle();

    expect(r.calls.map((c) => c.fn), [
      'admin_list_operating_costs',
      'admin_record_operating_cost',
      'admin_list_operating_costs',
    ]);
    expect(r.calls[1].params, {
      'p_month': '2026-12',
      'p_category': 'hosting',
      'p_amount_minor': 1250,
      'p_currency': 'eur',
      'p_note': 'hosting bill',
    });
    expect(r.changed, hasLength(1));
    expect(find.text('Add a cost'), findsOneWidget); // the dialog has closed
  });

  testWidgets('the category chosen in the form is the one sent', (
    tester,
  ) async {
    final r = await pump(tester);
    await tester.tap(find.byKey(const Key('support-add-cost')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cost-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Advertising').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cost-amount')), '40');
    await tester.tap(find.byKey(const Key('cost-save')));
    await tester.pumpAndSettle();
    expect(r.calls[1].params?['p_category'], 'advertising');
    expect(r.calls[1].params?['p_amount_minor'], 4000);
  });

  testWidgets('a bad month, currency or amount is caught before any request', (
    tester,
  ) async {
    final r = await pump(tester);
    await tester.tap(find.byKey(const Key('support-add-cost')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('cost-amount')), '1,200.00');
    await tester.tap(find.byKey(const Key('cost-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('plain number above 0'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cost-amount')), '12');
    await tester.enterText(find.byKey(const Key('cost-month')), 'December');
    await tester.tap(find.byKey(const Key('cost-save')));
    await tester.pumpAndSettle();
    expect(find.text('Write the month like 2026-12.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cost-month')), '2026-12');
    await tester.enterText(find.byKey(const Key('cost-currency')), 'dollars');
    await tester.tap(find.byKey(const Key('cost-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('three letters'), findsWidgets);
    expect(find.byKey(const Key('cost-error')), findsOneWidget);

    expect(r.calls.map((c) => c.fn), ['admin_list_operating_costs']);
    expect(r.changed, isEmpty);
  });

  testWidgets('a refusal from the server is shown in its own words', (
    tester,
  ) async {
    final r = await pump(
      tester,
      answer: (fn, _) async => fn == 'admin_record_operating_cost'
          ? throw const PostgrestException(
              message: 'Month is too far in the future',
              code: '22023',
            )
          : null,
    );
    await tester.tap(find.byKey(const Key('support-add-cost')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cost-amount')), '5');
    await tester.tap(find.byKey(const Key('cost-save')));
    await tester.pumpAndSettle();
    expect(find.text('Month is too far in the future'), findsOneWidget);
    expect(find.byKey(const Key('cost-save')), findsOneWidget); // still open
    expect(r.changed, isEmpty);
  });

  testWidgets('removing needs a reason, then reloads and tells the screen', (
    tester,
  ) async {
    final r = await pump(tester);
    await tester.tap(find.byTooltip('Remove this entry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('kept in the record'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('cost-remove-reason')), 'oops');
    await tester.tap(find.byKey(const Key('cost-remove-confirm')));
    await tester.pumpAndSettle();
    expect(
      find.text('Give a reason of at least 8 characters.'),
      findsOneWidget,
    );
    expect(r.calls, hasLength(1));

    await tester.enterText(
      find.byKey(const Key('cost-remove-reason')),
      'typed the bill twice',
    );
    await tester.tap(find.byKey(const Key('cost-remove-confirm')));
    await tester.pumpAndSettle();
    expect(r.calls[1].fn, 'admin_remove_operating_cost');
    expect(r.calls[1].params, {'p_id': 7, 'p_reason': 'typed the bill twice'});
    expect(r.calls[2].fn, 'admin_list_operating_costs');
    expect(r.changed, hasLength(1));
  });

  testWidgets('an entry someone else already removed says so', (tester) async {
    final r = await pump(
      tester,
      answer: (fn, _) async =>
          fn == 'admin_remove_operating_cost' ? false : null,
    );
    await tester.tap(find.byTooltip('Remove this entry'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('cost-remove-reason')),
      'typed the bill twice',
    );
    await tester.tap(find.byKey(const Key('cost-remove-confirm')));
    await tester.pumpAndSettle();
    expect(find.textContaining('no longer there'), findsOneWidget);
    expect(r.changed, isEmpty);
  });

  testWidgets('keeping the entry sends nothing', (tester) async {
    final r = await pump(tester);
    await tester.tap(find.byTooltip('Remove this entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep it'));
    await tester.pumpAndSettle();
    expect(r.calls, hasLength(1));
    expect(r.changed, isEmpty);
  });

  test('amounts are read as cents, strictly', () {
    expect(parseMinorAmount('12', 'usd'), 1200);
    expect(parseMinorAmount(' 12.5 ', 'USD'), 1250);
    expect(parseMinorAmount('0.05', 'eur'), 5);
    expect(parseMinorAmount('500', 'jpy'), 500);
    for (final bad in [
      '',
      '0',
      '0.00',
      '-5',
      '1,200',
      '12.345',
      r'$12',
      '.5',
    ]) {
      expect(parseMinorAmount(bad, 'usd'), isNull, reason: bad);
    }
    expect(parseMinorAmount('500.5', 'jpy'), isNull);
  });

  test('an entry reads as month, category, amount and note', () {
    expect(
      describeOperatingCost(entry(1, note: '')),
      '2026-11 · Domain · USD 12.00',
    );
    expect(
      describeOperatingCost({...entry(1), 'category': 'new-kind'}),
      '2026-11 · new-kind · USD 12.00 · yearly renewal',
    );
  });
}
