import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/pathways/pathway_directory.dart';
import 'package:learning_pwa/models/put_to_use/put_to_use_texts.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/people_provider.dart';
import 'package:learning_pwa/providers/put_it_to_use_provider.dart';
import 'package:learning_pwa/providers/readiness_checklist_provider.dart';
import 'package:learning_pwa/providers/resume_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/put_to_use/put_it_to_use_screen.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/put_to_use/learned_item_store.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/help/help_center_sheet.dart';
import 'package:learning_pwa/widgets/library/next_steps_section.dart';
import 'package:learning_pwa/providers/date_tools_provider.dart';
import 'package:learning_pwa/providers/deadline_reminders_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeDirectory extends PathwayDirectoryService {
  final calls = <String>[];

  @override
  Future<List<PathwaySection>> load(String topic, {String? region}) async {
    calls.add(topic);
    return PathwaySection.listFromJson([
      {
        'id': '21',
        'key': 'start-a-business',
        'topic': topic,
        'region': 'US',
        'title': 'Starting a small business',
        'summary': 'Free official help.',
        'entries': [
          {
            'id': 'sba',
            'title': 'SBA: launch your business',
            'text': 'Ten steps.',
            'link': {'title': 'SBA.gov', 'url': 'https://www.sba.gov/'},
            'fallback': 'If the link doesn\'t open, search for "SBA launch your business".',
          },
        ],
      },
    ]);
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<FakeDirectory> pump(WidgetTester tester, String location,
    {bool on = true, bool listOn = true, bool peopleOn = false, bool datesOn = false}) async {
  tester.view.physicalSize = const Size(1000, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final directory = FakeDirectory();
  final router = GoRouter(initialLocation: location, routes: [
    GoRoute(path: '/put-it-to-use', builder: (_, __) => const PutItToUseScreen()),
    GoRoute(
      path: '/put-it-to-use/:door',
      builder: (_, state) => PutToUseDoorScreen(doorId: state.pathParameters['door']!),
    ),
    GoRoute(path: '/progress/people', builder: (_, __) => const Text('people-page')),
    GoRoute(path: '/taxonomy', builder: (_, __) => const Text('careers-page')),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      siteFeatureSnapshotProvider.overrideWith((ref) async => const <String, SiteFeatureSetting>{}),
      putItToUseEnabledProvider.overrideWithValue(on),
      learnedItemsEnabledProvider.overrideWithValue(on && listOn),
      learnedItemsUseAccountProvider.overrideWithValue(false),
      learnedItemStoreProvider.overrideWithValue(DeviceLearnedItemStore('guest')),
      peopleFeatureEnabledProvider.overrideWithValue(peopleOn),
      resumeBuilderEnabledProvider.overrideWithValue(false),
      jobSearchGuideEnabledProvider.overrideWithValue(false),
      readinessChecklistsEnabledProvider.overrideWithValue(false),
      pathwayDirectoryEnabledProvider.overrideWithValue(true),
      schoolsProgramsEnabledProvider.overrideWithValue(false),
      contentFreshnessLabelsEnabledProvider.overrideWithValue(false),
      isChildProfileProvider.overrideWithValue(false),
      pathwayDirectoryServiceProvider.overrideWithValue(directory),
      dateToolsEnabledProvider.overrideWithValue(datesOn),
      deadlineRemindersEnabledProvider.overrideWithValue(datesOn),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await settle(tester);
  return directory;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('off: the page is empty', (tester) async {
    await pump(tester, '/put-it-to-use', on: false);
    expect(find.byKey(const Key('put-it-to-use-off')), findsOneWidget);
    expect(find.text(PutToUseTexts.subtitle), findsNothing);
    expect(find.byKey(const Key('learned-items-card')), findsNothing);
  });

  testWidgets('off: a section page is empty and reads nothing', (tester) async {
    final directory = await pump(tester, '/put-it-to-use/business', on: false);
    expect(find.byKey(const Key('put-it-to-use-door-off')), findsOneWidget);
    expect(directory.calls, isEmpty);
  });

  testWidgets('on: both headings, the description, the list, five sections and the AI words', (tester) async {
    await pump(tester, '/put-it-to-use');
    expect(find.text(PutToUseTexts.title), findsOneWidget);
    expect(find.text(PutToUseTexts.subtitle), findsOneWidget);
    expect(find.text(PutToUseTexts.intro), findsOneWidget);
    expect(find.byKey(const Key('learned-items-card')), findsOneWidget);
    expect(find.text(PutToUseTexts.learnedSavedBrowser), findsOneWidget);
    for (final d in PutToUseDoor.values) {
      expect(find.byKey(Key('put-it-to-use-door-${d.id}')), d == PutToUseDoor.help ? findsNothing : findsOneWidget,
          reason: d.id);
    }
    expect(find.byKey(const Key('ai-handoff-card')), findsOneWidget);
    for (final ai in PutToUseTexts.aiExamples) {
      expect(find.byKey(Key('ai-handoff-open-${ai.name}')), findsOneWidget);
      expect(find.byKey(Key('ai-handoff-link-${ai.name}')), findsOneWidget);
    }
    expect(find.byKey(const Key('ai-handoff-careful')), findsOneWidget);
    expect(find.byType(HelpAction), findsOneWidget, reason: 'Help stays in the top-right chrome');
  });

  testWidgets('Help someone learn shows with People on and opens it', (tester) async {
    await pump(tester, '/put-it-to-use', peopleOn: true);
    await tester.tap(find.byKey(const Key('put-it-to-use-door-help')));
    await settle(tester);
    expect(find.text('people-page'), findsOneWidget);
  });

  testWidgets('the list stays hidden while its own switch is off', (tester) async {
    await pump(tester, '/put-it-to-use', listOn: false);
    expect(find.byKey(const Key('learned-items-card')), findsNothing);
    expect(find.byKey(const Key('put-it-to-use-door-job')), findsOneWidget);
  });

  testWidgets('adding an item lists it, puts its section first and adds it to the AI words', (tester) async {
    await pump(tester, '/put-it-to-use');
    expect(find.byKey(const Key('learned-items-empty')), findsOneWidget);
    await tester.tap(find.byKey(const Key('learned-items-add')));
    await settle(tester);
    expect(find.byKey(const Key('learned-item-save')), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('learned-item-save'))).onPressed, isNull,
        reason: 'a title is needed first');
    await tester.enterText(find.byKey(const Key('learned-item-title')), 'Pottery');
    await tester.tap(find.byKey(const Key('learned-item-kind-hobby')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('learned-item-save')));
    await settle(tester);

    expect(find.text('Pottery'), findsOneWidget);
    expect(find.text('Hobby or sport'), findsOneWidget);
    final hobby = tester.getTopLeft(find.byKey(const Key('put-it-to-use-door-hobby'))).dy;
    final job = tester.getTopLeft(find.byKey(const Key('put-it-to-use-door-job'))).dy;
    expect(hobby, lessThan(job), reason: 'what fits the list comes first');
    final prompt = tester.widget<SelectableText>(find.byKey(const Key('ai-handoff-prompt'))).data!;
    expect(prompt, contains('- Pottery (Hobby or sport)'));
    expect(await DeviceLearnedItemStore('guest').list(), hasLength(1), reason: 'kept in this browser');
  });

  for (final datesOn in [false, true]) {
    testWidgets('a licence offers Remind me to renew only with the date tools on ($datesOn)', (tester) async {
      await pump(tester, '/put-it-to-use', datesOn: datesOn);
      await tester.tap(find.byKey(const Key('learned-items-add')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('learned-item-title')), 'CNA');
      await tester.tap(find.byKey(const Key('learned-item-kind-licence')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('learned-item-save')));
      await settle(tester);
      await tester.tap(find.byTooltip('Options for CNA'));
      await settle(tester);
      expect(find.text('Remind me to renew'), datesOn ? findsOneWidget : findsNothing);
      if (!datesOn) return;
      await tester.tap(find.text('Remind me to renew'));
      await settle(tester);
      expect(find.widgetWithText(TextField, 'Renew: CNA'), findsOneWidget);
      expect(find.text('Every 2 years'), findsOneWidget);
    });
  }

  testWidgets('a section page: tools, official links with their fallback line, and the AI words', (tester) async {
    final directory = await pump(tester, '/put-it-to-use/business');
    expect(directory.calls, ['business']);
    expect(find.text(PutToUseDoor.business.subtitle), findsOneWidget);
    expect(find.text(PutToUseTexts.officialLinks), findsOneWidget);
    expect(find.byKey(const Key('pathway-link-start-a-business-sba')), findsOneWidget);
    expect(find.byKey(const Key('pathway-fallback-start-a-business-sba')), findsOneWidget);
    final prompt = tester.widget<SelectableText>(find.byKey(const Key('ai-handoff-prompt'))).data!;
    expect(prompt, contains(PutToUseDoor.business.goal));
    expect(find.byType(HelpAction), findsOneWidget);
  });

  testWidgets('the job page links the careers list', (tester) async {
    await pump(tester, '/put-it-to-use/job');
    await tester.tap(find.byKey(const Key('put-it-to-use-tool-careers')));
    await settle(tester);
    expect(find.text('careers-page'), findsOneWidget);
  });

  testWidgets('an unknown section is empty', (tester) async {
    await pump(tester, '/put-it-to-use/nope');
    expect(find.byKey(const Key('put-it-to-use-door-off')), findsOneWidget);
  });

  for (final on in [false, true]) {
    testWidgets('Help lists Use what you learned only while the switch is on ($on)', (tester) async {
      tester.view.physicalSize = const Size(1000, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          siteFeatureSnapshotProvider.overrideWith((ref) async => const <String, SiteFeatureSetting>{}),
          helpTopicFeatureEnabledProvider(SiteFeatureKeys.learningPutItToUse).overrideWithValue(on),
        ],
        child: const MaterialApp(home: Scaffold(body: HelpCenterSheet())),
      ));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('help-search')), 'resume');
      await settle(tester);
      expect(find.byKey(const Key('help-result-put-it-to-use')), on ? findsOneWidget : findsNothing);
    });
  }
}
