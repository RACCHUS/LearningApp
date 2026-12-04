import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/providers/product_telemetry_provider.dart';
import 'package:learning_pwa/providers/router_provider.dart';
import 'package:learning_pwa/screens/simulation/simulation_screen.dart';
import 'package:learning_pwa/services/analytics/product_telemetry.dart';
import 'package:learning_pwa/widgets/literacy/currency_atm_widget.dart';
import 'package:learning_pwa/widgets/software_learning/excel_upload_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Only what the simulation screen tells the telemetry, in order.
class _Telemetry implements ProductTelemetry {
  final heard = <String>[];

  @override
  void Function(String outcome) simulationStarted(String simulationId) {
    heard.add('started $simulationId');
    return (outcome) => heard.add('$outcome $simulationId');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Telemetry telemetry;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    telemetry = _Telemetry();
  });

  Future<void> open(WidgetTester tester, String id, {bool preview = true}) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [productTelemetryProvider.overrideWithValue(telemetry)],
        child: MaterialApp(
          home: SimulationScreen(
            simulationId: id,
            version: '1.0.0',
            previewEnabled: preview,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('finished, then closed: one ending', (tester) async {
    await open(tester, 'atm-withdrawal');
    expect(telemetry.heard, ['started atm-withdrawal']);
    tester
        .widget<CurrencyAtmWidget>(find.byType(CurrencyAtmWidget))
        .onAtmCompleted!();
    await tester.pumpWidget(const SizedBox());
    expect(telemetry.heard, [
      'started atm-withdrawal',
      'completed atm-withdrawal',
    ]);
  });

  testWidgets('closed before the end', (tester) async {
    await open(tester, 'networking-basics');
    await tester.pumpWidget(const SizedBox());
    expect(telemetry.heard, [
      'started networking-basics',
      'left networking-basics',
    ]);
  });

  testWidgets('a checked workbook finishes it, whatever the result', (
    tester,
  ) async {
    await open(tester, 'excel-budget-total-v1');
    final card = tester.state<ExcelUploadCardState>(find.byType(ExcelUploadCard));
    card.loadSyntheticPracticeFile(noSum: true);
    await tester.pump();
    await tester.tap(find.byKey(const Key('excel-submit-button')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(telemetry.heard.last, 'completed excel-budget-total-v1');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('switched off or unknown: nothing started', (tester) async {
    await open(tester, 'networking-basics', preview: false);
    await open(tester, 'no-such-simulation');
    await tester.pumpWidget(const SizedBox());
    expect(telemetry.heard, isEmpty);
  });

  testWidgets('a simulation that does not load is reported', (tester) async {
    var failed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: buildSimulationRoute(
          simulationId: 'networking-basics',
          version: '1.0.0',
          loader: () async => throw StateError('offline'),
          onLoadFailed: () => failed++,
        ),
      ),
    );
    await tester.pump();
    expect(failed, 1);
    expect(find.byKey(const Key('simulation-load-failure-return')), findsOneWidget);
  });
}
