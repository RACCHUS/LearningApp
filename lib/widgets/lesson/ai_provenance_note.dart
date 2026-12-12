import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/lesson_ai_provenance.dart';
import 'package:learning_pwa/providers/lesson_ai_provenance_provider.dart';

/// One quiet line on a lesson tagged `ai-generated`: which AI wrote it and
/// when, and that no person checked it (docs/ui/study-screen.md, "Who wrote
/// it"). Only the owner can read the details; anyone else, and the owner
/// while they load or if the read fails, sees "Made with AI. Not checked by
/// a person.", which the lesson's tag already states.
class AiProvenanceNote extends ConsumerWidget {
  const AiProvenanceNote({
    super.key,
    required this.lessonId,
    required this.tags,
    required this.isOwner,
  });

  final String lessonId;
  final List<String> tags;
  final bool isOwner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!tags.contains('ai-generated')) return const SizedBox.shrink();
    final recorded = isOwner
        ? ref.watch(lessonAiProvenanceProvider(lessonId)).valueOrNull
        : null;
    final text = lessonAiProvenanceLine(recorded);
    final theme = Theme.of(context);
    final colour = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      container: true,
      label: text,
      excludeSemantics: true,
      child: Padding(
        key: const Key('lesson_ai_provenance_note'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.auto_awesome_outlined, size: 16, color: colour),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(color: colour),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
