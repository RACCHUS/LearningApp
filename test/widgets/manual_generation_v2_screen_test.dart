import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/lesson_ai_provenance.dart';
import 'package:learning_pwa/providers/byok_session_provider.dart';
import 'package:learning_pwa/providers/learning_support_controller_provider.dart';
import 'package:learning_pwa/providers/managed_ai_provider.dart';
import 'package:learning_pwa/providers/manual_generation_v2_provider.dart';
import 'package:learning_pwa/screens/lessons/manual_generation_v2_screen.dart';
import 'package:learning_pwa/services/content_generation/manual_job.dart';
import 'package:learning_pwa/services/content_generation/manual_job_store.dart';
import 'package:learning_pwa/services/content_generation/manual_prompt_builder.dart';
import 'package:learning_pwa/services/content_generation/model_capability_profile.dart';
import 'package:learning_pwa/services/content_generation/model_capability_store.dart';
import 'package:learning_pwa/services/ai/byok_provider.dart';
import 'package:learning_pwa/services/ai/llm_client.dart';
import 'package:learning_pwa/services/ai/managed_ai_service.dart';
import 'package:learning_pwa/services/content_generation/reuse_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late List<String> imported;
  late List<LessonAiSources> importedSources;
  String? clipboard;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    imported = [];
    importedSources = [];
    clipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String?;
          }
          if (call.method == 'Clipboard.getData') {
            return {'text': clipboard};
          }
          return null;
        });
  });

  Future<void> pump(
    WidgetTester tester, {
    required bool enabled,
    List<ReuseSource> sources = const [],
    List<Override> extra = const [],
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/gen',
      routes: [
        GoRoute(
          path: '/gen',
          builder: (_, __) =>
              const ManualGenerationV2Screen(initialSubject: 'Percentages'),
        ),
        GoRoute(
          path: '/lesson/:id',
          builder: (_, s) => Text('lesson ${s.pathParameters['id']}'),
        ),
        GoRoute(
          path: '/create-lesson',
          builder: (_, __) => const Text('create'),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          manualGenerationV2EnabledProvider.overrideWithValue(enabled),
          manualJobOwnerProvider.overrideWithValue('owner-1'),
          reuseSourcesProvider.overrideWith((ref) async => sources),
          manualDraftImporterProvider.overrideWithValue((
            json, {
            sources = LessonAiSources.none,
          }) async {
            imported.add(json);
            importedSources.add(sources);
            return 'new-lesson';
          }),
          ...extra,
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('flag OFF shows a safe message and nothing else', (tester) async {
    await pump(tester, enabled: false);
    expect(find.byKey(const Key('manual_v2_disabled')), findsOneWidget);
    expect(find.byKey(const Key('manual_v2_make_plan')), findsNothing);
  });

  testWidgets('plan → copy → paste → import a private draft', (tester) async {
    await pump(tester, enabled: true);
    await tester.enterText(
      find.byKey(const Key('manual_v2_ideas')),
      'Percent change',
    );
    await tester.tap(find.byKey(const Key('manual_v2_make_plan')));
    await tester.pumpAndSettle();
    expect(find.textContaining('0 of 4 items ready'), findsOneWidget);

    await tester.tap(find.byKey(const Key('manual_v2_copy_prompt')));
    await tester.pumpAndSettle();
    expect(clipboard, contains('FILL EXACTLY THESE 3 SLOTS'));
    final job = RegExp(r'"job": "(J\w{4})"').firstMatch(clipboard!)!.group(1)!;

    // First reply: S1 and S2 only, with no end marker.
    await tester.enterText(
      find.byKey(const Key('manual_v2_paste')),
      jsonEncode({
        'schema': 'la-gen/1.1',
        'job': job,
        'items': [
          {
            'slot': 'S1',
            'kind': 'explanation',
            'concept': 'C1',
            'title': 'Percent change',
            'text': 'Change divided by the original.',
          },
          {
            'slot': 'S2',
            'kind': 'term',
            'concept': 'C1',
            'term': 'Original amount',
            'definition': 'The starting value.',
          },
        ],
      }),
    );
    await tester.tap(find.byKey(const Key('manual_v2_check')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Accepted 2 new item(s)'), findsOneWidget);
    expect(find.textContaining('may have been cut off'), findsOneWidget);
    expect(find.textContaining('Still needed: S3, S4'), findsOneWidget);
    expect(
      find.textContaining('Import the 2 ready item(s) only'),
      findsOneWidget,
    );

    // The rest, as one-object-per-line records.
    await tester.tap(find.byKey(const Key('manual_v2_copy_prompt')));
    await tester.pumpAndSettle();
    expect(clipboard, contains('FILL EXACTLY THESE 2 SLOTS'));
    String q(String slot, String answer) => jsonEncode({
      'slot': slot,
      'kind': 'mcq',
      'concept': 'C1',
      'stem': 'From 50 to 60 is what change?',
      'options': ['10%', '20%', '60%'],
      'answer': answer,
    });
    await tester.enterText(
      find.byKey(const Key('manual_v2_paste')),
      '${q('S3', 'B')}\n${q('S4', 'Z')}\n{"end":"END-$job"}',
    );
    await tester.tap(find.byKey(const Key('manual_v2_check')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Accepted 1 new item(s)'), findsOneWidget);
    expect(find.textContaining('3 of 4 items ready'), findsOneWidget);

    expect(find.textContaining('Unreviewed AI content'), findsOneWidget);
    // The draft has a question with no "why", so a quality tip is offered.
    expect(find.byKey(const Key('manual_v2_quality_tips')), findsOneWidget);
    await tester.tap(find.byKey(const Key('manual_v2_import')));
    await tester.pumpAndSettle();
    expect(find.text('lesson new-lesson'), findsOneWidget);
    final lesson = jsonDecode(imported.single) as Map<String, dynamic>;
    expect(lesson['title'], 'Percentages');
    expect((lesson['questions'] as List).single['correct_answer'], 1);
    expect(lesson['tags'], contains('unreviewed'));
    expect(
      importedSources.single.isEmpty,
      isTrue,
      reason: 'pasted replies carry no AI provenance',
    );
  });

  group('own API key (BYOK)', () {
    const key = ByokConfig(
      provider: AiProvider.gemini,
      apiKey: 'test-key',
      model: 'gemini-flash-latest',
    );

    Future<ProviderContainer> plan(
      WidgetTester tester, {
      required bool available,
      Future<String> Function(String prompt)? reply,
    }) async {
      await pump(
        tester,
        enabled: true,
        extra: [
          byokAvailableProvider.overrideWithValue(available),
          byokRetryDelayProvider.overrideWithValue((_) async {}),
          llmClientFactoryProvider.overrideWithValue(
            (_) => _FakeClient(reply ?? (_) async => ''),
          ),
        ],
      );
      await tester.enterText(
        find.byKey(const Key('manual_v2_ideas')),
        'Percent change',
      );
      await tester.tap(find.byKey(const Key('manual_v2_make_plan')));
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(ManualGenerationV2Screen)),
      );
    }

    testWidgets('hidden unless released and switched on', (tester) async {
      await plan(tester, available: false);
      expect(find.byKey(const Key('manual_v2_byok_setup')), findsNothing);
      expect(find.byKey(const Key('manual_v2_ask_ai')), findsNothing);
      expect(find.byKey(const Key('manual_v2_copy_prompt')), findsOneWidget);
    });

    testWidgets('offers set-up when no key is in this tab', (tester) async {
      await plan(tester, available: true);
      expect(find.byKey(const Key('manual_v2_byok_setup')), findsOneWidget);
      expect(find.byKey(const Key('manual_v2_ask_ai')), findsNothing);
    });

    testWidgets('a reply from the key is checked like a pasted one', (
      tester,
    ) async {
      String? sent;
      final container = await plan(
        tester,
        available: true,
        reply: (prompt) async {
          sent = prompt;
          final job = RegExp(r'"job": "(J\w{4})"').firstMatch(prompt)!.group(1);
          return 'Here you go:\n```json\n${jsonEncode({
            'schema': 'la-gen/1.1',
            'job': job,
            'items': [
              {
                'slot': 'S1',
                'kind': 'explanation',
                'concept': 'C1',
                'title': 'Percent change',
                'text': 'Change divided by the original.',
              },
            ],
          })}\n```';
        },
      );
      container.read(byokSessionProvider.notifier).useConfig(key);
      await tester.pumpAndSettle();
      expect(find.text('Ask Gemini for me'), findsOneWidget);

      await tester.tap(find.byKey(const Key('manual_v2_ask_ai')));
      await tester.pumpAndSettle();
      expect(sent, contains('FILL EXACTLY THESE 3 SLOTS'));
      expect(find.textContaining('Accepted 1 new item(s)'), findsOneWidget);
      expect(find.textContaining('1 of 4 items ready'), findsOneWidget);
    });

    testWidgets('a used-up quota turns Ask off and says so', (tester) async {
      var calls = 0;
      final container = await plan(
        tester,
        available: true,
        reply: (_) async {
          calls++;
          throw const LlmException(
            'quota',
            statusCode: 429,
            kind: LlmFailureKind.quotaExhausted,
          );
        },
      );
      container.read(byokSessionProvider.notifier).useConfig(key);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('manual_v2_ask_ai')));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.byKey(const Key('manual_v2_ask_ai')), findsNothing);
      expect(find.byKey(const Key('manual_v2_byok_paused')), findsOneWidget);
      expect(
        find.textContaining('Your Gemini quota is used up for now'),
        findsWidgets,
      );
      // Copy and paste still works.
      expect(find.byKey(const Key('manual_v2_copy_prompt')), findsOneWidget);

      await tester.tap(find.byKey(const Key('manual_v2_byok_resume')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manual_v2_ask_ai')), findsOneWidget);
    });
  });

  group('free AI (ai.managed)', () {
    Future<void> plan(
      WidgetTester tester, {
      required bool enabled,
      required _FakeManagedApi api,
    }) async {
      await pump(
        tester,
        enabled: true,
        extra: [
          managedAiEnabledProvider.overrideWithValue(enabled),
          managedAiApiProvider.overrideWithValue(api),
          byokRetryDelayProvider.overrideWithValue((_) async {}),
        ],
      );
      await tester.enterText(
        find.byKey(const Key('manual_v2_ideas')),
        'Percent change',
      );
      await tester.tap(find.byKey(const Key('manual_v2_make_plan')));
      await tester.pumpAndSettle();
    }

    String replyFor(String prompt) {
      final job = RegExp(r'"job": "(J\w{4})"').firstMatch(prompt)!.group(1);
      return jsonEncode({
        'schema': 'la-gen/1.1',
        'job': job,
        'items': [
          {
            'slot': 'S1',
            'kind': 'explanation',
            'concept': 'C1',
            'title': 'Percent change',
            'text': 'Change divided by the original.',
          },
        ],
      });
    }

    testWidgets('hidden while the switch is off', (tester) async {
      final api = _FakeManagedApi(
        const ManagedAiStatus(enabled: true, remainingToday: 5),
      );
      await plan(tester, enabled: false, api: api);
      expect(find.byKey(const Key('manual_v2_free_ai')), findsNothing);
      expect(api.generated, 0);
    });

    testWidgets('asks for 18+ once, then the reply is checked like a paste', (
      tester,
    ) async {
      final api = _FakeManagedApi(
        const ManagedAiStatus(enabled: true, remainingToday: 5, dailyLimit: 10),
        reply: replyFor,
      );
      await plan(tester, enabled: true, api: api);
      expect(find.textContaining('5 left for you today'), findsOneWidget);

      await tester.tap(find.byKey(const Key('manual_v2_free_ai')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manual_v2_free_ai_confirm')), findsOneWidget);
      expect(api.generated, 0, reason: 'nothing is sent before confirming');
      await tester.tap(find.byKey(const Key('manual_v2_free_ai_confirm_yes')));
      await tester.pumpAndSettle();

      expect(api.generated, 1);
      expect(find.textContaining('Accepted 1 new item(s)'), findsOneWidget);
      expect(find.textContaining('4 left for you today'), findsOneWidget);

      // No second confirmation.
      await tester.tap(find.byKey(const Key('manual_v2_free_ai')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manual_v2_free_ai_confirm')), findsNothing);
      expect(api.generated, 2);
    });

    testWidgets('when the free allowance runs out it turns off and says so', (
      tester,
    ) async {
      final api = _FakeManagedApi(
        const ManagedAiStatus(enabled: true, remainingToday: 5),
        failure: ManagedAiFailure.paused,
      );
      SharedPreferences.setMockInitialValues({
        'managed_ai_adult_confirmed_v1': true,
      });
      await plan(tester, enabled: true, api: api);
      await tester.tap(find.byKey(const Key('manual_v2_free_ai')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manual_v2_free_ai')), findsNothing);
      expect(find.byKey(const Key('manual_v2_free_ai_off')), findsOneWidget);
      expect(
        find.textContaining("used up today's shared allowance"),
        findsWidgets,
      );
      expect(find.byKey(const Key('manual_v2_copy_prompt')), findsOneWidget);
    });

    testWidgets('with Claude on, the notice names Anthropic and the reply its '
        'author', (tester) async {
      final api = _FakeManagedApi(
        const ManagedAiStatus(enabled: true, remainingToday: 5, claude: true),
        reply: replyFor,
        provider: 'claude',
        model: 'claude-sonnet-5-5',
      );
      await plan(tester, enabled: true, api: api);
      expect(find.textContaining("free AI allowance: 5 left"), findsOneWidget);
      await tester.tap(find.byKey(const Key('manual_v2_free_ai')));
      await tester.pumpAndSettle();
      expect(find.textContaining("Anthropic's Claude"), findsOneWidget);
      expect(find.textContaining("It's for people 18 or older"), findsOneWidget);
      await tester.tap(find.byKey(const Key('manual_v2_free_ai_confirm_yes')));
      await tester.pumpAndSettle();
      expect(api.generated, 1);
      expect(
        find.text('Last reply written by Claude Sonnet 5.5 (Anthropic).'),
        findsOneWidget,
      );
    });

    testWidgets('the saved lesson carries the server receipt of the free-AI '
        'reply that filled it', (tester) async {
      const receipt = '0b7f6f7e-1f1a-4c55-9a43-1b2c3d4e5f60';
      final api = _FakeManagedApi(
        const ManagedAiStatus(enabled: true, remainingToday: 5),
        reply: replyFor,
        provider: 'gemini',
        model: 'gemini-2.5-flash',
        generationId: receipt,
      );
      SharedPreferences.setMockInitialValues({
        'managed_ai_adult_confirmed_v1': true,
      });
      await plan(tester, enabled: true, api: api);
      await tester.tap(find.byKey(const Key('manual_v2_free_ai')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Accepted 1 new item(s)'), findsOneWidget);
      expect(
        find.text('Last reply written by Gemini 2.5 Flash (Google).'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byKey(const Key('manual_v2_import')));
      await tester.tap(find.byKey(const Key('manual_v2_import')));
      await tester.pumpAndSettle();
      expect(importedSources.single.receiptIds, [receipt]);
      expect(importedSources.single.ownKeyModels, isEmpty);
      final lesson = jsonDecode(imported.single) as Map<String, dynamic>;
      expect(lesson['tags'], contains('ai-generated'));
      expect(
        lesson['description'],
        'Private draft written with AI. Not checked by a person.',
      );
    });

    testWidgets('when the monthly allowance is used up it says when it '
        'returns', (tester) async {
      final api = _FakeManagedApi(
        const ManagedAiStatus(enabled: true, remainingToday: 5, claude: true),
        failure: ManagedAiFailure.budget,
        resumesAt: DateTime.utc(2027, 1, 25, 12),
      );
      SharedPreferences.setMockInitialValues({
        'managed_ai_adult_confirmed_v1': true,
      });
      await plan(tester, enabled: true, api: api);
      await tester.tap(find.byKey(const Key('manual_v2_free_ai')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manual_v2_free_ai')), findsNothing);
      expect(find.byKey(const Key('manual_v2_free_ai_off')), findsOneWidget);
      expect(
        find.textContaining("used this month's allowance. It comes back on "),
        findsWidgets,
      );
      expect(find.textContaining('comes back on Mon, Jan 25'), findsWidgets);
      expect(find.byKey(const Key('manual_v2_copy_prompt')), findsOneWidget);
    });

    testWidgets('already paused: the learner is told before asking', (
      tester,
    ) async {
      final api = _FakeManagedApi(
        const ManagedAiStatus(enabled: true, paused: true, remainingToday: 5),
      );
      await plan(tester, enabled: true, api: api);
      expect(find.byKey(const Key('manual_v2_free_ai_off')), findsOneWidget);
      expect(find.byKey(const Key('manual_v2_free_ai')), findsNothing);
    });

    testWidgets('a learner who used today\'s requests is told so', (
      tester,
    ) async {
      final api = _FakeManagedApi(
        const ManagedAiStatus(enabled: true, remainingToday: 0),
      );
      await plan(tester, enabled: true, api: api);
      expect(
        find.textContaining("You've used your free AI requests for today"),
        findsOneWidget,
      );
    });
  });

  testWidgets('invalid plans explain themselves', (tester) async {
    await pump(tester, enabled: true);
    await tester.tap(find.byKey(const Key('manual_v2_make_plan')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('manual_v2_plan_error')), findsOneWidget);
    expect(find.byKey(const Key('manual_v2_copy_prompt')), findsNothing);
  });

  testWidgets('a saved job is offered and resumes with its items', (
    tester,
  ) async {
    final job = ManualJob.plan(
      ManualJobRequest(
        subject: 'Saved topic',
        concepts: ['Idea'],
        questionsPerConcept: 0,
        includeTerms: false,
      ),
    );
    final saved = ManualJobSession(job)
      ..applyPaste(
        jsonEncode({
          'schema': 'la-gen/1.1',
          'job': job.plan.jobCode,
          'items': [
            {
              'slot': 'S1',
              'kind': 'explanation',
              'concept': 'C1',
              'title': 'Idea',
              'text': 'Explained.',
            },
          ],
        }),
      );
    await ManualJobStore(editorId: 'earlier').save('owner-1', saved);

    await pump(tester, enabled: true);
    expect(find.byKey(const Key('manual_v2_resume_card')), findsOneWidget);
    expect(find.textContaining('"Saved topic", 1 of 1 items ready'), findsOne);
    await tester.tap(find.byKey(const Key('manual_v2_resume')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of 1 items ready'), findsWidgets);
    expect(find.byKey(const Key('manual_v2_import')), findsOneWidget);
  });

  testWidgets('progress is saved after checking a reply', (tester) async {
    await pump(tester, enabled: true);
    await tester.enterText(find.byKey(const Key('manual_v2_ideas')), 'Idea');
    await tester.tap(find.byKey(const Key('manual_v2_make_plan')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('manual_v2_save_status'))).data,
      'Saved on this device.',
    );
    final stored = await ManualJobStore(editorId: 'x').load('owner-1');
    expect(stored!.session.job.request.subject, 'Percentages');
  });

  group('AI chat capability profile', () {
    ModelSizeTier tier(WidgetTester tester) => tester
        .widget<SegmentedButton<ModelSizeTier>>(
          find.byKey(const Key('manual_v2_tier')),
        )
        .selected
        .single;

    testWidgets('picking a chat applies its saved suggestion', (tester) async {
      var p = const ModelCapabilityProfile(label: AiChatLabel.gemini);
      for (var i = 0; i < 3; i++) {
        p = p.record(
          const ReplyObservation(
            mode: ManualOutputMode.package,
            requested: 3,
            filled: 3,
            itemProblems: 0,
            unreadable: false,
            endMarker: true,
          ),
        );
      }
      await ModelCapabilityStore().save(
        'owner-1',
        CapabilityProfiles(profiles: {AiChatLabel.gemini: p}),
      );
      await pump(tester, enabled: true);
      expect(tier(tester), ModelSizeTier.compact);
      expect(find.byKey(const Key('manual_v2_ai_suggestion')), findsNothing);

      await tester.tap(find.byKey(const Key('manual_v2_ai_gemini')));
      await tester.pumpAndSettle();
      expect(tier(tester), ModelSizeTier.standard);
      expect(find.textContaining('Based on 3 replies'), findsOneWidget);
      expect(
        (await ModelCapabilityStore().load('owner-1')).selected,
        AiChatLabel.gemini,
      );
    });

    testWidgets('a checked reply counts once, and can be forgotten', (
      tester,
    ) async {
      await pump(tester, enabled: true);
      await tester.tap(find.byKey(const Key('manual_v2_ai_claude')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Not enough replies'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('manual_v2_ideas')), 'Idea');
      await tester.tap(find.byKey(const Key('manual_v2_make_plan')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manual_v2_copy_prompt')));
      await tester.pumpAndSettle();
      final job = RegExp(
        r'"job": "(J\w{4})"',
      ).firstMatch(clipboard!)!.group(1)!;
      await tester.enterText(
        find.byKey(const Key('manual_v2_paste')),
        jsonEncode({
          'schema': 'la-gen/1.1',
          'job': job,
          'items': [
            {
              'slot': 'S1',
              'kind': 'explanation',
              'concept': 'C1',
              'title': 'Idea',
              'text': 'Explained.',
            },
          ],
          'end': 'END-$job',
        }),
      );
      await tester.tap(find.byKey(const Key('manual_v2_check')));
      await tester.pumpAndSettle();
      // Checking the same reply again without a new prompt is not counted.
      await tester.tap(find.byKey(const Key('manual_v2_check')));
      await tester.pumpAndSettle();

      final saved = await ModelCapabilityStore().load('owner-1');
      final claude = saved.profileFor(AiChatLabel.claude);
      expect(claude.replies, 1);
      expect(claude.clean, 0, reason: 'asked for 3 slots, filled 1');
      expect(claude.missingEnd, 0);
      final raw = jsonEncode(claude.toJson());
      expect(raw, isNot(contains('Explained')));

      await tester.tap(find.byKey(const Key('manual_v2_ai_forget')));
      await tester.pumpAndSettle();
      final cleared = await ModelCapabilityStore().load('owner-1');
      expect(cleared.profiles, isEmpty);
      expect(cleared.selected, AiChatLabel.claude);
    });

    testWidgets('no chat picked: nothing is learned', (tester) async {
      await pump(tester, enabled: true);
      await tester.enterText(find.byKey(const Key('manual_v2_ideas')), 'Idea');
      await tester.tap(find.byKey(const Key('manual_v2_make_plan')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('manual_v2_copy_prompt')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('manual_v2_paste')), '{}');
      await tester.tap(find.byKey(const Key('manual_v2_check')));
      await tester.pumpAndSettle();
      expect((await ModelCapabilityStore().load('owner-1')).profiles, isEmpty);
    });
  });

  group('blocked clipboard (browsers may refuse access)', () {
    void blockClipboard() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData' ||
                call.method == 'Clipboard.getData') {
              throw PlatformException(code: 'NotAllowedError');
            }
            if (call.method == 'Clipboard.hasStrings') return {'value': false};
            return null;
          });
    }

    String reply(String job) => jsonEncode({
      'schema': 'la-gen/1.1',
      'job': job,
      'items': [
        {
          'slot': 'S1',
          'kind': 'explanation',
          'concept': 'C1',
          'title': 'Idea',
          'text': 'Explained.',
        },
      ],
      'end': 'END-$job',
    });

    Future<String> planOneSlot(WidgetTester tester) async {
      await pump(tester, enabled: true);
      await tester.tap(find.byKey(const Key('manual_v2_ai_claude')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('manual_v2_ideas')), 'Idea');
      await tester.tap(find.byKey(const Key('manual_v2_questions')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('0 questions per idea').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Key terms'));
      await tester.tap(find.byKey(const Key('manual_v2_make_plan')));
      await tester.pumpAndSettle();
      final progress = tester
          .widget<Text>(find.byKey(const Key('manual_v2_progress')))
          .data!;
      expect(progress, contains('0 of 1 items ready'));
      return RegExp(r'Job (J\w{4})').firstMatch(progress)!.group(1)!;
    }

    Future<void> checkReply(WidgetTester tester, String job) async {
      await tester.enterText(
        find.byKey(const Key('manual_v2_paste')),
        reply(job),
      );
      await tester.tap(find.byKey(const Key('manual_v2_check')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Accepted 1 new item(s)'), findsOneWidget);
    }

    testWidgets('a failed copy explains itself and the reply still counts', (
      tester,
    ) async {
      final job = await planOneSlot(tester);
      blockClipboard();
      await tester.tap(find.byKey(const Key('manual_v2_copy_prompt')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining("Couldn't copy automatically"), findsOne);

      await checkReply(tester, job);
      final p = (await ModelCapabilityStore().load(
        'owner-1',
      )).profileFor(AiChatLabel.claude);
      expect(p.replies, 1);
      expect(p.clean, 1);
    });

    testWidgets('copying by hand from "Show the prompt" counts too', (
      tester,
    ) async {
      final job = await planOneSlot(tester);
      await tester.tap(find.text('Show the prompt'));
      await tester.pumpAndSettle();
      await checkReply(tester, job);
      final p = (await ModelCapabilityStore().load(
        'owner-1',
      )).profileFor(AiChatLabel.claude);
      expect(p.replies, 1);
    });

    testWidgets('a blocked paste explains itself', (tester) async {
      await planOneSlot(tester);
      blockClipboard();
      await tester.tap(find.text('Paste from clipboard'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining("Couldn't read the clipboard"), findsOne);
    });
  });

  testWidgets(
    'after a refresh, saved work appears once the switch settings arrive',
    (tester) async {
      final job = ManualJob.plan(
        ManualJobRequest(
          subject: 'Saved topic',
          concepts: ['Idea'],
          questionsPerConcept: 0,
          includeTerms: false,
        ),
      );
      await ManualJobStore(
        editorId: 'earlier',
      ).save('owner-1', ManualJobSession(job));
      await ModelCapabilityStore().save(
        'owner-1',
        const CapabilityProfiles(selected: AiChatLabel.gemini),
      );

      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Switch settings load after the first frame, as on a page refresh.
      final switchOn = StateProvider<bool>((ref) => false);
      final container = ProviderContainer(
        overrides: [
          manualGenerationV2EnabledProvider.overrideWith(
            (ref) => ref.watch(switchOn),
          ),
          manualJobOwnerProvider.overrideWithValue('owner-1'),
          reuseSourcesProvider.overrideWith((ref) async => const []),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ManualGenerationV2Screen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manual_v2_disabled')), findsOneWidget);

      container.read(switchOn.notifier).state = true;
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manual_v2_resume_card')), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('manual_v2_ai_gemini')))
            .selected,
        isTrue,
      );
    },
  );

  testWidgets('the optional quick test sets a starting suggestion', (
    tester,
  ) async {
    await pump(tester, enabled: true);
    expect(find.byKey(const Key('manual_v2_probe')), findsNothing);
    await tester.tap(find.byKey(const Key('manual_v2_ai_copilot')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quick test of this AI (optional)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('manual_v2_probe_copy')));
    await tester.pumpAndSettle();
    expect(clipboard, contains('la-probe/1'));

    await tester.enterText(
      find.byKey(const Key('manual_v2_probe_reply')),
      '{"schema":"la-probe/1","items":[{"n":1,"v":"ok"},{"n":2,"v":"ok"}],'
      '"end":"END-PROBE"}',
    );
    await tester.tap(find.byKey(const Key('manual_v2_probe_check')));
    await tester.pumpAndSettle();
    expect(find.textContaining('It worked'), findsOneWidget);
    expect(
      tester
          .widget<SegmentedButton<ModelSizeTier>>(
            find.byKey(const Key('manual_v2_tier')),
          )
          .selected
          .single,
      ModelSizeTier.standard,
    );
    final saved = (await ModelCapabilityStore().load(
      'owner-1',
    )).profileFor(AiChatLabel.copilot);
    expect(saved.probePassed, isTrue);
    expect(saved.replies, 0, reason: 'a probe is not a real reply');
  });

  group('Reuse Gate', () {
    const lesson = ReuseSource(
      kind: ReuseSourceKind.lesson,
      id: 'lesson-pc',
      title: 'Percentages: percent change',
      tags: ['percentages'],
    );

    Future<void> plan(WidgetTester tester, String ideas) async {
      await tester.enterText(find.byKey(const Key('manual_v2_ideas')), ideas);
      await tester.tap(find.byKey(const Key('manual_v2_make_plan')));
      await tester.pumpAndSettle();
    }

    testWidgets('a covering lesson pauses the plan; override records it', (
      tester,
    ) async {
      await pump(tester, enabled: true, sources: [lesson]);
      await plan(tester, 'Percent change');
      expect(find.text('We already have this'), findsOneWidget);
      expect(
        find.byKey(const Key('manual_v2_reuse_lesson_lesson-pc')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('manual_v2_copy_prompt')), findsNothing);

      await tester.tap(find.byKey(const Key('manual_v2_reuse_override')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manual_v2_copy_prompt')), findsOneWidget);
      final saved = await ManualJobStore(editorId: 'x').load('owner-1');
      expect(saved!.session.resolution!.reason, contains('own version'));
      expect(saved.session.resolution!.eligibleAssetRef, 'lesson:lesson-pc');
    });

    testWidgets('partly covered: plan only what is missing', (tester) async {
      await pump(tester, enabled: true, sources: [lesson]);
      await plan(tester, 'Percent change\nCompound interest');
      expect(find.text('Some of this already exists'), findsOneWidget);
      expect(find.textContaining('Already covered: Percent change'), findsOne);
      await tester.tap(find.byKey(const Key('manual_v2_reuse_missing')));
      await tester.pumpAndSettle();
      final saved = await ManualJobStore(editorId: 'x').load('owner-1');
      expect(saved!.session.job.request.concepts, ['Compound interest']);
    });

    testWidgets('a free open textbook section is offered before AI', (
      tester,
    ) async {
      final opened = <Uri>[];
      const section = ReuseSource(
        kind: ReuseSourceKind.openSection,
        id: 'https://openstax.org/books/prealgebra/pages/6-1-understand-percent',
        title: '6.1 Understand Percent',
        text: 'Percents prealgebra math',
        tags: ['percent change'],
        url:
            'https://openstax.org/books/prealgebra/pages/6-1-understand-percent',
        credit: 'OpenStax Prealgebra · CC BY 4.0',
      );
      await pump(
        tester,
        enabled: true,
        sources: [section],
        extra: [
          externalLinkLauncherProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return true;
          }),
        ],
      );
      await plan(tester, 'Percent change');
      expect(find.text('Free open content covers this'), findsOneWidget);
      expect(
        find.textContaining('OpenStax Prealgebra · CC BY 4.0'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('manual_v2_copy_prompt')), findsNothing);

      await tester.tap(find.text('6.1 Understand Percent'));
      await tester.pumpAndSettle();
      expect(opened.single.toString(), section.url);

      // The learner can still make their own with AI.
      await tester.tap(find.byKey(const Key('manual_v2_reuse_override')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('manual_v2_copy_prompt')), findsOneWidget);
    });

    testWidgets('nothing similar: the plan starts straight away', (
      tester,
    ) async {
      await pump(tester, enabled: true, sources: [lesson]);
      await plan(tester, 'Compound interest');
      expect(find.byKey(const Key('manual_v2_reuse_card')), findsNothing);
      expect(find.byKey(const Key('manual_v2_copy_prompt')), findsOneWidget);
    });
  });

  testWidgets('a weak question can be redone with the AI', (tester) async {
    await pump(tester, enabled: true);
    await tester.enterText(find.byKey(const Key('manual_v2_ideas')), 'Idea');
    await tester.tap(find.byKey(const Key('manual_v2_questions')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 questions per idea').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Key terms'));
    await tester.tap(find.byKey(const Key('manual_v2_make_plan')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('manual_v2_copy_prompt')));
    await tester.pumpAndSettle();
    final job = RegExp(r'"job": "(J\w{4})"').firstMatch(clipboard!)!.group(1)!;

    Map<String, Object> mcq(List<String> options) => {
      'slot': 'S2',
      'kind': 'mcq',
      'concept': 'C1',
      'stem': 'Which is right?',
      'options': options,
      'answer': 'A',
      'why': 'Because the first option is the correct one here.',
    };
    String reply(List<Map<String, Object>> items) => jsonEncode({
      'schema': 'la-gen/1.1',
      'job': job,
      'items': items,
      'end': 'END-$job',
    });
    const explanation = {
      'slot': 'S1',
      'kind': 'explanation',
      'concept': 'C1',
      'title': 'Idea',
      'text':
          'A full explanation of the idea that is long enough to pass '
          'the quality check without any trouble at all.',
    };

    await tester.enterText(
      find.byKey(const Key('manual_v2_paste')),
      reply([
        explanation,
        mcq([
          'The long and obviously detailed correct answer here',
          'No',
          'Maybe',
        ]),
      ]),
    );
    await tester.tap(find.byKey(const Key('manual_v2_check')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('manual_v2_quality_tips')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('S2 · Question 1: The right answer is much'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('manual_v2_redo')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of 2 items ready'), findsOneWidget);
    await tester.tap(find.byKey(const Key('manual_v2_copy_prompt')));
    await tester.pumpAndSettle();
    expect(clipboard, contains('IMPROVE THESE'));
    expect(clipboard, contains('- S2: The right answer is much longer'));

    await tester.enterText(
      find.byKey(const Key('manual_v2_paste')),
      reply([
        mcq(['Paris', 'Rome', 'Madrid']),
      ]),
    );
    await tester.tap(find.byKey(const Key('manual_v2_check')));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 of 2 items ready'), findsOneWidget);
    // Only the lesson-level tip (one question is few) is left; S2 is fixed.
    await tester.tap(find.byKey(const Key('manual_v2_quality_tips')));
    await tester.pumpAndSettle();
    expect(find.textContaining('S2 · Question'), findsNothing);
    expect(find.byKey(const Key('manual_v2_redo')), findsNothing);
  });
}

class _FakeClient implements LlmClient {
  _FakeClient(this.reply);

  final Future<String> Function(String prompt) reply;

  @override
  Future<String> generateText({
    required String prompt,
    int maxOutputTokens = 8192,
  }) => reply(prompt);

  @override
  Future<List<String>> listModels() async => const [];

  @override
  Future<String> generateStructuredJson({
    required String prompt,
    required Map<String, dynamic> jsonSchema,
    String? systemPrompt,
  }) => throw UnimplementedError();
}

class _FakeManagedApi implements ManagedAiApi {
  _FakeManagedApi(
    this._status, {
    this.reply,
    this.failure,
    this.resumesAt,
    this.provider,
    this.model,
    this.generationId,
  });

  final ManagedAiStatus _status;
  final String Function(String prompt)? reply;
  final ManagedAiFailure? failure;
  final DateTime? resumesAt;
  final String? provider;
  final String? model;
  final String? generationId;
  int generated = 0;
  int _left = -1;

  @override
  Future<ManagedAiStatus> status() async => _status;

  @override
  Future<ManagedAiReply> generate(String prompt) async {
    generated++;
    if (failure != null) {
      throw ManagedAiException(failure!, resumesAt: resumesAt);
    }
    if (_left < 0) _left = _status.remainingToday;
    _left--;
    return (
      text: reply!(prompt),
      remainingToday: _left,
      provider: provider,
      model: model,
      generationId: generationId,
    );
  }
}
