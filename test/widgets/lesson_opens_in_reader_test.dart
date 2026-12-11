import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:learning_pwa/models/concept_content.dart';
import 'package:learning_pwa/models/lesson.dart';
import 'package:learning_pwa/models/lesson_block.dart';
import 'package:learning_pwa/models/lesson_content.dart';
import 'package:learning_pwa/models/unified_lesson.dart';
import 'package:learning_pwa/models/hands_free_settings.dart';
import 'package:learning_pwa/providers/hands_free_settings_provider.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/lesson_progress_provider.dart';
import 'package:learning_pwa/providers/lesson_provider.dart';
import 'package:learning_pwa/providers/unified_lesson_provider.dart';
import 'package:learning_pwa/screens/study/concept_screen.dart';
import 'package:learning_pwa/providers/study_provider.dart';
import 'package:learning_pwa/screens/study/lesson_screen.dart';
import 'package:learning_pwa/widgets/lesson/rich_lesson_reader.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helper.dart';
import '../test_helpers/fake_study_notifier.dart';

/// A lesson opens in the reader, under one title bar, and does not claim to be
/// finished before the learner says so (learner-facing review, 2026-12-03).
void main() {
  late Directory storage;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await TestHelper.initializeSupabase();
    storage = Directory.systemTemp.createTempSync('lesson_opens_');
    Hive.init(storage.path);
  });
  tearDownAll(() async {
    await Hive.close();
    storage.deleteSync(recursive: true);
  });

  final now = DateTime.utc(2026, 12, 3);
  final lesson = Lesson(
    id: 'lesson-1',
    title: 'Photosynthesis',
    tags: const [],
    createdAt: now,
    updatedAt: now,
    userId: 'someone-else',
    visibility: 'public',
    terms: const [],
    questions: const [],
    concepts: const [],
  );

  final plantsBlock = LessonBlock(
    id: 'b1',
    lessonId: 'lesson-1',
    sortOrder: 1,
    blockType: LessonBlockType.markdown,
    content: const {'body': 'Plants use light.'},
    createdAt: now,
    updatedAt: now,
  );

  Future<void> pump(
    WidgetTester tester, {
    List<LessonContent>? content,
    List<LessonBlock>? blocks,
  }) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        studyProvider.overrideWith((ref) => FakeStudyNotifier()),
        handsFreeSettingsProvider
            .overrideWith((ref) => _FakeHandsFreeSettingsNotifier()),
        learnerIdProvider.overrideWith((ref) => 'learner-1'),
        lessonProvider('lesson-1').overrideWith((ref) => FullLesson(
              lesson: lesson,
              lessonContent: content ??
                  [
                    ConceptContent(
                      id: 'c1',
                      lessonId: 'lesson-1',
                      order: 1,
                      conceptText: 'Plants use light.',
                      createdAt: now,
                      updatedAt: now,
                    ),
                  ],
            )),
        lessonProgressProvider('lesson-1').overrideWith((ref) => 0.0),
        unifiedLessonProvider('lesson-1').overrideWith(
          (ref) => UnifiedLesson(
            lesson: lesson,
            blocks: blocks ?? [plantsBlock],
          ),
        ),
      ],
      child: const MaterialApp(home: LessonScreen(lessonId: 'lesson-1')),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('opens in the reader with one title bar and no mode picker',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pump(tester);
    expect(find.byType(RichLessonReader), findsOneWidget);
    expect(find.text('Choose Study Mode'), findsNothing);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byTooltip('Adjust text size'), findsOneWidget);
    expect(find.byTooltip('Change study mode'), findsOneWidget);
  });

  testWidgets('the end of the lesson asks for Done instead of claiming it',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pump(tester);
    expect(find.text('Tap Done to mark this lesson complete.'), findsOneWidget);
    expect(find.textContaining('synced'), findsNothing);
    expect(find.textContaining('Completed'), findsNothing);
  });

  testWidgets(
      'a teaching-only lesson (blocks, no terms or questions) opens its blocks',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    LessonBlock block(String id, int order, LessonBlockType type,
            Map<String, dynamic> content) =>
        LessonBlock(
          id: id,
          lessonId: 'lesson-1',
          sortOrder: order,
          blockType: type,
          content: content,
          createdAt: now,
          updatedAt: now,
        );
    await pump(tester, content: const [], blocks: [
      block('m1', 1, LessonBlockType.markdown,
          {'body': 'Wash your hands for twenty seconds.'}),
      block('c1', 2, LessonBlockType.callout, {
        'callout_type': 'tip',
        'title': 'Remember',
        'body': 'Soap matters more than hot water.',
      }),
      block('p1', 3, LessonBlockType.practicePrompt, {
        'prompt': 'When should you wash your hands?',
        'answer': 'Before eating',
      }),
    ]);
    expect(find.byType(RichLessonReader), findsOneWidget);
    expect(find.text('No content available'), findsNothing);
    expect(find.textContaining('Wash your hands for twenty seconds.'),
        findsOneWidget);
    expect(find.textContaining('Soap matters more than hot water.'),
        findsOneWidget);
    expect(find.textContaining('When should you wash your hands?'),
        findsOneWidget);
  });

  testWidgets('a lesson with neither blocks nor content shows the empty state',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pump(tester, content: const [], blocks: const []);
    expect(find.text('No content available'), findsOneWidget);
    expect(
      find.text('This lesson does not contain any study materials yet.'),
      findsOneWidget,
    );
    expect(find.byType(RichLessonReader), findsNothing);
  });

  testWidgets('a remembered study mode still wins', (tester) async {
    SharedPreferences.setMockInitialValues({'study_mode_lesson-1': 'concepts'});
    await pump(tester);
    expect(find.byType(ConceptScreen), findsOneWidget);
    expect(find.byType(RichLessonReader), findsNothing);
  });
}

class _FakeHandsFreeSettingsNotifier extends StateNotifier<HandsFreeSettings>
    implements HandsFreeSettingsNotifier {
  _FakeHandsFreeSettingsNotifier()
      : super(const HandsFreeSettings(autoLessonHandsFree: false));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
