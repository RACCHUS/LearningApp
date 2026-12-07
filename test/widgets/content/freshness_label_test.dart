import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/content/content_freshness.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/widgets/content/freshness_label.dart';

class _FakeService extends ContentFreshnessService {
  _FakeService(this.rows);

  final Map<String, ContentFreshness> rows;
  int calls = 0;

  @override
  Future<Map<String, ContentFreshness>> load(FreshnessItemKind kind, List<String> keys) async {
    calls++;
    return {for (final k in keys) if (rows[k] != null) k: rows[k]!};
  }

  final reports = <String>[];
  FreshnessReportOutcome outcome = FreshnessReportOutcome.sent;

  @override
  Future<FreshnessReportOutcome> report(
    FreshnessReportTarget target,
    FreshnessReportReason reason, {
    String? note,
    String? link,
  }) async {
    reports.add('${target.kind}/${target.key}:${reason.wireName}:$note:$link');
    return outcome;
  }
}

FreshnessCheck _check({
  String kind = 'ai',
  String label = 'AI assistant',
  String result = 'confirmed',
  bool recorded = true,
}) =>
    FreshnessCheck(
      checkedAt: DateTime.utc(2026, 12, 6, 12),
      checkerKind: kind,
      checkerLabel: label,
      result: result,
      method: 'Compared each statement with the rule.',
      sources: [FreshnessSource(title: 'OSHA 29 CFR 1910.22', url: Uri.parse('https://www.osha.gov/x'))],
      comparisonRecorded: recorded,
    );

Widget _host(Widget child, {List<Override> overrides = const []}) => ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: Scaffold(body: Center(child: child))),
    );

void main() {
  group('wording', () {
    test('a current item says when, who and against what', () {
      final text = freshnessSummary(ContentFreshness(
        status: FreshnessStatus.current,
        checkBy: DateTime.utc(2027, 12, 31),
        lastCheck: _check(),
      ));
      expect(text, 'Checked 6 Dec 2026 by an AI assistant against OSHA 29 CFR 1910.22.');
    });

    test('an AI check is never presented as a person, and a person shows their role', () {
      expect(freshnessChecker(_check()), 'an AI assistant');
      expect(freshnessChecker(_check(kind: 'person', label: 'Site owner')), 'a person (site owner)');
      expect(freshnessChecker(_check(kind: 'automatic')), 'an automatic comparison');
    });

    test('a mark with no recorded comparison says so', () {
      final text = freshnessSummary(ContentFreshness(
        status: FreshnessStatus.current,
        lastCheck: _check(recorded: false),
      ));
      expect(text, contains('Marked as checked 6 Dec 2026 by an AI assistant'));
      expect(text, contains('was not recorded'));
    });

    test('overdue items stay readable and point to the official source', () {
      final text = freshnessSummary(ContentFreshness(
        status: FreshnessStatus.overdue,
        checkBy: DateTime.utc(2027, 1, 31),
        lastCheck: _check(),
      ));
      expect(text, startsWith('Due for a re-check since 31 Jan 2027.'));
      expect(text, contains('Shown so you still have it; confirm with the official source.'));
      final changed = freshnessSummary(const ContentFreshness(
        status: FreshnessStatus.overdue,
        sourceChanged: true,
      ));
      expect(changed, startsWith('The official source has changed since this was checked.'));
    });

    test('could not confirm and not checked', () {
      expect(
        freshnessSummary(ContentFreshness(status: FreshnessStatus.couldNotConfirm, lastCheck: _check(result: 'could_not_confirm'))),
        'We could not confirm this on 6 Dec 2026. Check the official source.',
      );
      expect(
        freshnessSummary(ContentFreshness(status: FreshnessStatus.notChecked, checkBy: DateTime.utc(2027, 6, 30))),
        'Not checked against its source yet. A check is due by 30 Jun 2027.',
      );
    });
  });

  group('status rules match the server read', () {
    final today = DateTime(2027, 2, 1);
    test('past or on the check-by date is overdue', () {
      expect(
        ContentFreshness.statusFor(today: today, checkedAt: DateTime.utc(2026, 12, 6), result: 'confirmed', checkBy: DateTime.utc(2027, 2, 1)),
        FreshnessStatus.overdue,
      );
      expect(
        ContentFreshness.statusFor(today: today, checkedAt: DateTime.utc(2026, 12, 6), result: 'confirmed', checkBy: DateTime.utc(2027, 2, 2)),
        FreshnessStatus.current,
      );
    });
    test('could not confirm wins; no check is not checked', () {
      expect(ContentFreshness.statusFor(today: today, result: 'could_not_confirm', checkBy: DateTime.utc(2020)), FreshnessStatus.couldNotConfirm);
      expect(ContentFreshness.statusFor(today: today, checkBy: DateTime.utc(2028)), FreshnessStatus.notChecked);
    });
  });

  test('a server row parses, and only https sources keep their link', () {
    final f = ContentFreshness.fromJson({
      'item_kind': 'official_link',
      'item_key': 'issuer/fl-dbpr',
      'status': 'overdue',
      'last_changed_at': '2026-10-01T00:00:00Z',
      'source_edition': 'revision 2',
      'check_by': '2027-04-01',
      'source_changed': false,
      'last_check': {
        'checked_at': '2026-10-01T00:00:00Z',
        'checker_kind': 'ai',
        'checker_label': 'AI assistant',
        'method': 'Opened the page.',
        'result': 'confirmed',
        'sources': [
          {'title': 'Florida DBPR', 'url': 'https://www2.myfloridalicense.com/'},
          {'title': 'Old page', 'url': 'http://example.com/'},
          {'url': 'https://no-title.example/'},
        ],
      },
    });
    expect(f.status, FreshnessStatus.overdue);
    expect(f.sourceEdition, 'revision 2');
    expect(f.checkBy, DateTime.parse('2027-04-01'));
    expect(f.lastCheck!.sources.map((s) => s.title), ['Florida DBPR', 'Old page']);
    expect(f.lastCheck!.sources[1].url, isNull);
    expect(f.officialUrl, Uri.parse('https://www2.myfloridalicense.com/'));
  });

  testWidgets('with the switch off nothing shows and the server is not asked', (tester) async {
    final service = _FakeService({'v1': const ContentFreshness(status: FreshnessStatus.current)});
    await tester.pumpWidget(_host(
      const Column(children: [
        ContentFreshnessLabel(kind: FreshnessItemKind.targetVersion, itemKey: 'v1'),
        SeedFaqFreshnessLabel(seedKey: 'seed-faq-013'),
      ]),
      overrides: [
        contentFreshnessLabelsEnabledProvider.overrideWithValue(false),
        contentFreshnessServiceProvider.overrideWithValue(service),
      ],
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('freshness-label')), findsNothing);
    expect(service.calls, 0);
  });

  testWidgets('with the switch on a server item shows its line and details', (tester) async {
    final service = _FakeService({
      'v1': ContentFreshness(
        status: FreshnessStatus.current,
        sourceEdition: '2026-R2',
        lastChangedAt: DateTime.utc(2026, 11, 14),
        checkBy: DateTime.utc(2027, 6, 30),
        lastCheck: _check(),
      ),
    });
    await tester.pumpWidget(_host(
      const ContentFreshnessLabel(kind: FreshnessItemKind.targetVersion, itemKey: 'v1'),
      overrides: [
        contentFreshnessLabelsEnabledProvider.overrideWithValue(true),
        contentFreshnessServiceProvider.overrideWithValue(service),
      ],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Checked 6 Dec 2026 by an AI assistant against OSHA 29 CFR 1910.22.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('freshness-label')));
    await tester.pumpAndSettle();
    expect(find.text('How this was checked'), findsOneWidget);
    expect(find.text('An AI assistant'), findsOneWidget);
    expect(find.text('Compared each statement with the rule.'), findsOneWidget);
    expect(find.text('OSHA 29 CFR 1910.22'), findsOneWidget);
    expect(find.text('2026-R2'), findsOneWidget);
    expect(find.text('30 Jun 2027'), findsOneWidget);
    expect(find.textContaining('A check is not a guarantee'), findsOneWidget);
  });

  testWidgets('a built-in FAQ answer past its check-by date stays, with a re-check note', (tester) async {
    await tester.pumpWidget(_host(
      const SeedFaqFreshnessLabel(seedKey: 'seed-faq-013'),
      overrides: [
        contentFreshnessLabelsEnabledProvider.overrideWithValue(true),
        freshnessTodayProvider.overrideWithValue(DateTime(2027, 4, 1)),
      ],
    ));
    expect(find.textContaining('Due for a re-check since 31 Mar 2027.'), findsOneWidget);
  });

  testWidgets('a checked built-in FAQ answer names its source', (tester) async {
    await tester.pumpWidget(_host(
      const SeedFaqFreshnessLabel(seedKey: 'seed-faq-013'),
      overrides: [
        contentFreshnessLabelsEnabledProvider.overrideWithValue(true),
        freshnessTodayProvider.overrideWithValue(DateTime(2026, 12, 8)),
      ],
    ));
    expect(
      find.text('Checked 6 Dec 2026 by an AI assistant against Rule 61G5-32.001, F.A.C. (Continuing Education).'),
      findsOneWidget,
    );
  });

  group('This looks out of date (FR-5)', () {
    Future<_FakeService> openDetails(
      WidgetTester tester, {
      bool reportsOn = true,
      bool canAddNote = false,
      Widget label = const SeedFaqFreshnessLabel(seedKey: 'seed-faq-013'),
      Map<String, ContentFreshness> rows = const {},
    }) async {
      tester.view.physicalSize = const Size(1000, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      final service = _FakeService(rows);
      await tester.pumpWidget(_host(label, overrides: [
        contentFreshnessLabelsEnabledProvider.overrideWithValue(true),
        contentFreshnessReportsEnabledProvider.overrideWithValue(reportsOn),
        freshnessReportCanAddNoteProvider.overrideWithValue(canAddNote),
        freshnessTodayProvider.overrideWithValue(DateTime(2026, 12, 8)),
        contentFreshnessServiceProvider.overrideWithValue(service),
      ]));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('freshness-label')));
      await tester.pumpAndSettle();
      return service;
    }

    testWidgets('with its switch off there is no report button', (tester) async {
      await openDetails(tester, reportsOn: false);
      expect(find.byKey(const Key('freshness-details')), findsOneWidget);
      expect(find.byKey(const Key('freshness-report')), findsNothing);
    });

    testWidgets('a guest sends a reason only, and the details close with a thank-you', (tester) async {
      final service = await openDetails(tester);
      await tester.tap(find.byKey(const Key('freshness-report')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('freshness-report-note')), findsNothing);
      expect(find.byKey(const Key('freshness-report-guest-note')), findsOneWidget);
      final send = find.byKey(const Key('freshness-report-send'));
      expect(tester.widget<FilledButton>(send).onPressed, isNull, reason: 'a reason is needed');
      await tester.tap(find.byKey(const Key('freshness-report-reason-source_differs')));
      await tester.pumpAndSettle();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(service.reports, ['seed_faq/seed-faq-013:source_differs:null:null']);
      expect(find.byKey(const Key('freshness-details')), findsNothing);
      expect(find.text('Thanks. It is on the list to be checked.'), findsOneWidget);
    });

    testWidgets('a signed-in learner can add a note and an https link', (tester) async {
      final service = await openDetails(
        tester,
        canAddNote: true,
        label: const ContentFreshnessLabel(kind: FreshnessItemKind.officialLink, itemKey: 'fl/board'),
        rows: {'fl/board': ContentFreshness(status: FreshnessStatus.current, lastCheck: _check())},
      );
      await tester.tap(find.byKey(const Key('freshness-report')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('freshness-report-reason-link_broken')));
      await tester.enterText(find.byKey(const Key('freshness-report-note')), '  The page moved.  ');
      await tester.enterText(find.byKey(const Key('freshness-report-link')), 'http://example.org/new');
      await tester.pumpAndSettle();
      expect(find.text('Use a link that starts with https://'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('freshness-report-send'))).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('freshness-report-link')), 'https://example.org/new');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('freshness-report-send')));
      await tester.pumpAndSettle();
      expect(service.reports, ['official_link/fl/board:link_broken:The page moved.:https://example.org/new']);
    });

    testWidgets('too many reports in a day get a plain answer', (tester) async {
      final service = await openDetails(tester);
      service.outcome = FreshnessReportOutcome.rateLimited;
      await tester.tap(find.byKey(const Key('freshness-report')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('freshness-report-reason-other')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('freshness-report-send')));
      await tester.pumpAndSettle();
      expect(find.text('You have sent a lot of reports today. Please try again tomorrow.'), findsOneWidget);
    });

    testWidgets('cancelling sends nothing', (tester) async {
      final service = await openDetails(tester);
      await tester.tap(find.byKey(const Key('freshness-report')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(service.reports, isEmpty);
      expect(find.byKey(const Key('freshness-details')), findsOneWidget);
    });
  });

  testWidgets('without a ProviderScope the label shows nothing instead of failing', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: SeedFaqFreshnessLabel(seedKey: 'seed-faq-013')),
    ));
    expect(find.byKey(const Key('freshness-label')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
