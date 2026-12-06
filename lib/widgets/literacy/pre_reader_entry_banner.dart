import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_track_picker_dialog.dart';

/// The "Learn to read and write" path on Learn (docs/ui/learn.md §5.1A).
///
/// It has its own paper look ([ReadingPathColors]) because it is a separate
/// path, not more of the same app. Words are in sentence case and avoid
/// labels like "accessible" (docs/ui/visual/text.md).
///
/// Only the explicit Start button navigates; tapping the card background or
/// the listen button must never open this path.
///
/// [compact] is the smaller version shown on active Learn under the review
/// prompt (§5.1B), so the path stays findable after a learner has started
/// something else.
class PreReaderEntryBanner extends ConsumerWidget {
  final bool compact;

  const PreReaderEntryBanner({super.key, this.compact = false});

  static const String entryInstructions =
      'Want to learn with pictures and spoken instructions? '
      'First tap the big Start with pictures button in this box. '
      'Next choose Adult or Kids. Then press the Start button. '
      'You can tap the speaker to hear these steps again.';

  static const String continueInstructions =
      'You have already chosen your learning path. '
      'Tap the big picture button to continue learning. '
      'Tap the speaker to hear these instructions again.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = ReadingPathColors.of(context);
    final profile = ref.watch(preReaderProvider);

    void openTrack() {
      if (profile.enabled) {
        context.go('/literacy');
      } else {
        PreReaderTrackPickerDialog.show(context);
      }
    }

    void listen() => ref
        .read(preReaderProvider.notifier)
        .speak(profile.enabled ? continueInstructions : entryInstructions);

    final title = profile.enabled
        ? 'Keep reading and writing'
        : 'Learn to read and write';

    final decoration = BoxDecoration(
      color: colors.card,
      borderRadius: BorderRadius.circular(DesignTokens.radiusXl),
      border: Border.all(color: colors.border, width: 2),
    );

    final startStyle = FilledButton.styleFrom(
      backgroundColor: colors.button,
      foregroundColor: colors.onButton,
    );

    final startLabel = profile.enabled
        ? 'Continue with pictures'
        : 'Start with pictures';

    if (compact) {
      return Container(
        key: const Key('pre-reader-entry-card'),
        decoration: decoration,
        padding: const EdgeInsets.fromLTRB(
          DesignTokens.space3,
          DesignTokens.space1,
          DesignTokens.space2,
          DesignTokens.space3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.menu_book_rounded,
                  size: 28,
                  color: colors.text,
                  semanticLabel: 'Book',
                ),
                const SizedBox(width: DesignTokens.space3),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colors.text,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('pre-reader-listen-button'),
                  tooltip: 'Hear how to start',
                  onPressed: listen,
                  color: colors.text,
                  icon: const Icon(Icons.volume_up_rounded),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: DesignTokens.space1),
              // Outlined here, not filled: on active Learn the Continue card's
              // button must stay the most noticeable control (§7.1).
              child: OutlinedButton.icon(
                key: const Key('pre-reader-open-button'),
                onPressed: openTrack,
                icon: const Icon(Icons.touch_app_rounded),
                label: Text(startLabel),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: colors.text,
                  side: BorderSide(color: colors.border, width: 1.5),
                  textStyle: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      key: const Key('pre-reader-entry-card'),
      decoration: decoration,
      padding: const EdgeInsets.all(DesignTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.button,
                  borderRadius: BorderRadius.circular(16),
                ),
                // Material icons, not emoji: emoji make Flutter web download
                // ~430 KB of Noto fallback fonts on the very first screen.
                // An open book suits adults and kids; an ABC block reads as
                // a children's app.
                child: Icon(
                  Icons.menu_book_rounded,
                  size: 40,
                  color: colors.onButton,
                  semanticLabel: 'Book',
                ),
              ),
              const SizedBox(width: DesignTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _PictureCues(
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: DesignTokens.space3),
          Text(
            profile.enabled
                ? 'Use pictures and sound to keep learning.'
                : 'No reading needed. Listen, tap, look.',
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.text),
          ),
          const SizedBox(height: DesignTokens.space3),
          // The spoken steps say "tap the big Start with pictures button",
          // so it is the loudest control in the card, but no taller than the
          // main choices above it (52): the card must not outshout them.
          FilledButton.icon(
            key: const Key('pre-reader-open-button'),
            onPressed: openTrack,
            icon: const Icon(Icons.touch_app_rounded, size: 24),
            label: Text(startLabel),
            style: startStyle.copyWith(
              minimumSize: const WidgetStatePropertyAll(Size.fromHeight(52)),
              textStyle: const WidgetStatePropertyAll(
                TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: DesignTokens.space2),
          OutlinedButton.icon(
            key: const Key('pre-reader-listen-button'),
            onPressed: listen,
            icon: const Icon(Icons.volume_up_rounded, size: 24),
            label: const Text('Hear how to start'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: colors.text,
              side: BorderSide(color: colors.border, width: 1.5),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Listen • Tap • Pictures" with an icon before each word.
class _PictureCues extends StatelessWidget {
  final TextStyle? style;

  const _PictureCues({this.style});

  @override
  Widget build(BuildContext context) {
    final size = (style?.fontSize ?? 14) + 4;
    final color = style?.color;
    Widget cue(IconData icon, String word) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: size, color: color),
        const SizedBox(width: 4),
        Text(word, style: style),
      ],
    );
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        cue(Icons.hearing_rounded, 'Listen'),
        Text('•', style: style),
        cue(Icons.touch_app_rounded, 'Tap'),
        Text('•', style: style),
        cue(Icons.image_outlined, 'Pictures'),
      ],
    );
  }
}
