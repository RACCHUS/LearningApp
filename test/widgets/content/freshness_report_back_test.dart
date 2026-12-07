import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/content/content_freshness.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/screens/settings/freshness_reports_screen.dart';
import 'package:learning_pwa/widgets/content/freshness_report_back.dart';

class _FakeStore extends FreshnessReportStore {
  _FakeStore({this.saved = const [], Set<String>? told})
    : toldKeys = told ?? {};

  final List<String> saved;
  final Set<String> toldKeys;

  @override
  Future<List<String>> ids() async => saved;

  @override
  Future<Set<String>> told() async => {...toldKeys};

  @override
  Future<void> markTold(Iterable<String> keys) async => toldKeys.addAll(keys);
}

class _FakeService extends ContentFreshnessService {
  _FakeService(this.reports);

  final List<MyFreshnessReport> reports;
  int reads = 0;

  @override
  Future<List<MyFreshnessReport>> myReports(List<String> ids) async {
    reads++;
    return reports;
  }
}

MyFreshnessReport _report({
  String id = 'r1',
  String outcome = 'confirmed',
  String? checker = 'ai',
  String kind = 'target_version',
  String key = 'v1',
}) => MyFreshnessReport.fromJson({
  'report_id': id,
  'item_kind': kind,
  'item_key': key,
  'label': 'NCLEX-RN (2026)',
  'reason': 'source_differs',
  'reported_at': '2026-12-07T10:00:00Z',
  'outcome': outcome,
  'outcome_at': outcome == 'waiting' ? null : '2026-12-09T10:00:00Z',
  'checker_kind': checker,
  'checker_label': 'AI assistant (Claude)',
});

void main() {
  group('wording', () {
    test('each answer is said in plain words, with when and who', () {
      expect(
        freshnessReportAnswer(_report()),
        'Checked: still correct, 9 Dec 2026, by an AI assistant.',
      );
      expect(
        freshnessReportAnswer(_report(outcome: 'changed', checker: 'person')),
        'Updated, 9 Dec 2026, by a person. The page now shows the corrected version.',
      );
      expect(
        freshnessReportAnswer(_report(outcome: 'could_not_confirm')),
        "We couldn't confirm it, 9 Dec 2026, by an AI assistant. It stays on the list to be checked again.",
      );
      expect(
        freshnessReportAnswer(_report(outcome: 'dismissed', checker: 'person')),
        'Looked at: no change needed, 9 Dec 2026, by a person.',
      );
      expect(
        freshnessReportAnswer(_report(outcome: 'waiting', checker: null)),
        'Waiting to be checked.',
      );
    });

    test('an unknown answer from the server reads as waiting', () {
      final r = _report(outcome: 'something_new');
      expect(r.result, FreshnessReportResult.waiting);
      expect(r.answered, isFalse);
    });

    test('the one-time message names one item, or counts several', () {
      expect(freshnessReportBackMessage(const []), isNull);
      expect(
        freshnessReportBackMessage([_report()]),
        'You reported "NCLEX-RN (2026)". Checked: still correct.',
      );
      expect(
        freshnessReportBackMessage([_report(), _report(id: 'r2')]),
        '2 things you reported have been looked at.',
      );
    });

    test('a new answer to the same report is told again', () {
      expect(_report().tellKey, isNot(_report(outcome: 'changed').tellKey));
    });
  });

  group('one-time message', () {
    Widget host(_FakeStore store, _FakeService service, {bool on = true}) =>
        ProviderScope(
          overrides: [
            contentFreshnessReportsEnabledProvider.overrideWithValue(on),
            freshnessReportStoreProvider.overrideWithValue(store),
            contentFreshnessServiceProvider.overrideWithValue(service),
          ],
          child: const MaterialApp(
            home: FreshnessReportBack(child: Scaffold(body: Text('app'))),
          ),
        );

    testWidgets('an answer to a report from this device is told once', (
      tester,
    ) async {
      final store = _FakeStore(saved: ['r1']);
      final service = _FakeService([_report()]);
      await tester.pumpWidget(host(store, service));
      await tester.pumpAndSettle();
      expect(
        find.text('You reported "NCLEX-RN (2026)". Checked: still correct.'),
        findsOneWidget,
      );
      expect(find.text('See'), findsOneWidget);
      expect(store.toldKeys, {'r1:confirmed'});

      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(host(store, service));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('freshness-report-back')),
        findsNothing,
        reason: 'already told',
      );
    });

    testWidgets('a report still waiting is not announced', (tester) async {
      final store = _FakeStore(saved: ['r1']);
      await tester.pumpWidget(
        host(store, _FakeService([_report(outcome: 'waiting', checker: null)])),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('freshness-report-back')), findsNothing);
    });

    testWidgets('a device that sent nothing does not ask', (tester) async {
      final service = _FakeService([_report()]);
      await tester.pumpWidget(host(_FakeStore(), service));
      await tester.pumpAndSettle();
      expect(service.reads, 0);
    });

    testWidgets('with the switch off nothing is asked', (tester) async {
      final service = _FakeService([_report()]);
      await tester.pumpWidget(
        host(_FakeStore(saved: ['r1']), service, on: false),
      );
      await tester.pumpAndSettle();
      expect(service.reads, 0);
    });
  });

  group('details sheet line', () {
    Widget host(
      List<MyFreshnessReport> reports,
      FreshnessReportTarget target,
    ) => ProviderScope(
      overrides: [
        myFreshnessReportsProvider.overrideWith((ref) async => reports),
      ],
      child: MaterialApp(
        home: Scaffold(body: FreshnessYourReportLine(target: target)),
      ),
    );

    testWidgets('says what happened to the learner\'s report on this item', (
      tester,
    ) async {
      await tester.pumpWidget(
        host([_report()], const FreshnessReportTarget('target_version', 'v1')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'You reported this on 7 Dec 2026. Checked: still correct, 9 Dec 2026, by an AI assistant.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows nothing for an item the learner did not report', (
      tester,
    ) async {
      await tester.pumpWidget(
        host([_report()], const FreshnessReportTarget('target_version', 'v2')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('freshness-your-report')), findsNothing);
    });
  });

  group('Things you reported', () {
    Widget host(List<MyFreshnessReport> reports, _FakeStore store) =>
        ProviderScope(
          overrides: [
            myFreshnessReportsProvider.overrideWith((ref) async => reports),
            freshnessReportStoreProvider.overrideWithValue(store),
          ],
          child: const MaterialApp(home: FreshnessReportsScreen()),
        );

    testWidgets('lists each report with its answer and marks answers as told', (
      tester,
    ) async {
      final store = _FakeStore();
      await tester.pumpWidget(
        host([
          _report(),
          _report(id: 'r2', outcome: 'waiting', checker: null),
        ], store),
      );
      await tester.pumpAndSettle();
      expect(find.text('NCLEX-RN (2026)'), findsNWidgets(2));
      expect(
        find.textContaining(
          'Reported 7 Dec 2026: the official source says something different',
        ),
        findsNWidgets(2),
      );
      expect(
        find.textContaining(
          'Checked: still correct, 9 Dec 2026, by an AI assistant.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Waiting to be checked.'), findsOneWidget);
      expect(store.toldKeys, {'r1:confirmed'});
    });

    testWidgets('says so when there is nothing yet', (tester) async {
      await tester.pumpWidget(host(const [], _FakeStore()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('freshness-reports-empty')), findsOneWidget);
    });
  });
}
