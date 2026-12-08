import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/models/resume/resume_from_app.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';
import 'package:learning_pwa/providers/resume_from_app_provider.dart';
import 'package:learning_pwa/providers/resume_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/resume/resume_builder_screen.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';

import '../../test_helpers/resume_fakes.dart';

const _account = '11111111-1111-4111-8111-111111111111';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late MemoryResumeStore store;
  String? clipboard;

  setUp(() {
    store = MemoryResumeStore();
    clipboard = null;
  });

  Future<void> open(
    WidgetTester tester, {
    bool fromApp = true,
    List<ResumeStudyLine> lines = const [
      ResumeStudyLine(
        key: 'v1',
        title: 'CLEP College Algebra',
        practiced: 12,
        total: 60,
      ),
    ],
    Resume? saved,
  }) async {
    if (saved != null) store.saved[_account] = saved;
    tester.view.physicalSize = const Size(1000, 8000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final words = File(onetJobWordsAsset).readAsStringSync();
    final router = GoRouter(
      initialLocation: '/resume',
      routes: [
        GoRoute(
          path: '/library',
          builder: (_, __) => const Scaffold(body: Text('library-page')),
        ),
        GoRoute(
          path: '/resume',
          builder: (_, __) => const ResumeBuilderScreen(),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          siteFeatureSnapshotProvider.overrideWith(
            (ref) async => const <String, SiteFeatureSetting>{},
          ),
          resumeBuilderSwitchProvider.overrideWithValue(true),
          resumeIsChildProvider.overrideWithValue(false),
          resumeOwnerProvider.overrideWithValue(_account),
          resumeStoreProvider.overrideWithValue(store),
          resumeTeenProvider.overrideWithValue(false),
          resumeFilesProvider.overrideWithValue(FakeResumeFiles()),
          resumeExportProvider.overrideWithValue(FakeResumeExport()),
          resumeFromAppEnabledProvider.overrideWithValue(fromApp),
          resumeStudyLinesProvider.overrideWith((ref) async => lines),
          onetJobWordsLoaderProvider.overrideWithValue(() async => words),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await settle(tester);
  }

  Future<void> expand(WidgetTester tester, String key) async {
    final panel = find.byKey(Key(key));
    await tester.ensureVisible(panel);
    await tester.tap(
      find.descendant(of: panel, matching: find.byType(ListTile)).first,
    );
    await settle(tester);
  }

  Future<void> waitForSave() async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  testWidgets('switch off: none of the three cards', (tester) async {
    await open(tester, fromApp: false);
    expect(find.text(ResumeTexts.sharedDevice), findsOneWidget);
    for (final key in [
      'resume-from-app-study',
      'resume-from-app-job-words',
      'resume-from-app-job-ad',
    ]) {
      expect(find.byKey(Key(key)), findsNothing, reason: key);
    }
  });

  testWidgets('a study line is added to Education only when tapped', (
    tester,
  ) async {
    await open(tester);
    expect(store.saved[_account], isNull);

    await expand(tester, 'resume-from-app-study');
    expect(
      find.text('Studied CLEP College Algebra: 12 of 60 topics practiced'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('resume-study-add-v1')));
    await settle(tester);
    await tester.runAsync(waitForSave);
    await settle(tester);

    final education = store.saved[_account]!.education.single;
    expect(education.institution, ResumeTexts.studyInstitution);
    expect(
      education.credential,
      'Studied CLEP College Algebra: 12 of 60 topics practiced',
    );
    expect(find.byKey(const Key('resume-study-add-v1')), findsNothing);
    expect(find.text(ResumeTexts.addedToEducation), findsOneWidget);
    expect(
      find.byKey(const Key('resume-field-edu-0-credential')),
      findsOneWidget,
    );
  });

  testWidgets('with nothing practised it says so', (tester) async {
    await open(tester, lines: const []);
    await expand(tester, 'resume-from-app-study');
    expect(find.text(ResumeTexts.fromAppEmpty), findsOneWidget);
  });

  testWidgets(
    'words for a job: skills go to Skills, tasks are copied, credit shown',
    (tester) async {
      await open(
        tester,
        saved: const Resume(name: 'Sam', skills: ['Speaking']),
      );
      await expand(tester, 'resume-from-app-job-words');
      expect(find.byKey(const Key('resume-onet-credit')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('resume-job-words-search')),
        'cashier',
      );
      await settle(tester);
      await tester.tap(find.byKey(const Key('resume-job-41-2011.00')));
      await settle(tester);
      expect(find.text('Cashiers'), findsOneWidget);

      // Already on the résumé: shown as held, not offered again.
      expect(
        find.descendant(
          of: find.byKey(const Key('resume-skill-word-Speaking')),
          matching: find.byIcon(Icons.check),
        ),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('resume-skill-word-Service Orientation')),
      );
      await tester.tap(
        find.byKey(const Key('resume-skill-word-Service Orientation')),
      );
      await settle(tester);
      await tester.runAsync(waitForSave);
      await settle(tester);
      expect(store.saved[_account]!.skills, [
        'Speaking',
        'Service Orientation',
      ]);
      expect(find.text(ResumeTexts.skillAdded), findsOneWidget);
      final skillsField = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const Key('resume-field-skills')),
          matching: find.byType(EditableText),
        ),
      );
      expect(skillsField.controller.text, 'Speaking\nService Orientation');

      await tester.ensureVisible(find.byKey(const Key('resume-task-0')));
      await tester.tap(find.byKey(const Key('resume-task-0')));
      await settle(tester);
      expect(clipboard, isNotNull);
      expect(clipboard, isNotEmpty);
    },
  );

  testWidgets('a job name nobody has says to try another', (tester) async {
    await open(tester);
    await expand(tester, 'resume-from-app-job-words');
    await tester.enterText(
      find.byKey(const Key('resume-job-words-search')),
      'qqqzz',
    );
    await settle(tester);
    expect(find.text(ResumeTexts.jobWordsNone), findsOneWidget);
  });

  testWidgets('a job ad is compared with the résumé and not saved', (
    tester,
  ) async {
    await open(
      tester,
      saved: const Resume(
        name: 'Sam',
        summary: 'Friendly; good with customers and payments.',
      ),
    );
    await expand(tester, 'resume-from-app-job-ad');
    await tester.enterText(
      find.byKey(const Key('resume-job-ad-text')),
      'Cashier wanted. Greet customers, take cash and card payments, restock shelves.',
    );
    await tester.tap(find.byKey(const Key('resume-job-ad-compare')));
    await settle(tester);

    Finder chip(String kind, String word) => find.descendant(
      of: find.byKey(Key('resume-job-ad-$kind')),
      matching: find.text(word),
    );
    expect(chip('found', 'customers'), findsOneWidget);
    expect(chip('found', 'payments'), findsOneWidget);
    expect(chip('missing', 'cashier'), findsOneWidget);
    expect(chip('missing', 'shelves'), findsOneWidget);
    expect(find.text(ResumeTexts.adMissingNote), findsOneWidget);

    await tester.runAsync(waitForSave);
    final kept = store.saved[_account]!;
    expect(kept.toString(), isNot(contains('restock')));
    expect(kept.summary, 'Friendly; good with customers and payments.');
  });
}
