import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/learning_context.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/learning_context_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/screens/literacy/watch_how_screen.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/literacy/global_narration_controls.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_speaker.dart';

/// "Who is learning?" — the first screen of the pictures path
/// (docs/ui/accessibility/non-reader-research.md rules 6–9 and 32).
///
/// Two big pictures, grown-ups and children, and no words for the learner:
/// the screen speaks its question when it opens (the tap that opened it has
/// already let the browser play sound). One tap on a picture goes straight
/// in; there is no separate Start button. The one line of text is for a
/// helper. The choice can be changed later from the start screen's helper
/// menu. A "Watch how" button under the pictures opens a short
/// demonstration (rule 35).
class WhoIsLearningScreen extends ConsumerStatefulWidget {
  const WhoIsLearningScreen({super.key});

  static const String question =
      'Who is learning? Tap the grown-ups, or tap the children.';

  static const String helperLine = 'Helping someone? Let them choose.';

  /// The two pictures, shared with the "Watch how" demo: tall figures for
  /// grown-ups, short ones for children.
  static const List<IconData> adultIcons = [
    Icons.man_rounded,
    Icons.woman_rounded,
  ];
  static const List<IconData> childIcons = [
    Icons.boy_rounded,
    Icons.girl_rounded,
  ];
  static const double adultIconSize = 112;
  static const double childIconSize = 78;

  @override
  ConsumerState<WhoIsLearningScreen> createState() =>
      _WhoIsLearningScreenState();
}

class _WhoIsLearningScreenState extends ConsumerState<WhoIsLearningScreen> {
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(preReaderProvider).autoSpeakScreens) {
        _askQuestion();
      }
    });
  }

  void _askQuestion() =>
      ref.read(preReaderProvider.notifier).speak(WhoIsLearningScreen.question);

  Future<void> _choose(PreReaderTrack track) async {
    if (_starting) return;
    setState(() => _starting = true);
    final router = GoRouter.of(context);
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
    if (mounted) router.go('/literacy');
  }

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
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/learn'),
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
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.all(DesignTokens.space4),
                child: Column(
                  children: [
                    Expanded(
                      child: WhoIsLearningPicture(
                        key: const Key('pre-reader-adult-card'),
                        semanticLabel: 'Grown-up',
                        icons: WhoIsLearningScreen.adultIcons,
                        iconSize: WhoIsLearningScreen.adultIconSize,
                        colors: colors,
                        onTap: () => _choose(PreReaderTrack.adult),
                      ),
                    ),
                    const SizedBox(height: DesignTokens.space4),
                    Expanded(
                      child: WhoIsLearningPicture(
                        key: const Key('pre-reader-youth-card'),
                        semanticLabel: 'Child',
                        icons: WhoIsLearningScreen.childIcons,
                        iconSize: WhoIsLearningScreen.childIconSize,
                        colors: colors,
                        onTap: () => _choose(PreReaderTrack.youth),
                      ),
                    ),
                    const SizedBox(height: DesignTokens.space3),
                    // Rule 35: a short demonstration, never played by
                    // itself. A video picture and two words, like the start
                    // screen's More button.
                    SizedBox(
                      height: 56,
                      child: OutlinedButton.icon(
                        key: const Key('who-watch-how'),
                        onPressed: () => context.push(WatchHowScreen.path),
                        icon: const Icon(Icons.smart_display_rounded, size: 30),
                        label: const Text(WatchHowScreen.label),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.text,
                          side: BorderSide(color: colors.border, width: 1.5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              DesignTokens.radiusLg,
                            ),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: DesignTokens.space3),
                    Text(
                      WhoIsLearningScreen.helperLine,
                      key: const Key('who-helper-line'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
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
/// apart. Public so the "Watch how" demo can show the real pictures.
class WhoIsLearningPicture extends StatelessWidget {
  final String semanticLabel;
  final List<IconData> icons;
  final double iconSize;
  final ReadingPathColors colors;
  final VoidCallback onTap;

  const WhoIsLearningPicture({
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
