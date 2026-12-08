import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/resume/resume.dart';
import 'package:learning_pwa/models/resume/resume_texts.dart';
import 'package:learning_pwa/providers/resume_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/resume/resume_builder_screen.dart';
import 'package:learning_pwa/services/governance/site_feature_service.dart';
import 'package:learning_pwa/services/resume/resume_store.dart';

import '../../test_helpers/resume_fakes.dart';

const _account = '11111111-1111-4111-8111-111111111111';

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late MemoryResumeStore store;
  late FakeResumeFiles files;
  late FakeResumeExport export;
  String? clipboard;

  setUp(() {
    store = MemoryResumeStore();
    files = FakeResumeFiles();
    export = FakeResumeExport();
    clipboard = null;
  });

  Future<void> open(
    WidgetTester tester, {
    bool enabled = true,
    bool? isChild = false,
    bool teen = false,
    String owner = _account,
  }) async {
    tester.view.physicalSize = const Size(1000, 6000);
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
          resumeBuilderSwitchProvider.overrideWithValue(enabled),
          resumeIsChildProvider.overrideWithValue(isChild),
          resumeOwnerProvider.overrideWithValue(owner),
          resumeStoreProvider.overrideWithValue(store),
          resumeTeenProvider.overrideWithValue(teen),
          resumeFilesProvider.overrideWithValue(files),
          resumeExportProvider.overrideWithValue(export),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await settle(tester);
  }

  Finder field(String key) => find.byKey(Key('resume-field-$key'));

  testWidgets('says where it is kept; offers only ATS-safe fields', (
    tester,
  ) async {
    await open(tester);

    expect(find.text(ResumeTexts.sharedDevice), findsOneWidget);
    for (final h in [
      ResumeTexts.contact,
      ResumeTexts.summary,
      ResumeTexts.experience,
      ResumeTexts.education,
      ResumeTexts.skills,
      ResumeTexts.certifications,
    ]) {
      expect(find.text(h), findsWidgets, reason: h);
    }
    for (final banned in [
      'Photo',
      'Date of birth',
      'Social Security',
      'Address',
    ]) {
      expect(find.widgetWithText(TextFormField, banned), findsNothing);
    }
  });

  testWidgets('saves to this browser as it is typed', (tester) async {
    await open(tester);
    await tester.enterText(field('name'), 'Ana Díaz');
    await tester.enterText(field('email'), 'ana@example.invalid');
    await settle(tester);

    expect(store.saved[_account]?.name, 'Ana Díaz');
    expect(store.saved[_account]?.email, 'ana@example.invalid');
  });

  testWidgets('warns about a number shaped like an SSN', (tester) async {
    await open(tester);
    await tester.enterText(field('summary'), 'My number is 123-45-6789');
    await settle(tester);

    expect(find.text(ResumeTexts.ssnWarning), findsOneWidget);
    expect(find.text('• ${ResumeTexts.checkSsn}'), findsOneWidget);

    await tester.enterText(field('summary'), 'Call 555-010-2030');
    await settle(tester);
    expect(find.text(ResumeTexts.ssnWarning), findsNothing);
  });

  testWidgets('federal job: warns past two pages', (tester) async {
    store.saved[_account] = const Resume(name: 'Ana');
    export.pages = 3;
    await open(tester);
    expect(find.byKey(const Key('resume-federal-too-long')), findsNothing);

    await tester.tap(find.byKey(const Key('resume-federal')));
    await settle(tester);
    expect(find.text(ResumeTexts.federalTooLong(3)), findsOneWidget);

    export.pages = 2;
    await tester.enterText(field('name'), 'Ana D');
    await settle(tester);
    expect(find.byKey(const Key('resume-federal-too-long')), findsNothing);
    expect(store.saved[_account]!.federalJob, isTrue);
  });

  testWidgets('adds and removes experience without losing other entries', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('resume-add-experience')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('resume-add-experience')));
    await settle(tester);
    await tester.enterText(field('exp-0-title'), 'First');
    await tester.enterText(field('exp-1-title'), 'Second');
    await tester.enterText(
      field('exp-1-highlights'),
      'Trained 2 staff\nCut errors',
    );
    await settle(tester);

    await tester.tap(find.text(ResumeTexts.remove).first);
    await settle(tester);

    final saved = store.saved[_account]!;
    expect(saved.experience.single.title, 'Second');
    expect(saved.experience.single.highlights, [
      'Trained 2 staff',
      'Cut errors',
    ]);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: field('exp-0-title'),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      'Second',
    );
  });

  testWidgets('exports PDF, Word, text and JSON in the browser only', (
    tester,
  ) async {
    store.saved[_account] = const Resume(
      name: 'Ana Díaz',
      email: 'ana@example.invalid',
      skills: ['Excel'],
    );
    await open(tester);

    await tester.tap(find.byKey(const Key('resume-export-pdf')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('resume-export-docx')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('resume-export-json')));
    await settle(tester);

    expect(files.downloads.map((d) => d.name), [
      'Ana Díaz resume.pdf',
      'Ana Díaz resume.docx',
      'Ana Díaz resume.json',
    ]);
    expect(files.downloads.map((d) => d.mime), [
      'application/pdf',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/json',
    ]);
    expect(
      jsonDecode(utf8.decode(files.downloads.last.bytes))['basics']['name'],
      'Ana Díaz',
    );
    expect(find.text(ResumeTexts.downloaded), findsWidgets);

    await tester.tap(find.byKey(const Key('resume-copy-text')));
    await settle(tester);
    expect(clipboard, startsWith('Ana Díaz\n\nCONTACT\nana@example.invalid'));
  });

  testWidgets('nothing to export while empty', (tester) async {
    await open(tester);
    for (final key in [
      'resume-export-pdf',
      'resume-export-docx',
      'resume-copy-text',
      'resume-export-json',
    ]) {
      expect(
        tester.widget<ButtonStyleButton>(find.byKey(Key(key))).onPressed,
        isNull,
        reason: key,
      );
    }
    expect(find.byKey(const Key('resume-delete')), findsNothing);
  });

  testWidgets('opens a JSON Resume backup after asking', (tester) async {
    store.saved[_account] = const Resume(name: 'Old');
    files.picked = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'basics': {'name': 'New', 'image': 'x.png'},
          'work': [
            {'name': 'Shop', 'position': 'Clerk'},
          ],
        }),
      ),
    );
    await open(tester);

    await tester.tap(find.byKey(const Key('resume-import-json')));
    await settle(tester);
    expect(find.text(ResumeTexts.importReplaceTitle), findsOneWidget);
    await tester.tap(find.byKey(const Key('resume-confirm')));
    await settle(tester);

    expect(store.saved[_account]!.name, 'New');
    expect(store.saved[_account]!.experience.single.title, 'Clerk');
    expect(find.text(ResumeTexts.importedSkipped(['photo'])), findsOneWidget);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: field('name'),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      'New',
    );
  });

  testWidgets('a file that is not JSON Resume changes nothing', (tester) async {
    store.saved[_account] = const Resume(name: 'Old');
    files.picked = Uint8List.fromList(utf8.encode('not json'));
    await open(tester);
    await tester.tap(find.byKey(const Key('resume-import-json')));
    await settle(tester);

    expect(find.text(ResumeTexts.importFailed), findsOneWidget);
    expect(store.saved[_account]!.name, 'Old');
  });

  testWidgets('Delete my résumé asks, then clears this browser', (
    tester,
  ) async {
    store.saved[_account] = const Resume(name: 'Ana');
    await open(tester);

    await tester.tap(find.byKey(const Key('resume-delete')));
    await settle(tester);
    expect(find.text(ResumeTexts.deleteBody), findsOneWidget);
    await tester.tap(find.text(ResumeTexts.cancel));
    await settle(tester);
    expect(store.saved, contains(_account));

    await tester.tap(find.byKey(const Key('resume-delete')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('resume-confirm')));
    await settle(tester);

    expect(store.saved, isEmpty);
    expect(find.text(ResumeTexts.deleted), findsOneWidget);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: field('name'),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      '',
    );
  });

  testWidgets('teen tips open for a stated teenager, folded otherwise', (
    tester,
  ) async {
    await open(tester, teen: true);
    expect(find.text('• ${ResumeTexts.teenTips.first}'), findsOneWidget);
  });

  testWidgets('tips are folded for others but still offered', (tester) async {
    await open(tester);
    expect(find.text(ResumeTexts.teenTipsTitle), findsOneWidget);
    expect(find.text('• ${ResumeTexts.teenTips.first}'), findsNothing);
  });

  testWidgets("a guest's résumé can be used after signing in", (tester) async {
    store.saved[ResumeStore.guestOwner] = const Resume(name: 'From guest');
    await open(tester);

    await tester.tap(find.text(ResumeTexts.guestUse));
    await settle(tester);

    expect(store.saved.keys, [_account]);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: field('name'),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      'From guest',
    );
  });

  testWidgets("never on a child's profile", (tester) async {
    store.saved['child'] = const Resume(name: 'x');
    await open(tester, isChild: true, owner: 'child');
    expect(find.byType(ResumeBuilderScreen), findsNothing);
    expect(find.text('library-page'), findsOneWidget);
  });

  testWidgets('waits while it is unknown whether this is a child', (
    tester,
  ) async {
    await open(tester, isChild: null);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(ResumeTexts.sharedDevice), findsNothing);
  });

  testWidgets('switch off: leaves for Library', (tester) async {
    await open(tester, enabled: false);
    expect(find.text('library-page'), findsOneWidget);
  });
}
