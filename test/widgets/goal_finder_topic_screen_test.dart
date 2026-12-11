import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/goal_request.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/content_freshness_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_request_provider.dart';
import 'package:learning_pwa/providers/goal_finder/topic_directory_provider.dart';
import 'package:learning_pwa/providers/learning_support_controller_provider.dart';
import 'package:learning_pwa/screens/learn/topic_screen.dart';
import 'package:learning_pwa/services/goal_finder/goal_request_service.dart';

class _FakeService extends GoalRequestService {
  final sent = <GoalNeed>[];

  @override
  Future<GoalRequestOutcome> ask(GoalNeed need) async {
    sent.add(need);
    return GoalRequestOutcome.sent;
  }

  @override
  Future<List<GoalMadeLink>> madeFor(GoalNeed need) async => const [];
}

class _FakeStore extends GoalRequestStore {
  _FakeStore() : super('test');

  final askedIds = <String>{};

  @override
  Future<Set<String>> asked() async => {...askedIds};

  @override
  Future<void> rememberAsked(String needId) async => askedIds.add(needId);
}

final _files = {
  'data/directory/sources.json': jsonEncode({
    'sources': [
      {'id': 'gov', 'publisher': 'Example Agency', 'reuse': 'public_domain'},
    ],
  }),
  'data/directory/life_tests.json': jsonEncode({
    'entries': [
      {
        'id': 'citizenship',
        'name': 'U.S. citizenship test',
        'also_called': ['Naturalization test', 'Civics test'],
        'spoken': 'The U.S. citizenship test',
        'picture': '🇺🇸',
        'kind': 'life_test',
        'region': 'US',
        'credential': {
          'name': 'Certificate of Naturalization',
          'issuer': 'Example Agency',
          'url': 'https://www.example.gov/naturalization',
          'source': 'gov',
        },
        'free_ways': [
          {
            'title': 'Study for the Test',
            'url': 'https://www.example.gov/study',
            'source': 'gov',
            'signup': false,
          },
          {
            'title': 'Practice online',
            'url': 'https://www.example.gov/practice',
            'source': 'gov',
            'signup': true,
          },
        ],
        'ours': {'goal': 'clep-college-algebra'},
        'leads_to': ['hunting'],
        'checked': {'on': '2026-12-11', 'by': 'ai', 'check_by': '2027-06-11'},
      },
      {
        'id': 'not-yet',
        'name': 'Civics course',
        'spoken': 'Civics course',
        'picture': '🏛️',
        'kind': 'life_test',
        'region': 'US',
        'credential': null,
        'free_ways': <Object>[],
        'ours': {'goal': 'not-in-the-catalog-yet'},
        'checked': {'on': '2026-12-11', 'by': 'ai', 'check_by': '2027-06-11'},
      },
      {
        'id': 'hunting',
        'name': 'Hunter education',
        'spoken': 'Hunter education',
        'picture': '🦌',
        'kind': 'safety_training',
        'region': 'US',
        'credential': null,
        'free_ways': <Object>[],
        'checked': {'on': '2026-12-11', 'by': 'ai', 'check_by': '2027-06-11'},
      },
    ],
  }),
  for (final area in ['school', 'skills', 'hobbies', 'sports'])
    'data/directory/$area.json': jsonEncode({'entries': <Object>[]}),
};

final _goal = LearningTarget(
  id: 'goal-1',
  targetType: TargetType.standardizedExam,
  title: 'CLEP College Algebra',
  slug: 'clep-college-algebra',
  isOfficial: true,
  isPublic: true,
  createdAt: DateTime(2026, 12, 10),
  updatedAt: DateTime(2026, 12, 10),
);

/// One topic of the directory (figure-it-out plan §7, FIO-10).
void main() {
  late List<Uri> opened;
  late _FakeService service;

  setUp(() {
    opened = [];
    service = _FakeService();
  });

  Future<GoRouter> pump(
    WidgetTester tester,
    String id, {
    bool on = true,
    bool requests = false,
  }) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final r = GoRouter(
      initialLocation: '/figure-it-out/topic/$id',
      routes: [
        GoRoute(
          path: '/figure-it-out/topic/:id',
          builder: (context, state) =>
              TopicScreen(topicId: state.pathParameters['id']!),
        ),
        for (final path in ['/library', '/figure-it-out', '/target/:id'])
          GoRoute(
            path: path,
            builder: (context, state) =>
                Scaffold(body: Text('Opened ${state.uri}')),
          ),
      ],
    );
    addTearDown(r.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          goalFinderEnabledProvider.overrideWithValue(on),
          goalFinderRequestsEnabledProvider.overrideWithValue(requests),
          goalRequestHearsBackProvider.overrideWithValue(false),
          goalRequestServiceProvider.overrideWithValue(service),
          goalRequestStoreProvider.overrideWithValue(_FakeStore()),
          topicDirectoryLoaderProvider.overrideWithValue(
            (path) async => _files[path]!,
          ),
          goalBySlugProvider.overrideWith(
            (ref, slug) async => slug == _goal.slug ? _goal : null,
          ),
          contentFreshnessLabelsEnabledProvider.overrideWithValue(true),
          freshnessTodayProvider.overrideWithValue(DateTime(2026, 12, 11)),
          externalLinkLauncherProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
        child: MaterialApp.router(routerConfig: r),
      ),
    );
    await tester.pumpAndSettle();
    return r;
  }

  testWidgets('an entry: its credential, ours, its free ways, what comes '
      'next and when it was checked', (tester) async {
    final r = await pump(tester, 'citizenship');
    expect(find.byKey(const Key('topic-name')), findsOneWidget);
    expect(find.text('Life test'), findsOneWidget);
    expect(
      find.text('Also called Naturalization test, Civics test'),
      findsOneWidget,
    );
    expect(
      find.text('Certificate of Naturalization, from Example Agency'),
      findsOneWidget,
    );
    expect(find.text('Study for the Test · Example Agency'), findsOneWidget);
    expect(find.text('Free.'), findsOneWidget);
    expect(find.text('Free, with a free account.'), findsOneWidget);
    expect(find.byKey(const Key('freshness-label')), findsOneWidget);

    await tester.tap(find.byKey(const Key('topic-way-open-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('topic-credential-open')));
    await tester.pumpAndSettle();
    expect(opened.map((u) => '$u'), [
      'https://www.example.gov/study',
      'https://www.example.gov/naturalization',
    ]);

    await tester.tap(find.byKey(const Key('topic-ours-goal')));
    await tester.pumpAndSettle();
    expect(r.state.uri.toString(), '/target/goal-1');
  });

  testWidgets('what comes next opens that topic; nothing to learn from says '
      'so plainly', (tester) async {
    await pump(tester, 'citizenship');
    await tester.ensureVisible(find.byKey(const Key('topic-next-hunting')));
    await tester.tap(find.byKey(const Key('topic-next-hunting')));
    await tester.pumpAndSettle();
    expect(find.text('Hunter education'), findsWidgets);
    expect(find.byKey(const Key('topic-no-credential')), findsOneWidget);
    expect(find.byKey(const Key('topic-no-free-way')), findsOneWidget);
    expect(find.text('In LearningApp'), findsNothing);
  });

  testWidgets('Ask us to add this: only with its switch on, only when '
      'nothing of ours exists, asked by the topic name', (tester) async {
    await pump(tester, 'hunting');
    expect(find.byKey(const Key('ask-us-button')), findsNothing);

    await pump(tester, 'citizenship', requests: true);
    expect(find.byKey(const Key('ask-us-button')), findsNothing);

    await pump(tester, 'hunting', requests: true);
    await tester.ensureVisible(find.byKey(const Key('ask-us-button')));
    await tester.tap(find.byKey(const Key('ask-us-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ask-us-send')));
    await tester.pumpAndSettle();
    final need = service.sent.single;
    expect(need.kind, GoalNeedKind.search);
    expect(need.words, 'Hunter education');
    expect(need.path, 'topic page → Hunter education');
    expect(find.byKey(const Key('ask-us-asked')), findsOneWidget);
  });

  testWidgets('a goal of ours that is not in the catalog yet counts as '
      'nothing of ours', (tester) async {
    await pump(tester, 'not-yet', requests: true);
    expect(find.text('In LearningApp'), findsNothing);
    expect(find.byKey(const Key('ask-us-button')), findsOneWidget);
  });

  testWidgets('an unknown topic offers Help me figure it out', (tester) async {
    final r = await pump(tester, 'nope');
    expect(find.text("We couldn't find this topic."), findsOneWidget);
    await tester.tap(find.byKey(const Key('topic-figure-it-out')));
    await tester.pumpAndSettle();
    expect(r.state.uri.toString(), '/figure-it-out');
  });

  testWidgets('switch off: not available, and Library', (tester) async {
    await pump(tester, 'citizenship', on: false);
    expect(find.text('This page is not available right now.'), findsOneWidget);
    expect(find.byKey(const Key('topic-name')), findsNothing);
  });
}
