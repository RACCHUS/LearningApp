import 'package:flutter/material.dart';
import 'package:learning_pwa/models/learning_support/practice_hint.dart';
import 'package:learning_pwa/widgets/lesson/blocks/markdown_math.dart';

/// Keys for tests and the browser walk.
abstract final class PracticeHintPanelKeys {
  static const showHint = Key('practice-hint-show');
  static const showExample = Key('practice-hint-example');
  static const panel = Key('practice-hint-panel');
}

/// "Show a hint" under a lesson practice question (Phase 6).
///
/// Quiet on purpose: a text button, no colour that reads as a warning, no
/// count of hints used. Step 1 is a reminder of the method, step 2 a worked
/// example with other numbers; both come from a reviewed Bridge. The answer
/// is never part of a hint.
class PracticeHintPanel extends StatelessWidget {
  const PracticeHintPanel({
    super.key,
    required this.hint,
    required this.step,
    required this.canOpen,
    required this.onNext,
  });

  final PracticeHint hint;

  /// 0: closed, 1: reminder shown, 2: worked example shown too.
  final int step;

  /// Whether a closed hint may still be opened (before answering).
  final bool canOpen;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    if (step == 0) {
      if (!canOpen) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          key: PracticeHintPanelKeys.showHint,
          onPressed: onNext,
          icon: const Icon(Icons.lightbulb_outline, size: 18),
          label: const Text('Show a hint'),
        ),
      );
    }
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.5) ??
        const TextStyle(height: 1.5);
    final heading = theme.textTheme.titleSmall;
    return Container(
      key: PracticeHintPanelKeys.panel,
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text('A reminder', style: heading)),
          const SizedBox(height: 6),
          mathAwareText(hint.reminder, body),
          if (hint.workedExample case final example?) ...[
            const SizedBox(height: 10),
            if (step < 2)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: PracticeHintPanelKeys.showExample,
                  onPressed: onNext,
                  child: const Text('Show a worked example'),
                ),
              )
            else ...[
              Semantics(
                header: true,
                child: Text('A worked example', style: heading),
              ),
              const SizedBox(height: 6),
              mathAwareText(example, body),
            ],
          ],
          const SizedBox(height: 10),
          Text(
            'From the help lesson "${hint.bridgeTitle}".',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
