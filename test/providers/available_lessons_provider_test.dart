import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/base_lesson.dart';
import 'package:learning_pwa/models/lesson.dart';
import 'package:learning_pwa/providers/available_lessons_provider.dart';

import '../support/mock_bundled_assets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('assetLessonsProvider', () {
    test('loads bundled lessons from assets/lessons', () async {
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

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final lessons = await container.read(assetLessonsProvider.future);

      expect(lessons, hasLength(1));
      expect(lessons.single.id, 'prog_01_variables');
      expect(lessons.single.title, 'Variables & Data Types');
      expect(lessons.single.terms, hasLength(1));
      expect(lessons.single.questions, hasLength(1));
      expect(lessons.single.concepts, hasLength(1));
    });

    test('ignores other assets and skips malformed lessons', () async {
      mockBundledAssets({
        'assets/lessons/bad.json': '{',
        'assets/lessons/good.json': '''{
          "title": "Good Lesson",
          "tags": [],
          "terms": [],
          "questions": [],
          "concepts": []
        }''',
        'assets/lessons/budget.csv': 'a,b',
        'assets/other/not_a_lesson.json': '{"title": "Not a lesson"}',
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final lessons = await container.read(assetLessonsProvider.future);

      expect(lessons.map((l) => l.title), ['Good Lesson']);
    });
  });

  group('availableLessonsCatalogProvider', () {
    Future<AvailableLessonsCatalog> catalog({
      List<Lesson> assets = const [],
      List<Lesson> remote = const [],
      List<BaseLesson> offline = const [],
      bool remoteFails = false,
    }) {
      final container = ProviderContainer(
        overrides: [
          assetLessonsProvider.overrideWith((ref) async => assets),
          remoteCatalogLessonsProvider.overrideWith(
            (ref) async => remoteFails ? throw Exception('offline') : remote,
          ),
          offlineCatalogLessonsProvider.overrideWith((ref) async => offline),
        ],
      );
      addTearDown(container.dispose);
      return container.read(availableLessonsCatalogProvider.future);
    }

    final bundled = [
      _lesson('prog_01_variables', 'Variables & Data Types'),
      _lesson('prog_06_recursion', 'Recursion'),
    ];
    const serverId = '8c73e33b-825f-45f3-a7e5-3c498350df60';

    test('lists a bundled lesson once when the server has it too', () async {
      final result = await catalog(
        assets: bundled,
        remote: [_lesson(serverId, 'Variables & data types ')],
      );

      expect(
        result.lessons.map((l) => l.id),
        unorderedEquals([serverId, 'prog_06_recursion']),
      );
    });

    test('lists every bundled lesson when the server cannot be reached',
        () async {
      final result = await catalog(assets: bundled, remoteFails: true);

      expect(result.hasRemoteError, isTrue);
      expect(
        result.lessons.map((l) => l.id),
        unorderedEquals(['prog_01_variables', 'prog_06_recursion']),
      );
    });

    test('a copy saved on the device also replaces the bundled one', () async {
      final result = await catalog(
        assets: bundled,
        offline: [_lesson(serverId, 'Variables & Data Types')],
        remoteFails: true,
      );

      expect(
        result.lessons.map((l) => l.id),
        unorderedEquals([serverId, 'prog_06_recursion']),
      );
    });
  });
}

Lesson _lesson(String id, String title) => Lesson(
      id: id,
      title: title,
      tags: const [],
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
      userId: 'someone',
      terms: const [],
      questions: const [],
      concepts: const [],
    );
