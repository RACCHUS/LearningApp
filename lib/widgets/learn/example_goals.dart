import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/learning_target.dart';
import 'package:learning_pwa/providers/learning_target_provider.dart';
import 'package:learning_pwa/screens/library/catalog_source.dart';
import 'package:learning_pwa/theme/design_tokens.dart';

/// The kinds of goal the examples cover, in the order shown. One example
/// each, so the row shows the range of what's here rather than four exams.
const List<List<TargetType>> exampleGoalGroups = [
  [TargetType.standardizedExam, TargetType.licensureExam],
  [TargetType.certification, TargetType.professionalLicense],
  [TargetType.course],
  [TargetType.career],
];

/// Up to one trusted goal per [exampleGoalGroups] entry, first by title.
///
/// [goals] must already be limited to goals with something to study. These
/// are examples the learner may pick, not recommendations: there's no
/// ranking or personalisation.
List<LearningTarget> pickExampleGoals(Iterable<LearningTarget> goals) {
  final trusted =
      goals
          .where((goal) => CatalogSource.trusted.shows(goal, userId: null))
          .toList()
        ..sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
  return [
    for (final group in exampleGoalGroups)
      ...trusted.where((goal) => group.contains(goal.targetType)).take(1),
  ];
}

/// "For example:" and a few real goals as small buttons on the Learn zero state
/// (docs/ui/learn.md §5.1A). A tap opens the goal's page; nothing starts
/// until the learner chooses there. Hidden while loading, on error, or when
/// there are no trusted goals with content.
class ExampleGoals extends ConsumerWidget {
  const ExampleGoals({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsWithContentProvider).valueOrNull;
    if (goals == null) return const SizedBox.shrink();
    final examples = pickExampleGoals(goals);
    if (examples.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Padding(
      key: const Key('zero-example-goals'),
      padding: const EdgeInsets.only(top: DesignTokens.space3),
      child: Column(
        children: [
          Text(
            'For example:',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: DesignTokens.space2),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: DesignTokens.space2,
            runSpacing: DesignTokens.space2,
            children: [
              // Small outlined buttons, not ActionChips: Flutter web
              // announces an ActionChip as a checkbox, but these open a page.
              for (final goal in examples)
                OutlinedButton(
                  key: Key('zero-example-${goal.id}'),
                  onPressed: () => context.push('/target/${goal.id}'),
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(goal.title),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
