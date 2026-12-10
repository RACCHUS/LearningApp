import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/literacy/global_narration_controls.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_feedback.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_speaker.dart';

/// "Who is learning?" — the first screen of the pictures path
/// (docs/ui/accessibility/non-reader-research.md rules 6–9 and 32).
///
/// Two big pictures, grown-ups and children, and no words for the learner:
/// the screen speaks its question when it opens (the tap that opened it has
/// already let the browser play sound). One tap on a picture goes straight
/// in; there is no separate Start button. The one line of text is for a
/// helper. The choice can be changed later from the start screen's helper
/// menu.
///
/// After the choice comes the hand-over (research rule 33): "Now it's your
/// turn", shown and said, with one big hand for the learner to tap. Helpers
/// who do everything themselves keep the learner from learning, so the
/// first tap inside belongs to the learner.
class WhoIsLearningScreen extends ConsumerStatefulWidget {
  const WhoIsLearningScreen({super.key});

  static const String question =
      'Who is learning? Tap the grown-ups, or tap the children.';

  static const String helperLine = 'Helping someone? Let them choose.';

  static const String handOverTitle = "Now it's your turn";

  /// What screen readers call the big hand.
  static const String handOverButton = 'Start';
  static const String handOver = "Now it's your turn. Tap the hand.";
  static const String handOverHelperLine =
      'Helping someone? Give them the phone now.';

  @override
  ConsumerState<WhoIsLearningScreen> createState() =>
      _WhoIsLearningScreenState();
}

class _WhoIsLearningScreenState extends ConsumerState<WhoIsLearningScreen>
    with SpokenHighlight {
  bool _starting = false;

  /// Set once the helper has chosen: the hand-over page shows.
  bool _handingOver = false;

  static const String _questionTarget = 'question';
  static const String _handTarget = 'hand';
  static const String _helperTarget = 'helper';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(preReaderProvider).autoSpeakScreens) {
        _askQuestion();
      }
    });
  }

  void _askQuestion() => _handingOver
      ? speakHighlighted(_handTarget, WhoIsLearningScreen.handOver)
      : speakHighlighted(_questionTarget, WhoIsLearningScreen.question);

  void _reprompt() {
    if (ref.read(preReaderProvider).autoSpeakScreens) {
      _askQuestion();
    } else {
      flashHighlight(_handingOver ? _handTarget : _questionTarget);
    }
  }

  Future<void> _choose(PreReaderTrack track) async {
    if (_starting) return;
    ref.read(picturePathSoundsProvider).tap();
    setState(() => _starting = true);
    await ref.read(preReaderProvider.notifier).enable(track);
    try {
      // A learning context, so active Learn can offer to continue the path.
      await ref
          .read(learningContextsProvider.notifier)
          .add(
            label: track == PreReaderTrack.adult
                ? 'Foundational Literacy (Adult)'
                : 'Foundational Literacy (Youth)',
            rootType: ContextRootType.course,
            rootId: 'foundational-literacy',
            emoji: track == PreReaderTrack.adult ? '💼' : '🎒',
          );
    } catch (_) {
      // Guests and offline learners go on without one.
    }
    if (!mounted) return;
    setState(() {
      _starting = false;
      _handingOver = true;
    });
    if (ref.read(preReaderProvider).autoSpeakScreens) _askQuestion();
  }

  /// The learner's own first tap.
  void _start() {
    ref.read(picturePathSoundsProvider).tap();
    ref.read(preReaderProvider.notifier).stop();
    context.go('/literacy');
  }

  void _backFromHandOver() {
    ref.read(picturePathSoundsProvider).tap();
    setState(() => _handingOver = false);
    if (ref.read(preReaderProvider).autoSpeakScreens) _askQuestion();
  }

  Widget _helperText(ThemeData theme, String text) => InkWell(
    key: const Key('who-helper-line'),
    borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
    // Every visible word speaks when touched (rule 17).
    onTap: () {
      ref.read(picturePathSoundsProvider).tap();
      speakHighlighted(_helperTarget, text);
    },
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: spokenTarget == _helperTarget
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
            fontWeight: spokenTarget == _helperTarget ? FontWeight.w700 : null,
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ReadingPathColors.of(context);

    return HidesGlobalNarrationControls(
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            key: const Key('who-back'),
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded, size: 28),
            onPressed: _handingOver
                ? _backFromHandOver
                : () {
                    ref.read(picturePathSoundsProvider).tap();
                    context.canPop() ? context.pop() : context.go('/learn');
                  },
          ),
          actions: [
            PicturePathSpeaker(
              key: const Key('who-hear-again'),
              onHearAgain: _askQuestion,
            ),
            const HelpAction(),
            const SizedBox(width: DesignTokens.space1),
          ],
        ),
        body: IdleReprompt(
          timing: RepromptTiming.calm,
          page: _handingOver,
          onReprompt: _reprompt,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.all(DesignTokens.space4),
                  child: _handingOver
                      ? _HandOver(
                          colors: colors,
                          glow: spokenTarget == _handTarget,
                          onTap: _start,
                          helper: _helperText(
                            theme,
                            WhoIsLearningScreen.handOverHelperLine,
                          ),
                        )
                      : Column(
                          children: [
                            Expanded(
                              child: PicturePathGlow(
                                on: spokenTarget == _questionTarget,
                                child: _Choice(
                                  key: const Key('pre-reader-adult-card'),
                                  semanticLabel: 'Grown-up',
                                  icons: const [
                                    Icons.man_rounded,
                                    Icons.woman_rounded,
                                  ],
                                  iconSize: 112,
                                  colors: colors,
                                  onTap: () => _choose(PreReaderTrack.adult),
                                ),
                              ),
                            ),
                            const SizedBox(height: DesignTokens.space4),
                            Expanded(
                              child: PicturePathGlow(
                                on: spokenTarget == _questionTarget,
                                child: _Choice(
                                  key: const Key('pre-reader-youth-card'),
                                  semanticLabel: 'Child',
                                  icons: const [
                                    Icons.boy_rounded,
                                    Icons.girl_rounded,
                                  ],
                                  iconSize: 78,
                                  colors: colors,
                                  onTap: () => _choose(PreReaderTrack.youth),
                                ),
                              ),
                            ),
                            const SizedBox(height: DesignTokens.space2),
                            _helperText(theme, WhoIsLearningScreen.helperLine),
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

/// One big picture choice. Tall figures stand for grown-ups and short ones
/// for children, standing on the same floor line, so size alone tells them
/// apart.
class _Choice extends StatelessWidget {
  final String semanticLabel;
  final List<IconData> icons;
  final double iconSize;
  final ReadingPathColors colors;
  final VoidCallback onTap;

  const _Choice({
    super.key,
    required this.semanticLabel,
    required this.icons,
    required this.iconSize,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      // Excluding the children drops the InkWell's tap action, so give it
      // back here, or screen readers and browser tests can't press it.
      onTap: onTap,
      child: Material(
        color: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusXl),
          side: BorderSide(color: colors.border, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.expand(
            child: Padding(
              padding: const EdgeInsets.only(bottom: DesignTokens.space4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final icon in icons)
                    Icon(icon, size: iconSize, color: colors.text),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The hand-over page: "Now it's your turn" in big words for the helper and
/// a big hand for the learner, who makes the next tap.
class _HandOver extends StatelessWidget {
  const _HandOver({
    required this.colors,
    required this.glow,
    required this.onTap,
    required this.helper,
  });

  final ReadingPathColors colors;
  final bool glow;
  final VoidCallback onTap;
  final Widget helper;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(DesignTokens.radiusXl);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          WhoIsLearningScreen.handOverTitle,
          key: const Key('who-your-turn-title'),
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: colors.text,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: DesignTokens.space3),
        Expanded(
          child: PicturePathGlow(
            on: glow,
            borderRadius: radius,
            child: Semantics(
              container: true,
              button: true,
              label: WhoIsLearningScreen.handOverButton,
              excludeSemantics: true,
              onTap: onTap,
              child: Material(
                color: colors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(color: colors.border, width: 2),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('who-your-turn'),
                  onTap: onTap,
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Icon(
                        Icons.touch_app_rounded,
                        size: 160,
                        color: colors.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: DesignTokens.space2),
        helper,
      ],
    );
  }
}
