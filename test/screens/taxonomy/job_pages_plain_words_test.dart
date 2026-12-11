// FIO-7: friendlier job pages behind learning.goal_finder. With the switch
// on, the occupation page and the job explorer say how much preparation a job
// usually needs instead of "Job Zone", and keep the SOC and CIP codes in a
// small details line. With it off, both pages stay exactly as before.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/goal_finder/job_page_words.dart';
import 'package:learning_pwa/models/taxonomy/taxonomy.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/taxonomy_provider.dart';
import 'package:learning_pwa/screens/taxonomy/occupation_detail_screen.dart';
import 'package:learning_pwa/screens/taxonomy/taxonomy_explorer_screen.dart';

const _phone = Size(375, 812);
const _desktop = Size(1280, 800);

const _noZone = OccupationNode(
  id: 'occ-47-2111',
  code: '47-2111',
  title: 'Electricians',
  level: 'detailed_occupation',
  taxonomySystem: 'bls_soc',
  taxonomyVersion: '2018',
  description: 'Install and repair wiring.',
);

Future<void> _setSize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _pumpJob(
  WidgetTester tester, {
  required bool on,
  String code = '15-1252',
  List<Override> extra = const [],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        goalFinderEnabledProvider.overrideWithValue(on),
        targetIdsWithContentProvider.overrideWith((ref) async => null),
        ...extra,
      ],
      child: MaterialApp(home: OccupationDetailScreen(occupationCode: code)),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpExplorer(WidgetTester tester, {required bool on}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [goalFinderEnabledProvider.overrideWithValue(on)],
      child: const MaterialApp(home: TaxonomyExplorerScreen()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('JobPageWords', () {
    test('every Job Zone has its own plain words', () {
      final headings = {
        for (var z = 1; z <= 5; z++) JobPageWords.preparation(z),
      };
      final have = {for (var z = 1; z <= 5; z++) JobPageWords.usuallyHave(z)};
      expect(headings, hasLength(5));
      expect(have, hasLength(5));
      for (var z = 1; z <= 5; z++) {
        expect(JobPageWords.preparation(z), isNot(contains('Zone')));
        expect(JobPageWords.takes(z), startsWith('Usually takes '));
        expect(JobPageWords.takes(z), endsWith(' to get into.'));
      }
      expect(JobPageWords.takes(4), 'Usually takes about 4 years to get into.');
    });

    test('codes go in the details line, Job Zone only when known', () {
      expect(
        JobPageWords.jobDetails('15-1252', 4),
        'Job code (SOC) 15-1252 · O*NET Job Zone 4',
      );
      expect(
        JobPageWords.jobDetails('47-2111', null),
        'Job code (SOC) 47-2111',
      );
      expect(JobPageWords.fieldDetails('11.0701'), 'Field code (CIP) 11.0701');
    });
  });

  for (final size in [_phone, _desktop]) {
    final width = size.width.toInt();

    group('occupation page at $width px', () {
      testWidgets('switch on: plain words, codes in a details line', (
        tester,
      ) async {
        await _setSize(tester, size);
        await _pumpJob(tester, on: true);

        expect(find.text('About this job'), findsOneWidget);
        expect(find.text('Occupation Details'), findsNothing);

        // How much preparation, not "Job Zone".
        final card = find.byKey(const Key('occupation-preparation-card'));
        expect(card, findsOneWidget);
        expect(
          find.descendant(
            of: card,
            matching: find.text('How much preparation it needs'),
          ),
          findsOneWidget,
        );
        expect(find.text('Needs a lot of preparation'), findsOneWidget);
        expect(
          find.text('Usually takes about 4 years to get into.'),
          findsOneWidget,
        );
        expect(
          find.text(
            "Most need a four-year (bachelor's) degree, but some don't.",
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Job Zone 4:'), findsNothing);
        expect(find.textContaining('Typical Education'), findsNothing);

        // The SOC code and level label leave the header; the codes stay in
        // the small details line.
        expect(find.text('15-1252'), findsNothing);
        expect(find.text('DETAILED OCCUPATION'), findsNothing);
        expect(
          find.text('Job code (SOC) 15-1252 · O*NET Job Zone 4'),
          findsOneWidget,
        );

        // Fields of study instead of "CIP".
        await tester.scrollUntilVisible(
          find.text('Field code (CIP) 11.0701'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Fields of study for this job'), findsOneWidget);
        expect(find.textContaining('Crosswalked'), findsNothing);
        expect(find.text('CIP 11.0701'), findsNothing);
        expect(find.textContaining('Studying a field'), findsOneWidget);
        expect(find.textContaining('qualitative matrices'), findsNothing);

        // No pay until GJ-4.
        expect(find.textContaining(r'$'), findsNothing);
        expect(find.textContaining('pay'), findsNothing);
      });

      testWidgets('switch off: the page is as before', (tester) async {
        await _setSize(tester, size);
        await _pumpJob(tester, on: false);

        expect(find.text('Occupation Details'), findsOneWidget);
        expect(find.text('15-1252'), findsOneWidget);
        expect(find.text('DETAILED OCCUPATION'), findsOneWidget);
        expect(
          find.text('Job Zone 4: Considerable Preparation Needed'),
          findsOneWidget,
        );
        expect(
          find.text('Crosswalked Educational Programs (NCES CIP 2020)'),
          findsOneWidget,
        );
        expect(find.text('CIP 11.0701'), findsOneWidget);

        expect(find.text('About this job'), findsNothing);
        expect(
          find.byKey(const Key('occupation-preparation-card')),
          findsNothing,
        );
        expect(find.byKey(const Key('occupation-details-line')), findsNothing);
        expect(find.textContaining('Usually takes'), findsNothing);
        expect(find.textContaining('Field code'), findsNothing);
      });

      testWidgets('switch on, Job Zone not known: says so plainly', (
        tester,
      ) async {
        await _setSize(tester, size);
        await _pumpJob(
          tester,
          on: true,
          code: '47-2111',
          extra: [
            occupationByCodeProvider(
              '47-2111',
            ).overrideWith((ref) async => _noZone),
            targetsForOccupationProvider(
              '47-2111',
            ).overrideWith((ref) async => const []),
            cipCrosswalksForOccupationProvider(
              '47-2111',
            ).overrideWith((ref) async => const []),
          ],
        );

        expect(
          find.text("We don't know yet how much preparation this job needs."),
          findsOneWidget,
        );
        expect(find.textContaining('Standard Preparation'), findsNothing);
        expect(find.text('Job code (SOC) 47-2111'), findsOneWidget);
        expect(find.text("What you'd do"), findsOneWidget);
        expect(find.text('Official Description'), findsNothing);
        expect(find.text('Install and repair wiring.'), findsOneWidget);
        expect(
          find.text('No field of study is linked to this job yet.'),
          findsOneWidget,
        );
      });
    });

    group('job explorer at $width px', () {
      testWidgets('switch on: plain tabs, filters and job cards', (
        tester,
      ) async {
        await _setSize(tester, size);
        await _pumpExplorer(tester, on: true);

        expect(find.text('Jobs'), findsOneWidget);
        expect(find.text('Fields of study'), findsOneWidget);
        expect(find.text('Careers & SOC'), findsNothing);
        expect(find.text('CIP Programs'), findsNothing);

        expect(find.text('Any preparation'), findsOneWidget);
        expect(find.text('All Zones'), findsNothing);
        expect(find.text('Zone 4'), findsNothing);
        expect(find.textContaining('B.S./B.A.'), findsNothing);

        final job = find.byKey(const Key('taxonomy-job-15-1252'));
        expect(job, findsOneWidget);
        expect(
          find.descendant(
            of: job,
            matching: find.text('Usually takes about 4 years to get into.'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: job,
            matching: find.text('Job code (SOC) 15-1252 · O*NET Job Zone 4'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: job, matching: find.text('15-1252')),
          findsNothing,
        );

        // A filter with nothing in it says so in plain words.
        await tester.ensureVisible(find.text('A year or less'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('A year or less'));
        await tester.pumpAndSettle();
        expect(
          find.text('No jobs need that much preparation here.'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('Any preparation'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Any preparation'));
        await tester.pumpAndSettle();
        expect(job, findsOneWidget);

        // Fields of study keep the CIP code in the details line only.
        await tester.tap(find.text('Fields of study'));
        await tester.pumpAndSettle();
        expect(find.text('Field code (CIP) 11.0701'), findsOneWidget);
        expect(find.text('11.0701'), findsNothing);

        // Search results too.
        await tester.enterText(
          find.byKey(const Key('taxonomy-search-field')),
          'Software',
        );
        await tester.pumpAndSettle();
        expect(find.text('Software Developers'), findsAtLeastNWidgets(1));
        expect(find.text('15-1252'), findsNothing);
        expect(find.textContaining('Job code (SOC)'), findsAtLeastNWidgets(1));
      });

      testWidgets('switch off: the list is as before', (tester) async {
        await _setSize(tester, size);
        await _pumpExplorer(tester, on: false);

        expect(find.text('Careers & SOC'), findsOneWidget);
        expect(find.text('CIP Programs'), findsOneWidget);
        expect(find.text('All Zones'), findsOneWidget);
        expect(find.text('Zone 4 (B.S./B.A.)'), findsOneWidget);
        expect(find.text('15-1252'), findsOneWidget);
        expect(find.text('Zone 4'), findsAtLeastNWidgets(1));

        expect(find.text('Any preparation'), findsNothing);
        expect(find.byKey(const Key('taxonomy-job-15-1252')), findsNothing);
        expect(find.textContaining('Usually takes'), findsNothing);
        expect(find.textContaining('Job code (SOC)'), findsNothing);
      });
    });
  }
}
