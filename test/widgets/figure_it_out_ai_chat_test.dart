import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/figure_it_out_start.dart';
import 'package:learning_pwa/models/governance/site_feature_keys.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/auth_provider.dart';
import 'package:learning_pwa/providers/canonical_taxonomy_provider.dart';
import 'package:learning_pwa/providers/child_profile_provider.dart';
import 'package:learning_pwa/providers/goal_finder/ai_chat_provider.dart';
import 'package:learning_pwa/providers/goal_finder/deep_dive_provider.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/goal_finder/job_finder_provider.dart';
import 'package:learning_pwa/providers/learner_resource_provider.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/providers/manual_generation_v2_provider.dart';
import 'package:learning_pwa/providers/pathway_directory_provider.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/providers/schools_programs_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/learn/ai_chat_screen.dart';
import 'package:learning_pwa/screens/learn/figure_it_out_screen.dart';
import 'package:learning_pwa/services/goal_finder/ai_chat_answer_store.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/widgets/companion/suggest_for_catalog.dart';
import 'package:learning_pwa/widgets/goal_finder/ai_chat_plan_card.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Read once, outside the test clock.
final _questionMap = File(
  'content/figure_it_out/question_map.json',
).readAsStringSync();

const _jobsJson = '''
{"release": "O*NET 31.0", "credit": "O*NET credit line", "skills": ["Speaking"],
 "jobs": [
  {"code": "29-1141.00", "title": "Registered Nurses", "skills": [0],
   "tasks": ["Record patients' medical information."]}
 ]}
''';

const _finderJson = '''
{"release": "O*NET 31.0", "credit": "O*NET credit line",
 "interest_areas": ["Realistic", "Investigative", "Artistic", "Social",
                    "Enterprising", "Conventional"],
 "jobs": [
  {"code": "29-1141.00", "zone": 4, "interests": [2, 4, 1, 6, 2, 4],
   "names": ["Staff Nurse", "RN"]}
 ]}
''';

const _answer = '''
Here you go!

## 1. What it is
Beekeeping is keeping honey bees in hives.

## 2. Official certificate, licence or degree
Some states ask you to register hives with the state: https://www.fdacs.gov/bees

## 3. Best free ways to learn it
- Beekeeping basics | Penn State Extension | https://extension.psu.edu/beekeeping-basics | Sign-up: no
- Bee club | your area | Sign-up: no

## 4. Steps from where I am
1. Read a beginner guide (2 weeks)
2. Visit a hive with a club (a month)

## 5. Safety, rules or costs
Stings can cause allergic reactions.

## 6. How to check I've learned it
Inspect a hive on your own.
''';

const _phone = Size(375, 667);
const _desktop = Size(1280, 900);

/// Ask an AI chat about this (figure-it-out plan §9, FIO-12), at phone and
/// desktop width, behind learning.ai_chat_handoff.
void main() {
  late List<Uri> opened;
  late List<String> copied;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    opened = [];
    copied = [];
  });

  List<Override> overrides({
    bool on = true,
    bool childProfile = false,
    bool alongside = true,
    bool suggestions = true,
    AiChatAnswerStore? store,
  }) => [
    goalFinderEnabledProvider.overrideWithValue(true),
    // The switch, never on a child's profile (the real provider is
    // checked below; it needs SITE_FEATURE_RPC_READY to turn on).
    aiChatHandOffEnabledProvider.overrideWith(
      (ref) => on && !ref.watch(isChildProfileProvider),
    ),
    isChildProfileProvider.overrideWithValue(childProfile),
    authProvider.overrideWith((ref) => _Auth(AuthInitial())),
    aiChatAnswerStoreProvider.overrideWithValue(
      store ?? AiChatAnswerStore('guest'),
    ),
    handOffLauncherProvider.overrideWithValue((uri) async {
      opened.add(uri);
      return true;
    }),
    companionCaptureEnabledProvider.overrideWithValue(alongside),
    resourceNominationsEnabledProvider.overrideWithValue(suggestions),
    manualGenerationV2EnabledProvider.overrideWithValue(false),
    questionMapLoaderProvider.overrideWithValue(() async => _questionMap),
    onetJobWordsLoaderProvider.overrideWithValue(() async => _jobsJson),
    jobFinderLoaderProvider.overrideWithValue(() async => _finderJson),
    targetsListProvider.overrideWith((ref, args) async => <LearningTarget>[]),
    targetIdsWithContentProvider.overrideWith((ref) async => <String>{}),
    targetDetailProvider.overrideWith((ref, id) async => null),
    catalogClustersProvider.overrideWith((ref) async => const []),
    schoolsProgramsEnabledProvider.overrideWithValue(false),
    pathwayDirectoryEnabledProvider.overrideWithValue(false),
  ];

  GoRouter router(String at) => GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(
        path: '/figure-it-out',
        builder: (context, state) => FigureItOutScreen(
          start: FigureItOutStart.fromQuery(state.uri.queryParameters),
        ),
      ),
      GoRoute(
        path: '/figure-it-out/ai-chat',
        builder: (context, state) => AiChatScreen(
          topic: state.uri.queryParameters['topic'],
          level: state.uri.queryParameters['level'],
          state: state.uri.queryParameters['state'],
        ),
      ),
      for (final path in [
        '/learn',
        '/library',
        '/add-resource',
        '/create-lesson',
        '/target/:id',
        '/taxonomy/occupation/:code',
      ])
        GoRoute(
          path: path,
          builder: (context, state) =>
              Scaffold(body: Text('Opened ${state.uri}')),
        ),
    ],
  );

  Future<GoRouter> pump(
    WidgetTester tester,
    String at, {
    Size size = _desktop,
    bool on = true,
    bool childProfile = false,
    bool alongside = true,
    bool suggestions = true,
    AiChatAnswerStore? store,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final r = router(at);
    addTearDown(r.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(
          on: on,
          childProfile: childProfile,
          alongside: alongside,
          suggestions: suggestions,
          store: store,
        ),
        child: MaterialApp.router(routerConfig: r),
      ),
    );
    await tester.pumpAndSettle();
    return r;
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> paste(WidgetTester tester, String text) async {
    final field = find.byKey(const Key('ai-chat-paste'));
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
    await tap(tester, 'ai-chat-read');
  }

  const beekeeping =
      '/figure-it-out/ai-chat?topic=Beekeeping&level=I+know+a+little'
      '&state=Florida';

  group('the page', () {
    for (final (name, size) in [('phone', _phone), ('desktop', _desktop)]) {
      testWidgets('at $name width: 18 or older, copy the words, open a chat, '
          'bring back the answer as a card that is not checked', (
        tester,
      ) async {
        final r = await pump(tester, beekeeping, size: size);
        expect(find.byType(HelpAction), findsOneWidget);
        // Adults only: asked once, before anything else.
        expect(find.byKey(const Key('ai-chat-adult')), findsOneWidget);
        expect(find.byKey(const Key('ai-chat-copy')), findsNothing);
        await tap(tester, 'ai-chat-adult-yes');
        expect(find.byKey(const Key('ai-chat-intro')), findsOneWidget);

        // The fixed words, with the topic and the learner's own answers.
        await tap(tester, 'ai-chat-copy');
        expect(copied.single, startsWith('I want to learn: Beekeeping.'));
        expect(copied.single, contains('Where I am with it now: I know a '));
        expect(copied.single, contains('I live in Florida'));
        expect(find.text('Copied. Paste them into the AI chat.'), findsOne);

        // Three chats, each opening its own site; nothing else is sent.
        for (final chat in ['chatgpt', 'gemini', 'claude']) {
          expect(find.byKey(Key('ai-chat-open-$chat')), findsOneWidget);
        }
        await tap(tester, 'ai-chat-open-gemini');
        expect(opened.single, Uri.parse('https://gemini.google.com/'));

        await paste(tester, _answer);
        expect(tester.takeException(), isNull);
        expect(find.text(AiChatPlanCard.notChecked), findsOneWidget);
        expect(find.text(AiChatPlanCard.confirmIssuer), findsOneWidget);
        expect(find.text('Open fdacs.gov'), findsOneWidget);
        expect(find.text('Beekeeping basics'), findsOneWidget);
        expect(
          find.textContaining('Run by Penn State Extension'),
          findsOneWidget,
        );
        expect(find.text('Open extension.psu.edu'), findsOneWidget);
        expect(find.textContaining('no web address given'), findsOneWidget);
        expect(find.text('1. Read a beginner guide (2 weeks)'), findsOneWidget);
        expect(find.byKey(const Key('ai-chat-partial')), findsNothing);
        expect(find.byKey(const Key('ai-chat-suggest-note')), findsOneWidget);
        // Text before the first heading is left out.
        expect(
          find.descendant(
            of: find.byKey(const Key('ai-chat-card')),
            matching: find.textContaining('Here you go'),
          ),
          findsNothing,
        );
        // Links open only when tapped.
        expect(opened, hasLength(1));
        await tester.tap(find.text('Beekeeping basics'));
        await tester.pumpAndSettle();
        expect(opened, hasLength(1), reason: 'the name itself opens nothing');

        // Study it alongside: the companion's add-from-a-link form.
        await tap(tester, 'ai-chat-alongside');
        expect(r.state.uri.path, '/add-resource');
        expect(
          r.state.uri.queryParameters['url'],
          'https://extension.psu.edu/beekeeping-basics',
        );
        expect(r.state.uri.queryParameters['title'], 'Beekeeping basics');
      });
    }

    testWidgets('Make it into a lesson opens Create', (tester) async {
      final r = await pump(tester, beekeeping, size: _phone);
      await tap(tester, 'ai-chat-adult-yes');
      await paste(tester, _answer);
      await tap(tester, 'ai-chat-make-lesson');
      expect(r.state.uri.path, '/create-lesson');
    });

    testWidgets('the answer is kept on this device for the topic until it is '
        'deleted', (tester) async {
      final store = AiChatAnswerStore('guest');
      await pump(tester, beekeeping, store: store);
      await tap(tester, 'ai-chat-adult-yes');
      await paste(tester, _answer);
      expect((await store.get('beekeeping'))?.text, _answer.trim());
      expect(await store.adultConfirmed(), isTrue);

      // Opened again: no question about age, the card is back.
      await pump(tester, beekeeping, store: store);
      expect(find.byKey(const Key('ai-chat-adult')), findsNothing);
      expect(find.text(AiChatPlanCard.notChecked), findsOneWidget);

      await tap(tester, 'ai-chat-delete');
      expect(find.text(AiChatPlanCard.notChecked), findsNothing);
      expect(find.text('Deleted from this device.'), findsOneWidget);
      expect(await store.get('beekeeping'), isNull);
    });

    testWidgets('a partial answer says what is missing; junk is refused', (
      tester,
    ) async {
      await pump(tester, beekeeping, size: _phone);
      await tap(tester, 'ai-chat-adult-yes');
      await paste(tester, 'Sorry, I cannot help with that.');
      expect(find.textContaining("couldn't find the six headings"), findsOne);
      expect(find.text(AiChatPlanCard.notChecked), findsNothing);

      await paste(
        tester,
        '## What it is\nPottery.\n## Steps from where I am\n'
        '1. Take a class.',
      );
      expect(find.text(AiChatPlanCard.notChecked), findsOneWidget);
      expect(find.byKey(const Key('ai-chat-partial')), findsOneWidget);
      expect(find.textContaining('We found 2 of the 6 parts'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('without the companion or suggestions, only the links show', (
      tester,
    ) async {
      await pump(tester, beekeeping, alongside: false, suggestions: false);
      await tap(tester, 'ai-chat-adult-yes');
      await paste(tester, _answer);
      expect(find.byKey(const Key('ai-chat-alongside')), findsNothing);
      expect(find.byKey(const Key('ai-chat-suggest-note')), findsNothing);
      expect(find.text('Open extension.psu.edu'), findsOneWidget);
    });

    testWidgets('Go back at the age question leaves the page', (tester) async {
      final r = await pump(tester, '/learn');
      r.push(beekeeping);
      await tester.pumpAndSettle();
      await tap(tester, 'ai-chat-adult-no');
      expect(r.state.uri.path, '/learn');
    });

    for (final (why, on, child) in [
      ('switch off', false, false),
      ("on a child's profile", true, true),
    ]) {
      testWidgets('$why: not available, nothing to copy or paste', (
        tester,
      ) async {
        await pump(tester, beekeeping, on: on, childProfile: child);
        expect(find.byKey(const Key('ai-chat-off')), findsOneWidget);
        expect(find.byKey(const Key('ai-chat-adult')), findsNothing);
        expect(find.byKey(const Key('ai-chat-copy')), findsNothing);
        expect(find.byKey(const Key('ai-chat-paste')), findsNothing);
      });
    }
  });

  group('on the plan card', () {
    Future<void> nursePlan(WidgetTester tester) async {
      await tap(tester, 'figure-answer-know_job');
      await tester.enterText(
        find.byKey(const Key('figure-interview-search')),
        'RN',
      );
      await tester.pumpAndSettle();
      await tap(tester, 'figure-search-job-29-1141.00');
      await tap(tester, 'figure-answer-what_it_takes');
      await tap(tester, 'figure-answer-brand_new');
      expect(find.byKey(const Key('figure-plan-heading')), findsOneWidget);
    }

    for (final (name, size) in [('phone', _phone), ('desktop', _desktop)]) {
      testWidgets('at $name width: Ask an AI chat about this carries the '
          'topic and level', (tester) async {
        final r = await pump(tester, '/figure-it-out', size: size);
        await nursePlan(tester);
        expect(tester.takeException(), isNull);
        await tap(tester, 'figure-plan-ai-chat');
        expect(r.state.uri.path, '/figure-it-out/ai-chat');
        expect(r.state.uri.queryParameters['topic'], 'Registered Nurses');
        expect(r.state.uri.queryParameters['level'], 'Brand new');
      });
    }

    testWidgets('switch off: no button', (tester) async {
      await pump(tester, '/figure-it-out', on: false);
      await nursePlan(tester);
      expect(find.byKey(const Key('figure-plan-ai-chat')), findsNothing);
    });

    testWidgets("choosing for a child: no button", (tester) async {
      await pump(tester, '/figure-it-out');
      await tap(tester, 'figure-answer-for_someone');
      await tap(tester, 'figure-answer-child');
      await tap(tester, 'figure-answer-age_6_8');
      await tap(tester, 'figure-tile-nature_animals');
      await tap(tester, 'figure-continue');
      await tap(tester, 'figure-answer-brand_new');
      expect(find.byKey(const Key('figure-plan-heading')), findsOneWidget);
      expect(find.byKey(const Key('figure-plan-ai-chat')), findsNothing);
    });

    testWidgets("on a child's profile: no button", (tester) async {
      await pump(tester, '/figure-it-out', childProfile: true);
      await nursePlan(tester);
      expect(find.byKey(const Key('figure-plan-ai-chat')), findsNothing);
    });
  });

  group('the switch', () {
    ProviderContainer container({required bool finder, bool child = false}) {
      final c = ProviderContainer(
        overrides: [
          goalFinderEnabledProvider.overrideWithValue(finder),
          isChildProfileProvider.overrideWithValue(child),
          siteFeatureSnapshotProvider.overrideWith(
            (ref) async => const {
              SiteFeatureKeys.learningAiChatHandoff: SiteFeatureSetting(
                enabled: true,
                maturity: 'experimental',
                revision: 1,
              ),
            },
          ),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('fails closed: off without Help me figure it out, on a child\'s '
        'profile, or with no snapshot', () async {
      for (final c in [
        container(finder: false),
        container(finder: true, child: true),
      ]) {
        await c.read(siteFeatureSnapshotProvider.future);
        expect(c.read(aiChatHandOffEnabledProvider), isFalse);
      }
      final none = ProviderContainer(
        overrides: [
          goalFinderEnabledProvider.overrideWithValue(true),
          isChildProfileProvider.overrideWithValue(false),
          siteFeatureSnapshotProvider.overrideWith(
            (ref) async => const <String, SiteFeatureSetting>{},
          ),
        ],
      );
      addTearDown(none.dispose);
      await none.read(siteFeatureSnapshotProvider.future);
      expect(none.read(aiChatHandOffEnabledProvider), isFalse);
    });
  });
}
