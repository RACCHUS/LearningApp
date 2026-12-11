import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';

/// The book picture answer on Help me figure it out's first question
/// (figure-it-out plan §3.2, FIO-5): "Learn to read and write" leaves the
/// interview for the pictures path.
///
/// It is the same open book as the reading card on Learn, in the reading
/// path's paper colours, so it is one landmark wherever it shows. It is the
/// same size as the other answers and keeps its place in their fixed order
/// (§3.3), and it never says why it is there: nothing names the problem.
/// The tap makes the pictures path's soft tick, and lets the browser speak
/// on the next screen.
class BookPictureAnswer extends ConsumerWidget {
  const BookPictureAnswer({
    super.key,
    required this.label,
    required this.spoken,
    required this.onTap,
  });

  final String label;
  final String spoken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = ReadingPathColors.of(context);
    final radius = BorderRadius.circular(DesignTokens.radiusMd);

    void tap() {
      ref.read(picturePathSoundsProvider).tap();
      onTap();
    }

    return Semantics(
      container: true,
      button: true,
      label: spoken,
      excludeSemantics: true,
      // Excluding the children drops the InkWell's tap action: give it back
      // so screen readers and browser tests can press it.
      onTap: tap,
      child: Material(
        color: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: colors.border, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.space4,
                vertical: DesignTokens.space3,
              ),
              child: Row(
                children: [
                  // A Material icon, not an emoji (the reading card's rule:
                  // emoji pull extra fonts on web).
                  Icon(
                    Icons.menu_book_rounded,
                    key: const Key('figure-book-picture'),
                    size: 32,
                    color: colors.text,
                  ),
                  const SizedBox(width: DesignTokens.space3),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: colors.mutedText),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
