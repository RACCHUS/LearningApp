import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/services/next_action_engine.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/learn/continue_card.dart';

/// One quiet line under the primary action: something a person in People
/// suggested (`people.assignments_in_learn`). Styled like the review prompt;
/// it never replaces the learner's own next step.
class SuggestionLine extends StatelessWidget {
  final AssignedItem item;

  const SuggestionLine({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detail = suggestionDetail(item);
    final muted = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(
      key: const Key('learn-suggestion'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${item.fromName} suggests: ${item.title}', style: muted),
        if (detail != null)
          Text(detail, style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: DesignTokens.space3),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton(
            key: const Key('learn-suggestion-open'),
            onPressed: () => context.push(item.route),
            child: const Text('Open'),
          ),
        ),
      ],
    );
  }
}
