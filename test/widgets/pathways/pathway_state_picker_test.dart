import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/pathways/pathway_directory.dart';
import 'package:learning_pwa/models/pathways/pathway_texts.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/pathways/pathway_topic_screen.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object> _section(String key, String region, String title) => {
      'id': key,
      'key': key,
      'topic': 'paying',
      'region': region,
      'title': title,
      'summary': 'Summary of $title.',
      'entries': [
        {'id': 'one', 'title': 'Entry of $title', 'text': 'Text.'},
      ],
    };

/// Answers like the server: nationwide sections, plus the picked state's.
class FakeDirectory extends PathwayDirectoryService {
  final calls = <String?>[];

  @override
  Future<List<PathwaySection>> load(String topic, {String? region}) async {
    calls.add(region);
    return PathwaySection.listFromJson([
      _section('federal-aid', 'US', 'Federal student aid'),
      if (region == 'TX') _section('texas-aid', 'TX', 'Texas aid'),
      _section('state-aid-deadlines-m-w', 'US', 'State aid deadlines: Missouri to Wyoming'),
    ]);
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<FakeDirectory> pump(WidgetTester tester, {required bool states}) async {
  tester.view.physicalSize = const Size(1000, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final service = FakeDirectory();
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      siteFeatureSnapshotProvider.overrideWith((ref) async => const <String, SiteFeatureSetting>{}),
      pathwayDirectoryEnabledProvider.overrideWithValue(true),
      stateDirectoryEnabledProvider.overrideWithValue(states),
      contentFreshnessLabelsEnabledProvider.overrideWithValue(false),
      isChildProfileProvider.overrideWithValue(false),
      pathwayDirectoryServiceProvider.overrideWithValue(service),
    ],
    child: const MaterialApp(
      home: PathwayTopicScreen(
        topic: 'paying',
        title: PathwayTexts.payingTitle,
        intro: PathwayTexts.payingIntro,
        statesIntro: PathwayTexts.payingIntroStates,
      ),
    ),
  ));
  await settle(tester);
  return service;
}

void main() {
  test('the picker offers the 50 states and DC, not the territories', () {
    expect(PathwayTexts.directoryStates, hasLength(51));
    expect(PathwayTexts.directoryStates, containsAll(['DC', 'FL', 'TX', 'WY']));
    expect(PathwayTexts.directoryStates.intersection({'PR', 'GU', 'VI', 'AS'}), isEmpty);
  });

  testWidgets('switch off: no picker, the Florida intro, and no state is sent', (tester) async {
    SharedPreferences.setMockInitialValues({PathwayStateNotifier.prefsKey: 'TX'});
    final service = await pump(tester, states: false);
    expect(find.byKey(const Key('pathway-state-picker')), findsNothing);
    expect(find.text(PathwayTexts.payingIntro), findsOneWidget);
    expect(service.calls, [null], reason: 'a stored state is not sent while the switch is off');
    expect(find.text('State aid deadlines: Missouri to Wyoming'), findsOneWidget);
  });

  testWidgets("switch on, no state yet: the picker and every state's deadlines", (tester) async {
    SharedPreferences.setMockInitialValues({});
    final service = await pump(tester, states: true);
    expect(find.byKey(const Key('pathway-state-picker')), findsOneWidget);
    expect(find.text(PathwayTexts.stateNone), findsOneWidget);
    expect(find.text(PathwayTexts.stateNote), findsOneWidget);
    expect(find.text(PathwayTexts.payingIntroStates), findsOneWidget);
    expect(find.text('State aid deadlines: Missouri to Wyoming'), findsOneWidget);
    expect(service.calls, [null]);
  });

  testWidgets('picking a state keeps it on the device and shows its own sections', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final service = await pump(tester, states: true);
    await tester.tap(find.byKey(const Key('pathway-state')));
    await settle(tester);
    await tester.tap(find.text('Texas').last);
    await settle(tester);
    expect((await SharedPreferences.getInstance()).getString(PathwayStateNotifier.prefsKey), 'TX');
    expect(service.calls.last, 'TX');
    expect(find.text('Texas aid'), findsOneWidget);
    expect(find.text('State aid deadlines: Missouri to Wyoming'), findsNothing,
        reason: "the picked state's own section carries its date");

    await tester.tap(find.byKey(const Key('pathway-state')));
    await settle(tester);
    await tester.tap(find.text(PathwayTexts.stateNone).last);
    await settle(tester);
    expect((await SharedPreferences.getInstance()).getString(PathwayStateNotifier.prefsKey), isNull);
    expect(service.calls.last, isNull);
    expect(find.text('Texas aid'), findsNothing);
  });

  testWidgets('a stored state is used', (tester) async {
    SharedPreferences.setMockInitialValues({PathwayStateNotifier.prefsKey: 'TX'});
    final service = await pump(tester, states: true);
    expect(service.calls, ['TX']);
    expect(find.text('Texas aid'), findsOneWidget);
  });

  testWidgets('an unknown stored state is ignored', (tester) async {
    SharedPreferences.setMockInitialValues({PathwayStateNotifier.prefsKey: 'PR'});
    final service = await pump(tester, states: true);
    expect(service.calls, [null]);
  });
}
