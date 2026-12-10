import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/phonics_item.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_feedback.dart';

/// "Tap the picture that starts with this letter."
///
/// Every tap makes a sound and a visible change; a right answer gets a
/// gentle wordless "right" sound, a wrong one a soft "try again" sound and
/// three steps of help: try again, then a hint, then the right picture lit
/// up until it is chosen (docs/ui/accessibility/non-reader-research.md
/// rule 18). Whatever is being spoken about lights up (rule 17).
class AudioPhonicsWidget extends ConsumerStatefulWidget {
  final PhonicsItem item;
  final VoidCallback? onCompleted;

  const AudioPhonicsWidget({super.key, required this.item, this.onCompleted});

  /// The goal, action last.
  static String goalFor(PhonicsItem item) =>
      'Tap the picture that starts with ${item.letter}.';

  /// What the activity says as it opens (also spoken by the "Watch how"
  /// demo, so the two stay the same).
  static String promptFor(PhonicsItem item) =>
      'The letter ${item.letter} makes the "${item.phonemeSound}" sound. '
      '${goalFor(item)}';

  /// What it says when the learner taps the right picture: plain words for
  /// grown-ups (research rule 21).
  static String praiseFor(
    PhonicsItem item,
    PhonicsAnchor anchor, {
    required bool youth,
  }) => youth
      ? 'Yes! ${anchor.label} starts with ${item.letter}!'
      : "That's right. ${anchor.label} starts with ${item.letter}.";

  @override
  ConsumerState<AudioPhonicsWidget> createState() => _AudioPhonicsWidgetState();
}

class _AudioPhonicsWidgetState extends ConsumerState<AudioPhonicsWidget>
    with SpokenHighlight {
  late ConfettiController _confettiController;
  String? _selectedLabel;
  bool _isSuccess = false;
  final TryAgainHelp _help = TryAgainHelp();

  static const String _letterTarget = 'letter';

  @override
  void initState() {
    super.initState();
    _confettiController = ConfettiController(
      duration: const Duration(seconds: 1),
    );

    // Say the prompt on open, unless the learner wants sound only on tap.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(preReaderProvider).autoSpeakScreens) {
        _announcePrompt();
      }
    });
  }

  @override
  void dispose() {
    _confettiController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(AudioPhonicsWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.letter != widget.item.letter) {
      setState(() {
        _selectedLabel = null;
        _isSuccess = false;
      });
      _help.reset();
      if (ref.read(preReaderProvider).autoSpeakScreens) _announcePrompt();
    }
  }

  bool get _youth => ref.read(preReaderProvider).track == PreReaderTrack.youth;

  String get _goal => AudioPhonicsWidget.goalFor(widget.item);

  String get _prompt => AudioPhonicsWidget.promptFor(widget.item);

  String get _hint =>
      'Say the name of each picture, and listen for '
      '"${widget.item.phonemeSound}" at the start.';

  void _announcePrompt() => speakHighlighted(_letterTarget, _prompt);

  void _speakAnchor(PhonicsAnchor anchor) {
    ref.read(picturePathSoundsProvider).tap();
    speakHighlighted(anchor.label, anchor.label);
  }

  void _onCardTapped(PhonicsAnchor anchor) {
    if (_isSuccess) {
      // Already answered: the picture just says its name.
      _speakAnchor(anchor);
      return;
    }
    final sounds = ref.read(picturePathSoundsProvider);
    setState(() => _selectedLabel = anchor.label);

    if (anchor.isCorrect) {
      sounds.right();
      setState(() => _isSuccess = true);
      // Grown-ups get plain words and no confetti (research rule 21).
      if (_youth) _confettiController.play();
      speakHighlighted(
        anchor.label,
        AudioPhonicsWidget.praiseFor(widget.item, anchor, youth: _youth),
      );
      widget.onCompleted?.call();
      return;
    }

    sounds.tryAgain();
    final step = _help.wrong();
    final notThat = '${anchor.label}. Not that one.';
    setState(() {});
    speakHighlighted(anchor.label, switch (step) {
      TryAgainStep.tryAgain => '$notThat Try again.',
      TryAgainStep.hint => '$notThat $_goal $_hint',
      TryAgainStep.showAnswer =>
        '$notThat $_hint Tap the picture that is lit up.',
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final profile = ref.watch(preReaderProvider);
    final anchors = widget.item.anchorsFor(profile.track);

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Card(
          elevation: 0,
          color: colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusXl),
            side: BorderSide(
              color: _isSuccess ? Colors.green : colorScheme.outline,
              width: _isSuccess ? 2 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Letter header and sound replay button
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          ref.read(picturePathSoundsProvider).tap();
                          _announcePrompt();
                        },
                        borderRadius: BorderRadius.circular(
                          DesignTokens.radiusLg,
                        ),
                        child: Row(
                          children: [
                            PicturePathGlow(
                              key: const Key('phonics-letter-glow'),
                              on: spokenTarget == _letterTarget,
                              borderRadius: BorderRadius.circular(
                                DesignTokens.radiusLg,
                              ),
                              child: Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(
                                    DesignTokens.radiusLg,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  widget.item.letter,
                                  style: theme.textTheme.displaySmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: DesignTokens.space4),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Sound: "${widget.item.phonemeSound}"',
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.item.explanation,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton.filled(
                      key: const Key('phonics-listen-sound-btn'),
                      icon: const Icon(Icons.volume_up, size: 28),
                      tooltip: 'Listen to instructions',
                      onPressed: () {
                        ref.read(picturePathSoundsProvider).tap();
                        _announcePrompt();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: DesignTokens.space5),
                const Divider(),
                const SizedBox(height: DesignTokens.space4),

                // Words that are on screen speak when touched (rule 17).
                InkWell(
                  key: const Key('phonics-goal-words'),
                  borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
                  onTap: () {
                    ref.read(picturePathSoundsProvider).tap();
                    speakHighlighted(_letterTarget, _goal);
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        Icon(
                          Icons.touch_app,
                          size: 22,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: DesignTokens.space2),
                        Expanded(
                          child: Text(
                            'Tap the picture that starts with ${widget.item.letter}:',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const Icon(Icons.volume_up, size: 22),
                        const SizedBox(width: DesignTokens.space2),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: DesignTokens.space4),

                // Picture anchor choices
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = constraints.maxWidth < 450;
                    return Wrap(
                      spacing: DesignTokens.space3,
                      runSpacing: DesignTokens.space3,
                      alignment: WrapAlignment.center,
                      children: anchors.map((anchor) {
                        final isSelected = _selectedLabel == anchor.label;
                        final isCorrectCard = isSelected && anchor.isCorrect;
                        final isRevealed =
                            (_isSuccess && anchor.isCorrect) || isCorrectCard;
                        // After two wrong tries, the right picture glows
                        // until it is chosen.
                        final glow =
                            spokenTarget == anchor.label ||
                            (_help.showingAnswer &&
                                anchor.isCorrect &&
                                !_isSuccess);

                        return SizedBox(
                          width: isNarrow
                              ? (constraints.maxWidth - 20) / 2
                              : 124,
                          child: PicturePathGlow(
                            key: Key('anchor-glow-${anchor.label}'),
                            on: glow,
                            borderRadius: BorderRadius.circular(
                              DesignTokens.radiusLg,
                            ),
                            child: Material(
                              color: isCorrectCard
                                  ? Colors.green.withValues(alpha: 0.15)
                                  : colorScheme.surfaceContainerHigh,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  DesignTokens.radiusLg,
                                ),
                                side: BorderSide(
                                  color: isCorrectCard
                                      ? Colors.green
                                      : (isSelected && !anchor.isCorrect
                                            ? colorScheme.error
                                            : colorScheme.outlineVariant),
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: InkWell(
                                key: Key('anchor-card-${anchor.label}'),
                                borderRadius: BorderRadius.circular(
                                  DesignTokens.radiusLg,
                                ),
                                onTap: () => _onCardTapped(anchor),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: DesignTokens.space2,
                                    vertical: DesignTokens.space2,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Align(
                                        alignment: Alignment.topRight,
                                        child: IconButton(
                                          key: Key(
                                            'anchor-listen-${anchor.label}',
                                          ),
                                          icon: const Icon(
                                            Icons.volume_up,
                                            size: 20,
                                          ),
                                          // 48 dp, like every target here.
                                          constraints: const BoxConstraints(
                                            minWidth: 48,
                                            minHeight: 48,
                                          ),
                                          tooltip: 'Hear "${anchor.label}"',
                                          onPressed: () => _speakAnchor(anchor),
                                        ),
                                      ),
                                      Text(
                                        anchor.emoji,
                                        style: const TextStyle(fontSize: 44),
                                      ),
                                      const SizedBox(
                                        height: DesignTokens.space2,
                                      ),
                                      if (isRevealed)
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.check_circle,
                                              size: 15,
                                              color: Colors.green,
                                            ),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                anchor.label,
                                                style: theme
                                                    .textTheme
                                                    .labelLarge
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: Colors.green,
                                                    ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        )
                                      else
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colorScheme
                                                .surfaceContainerHighest
                                                .withValues(alpha: 0.6),
                                            borderRadius: BorderRadius.circular(
                                              DesignTokens.radiusSm,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.touch_app,
                                                size: 13,
                                                color: colorScheme.primary,
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                'Tap',
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      const SizedBox(
                                        height: DesignTokens.space1,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        ConfettiWidget(
          confettiController: _confettiController,
          blastDirectionality: BlastDirectionality.explosive,
          shouldLoop: false,
          colors: const [
            Colors.green,
            Colors.blue,
            Colors.orange,
            Colors.purple,
          ],
        ),
      ],
    );
  }
}
