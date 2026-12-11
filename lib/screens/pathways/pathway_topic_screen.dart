import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/pathways/pathway_texts.dart';
import '../../providers/pathway_directory_provider.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/pathways/pathway_section_card.dart';
import '../../widgets/pathways/pathway_state_picker.dart';

/// One topic of the pathway directory (next steps plan §4.3–§4.4):
/// **Paying for school** (NS-6) and **Training & apprenticeships** (NS-7).
/// Short checked facts with official links; no ranking, no "you qualify".
class PathwayTopicScreen extends ConsumerWidget {
  const PathwayTopicScreen({
    super.key,
    required this.topic,
    required this.title,
    required this.intro,
    this.statesIntro,
  });

  /// 'paying' or 'training'.
  final String topic;
  final String title;
  final String intro;

  /// The intro while every state's offices are on (content.state_directory).
  final String? statesIntro;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final enabled = ref.watch(pathwayDirectoryEnabledProvider);
    final sections = ref.watch(pathwaySectionsProvider(topic));
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: !enabled
          ? SizedBox.shrink(key: Key('pathway-topic-$topic-off'))
          : ListView(
              key: Key('pathway-topic-$topic'),
              padding: const EdgeInsets.all(DesignTokens.space4),
              children: [
                Text(
                  ref.watch(stateDirectoryEnabledProvider) ? statesIntro ?? intro : intro,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: DesignTokens.space2),
                const PathwayStatePicker(),
                ...sections.when(
                  loading: () => const [Center(child: CircularProgressIndicator())],
                  error: (_, __) => [
                    Text(
                      PathwayTexts.directoryFailed,
                      key: Key('pathway-topic-$topic-error'),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ],
                  data: (list) => list.isEmpty
                      ? [Text(PathwayTexts.directoryEmpty, key: Key('pathway-topic-$topic-empty'))]
                      : [for (final s in list) PathwaySectionCard(section: s)],
                ),
              ],
            ),
    );
  }
}
