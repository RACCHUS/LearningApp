import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/services/audio_unlock/page_activation_stub.dart'
    if (dart.library.js_interop) 'package:learning_pwa/services/audio_unlock/page_activation_web.dart'
    as page;
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';

/// The tap-to-hear speaker on Learn for people on the pictures path
/// (docs/ui/learn.md §5.1E, docs/ui/accessibility/non-reader-research.md
/// rules 22–23).
///
/// Browsers keep a page silent until the person taps it, so after a reload
/// Learn can't speak for someone who can't read. This is one big pulsing
/// speaker (64dp) and three words, "Tap to hear". Nothing here explains or
/// names the problem: the picture asks for the tap, and the tap is the
/// answer. The whole strip is one target; tapping it turns sound on and
/// says one short line.
///
/// It shows only while [soundBlocked]: the pictures path is on and the page
/// has had no tap yet, so it never appears outside a browser or once sound
/// already works. Learn shows it above the Continue card only: on the zero
/// state the reading card's own speaker pulses instead (`PreReaderEntryBanner`),
/// because a strip there pushed the card off a phone's screen.
class PwaAudioUnlockBanner extends ConsumerStatefulWidget {
  /// Whether the page has been tapped (tests replace it).
  final bool Function() hasBeenActivated;

  const PwaAudioUnlockBanner({
    super.key,
    this.hasBeenActivated = page.pageHasBeenActivated,
  });

  /// The only words on screen, and the speaker's accessible name.
  static const String label = 'Tap to hear';

  /// Said after the tap: sound works now, and how to hear more. Action
  /// last, everyday words (rule 15).
  static const String unlockedLine = 'Sound is on. To listen, tap a speaker.';

  /// Set once sound has been turned on, so the speaker doesn't come back
  /// when Learn is rebuilt later in the same visit.
  static bool unlockedThisVisit = false;

  /// The browser's answer, for widgets that take a replaceable check.
  static const bool Function() pageActivated = page.pageHasBeenActivated;

  /// Whether a person on the pictures path can't hear Learn yet.
  static bool soundBlocked(
    PreReaderProfile profile,
    bool Function() hasBeenActivated,
  ) => profile.enabled && !unlockedThisVisit && !hasBeenActivated();

  @override
  ConsumerState<PwaAudioUnlockBanner> createState() =>
      _PwaAudioUnlockBannerState();
}

class _PwaAudioUnlockBannerState extends ConsumerState<PwaAudioUnlockBanner> {
  void _unlock() {
    setState(() => PwaAudioUnlockBanner.unlockedThisVisit = true);
    final notifier = ref.read(preReaderProvider.notifier);
    final track = ref.read(preReaderProvider).track;
    // Start the line first, inside the tap handler: some browsers only
    // allow sound that starts from the tap itself.
    notifier.speak(PwaAudioUnlockBanner.unlockedLine);
    ref
        .read(preReaderAudioServiceProvider)
        .enablePreReaderDefaults(track: track);
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(preReaderProvider);
    if (!PwaAudioUnlockBanner.soundBlocked(profile, widget.hasBeenActivated)) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colors = ReadingPathColors.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final maxWidth = width < DesignTokens.breakpointMobile
        ? double.infinity
        : (width < DesignTokens.breakpointTablet ? 560.0 : 720.0);

    final speaker = TapToHearPulse(
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(color: colors.button, shape: BoxShape.circle),
        child: Icon(Icons.volume_up_rounded, size: 38, color: colors.onButton),
      ),
    );

    // Same width as the Learn column below it, so it lines up on tablets
    // and desktops. No bottom padding: the column brings its own.
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            DesignTokens.space4,
            DesignTokens.space3,
            DesignTokens.space4,
            0,
          ),
          child: Semantics(
            container: true,
            button: true,
            label: PwaAudioUnlockBanner.label,
            excludeSemantics: true,
            onTap: _unlock,
            child: Material(
              color: colors.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DesignTokens.radiusFull),
                side: BorderSide(color: colors.border, width: 1.5),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('pwa-audio-unlock-button'),
                onTap: _unlock,
                // The padding leaves room for the pulse inside the pill.
                child: Padding(
                  padding: const EdgeInsets.all(DesignTokens.space1),
                  child: Row(
                    children: [
                      speaker,
                      const SizedBox(width: DesignTokens.space3),
                      Expanded(
                        child: Text(
                          PwaAudioUnlockBanner.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A few slow pulses when [child] first appears: the visual pointer that
/// still works while the page is silent (research rule 23). Then it stays
/// still, so it doesn't pull readers' eyes away from the main button. No
/// pulse with reduced motion, or when [active] is false.
class TapToHearPulse extends StatefulWidget {
  final Widget child;
  final bool active;

  const TapToHearPulse({super.key, required this.child, this.active = true});

  @override
  State<TapToHearPulse> createState() => _TapToHearPulseState();
}

class _TapToHearPulseState extends State<TapToHearPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.active) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || MediaQuery.of(context).disableAnimations) return;
      _pulse.repeat(count: 3);
    });
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 1, end: 1.08), weight: 1),
        TweenSequenceItem(tween: Tween(begin: 1.08, end: 1), weight: 1),
      ]).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
      child: widget.child,
    );
  }
}
