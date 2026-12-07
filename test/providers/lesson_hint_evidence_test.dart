import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learning_pwa/providers/learning_support_controller_provider.dart';

/// Phase 6: an answer given after opening a hint is not a first try, so it is
/// never lesson help evidence, neither right nor wrong.
void main() {
  testWidgets('hinted answers stay out of lesson help evidence',
      (tester) async {
    late WidgetRef captured;
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: Consumer(builder: (context, ref, _) {
        captured = ref;
        return const SizedBox();
      }),
    ));

    recordLessonHintOpened(captured, 'l1', 'item:a');
    recordLessonPractice(captured, 'l1', 'item:a', true);
    recordLessonPractice(captured, 'l1', 'item:b', false);

    expect(container.read(lessonPracticeAttemptsProvider('l1')),
        {'item:b': false});
    expect(container.read(lessonHintedItemsProvider('l1')), {'item:a'});
  });

  test('hints are off by default', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(hintsEnabledProvider), isFalse);
    expect(container.read(practiceHintLookupProvider), isNull);
  });
}
