import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/pathways/pathway_texts.dart';
import 'package:learning_pwa/models/pathways/training_links.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/widgets/library/next_steps_section.dart';
import 'package:learning_pwa/widgets/pathways/training_for_occupation_section.dart';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> pump(WidgetTester tester, Widget child, {bool on = true}) async {
  tester.view.physicalSize = const Size(1000, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => Scaffold(body: SingleChildScrollView(child: child))),
    GoRoute(path: '/training-apprenticeships', builder: (_, __) => const Text('training-page')),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      siteFeatureSnapshotProvider.overrideWith((ref) async => const <String, SiteFeatureSetting>{}),
      pathwayDirectoryEnabledProvider.overrideWithValue(on),
      schoolsProgramsEnabledProvider.overrideWithValue(false),
      contentFreshnessLabelsEnabledProvider.overrideWithValue(false),
      isChildProfileProvider.overrideWithValue(false),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await settle(tester);
}

void main() {
  test('links are built from the O*NET-SOC code and a supported state', () {
    final links = TrainingLinks.forCode('47-2111')!;
    expect(links.onetCode, '47-2111.00');
    expect(links.overview, 'https://www.onetonline.org/link/summary/47-2111.00#TrainingCredentials');
    expect(links.certifications, 'https://www.onetonline.org/link/localcert/47-2111.00');
    expect(links.training('FL'), 'https://www.onetonline.org/link/localtraining/47-2111.00?st=FL');
    expect(links.licenses('PR'), 'https://www.onetonline.org/link/locallicenses/47-2111.00?st=PR');
    expect(TrainingLinks.forCode('29-1141.01')!.onetCode, '29-1141.01');
    expect(TrainingLinks.forCode('29-1140'), isNotNull);
    expect(TrainingLinks.forCode('29-11'), isNull);
    expect(TrainingLinks.forCode('51.3801'), isNull);
    expect(TrainingLinks.forCode('29-1141.00?x=1'), isNull);
    expect(() => links.training('ZZ'), throwsArgumentError);
    expect(() => links.licenses('PW'), throwsArgumentError, reason: 'O*NET OnLine has no Palau list');
  });

  testWidgets('hidden while the switch is off', (tester) async {
    await pump(tester, const TrainingForOccupationSection(occupationCode: '47-2111.00'), on: false);
    expect(find.byKey(const Key('training-for-occupation')), findsNothing);
  });

  testWidgets('hidden for a code that is not a detailed occupation', (tester) async {
    await pump(tester, const TrainingForOccupationSection(occupationCode: 'electricians'));
    expect(find.byKey(const Key('training-for-occupation')), findsNothing);
  });

  testWidgets('on: Florida first, the note, the links and the credit; another state changes the labels',
      (tester) async {
    await pump(tester, const TrainingForOccupationSection(occupationCode: '47-2111'));
    expect(find.text(PathwayTexts.trainingHereTitle), findsOneWidget);
    expect(find.text(PathwayTexts.trainingHereNote), findsOneWidget);
    expect(find.text('Training programs in Florida'), findsOneWidget);
    expect(find.text('Licenses in Florida'), findsOneWidget);
    expect(find.text(PathwayTexts.certificationsLink), findsOneWidget);
    expect(find.text(PathwayTexts.trainingOverviewLink), findsOneWidget);
    expect(find.text(PathwayTexts.trainingCredit), findsOneWidget);
    expect(find.text('Palau'), findsNothing);

    await tester.tap(find.byKey(const Key('training-state')));
    await settle(tester);
    await tester.tap(find.text('Georgia').last);
    await settle(tester);
    expect(find.text('Training programs in Georgia'), findsOneWidget);
    expect(find.text('Licenses in Georgia'), findsOneWidget);

    await tester.tap(find.byKey(const Key('training-link-apprenticeships')));
    await settle(tester);
    expect(find.text('training-page'), findsOneWidget);
  });

  testWidgets('Library → Next steps shows Training & apprenticeships only while the switch is on', (tester) async {
    await pump(tester, const NextStepsSection(), on: false);
    expect(find.byKey(const Key('library-next-steps-training')), findsNothing);
    await pump(tester, const NextStepsSection());
    expect(find.text(PathwayTexts.trainingTitle), findsOneWidget);
    await tester.tap(find.byKey(const Key('library-next-steps-training')));
    await settle(tester);
    expect(find.text('training-page'), findsOneWidget);
  });
}
