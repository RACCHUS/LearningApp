import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/pathways/pathway_texts.dart';
import '../../providers/pathway_directory_provider.dart';
import '../../theme/design_tokens.dart';

/// Picks the learner's state for the pathway directory
/// (`content.state_directory`). The choice is kept on this device only.
/// Nothing shows while the switch is off.
class PathwayStatePicker extends ConsumerWidget {
  const PathwayStatePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(stateDirectoryEnabledProvider)) return const SizedBox.shrink();
    final picked = ref.watch(pathwayStateProvider);
    if (!picked.hasValue) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      key: const Key('pathway-state-picker'),
      padding: const EdgeInsets.only(bottom: DesignTokens.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String?>(
            key: const Key('pathway-state'),
            initialValue: picked.value,
            isExpanded: true,
            decoration: const InputDecoration(labelText: PathwayTexts.yourStateLabel),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text(PathwayTexts.stateNone)),
              for (final e in PathwayTexts.states.entries)
                if (PathwayTexts.directoryStates.contains(e.key))
                  DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
            ],
            onChanged: (code) => ref.read(pathwayStateProvider.notifier).pick(code),
          ),
          const SizedBox(height: DesignTokens.space1),
          Text(PathwayTexts.stateNote, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
