import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/goal_finder/basics_check.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/goal_finder/goal_finder_provider.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/literacy/global_narration_controls.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_feedback.dart';
import 'package:learning_pwa/widgets/literacy/picture_path_speaker.dart';

/// The basics check (figure-it-out plan §10.2, FIO-11), at
/// `/literacy/basics-check`, inside the pictures path: nine spoken picture
/// questions (sounds, letters, numbers), then where to start.
///
/// Pictures-path rules (plan §13.1, §13.3): speech out and taps in, three
/// big choices with nothing to scroll, a tap sound on every tap, progress
/// shown with things, never called a test, and no score or level anywhere.
/// The first tap on each question is kept in memory only. Behind
/// `learning.goal_finder`: while it is off, the page goes to the pictures
/// path's start.
class BasicsCheckScreen extends ConsumerStatefulWidget {
  const BasicsCheckScreen({super.key});

  static const path = '/literacy/basics-check';

  static const startText = 'Letters and sounds first. To start, tap the book.';
  static const carryOnText = 'Well done. To carry on, tap the arrow.';
  static const helperLine =
      'For a helper: this only finds where to start. It is not a test.';
  static const numbersHelperLine =
      'For a helper: Prealgebra has a short check that goes further with '
      'numbers.';

  @override
  ConsumerState<BasicsCheckScreen> createState() => _BasicsCheckScreenState();
}

class _BasicsCheckScreenState extends ConsumerState<BasicsCheckScreen>
    with SpokenHighlight {
  late final List<BasicsItem> _items = basicsItemsFor(
    ref.read(preReaderProvider).track,
  );
  final Map<String, int> _firstTaps = {};
  int _index = 0;

  static const _promptTarget = 'prompt';
  static const _helperTarget = 'helper';

  bool get _finished => _index >= _items.length;
  BasicsResult get _result => BasicsResult(_items, Map.of(_firstTaps));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(preReaderProvider).autoSpeakScreens) _ask();
    });
  }

  String get _prompt => _finished
      ? (_result.lettersFirst
            ? BasicsCheckScreen.startText
            : BasicsCheckScreen.carryOnText)
      : _items[_index].prompt;

  void _ask() => speakHighlighted(_promptTarget, _prompt);

  void _tap(int choice) {
    ref.read(picturePathSoundsProvider).tap();
    final item = _items[_index];
    _firstTaps.putIfAbsent(item.id, () => choice);
    setState(() => _index++);
    if (ref.read(preReaderProvider).autoSpeakScreens) {
      _ask();
    } else {
      flashHighlight(_promptTarget);
    }
  }

  void _back() {
    ref.read(picturePathSoundsProvider).tap();
    if (_index == 0) {
      context.canPop() ? context.pop() : context.go('/literacy');
      return;
    }
    setState(() {
      _index--;
      _firstTaps.remove(_items[_index].id);
    });
    if (ref.read(preReaderProvider).autoSpeakScreens) _ask();
  }

  void _go(String route) {
    ref.read(picturePathSoundsProvider).tap();
    ref.read(preReaderProvider.notifier).stop();
    context.go(route);
  }

  Widget _helperText(ThemeData theme, String text, {VoidCallback? onTap}) =>
      InkWell(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        onTap:
            onTap ??
            () {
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
                color: onTap != null
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
                decoration: onTap != null ? TextDecoration.underline : null,
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(goalFinderEnabledProvider)) {
      return const _Off();
    }
    final theme = Theme.of(context);
    final colors = ReadingPathColors.of(context);
    final track = ref.watch(preReaderProvider).track;
    return HidesGlobalNarrationControls(
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            key: const Key('basics-back'),
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back_rounded, size: 28),
            onPressed: _finished
                ? () => setState(() {
                    _index = _items.length - 1;
                    _firstTaps.remove(_items[_index].id);
                  })
                : _back,
          ),
          actions: [
            PicturePathSpeaker(
              key: const Key('basics-hear-again'),
              onHearAgain: _ask,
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
                child: _finished
                    ? _resultView(theme, colors, track)
                    : _questionView(theme, colors, track),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _questionView(
    ThemeData theme,
    ReadingPathColors colors,
    PreReaderTrack track,
  ) {
    final item = _items[_index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Progress with things, not a bar (rule 30).
        Semantics(
          label: '${_index + 1} of ${_items.length}',
          excludeSemantics: true,
          child: Row(
            key: const Key('basics-progress'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < _items.length; i++)
                Icon(
                  i < _index ? Icons.star_rounded : Icons.star_border_rounded,
                  size: 22,
                  color: colors.text,
                ),
            ],
          ),
        ),
        const SizedBox(height: DesignTokens.space2),
        PicturePathGlow(
          on: spokenTarget == _promptTarget,
          child: SizedBox(
            height: 72,
            child: item.count == null
                ? Center(
                    child: Icon(
                      switch (item.area) {
                        BasicsArea.sounds => Icons.hearing_rounded,
                        BasicsArea.letters => Icons.abc_rounded,
                        BasicsArea.numbers => Icons.pin_rounded,
                      },
                      key: const Key('basics-prompt-picture'),
                      size: 56,
                      color: colors.text,
                    ),
                  )
                : Row(
                    key: const Key('basics-count'),
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < item.count!; i++)
                        Icon(
                          track == PreReaderTrack.youth
                              ? Icons.star_rounded
                              : Icons.payments_rounded,
                          size: 56,
                          color: colors.text,
                        ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: DesignTokens.space3),
        for (final (i, choice) in item.choices.indexed) ...[
          if (i > 0) const SizedBox(height: DesignTokens.space3),
          Expanded(
            child: _BigChoice(
              key: Key('basics-choice-$i'),
              choice: choice,
              colors: colors,
              onTap: () => _tap(i),
            ),
          ),
        ],
        const SizedBox(height: DesignTokens.space1),
        _helperText(theme, BasicsCheckScreen.helperLine),
      ],
    );
  }

  Widget _resultView(
    ThemeData theme,
    ReadingPathColors colors,
    PreReaderTrack track,
  ) {
    final result = _result;
    final radius = BorderRadius.circular(DesignTokens.radiusXl);
    final book = _ResultTile(
      key: const Key('basics-start-book'),
      label: 'Letters and sounds',
      glyph: 'Aa',
      icon: Icons.menu_book_rounded,
      colors: colors,
      radius: radius,
      glow: spokenTarget == _promptTarget && result.lettersFirst,
      onTap: () => _go('/literacy'),
    );
    final carryOn = _ResultTile(
      key: const Key('basics-carry-on'),
      label: 'Carry on',
      icon: Icons.arrow_forward_rounded,
      colors: colors,
      radius: radius,
      glow: spokenTarget == _promptTarget && !result.lettersFirst,
      onTap: () => _go('/literacy'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: result.lettersFirst ? book : carryOn),
        if (result.numbersToo &&
            track == PreReaderTrack.adult &&
            !result.lettersFirst) ...[
          const SizedBox(height: DesignTokens.space2),
          _helperText(
            theme,
            BasicsCheckScreen.numbersHelperLine,
            onTap: () => _go('/library?search=Prealgebra'),
          ),
        ],
        const SizedBox(height: DesignTokens.space1),
        _helperText(theme, BasicsCheckScreen.helperLine),
      ],
    );
  }
}

/// One of the three big choices: a picture, a letter or a number.
class _BigChoice extends StatelessWidget {
  const _BigChoice({
    super.key,
    required this.choice,
    required this.colors,
    required this.onTap,
  });

  final BasicsChoice choice;
  final ReadingPathColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      label: choice.spoken,
      excludeSemantics: true,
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  choice.shown,
                  style: TextStyle(
                    fontSize: choice.picture ? 56 : 52,
                    fontWeight: FontWeight.w800,
                    color: colors.text,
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

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    super.key,
    required this.label,
    required this.icon,
    required this.colors,
    required this.radius,
    required this.glow,
    required this.onTap,
    this.glyph,
  });

  final String label;
  final IconData icon;
  final String? glyph;
  final ReadingPathColors colors;
  final BorderRadius radius;
  final bool glow;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PicturePathGlow(
      on: glow,
      borderRadius: radius,
      child: Semantics(
        container: true,
        button: true,
        label: label,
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
            onTap: onTap,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 120, color: colors.text),
                        if (glyph != null)
                          Text(
                            glyph!,
                            style: TextStyle(
                              fontSize: 72,
                              fontWeight: FontWeight.w800,
                              color: colors.text,
                            ),
                          ),
                      ],
                    ),
                    Text(
                      label,
                      style: TextStyle(fontSize: 18, color: colors.mutedText),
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

/// While the switch is off: the pictures path's start.
class _Off extends StatelessWidget {
  const _Off();

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) context.go('/literacy');
    });
    return const Scaffold(body: SizedBox.shrink(key: Key('basics-off')));
  }
}
