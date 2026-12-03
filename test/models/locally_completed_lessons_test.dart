import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/lesson_progress.dart';

/// A guest who tapped Done was offered lesson 1 for ever: completions were
/// saved under 'local' and looked up under 'local-user' (found 2026-12-03).
void main() {
  const account = '11111111-1111-4111-8111-111111111111';
  const other = '22222222-2222-4222-8222-222222222222';

  UserProgress row(String owner, String lesson,
          {bool done = true, bool undo = false, int day = 1}) =>
      UserProgress(
        id: '$owner-$lesson-$day',
        userId: owner,
        lessonId: lesson,
        studyMode: StudyMode.lesson,
        date: DateTime.utc(2026, 12, day),
        questionsAnswered: 0,
        correctCount: 0,
        lessonCompleted: done,
        studyTimeSeconds: 0,
        metadata: {'completion_override': undo},
      );

  test('a guest owns completions saved under any placeholder', () {
    final rows = [
      row('local', 'a'),
      row('local-user', 'b'),
      row('guest', 'c'),
      row('', 'd'),
      row(account, 'e'),
    ];
    expect(locallyCompletedLessonIds(rows, null), {'a', 'b', 'c', 'd'});
    expect(locallyCompletedLessonIds(rows, 'local-user'), {'a', 'b', 'c', 'd'});
  });

  test('an account sees only its own completions', () {
    final rows = [row('local', 'a'), row(account, 'b'), row(other, 'c')];
    expect(locallyCompletedLessonIds(rows, account), {'b'});
  });

  test('marking incomplete undoes it; studying again does not', () {
    expect(
      locallyCompletedLessonIds([
        row('local', 'undone', day: 1),
        row('local', 'undone', done: false, undo: true, day: 2),
        row('local', 'restudied', day: 1),
        row('local', 'restudied', done: false, day: 2),
      ], null),
      {'restudied'},
    );
  });
}
