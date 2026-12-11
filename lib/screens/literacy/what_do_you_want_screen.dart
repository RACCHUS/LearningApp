import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/literacy/picture_goal.dart';
import 'package:learning_pwa/providers/picture_goal_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/providers/site_feature_provider.dart';
import 'package:learning_pwa/screens/literacy/foundational_literacy_screen.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/literacy/global_narration_controls.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_feedback.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_speaker.dart';

/// "What do you want to do?" and "the basics first, then your goal", inside
/// the pictures path (figure-it-out plan §13.2, FIO-5; behind
/// `learning.goal_finder`).
///
/// Reached from "My goal" on the start screen's More page, never from the
/// text interview. Grown-ups only: the child path skips it. Pictures only:
/// at most three a page and More, spoken as each page opens ("What do you
/// want to do? Tap a picture."), each with a corner speaker, the tap sound,
/// the spoken highlight and the re-prompt the rest of the path has.
///
/// After a picture, one page shows the basics (the book) and the goal side
/// by side, joined by an arrow and numbered 1 and 2. The book is the filled
/// one; the goal stays tappable, because a goal is never locked. A goal that
/// works without reading comes first and is the filled one. Either tap keeps
/// the goal on this device and opens it from the start screen, which from
/// then on shows the basics and the goal as its first pictures.
class WhatDoYouWantScreen extends ConsumerStatefulWidget {
  const WhatDoYouWantScreen({super.key});

  static const String path = '/literacy/want';

  @override
  ConsumerState<WhatDoYouWantScreen> createState() =>
      _WhatDoYouWantScreenState();
}

class _WhatDoYouWantScreenState extends ConsumerState<WhatDoYouWantScreen>
    with SpokenHighlight {
  int _page = 0;

  /// The goal on "the basics first, then your goal"; null on the pictures.
  PictureGoal? _picked;
  bool _leaving = false;

  static const String _pictures = 'pictures';
  static const String _basics = 'basics';
  static const String _goal = 'goal';

  PicturePathSounds get _sounds => ref.read(picturePathSoundsProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          ref.read(pictureGoalsOfferedProvider) &&
          ref.read(preReaderProvider).autoSpeakScreens) {
        _announce();
      }
    });
  }

  String get _prompt => _picked == null
      ? PictureGoalWords.question
      : PictureGoalWords.basicsFirst(_picked!);

  /// What lights up while the page speaks: the pictures, or the filled one.
  String get _target {
    final goal = _picked;
    if (goal == null) return _pictures;
    return goal.worksWithoutReading ? _goal : _basics;
  }

  void _announce() => speakHighlighted(_target, _prompt);

  void _reprompt() {
    if (ref.read(preReaderProvider).autoSpeakScreens) {
      _announce();
    } else {
      flashHighlight(_target);
    }
  }

  void _afterChange() {
    if (ref.read(preReaderProvider).autoSpeakScreens) _announce();
  }

  void _pick(PictureGoal goal) {
    _sounds.tap();
    setState(() => _picked = goal);
    _afterChange();
  }

  void _more() {
    _sounds.tap();
    setState(() => _page++);
    _afterChange();
  }

  void _back() {
    _sounds.tap();
    if (_picked != null) {
      setState(() => _picked = null);
    } else if (_page > 0) {
      setState(() => _page--);
    } else {
      _leave();
      return;
    }
    _afterChange();
  }

  void _leave() {
    ref.read(preReaderProvider.notifier).stop();
    context.canPop() ? context.pop() : context.go('/literacy');
  }

  /// Keeps the goal and opens the basics or the goal from the start screen:
  /// the start screen underneath gets it as the answer, or opens with it.
  Future<void> _start(PictureGoal goal, {required bool basics}) async {
    _sounds.tap();
    ref.read(preReaderProvider.notifier).stop();
    await ref.read(pictureGoalStoreProvider.notifier).choose(goal);
    if (!mounted) return;
    final open = basics
        ? FoundationalLiteracyScreen.openBasics
        : literacyGoalTileId;
    context.canPop() ? context.pop(open) : context.go('/literacy?open=$open');
  }

  @override
  Widget build(BuildContext context) {
    final offered = ref.watch(pictureGoalsOfferedProvider);
    if (!offered) {
      // Switch off, or a child is learning: back to the start screen once
      // the switches are known.
      if (!ref.watch(siteFeatureSnapshotPendingProvider) && !_leaving) {
        _leaving = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.go('/literacy');
        });
      }
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final picked = _picked;
    final lastPage = _page >= pictureGoalPages.length - 1;
    return HidesGlobalNarrationControls(
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: IconButton(
            key: const Key('want-back'),
            tooltip: 'Back',
            iconSize: 28,
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _back,
          ),
          actions: [
            PicturePathSpeaker(
              key: const Key('want-hear-again'),
              onHearAgain: _announce,
            ),
            const HelpAction(),
            const SizedBox(width: DesignTokens.space1),
          ],
        ),
        body: IdleReprompt(
          timing: RepromptTiming.calm,
          page: (_page, picked?.id),
          onReprompt: _reprompt,
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: picked == null
                    ? LiteracyPicturePage(
                        key: ValueKey('want-page-$_page'),
                        tiles: [
                          for (final g in pictureGoalPages[_page])
                            literacyGoalTile(g, id: 'goal-${g.id}'),
                        ],
                        firstIsCarryOn: false,
                        youth: false,
                        onOpen: (tile) => _pick(
                          pictureGoalById(tile.id.substring('goal-'.length))!,
                        ),
                        onMore: lastPage ? null : _more,
                        glowing: (target) =>
                            spokenTarget == _pictures || spokenTarget == target,
                        onSpeakTile: (target, spoken) {
                          _sounds.tap();
                          speakHighlighted(target, spoken);
                        },
                      )
                    : Padding(
                        padding: const EdgeInsets.all(DesignTokens.space4),
                        child: BasicsThenGoalPage(
                          key: ValueKey('want-basics-first-${picked.id}'),
                          goal: picked,
                          glowing: (target) => spokenTarget == target,
                          onBasics: () => _start(picked, basics: true),
                          onGoal: () => _start(picked, basics: false),
                          onSpeak: (target, spoken) {
                            _sounds.tap();
                            speakHighlighted(target, spoken);
                          },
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

/// "The basics first, then your goal": two numbered pictures side by side,
/// joined by a big arrow (plan §13.2). The step that comes first is filled.
class BasicsThenGoalPage extends StatelessWidget {
  const BasicsThenGoalPage({
    super.key,
    required this.goal,
    required this.glowing,
    required this.onBasics,
    required this.onGoal,
    required this.onSpeak,
  });

  final PictureGoal goal;
  final bool Function(String target) glowing;
  final VoidCallback onBasics;
  final VoidCallback onGoal;

  /// Says [spoken] about the picture whose glow id is the first argument.
  final void Function(String target, String spoken) onSpeak;

  @override
  Widget build(BuildContext context) {
    final colors = ReadingPathColors.of(context);
    final goalFirst = goal.worksWithoutReading;

    final book = _StepPicture(
      key: const Key('want-basics'),
      step: goalFirst ? 2 : 1,
      primary: !goalFirst,
      label: PictureGoalWords.basicsLabel,
      colors: colors,
      glow: glowing(_WhatDoYouWantScreenState._basics),
      onTap: onBasics,
      onSpeak: () => onSpeak(
        _WhatDoYouWantScreenState._basics,
        PictureGoalWords.basicsSpoken,
      ),
      picture: (color) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.menu_book_rounded, size: 64, color: color),
          Text(
            'Aa',
            style: TextStyle(
              fontFamily: 'Georgia',
              fontFamilyFallback: const ['serif'],
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
    final goalPicture = _StepPicture(
      key: const Key('want-goal'),
      step: goalFirst ? 1 : 2,
      primary: goalFirst,
      label: goal.label,
      colors: colors,
      glow: glowing(_WhatDoYouWantScreenState._goal),
      onTap: onGoal,
      onSpeak: () => onSpeak(_WhatDoYouWantScreenState._goal, goal.spokenName),
      picture: (color) => Icon(goal.icon, size: 72, color: color),
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 360),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: goalFirst ? goalPicture : book),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.space1,
              ),
              child: Icon(
                Icons.arrow_forward_rounded,
                key: const Key('want-arrow'),
                size: 48,
                color: colors.text,
              ),
            ),
            Expanded(child: goalFirst ? book : goalPicture),
          ],
        ),
      ),
    );
  }
}

class _StepPicture extends StatelessWidget {
  const _StepPicture({
    super.key,
    required this.step,
    required this.primary,
    required this.label,
    required this.colors,
    required this.glow,
    required this.onTap,
    required this.onSpeak,
    required this.picture,
  });

  final int step;
  final bool primary;
  final String label;
  final ReadingPathColors colors;
  final bool glow;
  final VoidCallback onTap;
  final VoidCallback onSpeak;
  final Widget Function(Color color) picture;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = primary ? colors.onButton : colors.text;
    final radius = BorderRadius.circular(DesignTokens.radiusXl);
    return PicturePathGlow(
      on: glow,
      borderRadius: radius,
      child: Material(
        color: primary ? colors.button : colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: colors.border, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                container: true,
                button: true,
                label: label,
                excludeSemantics: true,
                onTap: onTap,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      DesignTokens.space2,
                      DesignTokens.space6,
                      DesignTokens.space2,
                      DesignTokens.space2,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: picture(ink),
                          ),
                        ),
                        const SizedBox(height: DesignTokens.space1),
                        // A short label for helpers; never the only way to
                        // know the picture.
                        Text(
                          label,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: DesignTokens.space2,
              left: DesignTokens.space2,
              child: PicturePathStepNumber(
                step: step,
                colors: colors,
                inverted: primary,
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                key: Key('${(key as ValueKey<String>).value}-speak'),
                tooltip: 'Hear what this is',
                color: ink,
                icon: const Icon(Icons.volume_up_rounded),
                onPressed: onSpeak,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
