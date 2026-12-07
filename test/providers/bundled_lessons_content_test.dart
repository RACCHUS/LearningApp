import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/providers/available_lessons_provider.dart';
import 'package:learning_pwa/services/study_set_service.dart';

/// Uses the app's real asset bundle and real manifest, with no mocks: a
/// Flutter upgrade that moves the manifest again must fail here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the real bundle lists all bundled lessons with usable content',
      () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final lessons = await container.read(assetLessonsProvider.future);

    expect(lessons.map((l) => l.id), [
      'prog_01_variables',
      'prog_02_control_flow',
      'prog_03_functions',
      'prog_04_data_structures',
      'prog_05_oop',
      'prog_06_recursion',
    ]);
    for (final lesson in lessons) {
      expect(lesson.terms, isNotEmpty, reason: lesson.id);
      expect(lesson.concepts, isNotEmpty, reason: lesson.id);
      expect(lesson.questions, isNotEmpty, reason: lesson.id);
      for (final question in lesson.questions) {
        expect(
          question.correctAnswer,
          inInclusiveRange(0, question.options.length - 1),
          reason: question.id,
        );
      }
    }
  });

  test('a study set of bundled lessons never asks the server', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final lessons = await container.read(assetLessonsProvider.future);
    final recursion = lessons.last;

    // Supabase is not initialised here, so any request would throw.
    final set = await StudySetService().fetchStudySet(
      [recursion.id],
      bundledLessons: lessons,
    );

    expect(set.lessonIds, [recursion.id]);
    expect(set.terms, recursion.terms);
    expect(set.concepts, recursion.concepts);
    expect(set.questions, recursion.questions);
  });

  test('bundled lessons carry the dates in their freshness block', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final lessons = await container.read(assetLessonsProvider.future);

    for (final lesson in lessons) {
      expect(lesson.createdAt, DateTime.utc(2026, 6, 30), reason: lesson.id);
      expect(lesson.updatedAt, DateTime.utc(2026, 6, 30), reason: lesson.id);
    }
  });
}
