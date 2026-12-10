import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';
import 'package:learning_pwa/widgets/literacy/pwa_audio_unlock_banner.dart';

/// The pictures path's door on Learn (docs/ui/learn.md §5.1A,
/// docs/ui/accessibility/non-reader-research.md rules 1–5).
///
/// One big picture button (Start), one speaker, one short label. People who
/// can't read hear the card instead of reading it; the label is for helpers
/// and people who read a little. Nothing here names a problem ("no reading
/// needed" singled people out), and the card never speaks by itself: readers
/// share this screen, and browsers block sound before the first tap.
///
/// It has its own paper look ([ReadingPathColors]) because it is a separate
/// path. Only the picture button navigates; the card background and the
/// speaker never open the path.
///
/// [compact] is the smaller version shown on active Learn under the review
/// prompt (§5.1B), so the path stays findable after a learner has started
/// something else.
///
/// While the browser still blocks sound for someone on the pictures path,
/// the full card's speaker pulses a few times: it is the tap-to-hear target
/// on the zero state, where a separate strip would push the card off a
/// phone's screen (docs/ui/learn.md §5.1E).
class PreReaderEntryBanner extends ConsumerWidget {
  final bool compact;

  /// Whether the page has been tapped (tests replace it).
  final bool Function() hasBeenActivated;

  const PreReaderEntryBanner({
    super.key,
    this.compact = false,
    this.hasBeenActivated = PwaAudioUnlockBanner.pageActivated,
  });

  /// The one line of text on the card.
  static const String label = 'Learn with pictures and sound';

  /// What the speaker says before the path has been chosen. One or two
  /// short sentences, the action last (research rule 4).
  static const String entryInstructions =
      'Learn to read and write, one small step at a time. '
      'To start, tap the big picture of the book.';

  /// What the speaker says once a path has been chosen on this device.
  static const String continueInstructions =
      'To carry on learning to read and write, '
      'tap the big picture of the book.';

  /// Accessible names of the picture button (screen readers, browser tests).
  static const String startName = 'Start with pictures';
  static const String continueName = 'Continue with pictures';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = ReadingPathColors.of(context);
    final profile = ref.watch(preReaderProvider);

    void openTrack() {
      // `go`, not `push`: the address bar then shows the screen, so the
      // browser's Back button and a reload both work. Its own back arrow
      // returns to Learn.
      context.go(profile.enabled ? '/literacy' : '/literacy/who');
    }

    final soundBlocked =
        !compact &&
        PwaAudioUnlockBanner.soundBlocked(profile, hasBeenActivated);

    void listen() {
      ref
          .read(preReaderProvider.notifier)
          .speak(profile.enabled ? continueInstructions : entryInstructions);
      // Any tap lets the page speak from now on.
      if (soundBlocked) {
        PwaAudioUnlockBanner.unlockedThisVisit = true;
        ref
            .read(preReaderAudioServiceProvider)
            .enablePreReaderDefaults(track: profile.track);
      }
    }

    final pictureHeight = compact ? 56.0 : 88.0;
    final iconSize = compact ? 32.0 : 52.0;
    final radius = BorderRadius.circular(compact ? 14 : 16);

    // The picture is the Start button. On full Learn it is filled; on active
    // Learn it is outlined, so the Continue card's button stays the most
    // noticeable control (§7.1).
    final picture = Semantics(
      container: true,
      button: true,
      label: profile.enabled ? continueName : startName,
      excludeSemantics: true,
      // Excluding the children drops the InkWell's tap action, so give it
      // back here, or screen readers and browser tests can't press it.
      onTap: openTrack,
      child: SizedBox(
        height: pictureHeight,
        child: Material(
          color: compact ? Colors.transparent : colors.button,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: compact
                ? BorderSide(color: colors.border, width: 1.5)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('pre-reader-open-button'),
            onTap: openTrack,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Material icons, not emoji: emoji make Flutter web download
                // ~430 KB of fallback fonts on the very first screen. An open
                // book suits adults and kids; an ABC block reads as a
                // children's app.
                Icon(
                  Icons.menu_book_rounded,
                  size: iconSize,
                  color: compact ? colors.text : colors.onButton,
                ),
                const SizedBox(width: DesignTokens.space2),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: iconSize * 0.62,
                  color: compact ? colors.text : colors.onButton,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final speaker = TapToHearPulse(
      active: soundBlocked,
      child: SizedBox(
        width: compact ? 56 : 64,
        height: pictureHeight,
        child: OutlinedButton(
          key: const Key('pre-reader-listen-button'),
          onPressed: listen,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            foregroundColor: colors.text,
            side: BorderSide(color: colors.border, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: radius),
          ),
          child: Tooltip(
            message: 'Hear this',
            child: Icon(Icons.volume_up_rounded, size: compact ? 28 : 34),
          ),
        ),
      ),
    );

    return Container(
      key: const Key('pre-reader-entry-card'),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(DesignTokens.radiusXl),
        border: Border.all(color: colors.border, width: 2),
      ),
      padding: EdgeInsets.all(
        compact ? DesignTokens.space2 : DesignTokens.space3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: picture),
              const SizedBox(width: DesignTokens.space2),
              speaker,
            ],
          ),
          const SizedBox(height: DesignTokens.space2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              label,
              style:
                  (compact
                          ? theme.textTheme.bodyMedium
                          : theme.textTheme.titleSmall)
                      ?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
            ),
          ),
        ],
      ),
    );
  }
}
