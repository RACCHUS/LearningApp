import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/models/assessment_item.dart';
import 'package:learning_pwa/models/learning_support/practice_hint.dart';
import 'package:learning_pwa/services/assessment/assessment_grading_service.dart';
import 'package:learning_pwa/widgets/assessment/assessment_item_renderer.dart';
import 'package:learning_pwa/widgets/assessment/practice_hint_panel.dart';

/// Phase 6: a hint shows only where it is given and never in exam mode, opens
/// one step at a time, and marks the answer as hinted for grading.
void main() {
  final now = DateTime.utc(2026, 12, 7);
  final item = AssessmentItem(
    id: 'q-1',
    interactionType: AssessmentInteractionType.singleChoice,
    prompt: 'What is 20% of 70?',
    responseSpec: const {
      'options': ['14', '7', '140'],
    },
    createdAt: now,
    updatedAt: now,
  );
  const hint = PracticeHint(
    bridgeId: 'bridge-percent-of-number',
    bridgeTitle: 'Finding a percent of a number',
    reminder: 'Change the percent to a decimal, then multiply.',
    workedExample: '20% of 50: 0.2 × 50 = 10.',
  );

  late List<Map<String, dynamic>> sent;
  AssessmentGradingService service() =>
      AssessmentGradingService(transport: (payload) async {
        sent = payload;
        return [
          {
            'item_id': 'q-1',
            'score': 1,
            'is_correct': true,
            'scoring_spec': {'correct_index': 0},
            'explanation': null,
          },
        ];
      });

  Widget host({
    PracticeHint? withHint = hint,
    bool exam = false,
    VoidCallback? onOpened,
  }) =>
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AssessmentItemRenderer(
              item: item,
              shuffleOptions: false,
              isExamMode: exam,
              gradingService: service(),
              hint: withHint,
              onHintOpened: onOpened,
            ),
          ),
        ),
      );

  setUp(() => sent = const []);

  testWidgets('no hint given, no button', (tester) async {
    await tester.pumpWidget(host(withHint: null));
    expect(find.byKey(PracticeHintPanelKeys.showHint), findsNothing);
  });

  testWidgets('never in exam mode, even when a hint is passed',
      (tester) async {
    await tester.pumpWidget(host(exam: true));
    expect(find.byKey(PracticeHintPanelKeys.showHint), findsNothing);
    expect(find.text('A reminder'), findsNothing);
  });

  testWidgets('opens a reminder, then a worked example, and says where from',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(host(onOpened: () => opened++));
    expect(find.text('Show a hint'), findsOneWidget);
    expect(find.text('A reminder'), findsNothing);

    await tester.tap(find.byKey(PracticeHintPanelKeys.showHint));
    await tester.pump();
    expect(find.text('A reminder'), findsOneWidget);
    expect(find.text('A worked example'), findsNothing);
    expect(
      find.text('From the help lesson "Finding a percent of a number".'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(PracticeHintPanelKeys.showExample));
    await tester.pump();
    expect(find.text('A worked example'), findsOneWidget);
    expect(find.byKey(PracticeHintPanelKeys.showExample), findsNothing);
    expect(opened, 1, reason: 'reported once, on the first step');
  });

  testWidgets('an answer after a hint is sent as hinted', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.byKey(PracticeHintPanelKeys.showHint));
    await tester.pump();
    await tester.tap(find.text('14'));
    await tester.pump();
    await tester.ensureVisible(find.text('Check Answer'));
    await tester.tap(find.text('Check Answer'));
    await tester.pumpAndSettle();
    expect(sent, [
      {'item_id': 'q-1', 'response': 0, 'hinted': true},
    ]);
    expect(find.text('A reminder'), findsOneWidget,
        reason: 'an opened hint stays open after answering');
  });

  testWidgets('an answer without a hint is sent as before; the closed hint '
      'is gone after answering', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.text('14'));
    await tester.pump();
    await tester.ensureVisible(find.text('Check Answer'));
    await tester.tap(find.text('Check Answer'));
    await tester.pumpAndSettle();
    expect(sent, [
      {'item_id': 'q-1', 'response': 0},
    ]);
    expect(find.byKey(PracticeHintPanelKeys.showHint), findsNothing);
  });

  testWidgets('a hint without a worked example has one step', (tester) async {
    await tester.pumpWidget(host(
      withHint: const PracticeHint(
        bridgeId: 'b',
        bridgeTitle: 'B',
        reminder: 'Only a reminder.',
      ),
    ));
    await tester.tap(find.byKey(PracticeHintPanelKeys.showHint));
    await tester.pump();
    expect(find.text('Only a reminder.'), findsOneWidget);
    expect(find.byKey(PracticeHintPanelKeys.showExample), findsNothing);
  });
}
