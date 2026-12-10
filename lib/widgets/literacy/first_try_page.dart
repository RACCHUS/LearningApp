import 'package:flutter/material.dart';
import 'package:learning_pwa/models/phonics_item.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_feedback.dart';

/// The first thing a new learner does on the pictures path
/// (docs/ui/accessibility/non-reader-research.md rule 36): one big picture
/// to tap, so it can't go wrong, and no question, score or form. It says
/// out loud that nothing can break and every step can be undone; then a big
/// arrow goes on to what they picked.
///
/// The start screen speaks for it ([prompt], then [success]) so the
/// "hear this again" speaker and the re-prompts say the same words.
class FirstTryPage extends StatelessWidget {
  const FirstTryPage({
    super.key,
    required this.track,
    required this.done,
    required this.glowPicture,
    required this.glowPromise,
    required this.onPicture,
    required this.onPromise,
    required this.onGoOn,
  });

  final PreReaderTrack track;

  /// True once the picture has been tapped.
  final bool done;
  final bool glowPicture;
  final bool glowPromise;
  final VoidCallback onPicture;
  final VoidCallback onPromise;
  final VoidCallback onGoOn;

  static const String promise =
      'Nothing here can break, and you can always go back.';

  /// The letter and picture used: the first letter and its right picture.
  static PhonicsItem get item => foundationalPhonicsCatalog.first;

  static PhonicsAnchor anchor(PreReaderTrack track) =>
      item.anchorsFor(track).firstWhere((a) => a.isCorrect);

  static String prompt(PreReaderTrack track) {
    final name = anchor(track).label.toLowerCase();
    return track == PreReaderTrack.youth
        ? "Let's try one. $promise Tap the $name."
        : 'Here is the letter ${item.letter}, as in $name. $promise '
              'Tap the $name.';
  }

  static String success(PreReaderTrack track) {
    final name = anchor(track).label.toLowerCase();
    return track == PreReaderTrack.youth
        ? 'Yes! ${item.letter}, as in $name! To go on, tap the arrow.'
        : "That's right. ${item.letter}, as in $name. To go on, tap the arrow.";
  }

  @override
  Widget build(BuildContext context) {
    final colors = ReadingPathColors.of(context);
    final theme = Theme.of(context);
    final picked = anchor(track);
    final radius = BorderRadius.circular(DesignTokens.radiusXl);

    return Padding(
      padding: const EdgeInsets.all(DesignTokens.space4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: PicturePathGlow(
              key: const Key('first-try-glow'),
              on: glowPicture,
              borderRadius: radius,
              child: Semantics(
                container: true,
                button: true,
                label: '${item.letter}, ${picked.label}',
                excludeSemantics: true,
                onTap: onPicture,
                child: Material(
                  color: done
                      ? Colors.green.withValues(alpha: 0.12)
                      : colors.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: radius,
                    side: BorderSide(
                      color: done ? Colors.green : colors.border,
                      width: done ? 3 : 2,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const Key('first-try-picture'),
                    onTap: onPicture,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${item.letter}${item.letter.toLowerCase()}',
                              style: TextStyle(
                                fontFamily: 'Georgia',
                                fontFamilyFallback: const ['serif'],
                                fontSize: 72,
                                fontWeight: FontWeight.w800,
                                color: colors.text,
                              ),
                            ),
                            const SizedBox(width: DesignTokens.space4),
                            Text(
                              picked.emoji,
                              style: const TextStyle(fontSize: 96),
                            ),
                            if (done) ...[
                              const SizedBox(width: DesignTokens.space2),
                              const Icon(
                                Icons.check_circle_rounded,
                                key: Key('first-try-check'),
                                size: 56,
                                color: Colors.green,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: DesignTokens.space3),
          // The promise, in pictures and a few words that speak when
          // touched: undo arrow and a shield.
          PicturePathGlow(
            on: glowPromise,
            borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
            child: InkWell(
              key: const Key('first-try-promise'),
              borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
              onTap: onPromise,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Row(
                  children: [
                    const SizedBox(width: DesignTokens.space2),
                    Icon(Icons.shield_rounded, size: 32, color: colors.text),
                    const SizedBox(width: DesignTokens.space1),
                    Icon(Icons.undo_rounded, size: 32, color: colors.text),
                    const SizedBox(width: DesignTokens.space3),
                    Expanded(
                      child: Text(
                        promise,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: colors.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: DesignTokens.space3),
          // Only after the picture: until then it's the one thing to tap.
          SizedBox(
            height: 64,
            child: AnimatedOpacity(
              opacity: done ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: !done,
                child: ExcludeSemantics(
                  excluding: !done,
                  child: FilledButton.icon(
                    key: const Key('first-try-go-on'),
                    onPressed: onGoOn,
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.button,
                      foregroundColor: colors.onButton,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          DesignTokens.radiusLg,
                        ),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 34),
                    label: const Text('Go on'),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
