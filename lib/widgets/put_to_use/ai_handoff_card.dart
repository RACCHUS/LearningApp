import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/put_to_use/put_to_use_texts.dart';
import '../../providers/put_it_to_use_provider.dart';
import '../../theme/design_tokens.dart';

/// "Talk it through with an AI" (next steps plan NS-9): ready-made words to
/// paste into any AI chat, built on the device from what the learner told
/// us, with a few AI chats as examples. LearningApp sends nothing: the
/// learner copies the words and opens the chat themselves.
class AiHandoffCard extends ConsumerWidget {
  const AiHandoffCard({super.key, this.door});

  final PutToUseDoor? door;

  Future<void> _copy(
    BuildContext context,
    String text,
    String done,
    String failed,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: text));
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  Future<void> _open(BuildContext context, String url) async {
    try {
      if (await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {}
    if (context.mounted) {
      await _copy(
        context,
        url,
        PutToUseTexts.aiLinkCopied,
        PutToUseTexts.aiCopyFailed,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final learned = ref.watch(learnedItemsProvider).valueOrNull ?? const [];
    final prompt = PutToUseTexts.aiPrompt(door: door, learned: learned);
    return Card(
      key: const Key('ai-handoff-card'),
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: DesignTokens.space2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.forum_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: DesignTokens.space2),
                Expanded(
                  child: Text(
                    PutToUseTexts.aiTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: DesignTokens.space1),
            Text(PutToUseTexts.aiIntro, style: theme.textTheme.bodySmall),
            const SizedBox(height: DesignTokens.space2),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(DesignTokens.space3),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
              ),
              child: SelectableText(
                prompt,
                key: const Key('ai-handoff-prompt'),
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: DesignTokens.space2),
            FilledButton.tonalIcon(
              key: const Key('ai-handoff-copy'),
              onPressed: () => _copy(
                context,
                prompt,
                PutToUseTexts.aiCopied,
                PutToUseTexts.aiCopyFailed,
              ),
              icon: const Icon(Icons.copy),
              label: const Text(PutToUseTexts.aiCopyPrompt),
            ),
            const SizedBox(height: DesignTokens.space2),
            for (final ai in PutToUseTexts.aiExamples)
              Row(
                key: Key('ai-handoff-${ai.name}'),
                children: [
                  Expanded(
                    child: Text(ai.name, style: theme.textTheme.bodyMedium),
                  ),
                  TextButton.icon(
                    key: Key('ai-handoff-open-${ai.name}'),
                    onPressed: () => _open(context, ai.url),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: Text('${PutToUseTexts.aiOpen} ${ai.name}'),
                  ),
                  IconButton(
                    key: Key('ai-handoff-link-${ai.name}'),
                    tooltip: '${PutToUseTexts.aiCopyLink}: ${ai.name}',
                    onPressed: () => _copy(
                      context,
                      ai.url,
                      PutToUseTexts.aiLinkCopied,
                      PutToUseTexts.aiCopyFailed,
                    ),
                    icon: const Icon(Icons.link, size: 20),
                  ),
                ],
              ),
            Text(PutToUseTexts.aiAnyOther, style: theme.textTheme.bodySmall),
            const SizedBox(height: DesignTokens.space2),
            Text(
              PutToUseTexts.aiCareful,
              key: const Key('ai-handoff-careful'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
