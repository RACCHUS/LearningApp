import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/pathways/pathway_texts.dart';
import 'package:learning_pwa/models/pathways/scorecard_program.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/pathways/schools_programs_screen.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/pathways/scorecard_service.dart';
import 'package:learning_pwa/widgets/library/next_steps_section.dart';
import 'package:learning_pwa/widgets/pathways/program_card.dart';

Map<String, dynamic> _program(int unitid, String school, {bool pay = true}) => {
      'unitid': unitid,
      'school': school,
      'city': 'Tampa',
      'state': 'FL',
      'website': 'https://school$unitid.example/',
      'control': 1,
      'cip4': '5138',
      'field': 'Registered Nursing',
      'credential_level': 3,
      'cost_per_year': 20000,
      'net_price': null,
      'completion_rate': 0.65,
      'online_only': unitid.isEven,
      'median_debt': 25000,
      'earnings_1yr': pay ? 60000 : null,
      'earnings_5yr': pay ? 71000 : null,
    };

/// Answers like the server: [total] programs, 2 per page here.
class FakeScorecard extends ScorecardService {
  FakeScorecard({this.total = 3, this.earningsHidden = false});

  final int total;
  final bool earningsHidden;
  final calls = <String>[];

  ScorecardPage _page(int offset) => ScorecardPage.fromJson({
        'release': {'id': 4, 'label': 'most recent cohorts, released 2 Nov 2026', 'released_on': '2026-11-02'},
        'total': total,
        'earnings_hidden': earningsHidden,
        'fields': [
          {'cip4': '5138', 'title': 'Registered Nursing'},
        ],
        'programs': [
          for (var i = offset; i < total && i < offset + 2; i++) _program(i + 1, 'School ${i + 1}', pay: !earningsHidden),
        ],
      });

  @override
  Future<ScorecardPage> forOccupation(String occupationCode, {String? state, int? credential, int offset = 0}) async {
    calls.add('occupation $occupationCode ${state ?? '-'} $offset');
    return _page(offset);
  }

  @override
  Future<ScorecardPage> search({String? query, String? state, int? credential, int offset = 0}) async {
    calls.add('search ${query ?? '-'} ${state ?? '-'} ${credential ?? '-'} $offset');
    return _page(offset);
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> pump(WidgetTester tester, Widget child, {bool on = true, ScorecardService? service}) async {
  tester.view.physicalSize = const Size(1000, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => Scaffold(body: SingleChildScrollView(child: child))),
    GoRoute(path: '/schools-programs', builder: (_, __) => const Text('schools-page')),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      siteFeatureSnapshotProvider.overrideWith((ref) async => const <String, SiteFeatureSetting>{}),
      schoolsProgramsEnabledProvider.overrideWithValue(on),
      contentFreshnessLabelsEnabledProvider.overrideWithValue(false),
      isChildProfileProvider.overrideWithValue(false),
      scorecardServiceProvider.overrideWithValue(service ?? FakeScorecard()),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await settle(tester);
}

void main() {
  testWidgets('Programs that lead here is hidden while the switch is off', (tester) async {
    final service = FakeScorecard();
    await pump(tester, const ProgramsLeadHereSection(occupationCode: '29-1141.00'), on: false, service: service);
    expect(find.byKey(const Key('programs-lead-here')), findsNothing);
    expect(service.calls, isEmpty, reason: 'off costs nothing');
  });

  testWidgets('Programs that lead here: the crosswalk note, the field, cards and the credit', (tester) async {
    final service = FakeScorecard();
    await pump(tester, const ProgramsLeadHereSection(occupationCode: '29-1141.00'), service: service);
    expect(find.text(PathwayTexts.leadHereTitle), findsOneWidget);
    expect(find.text(PathwayTexts.leadHereNote), findsOneWidget);
    expect(find.text('${PathwayTexts.fieldsLabel}: Registered Nursing'), findsOneWidget);
    expect(find.text('Showing 2 of 3 programs'), findsOneWidget);
    expect(find.text('School 1'), findsOneWidget);
    expect(find.text('Yearly cost: \$20,000'), findsNWidgets(2));
    expect(find.text('Average yearly cost after grants: not published'), findsNWidgets(2));
    expect(find.text('Finished within 1.5 times the usual time: 65%'), findsNWidgets(2));
    expect(find.text('Typical pay 5 years after: \$71,000'), findsNWidgets(2));
    expect(find.text(PathwayTexts.credit), findsNWidgets(2), reason: 'the credit is under every card');
    expect(find.text('From College Scorecard, most recent cohorts, released 2 Nov 2026.'), findsNWidgets(2));
    expect(find.text(PathwayTexts.wholeSchool), findsNWidgets(2));
    expect(find.text(PathwayTexts.onlineOnly), findsOneWidget);
    expect(service.calls, ['occupation 29-1141.00 - 0']);

    await tester.tap(find.byKey(const Key('programs-more')));
    await settle(tester);
    expect(find.text('School 3'), findsOneWidget);
    expect(find.text('Showing 3 of 3 programs'), findsOneWidget);
    expect(find.byKey(const Key('programs-more')), findsNothing);
    expect(service.calls.last, 'occupation 29-1141.00 - 2');
  });

  testWidgets('no pay figures when the server hides them for a teenager', (tester) async {
    await pump(tester, const ProgramsLeadHereSection(occupationCode: '29-1141'),
        service: FakeScorecard(earningsHidden: true));
    expect(find.text('School 1'), findsOneWidget);
    expect(find.textContaining('Typical pay'), findsNothing);
    expect(find.textContaining('Typical debt'), findsNWidgets(2));
  });

  testWidgets('no programs says so', (tester) async {
    await pump(tester, const ProgramsLeadHereSection(occupationCode: '29-1141'), service: FakeScorecard(total: 0));
    expect(find.text(PathwayTexts.leadHereNone), findsOneWidget);
  });

  testWidgets('Library Next steps shows Schools & programs only while on', (tester) async {
    await pump(tester, const NextStepsSection(), on: false);
    expect(find.byKey(const Key('library-next-steps-schools-programs')), findsNothing);
    await pump(tester, const NextStepsSection());
    await tester.tap(find.byKey(const Key('library-next-steps-schools-programs')));
    await settle(tester);
    expect(find.text('schools-page'), findsOneWidget);
  });

  testWidgets('the Schools & programs screen asks for 2 letters or a state, then searches', (tester) async {
    final service = FakeScorecard();
    await pump(tester, const SizedBox(height: 4000, child: SchoolsProgramsScreen()), service: service);
    expect(find.byKey(const Key('schools-programs-hint')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('schools-programs-search')), 'n');
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    expect(find.byKey(const Key('schools-programs-hint')), findsOneWidget);
    expect(service.calls, isEmpty);
    await tester.enterText(find.byKey(const Key('schools-programs-search')), 'nurs');
    await tester.pump(const Duration(milliseconds: 500));
    await settle(tester);
    expect(service.calls, ['search nurs - - 0']);
    expect(find.text('School 1'), findsOneWidget);
  });

  testWidgets('the screen shows nothing while the switch is off', (tester) async {
    await pump(tester, const SizedBox(height: 4000, child: SchoolsProgramsScreen()), on: false);
    expect(find.byKey(const Key('schools-programs-off')), findsOneWidget);
    expect(find.byKey(const Key('schools-programs-search')), findsNothing);
  });
}
