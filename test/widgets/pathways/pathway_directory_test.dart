import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/pathways/pathway_directory.dart';
import 'package:learning_pwa/models/pathways/pathway_texts.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/pathways/pathway_topic_screen.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/widgets/library/next_steps_section.dart';

const _sections = [
  {
    'id': '11',
    'key': 'federal-aid',
    'topic': 'paying',
    'region': 'US',
    'title': 'Federal student aid',
    'summary': 'Money for school from the U.S. Department of Education.',
    'entries': [
      {
        'id': 'fafsa',
        'title': 'The FAFSA',
        'text': 'The free form for federal aid.',
        'link': {'title': 'StudentAid.gov: FAFSA', 'url': 'https://studentaid.gov/h/apply-for-aid/fafsa'},
      },
      {'id': 'no-link', 'title': 'No link', 'text': 'An entry without a link.'},
      {
        'id': 'bad-link',
        'title': 'Plain web link',
        'text': 'Its link is not https, so no button.',
        'link': {'title': 'Not safe', 'url': 'http://example.org/'},
      },
    ],
  },
  {
    'id': '12',
    'key': 'aid-scam-rules',
    'topic': 'paying',
    'region': 'US',
    'title': 'Spotting aid scams',
    'summary': 'Rules from the FTC.',
    'entries': [
      {'id': 'never-pay', 'title': 'Never pay for the FAFSA', 'text': 'The FAFSA is free.'},
    ],
  },
];

class FakeDirectory extends PathwayDirectoryService {
  FakeDirectory({this.fail = false, this.empty = false});

  final bool fail;
  final bool empty;
  final calls = <String>[];

  @override
  Future<List<PathwaySection>> load(String topic, {String? region}) async {
    calls.add(topic);
    if (fail) throw Exception('offline');
    return empty ? const [] : PathwaySection.listFromJson(_sections);
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> pump(WidgetTester tester, Widget child, {bool on = true, FakeDirectory? service}) async {
  tester.view.physicalSize = const Size(1000, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, __) => child),
    GoRoute(path: '/paying-for-school', builder: (_, __) => const Text('paying-page')),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      siteFeatureSnapshotProvider.overrideWith((ref) async => const <String, SiteFeatureSetting>{}),
      pathwayDirectoryEnabledProvider.overrideWithValue(on),
      schoolsProgramsEnabledProvider.overrideWithValue(false),
      contentFreshnessLabelsEnabledProvider.overrideWithValue(false),
      isChildProfileProvider.overrideWithValue(false),
      pathwayDirectoryServiceProvider.overrideWithValue(service ?? FakeDirectory()),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await settle(tester);
}

const _paying = PathwayTopicScreen(topic: 'paying', title: PathwayTexts.payingTitle, intro: PathwayTexts.payingIntro);

void main() {
  test('sections keep only entries with an id, a title and text, and only https links', () {
    final list = PathwaySection.listFromJson(_sections);
    expect(list, hasLength(2));
    expect(list.first.entries.map((e) => e.id), ['fafsa', 'no-link', 'bad-link']);
    expect(list.first.entries[0].linkUrl, 'https://studentaid.gov/h/apply-for-aid/fafsa');
    expect(list.first.entries[1].linkUrl, isNull);
    expect(list.first.entries[2].linkUrl, isNull, reason: 'http links are dropped');
    expect(list.last.isScamRules, isTrue);
    expect(PathwaySection.listFromJson('nonsense'), isEmpty);
    expect(PathwaySection.listFromJson([{'id': '1', 'key': 'k', 'title': 't', 'entries': []}]), isEmpty,
        reason: 'a section with no entries is not shown');
  });

  testWidgets('off: the screen is empty and nothing is read', (tester) async {
    final service = FakeDirectory();
    await pump(tester, _paying, on: false, service: service);
    expect(find.byKey(const Key('pathway-topic-paying-off')), findsOneWidget);
    expect(find.text('The FAFSA'), findsNothing);
    expect(service.calls, isEmpty, reason: 'off costs nothing');
  });

  testWidgets('on: the intro, the sections, their links and the scam rules', (tester) async {
    final service = FakeDirectory();
    await pump(tester, _paying, service: service);
    expect(find.text(PathwayTexts.payingIntro), findsOneWidget);
    expect(find.text('Federal student aid'), findsOneWidget);
    expect(find.text('The FAFSA'), findsOneWidget);
    expect(find.byKey(const Key('pathway-link-federal-aid-fafsa')), findsOneWidget);
    expect(find.text('StudentAid.gov: FAFSA'), findsOneWidget);
    expect(find.byKey(const Key('pathway-link-federal-aid-no-link')), findsNothing);
    expect(find.byKey(const Key('pathway-link-federal-aid-bad-link')), findsNothing);
    expect(find.byKey(const Key('pathway-section-aid-scam-rules')), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget, reason: 'the scam rules are set apart');
    expect(service.calls, ['paying']);
  });

  testWidgets('a failed read says so', (tester) async {
    await pump(tester, _paying, service: FakeDirectory(fail: true));
    expect(find.byKey(const Key('pathway-topic-paying-error')), findsOneWidget);
    expect(find.text(PathwayTexts.directoryFailed), findsOneWidget);
  });

  testWidgets('an empty topic says so', (tester) async {
    await pump(tester, _paying, service: FakeDirectory(empty: true));
    expect(find.text(PathwayTexts.directoryEmpty), findsOneWidget);
  });

  testWidgets('Library → Next steps shows Paying for school only while the switch is on', (tester) async {
    await pump(tester, const Scaffold(body: NextStepsSection()), on: false);
    expect(find.byKey(const Key('library-next-steps-paying-for-school')), findsNothing);

    await pump(tester, const Scaffold(body: NextStepsSection()));
    expect(find.text(PathwayTexts.payingTitle), findsOneWidget);
    await tester.tap(find.byKey(const Key('library-next-steps-paying-for-school')));
    await settle(tester);
    expect(find.text('paying-page'), findsOneWidget);
  });
}
