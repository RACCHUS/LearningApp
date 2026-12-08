import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/session_result.dart';
import 'package:learning_pwa/screens/study/session_results_screen.dart';

// Phase 0 of docs/product/LEARNING_TOGETHER_AND_MANAGER_MODE.md: a low score
// says what to do next, never judges the person, never turns red, and uses no
// exclamation mark (UI §9.2).
void main() {
  Future<void> show(WidgetTester tester, SessionResult result) async {
    await tester.pumpWidget(
      MaterialApp(home: SessionResultsScreen(result: result)),
    );
    await tester.pumpAndSettle();
  }

  Color ringColor(WidgetTester tester) => tester
      .widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      )
      .color!;

  testWidgets('every answer right says so plainly', (tester) async {
    await show(
      tester,
      const SessionResult(mode: SessionMode.mcq, correct: 5, total: 5),
    );
    expect(find.text('All correct'), findsOneWidget);
    expect(
      find.byKey(const Key('session-results-mistakes-note')),
      findsNothing,
    );
  });

  testWidgets('a low score says what to practice, in the calm colour', (
    tester,
  ) async {
    await show(
      tester,
      const SessionResult(mode: SessionMode.mcq, correct: 1, total: 5),
    );
    final scheme = Theme.of(
      tester.element(find.byType(SessionResultsScreen)),
    ).colorScheme;

    expect(find.text('4 to practice again'), findsOneWidget);
    expect(
      find.byKey(const Key('session-results-mistakes-note')),
      findsOneWidget,
    );
    expect(ringColor(tester), scheme.primary);
    expect(ringColor(tester), isNot(scheme.error));
    for (final old in [
      'Room to Improve',
      'Keep Practicing!',
      'Good Effort!',
      'Great Job!',
      'Perfect Score!',
    ]) {
      expect(find.text(old), findsNothing);
    }
    expect(find.textContaining('!'), findsNothing);
  });

  testWidgets('one miss is counted in the singular', (tester) async {
    await show(
      tester,
      const SessionResult(mode: SessionMode.flashcards, correct: 3, total: 4),
    );
    expect(find.text('1 to practice again'), findsOneWidget);
  });
}
