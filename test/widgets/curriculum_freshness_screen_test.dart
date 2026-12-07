import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/screens/governance/curriculum_freshness_screen.dart';

void main() {
  Map<String, dynamic> data({bool withItem = true}) => {
    'versions': [
      {'target_slug': 'open-openstax-prealgebra-1e', 'target_title': 'Prealgebra (open textbook)',
       'version_code': 'OPENSTAX-EB2E29D-R3', 'volatility_class': 'V0', 'review_by': '2029-11-21', 'source_pin': 'eb2e29d'},
      {'target_slug': 'clep-algebra', 'target_title': 'CLEP Algebra', 'version_code': 'v1',
       'volatility_class': null, 'review_by': null, 'source_pin': null},
    ],
    'open_items': [
      if (withItem)
        {'id': 'i1', 'target_slug': 'open-openstax-prealgebra-1e', 'version_code': 'OPENSTAX-EB2E29D-R3',
         'reason': 'source_changed', 'detail': 'Pinned eb2e29d, publisher now f00d123'},
    ],
  };

  testWidgets('shows link items with their reason, reports and result, and checked links', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
      home: CurriculumFreshnessScreen(
        load: () async => {
          'versions': const [],
          'open_items': [
            {'id': 'l1', 'item_kind': 'official_link', 'item_key': 'ns/board',
             'label': 'Example Licence (Example Board)', 'reason': 'link_broken',
             'detail': 'https://example.org/ did not answer: HTTP 404', 'report_count': 1,
             'last_result': 'could_not_confirm'},
            {'id': 'l2', 'item_kind': 'license_pathway', 'item_key': 'p1',
             'label': 'Nursing checklist (revision 2)', 'reason': 'learner_report',
             'detail': 'The official source says something different', 'report_count': 3,
             'reports': [
               {'reason': 'source_differs', 'note': 'Fees changed in 2027', 'link': 'https://example.org/fees',
                'reporter_kind': 'signed_in', 'created_at': '2026-12-07T10:00:00Z'},
               {'reason': 'link_broken', 'note': null, 'link': null,
                'reporter_kind': 'visitor', 'created_at': '2026-12-06T10:00:00Z'},
             ]},
          ],
          'checked_items': [
            {'item_kind': 'official_link', 'item_key': 'ns/board',
             'label': 'Example Licence (Example Board)', 'check_by': '2027-04-12'},
          ],
        },
        loadDecisions: () async => const [],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Link not answering: Example Licence (Example Board)'), findsOneWidget);
    expect(find.textContaining('HTTP 404 · Last check: could not confirm'), findsOneWidget);
    expect(find.text('Reported by learners: Nursing checklist (revision 2)'), findsOneWidget);
    expect(find.textContaining('· 3 reports'), findsOneWidget);
    expect(find.textContaining('• 2026-12-07 Signed-in learner: official source differs "Fees changed in 2027" <https://example.org/fees>'),
        findsOneWidget);
    expect(find.textContaining('• 2026-12-06 Visitor: link does not work'), findsOneWidget);
    expect(find.text('Official links, licence steps and exam rules (1)'), findsOneWidget);
    expect(find.text('Official link · check by 2027-04-12'), findsOneWidget);
  });

  testWidgets('shows the queue and the versions, and resolves an item', (tester) async {
    var withItem = true;
    final resolved = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: CurriculumFreshnessScreen(
        load: () async => data(withItem: withItem),
        resolve: (id, status) async {
          resolved.add('$id:$status');
          withItem = false;
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Needs attention (1)'), findsOneWidget);
    expect(find.textContaining('Source changed: open-openstax-prealgebra-1e'), findsOneWidget);
    expect(find.textContaining('V0 · review by 2029-11-21 · source eb2e29d'), findsOneWidget);
    expect(find.textContaining('No freshness set'), findsOneWidget);

    await tester.tap(find.text('Resolved'));
    await tester.pumpAndSettle();
    expect(resolved, ['i1:resolved']);
    expect(find.text('Needs attention (0)'), findsOneWidget);
    expect(find.text('Nothing due.'), findsOneWidget);
  });

  testWidgets('non-admins see a plain message', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: CurriculumFreshnessScreen(load: () async => throw StateError('42501')),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Admins only'), findsOneWidget);
  });

  testWidgets('lists champion/challenger decisions with their basis', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
      home: CurriculumFreshnessScreen(
        load: () async => data(withItem: false),
        loadDecisions: () async => [
          {'target_slug': 'open-openstax-prealgebra-1e', 'champion': 'R2', 'challenger': 'R3',
           'decision': 'replace', 'basis': 'fixes_defect', 'defect_ref': 'Inline math broke paragraphs',
           'decided_via': 'service_role', 'decided_at': '2026-11-22T10:00:00Z'},
          {'target_slug': 'open-openstax-prealgebra-1e', 'champion': 'R3', 'challenger': 'R4',
           'decision': 'alternate', 'basis': 'none', 'note': 'Different wording',
           'decided_via': 'admin', 'decided_at': '2026-11-23T10:00:00Z'},
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Replacement decisions (2)'), findsOneWidget);
    expect(find.text('Replaced: open-openstax-prealgebra-1e R2 → R3'), findsOneWidget);
    expect(find.textContaining('fixes: Inline math broke paragraphs · 2026-11-22'), findsOneWidget);
    expect(find.text('Kept as alternate: open-openstax-prealgebra-1e R3 → R4'), findsOneWidget);
  });

  testWidgets('a decisions failure still shows freshness', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: CurriculumFreshnessScreen(
        load: () async => data(withItem: false),
        loadDecisions: () async => throw Exception('nope'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Needs attention (0)'), findsOneWidget);
    expect(find.text('Replacement decisions (0)'), findsOneWidget);
  });
}
