import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/ai_chat_answer.dart';
import 'package:learning_pwa/providers/goal_finder/deep_dive_provider.dart';
import 'package:learning_pwa/providers/learner_resource_provider.dart';
import 'package:learning_pwa/providers/manual_generation_v2_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/companion/suggest_for_catalog.dart';

/// The plan card from your AI chat (figure-it-out plan §9, FIO-12): what was
/// read from the pasted answer's fixed headings, clearly marked as not
/// checked. Links show their website's name and open only when tapped. From
/// here the learner can study a free way alongside LearningApp (the
/// companion), make a lesson (Create), or suggest a source to the
/// maintainers (the existing resource nominations, on the companion).
class AiChatPlanCard extends ConsumerWidget {
  const AiChatPlanCard({
    super.key,
    required this.answer,
    required this.topic,
    required this.onDelete,
  });

  final AiChatAnswer answer;
  final String topic;
  final VoidCallback onDelete;

  static const notChecked = 'From your AI chat — not checked by LearningApp';
  static const confirmIssuer = 'Confirm with the official issuer.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final alongside = ref.watch(companionCaptureEnabledProvider);
    final suggest = ref.watch(resourceNominationsEnabledProvider);
    final lessonRoute = ref.watch(manualGenerationV2EnabledProvider)
        ? Uri(
            path: '/manual-generation-v2',
            queryParameters: {if (topic.isNotEmpty) 'subject': topic},
          ).toString()
        : '/create-lesson';

    Widget section(AiChatPart part, List<Widget> children) => Padding(
      key: Key('ai-chat-part-${part.name}'),
      padding: const EdgeInsets.only(top: DesignTokens.space3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            part.label,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: DesignTokens.space1),
          ...children,
        ],
      ),
    );

    List<Widget> plain(AiChatPart part, {bool numbered = false}) => [
      for (final (i, line) in answer.lines(part).indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: DesignTokens.space1),
          child: Text(numbered ? '${i + 1}. ${_unnumbered(line)}' : line),
        ),
    ];

    return Card(
      key: const Key('ai-chat-card'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(DesignTokens.space4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.report_outlined,
                  color: theme.colorScheme.tertiary,
                  size: 20,
                ),
                const SizedBox(width: DesignTokens.space2),
                Expanded(
                  child: Text(
                    notChecked,
                    key: const Key('ai-chat-not-checked'),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: DesignTokens.space1),
            Text(
              'AI chats often get licences, rules and costs wrong. Check '
              'anything important with the people who run it.',
              style: muted,
            ),
            if (answer.isPartial)
              Padding(
                padding: const EdgeInsets.only(top: DesignTokens.space2),
                child: Text(
                  'We found ${answer.parts.length} of the '
                  '${AiChatPart.values.length} parts. Not in the answer: '
                  '${answer.missing.map((p) => p.label).join(', ')}.',
                  key: const Key('ai-chat-partial'),
                  style: muted,
                ),
              ),
            if (answer.cut)
              Padding(
                padding: const EdgeInsets.only(top: DesignTokens.space2),
                child: Text(
                  'The answer was very long, so we read only the start.',
                  key: const Key('ai-chat-cut'),
                  style: muted,
                ),
              ),
            if (answer.parts.containsKey(AiChatPart.whatItIs))
              section(AiChatPart.whatItIs, plain(AiChatPart.whatItIs)),
            if (answer.parts.containsKey(AiChatPart.credential))
              section(AiChatPart.credential, [
                ...plain(AiChatPart.credential),
                if (!answer.noCredential ||
                    answer.credentialLinks.isNotEmpty) ...[
                  Text(
                    confirmIssuer,
                    key: const Key('ai-chat-confirm-issuer'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Wrap(
                    spacing: DesignTokens.space2,
                    children: [
                      for (final link in answer.credentialLinks.take(3))
                        _LinkButton(link: link),
                    ],
                  ),
                ],
              ]),
            if (answer.parts.containsKey(AiChatPart.freeWays))
              section(AiChatPart.freeWays, [
                if (answer.freeWays.isEmpty)
                  Text('The answer named no free ways.', style: muted),
                for (final (i, way) in answer.freeWays.indexed)
                  _FreeWayTile(
                    key: Key('ai-chat-way-$i'),
                    way: way,
                    alongside: alongside,
                  ),
                if (suggest && answer.freeWays.any((w) => w.link != null))
                  Padding(
                    padding: const EdgeInsets.only(top: DesignTokens.space1),
                    child: Text(
                      'Suggest one to us: use Study it alongside, then tap '
                      '"Suggest this for other learners" on it. If the '
                      'maintainers approve it, the next learner finds it '
                      'without an AI chat.',
                      key: const Key('ai-chat-suggest-note'),
                      style: muted,
                    ),
                  ),
              ]),
            if (answer.parts.containsKey(AiChatPart.steps))
              section(
                AiChatPart.steps,
                plain(AiChatPart.steps, numbered: true),
              ),
            if (answer.parts.containsKey(AiChatPart.safety))
              section(AiChatPart.safety, plain(AiChatPart.safety)),
            if (answer.parts.containsKey(AiChatPart.check))
              section(AiChatPart.check, plain(AiChatPart.check)),
            const SizedBox(height: DesignTokens.space4),
            Wrap(
              spacing: DesignTokens.space2,
              runSpacing: DesignTokens.space2,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('ai-chat-make-lesson'),
                  onPressed: () => context.push(lessonRoute),
                  icon: const Icon(Icons.edit_note_rounded),
                  label: const Text('Make it into a lesson'),
                ),
                TextButton.icon(
                  key: const Key('ai-chat-delete'),
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Delete what I pasted'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// A step's own number is replaced by ours, so "1. 1. Learn" can't show.
  static String _unnumbered(String line) => line.replaceFirst(
    RegExp(r'^(step\s*)?\d{1,2}\s*[.):-]\s*', caseSensitive: false),
    '',
  );
}

class _FreeWayTile extends StatelessWidget {
  const _FreeWayTile({super.key, required this.way, required this.alongside});

  final AiChatFreeWay way;
  final bool alongside;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final link = way.link;
    final about = [
      if (way.by != null) 'Run by ${way.by}',
      if (link != null) link.site else 'no web address given',
      if (way.signUp == true) 'sign-up needed',
      if (way.signUp == false) 'no sign-up',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: DesignTokens.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            way.name,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            about,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (link != null)
            Wrap(
              spacing: DesignTokens.space2,
              children: [
                _LinkButton(link: link),
                if (alongside)
                  TextButton.icon(
                    key: const Key('ai-chat-alongside'),
                    onPressed: () => context.push(
                      Uri(
                        path: '/add-resource',
                        queryParameters: {'url': link.url, 'title': way.name},
                      ).toString(),
                    ),
                    icon: const Icon(Icons.add_link_rounded, size: 18),
                    label: const Text('Study it alongside'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// A link shown by its website's name. It opens in a new tab only when
/// tapped; it can also be copied.
class _LinkButton extends ConsumerWidget {
  const _LinkButton({required this.link});

  final AiChatLink link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return TextButton.icon(
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        var opened = false;
        try {
          opened = await ref.read(handOffLauncherProvider)(Uri.parse(link.url));
        } catch (_) {}
        if (!opened) {
          await Clipboard.setData(ClipboardData(text: link.url));
          messenger.showSnackBar(
            const SnackBar(
              content: Text("Couldn't open it, so the link was copied."),
            ),
          );
        }
      },
      icon: const Icon(Icons.open_in_new_rounded, size: 18),
      label: Text('Open ${link.site}'),
    );
  }
}
