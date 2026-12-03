import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/lesson_block.dart';
import 'package:learning_pwa/models/unified_lesson.dart';
import 'package:learning_pwa/providers/lesson_provider.dart';
import 'package:learning_pwa/providers/unified_lesson_provider.dart';
import 'package:learning_pwa/services/lesson/content_loading_service.dart';

import '../support/mock_bundled_assets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    mockBundledAssets({
      'assets/lessons/prog_01_variables.json': '''{
        "title": "Variables & Data Types",
        "description": "The basics of storing data.",
        "tags": ["programming"],
        "terms": [
          {"id": "t1", "term": "String", "definition": "Text"}
        ],
        "questions": [
          {"id": "q1", "question": "Text type?", "options": ["int", "String"], "correct_answer": 1}
        ],
        "concepts": [
          {"id": "c1", "concept_text": "Variables store values."}
        ]
      }''',
    });
  });

  test('lessonProvider opens bundled asset lessons without a database row',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final lesson = await container.read(
      lessonProvider('prog_01_variables').future,
    );

    expect(lesson.lesson.title, 'Variables & Data Types');
    expect(lesson.lessonContent, hasLength(3));
    expect(lesson.lessonContent.map((c) => c.type),
        containsAll(['term', 'concept', 'question']));
  });

  test('Lesson mode shows the whole bundled lesson, not just its description',
      () async {
    final container = ProviderContainer(
      overrides: [
        contentLoadingServiceProvider.overrideWithValue(_UnreachableServer()),
      ],
    );
    addTearDown(container.dispose);

    final unified = await container.read(
      unifiedLessonProvider('prog_01_variables').future,
    );

    expect(unified.effectiveBlocks.map((b) => b.blockType), [
      LessonBlockType.markdown,
      LessonBlockType.callout,
      LessonBlockType.example,
      LessonBlockType.practicePrompt,
    ]);
    expect(unified.effectiveBlocks.last.content['answer'], 'String');
  });
}

class _UnreachableServer extends Fake implements ContentLoadingService {
  @override
  Future<UnifiedLesson> loadUnifiedLesson(String lessonId) async =>
      throw Exception('offline');
}
