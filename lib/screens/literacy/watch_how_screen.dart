import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:learning_pwa/models/phonics_item.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/screens/literacy/foundational_literacy_screen.dart';
import 'package:learning_pwa/screens/literacy/who_is_learning_screen.dart';
import 'package:learning_pwa/theme/design_tokens.dart';
import 'package:learning_pwa/theme/reading_path_colors.dart';
import 'package:learning_pwa/widgets/help/help_action.dart';
import 'package:learning_pwa/widgets/literacy/audio_phonics_widget.dart';
import 'package:learning_pwa/widgets/literacy/global_narration_controls.dart';
import 'package:learning_pwa/widgets/literacy/pre_reader_entry_banner.dart';
import 'package:learning_pwa/widgets/literacy/pwa_audio_unlock_banner.dart';

/// One step of the demonstration: a screen of the pictures path, the line
/// the app speaks on it, and the moment the hand taps.
class WatchHowStep {
  final String id;
  final Duration length;

  /// When the hand taps, as a share of [length].
  final double tapAt;

  /// Spoken as the step's screen appears: the same words the real screen
  /// says.
  final String line;

  /// Spoken just after the tap (the letter activity's "Yes! …").
  final String? afterTapLine;

  const WatchHowStep({
    required this.id,
    required this.length,
    required this.tapAt,
    required this.line,
    this.afterTapLine,
  });

  Duration get tapTime => length * tapAt;
}

/// "Watch how": a short demonstration of the pictures path
/// (docs/ui/accessibility/non-reader-research.md rule 35; docs/ui/learn.md
/// §5.1A).
///
/// About 40 seconds. A hand taps the book on Learn, the grown-ups (or, on
/// the child path, the children), the big hand of "Now it's your turn",
/// then Letters, then the picture that starts with A, and the screen praises
/// it. Each step speaks the same line the real screen speaks. The screens
/// are the app's own widgets drawn small (the reading card, the
/// who-is-learning pictures, the hand-over and the start page), so
/// the demo changes when they do; only Learn's other buttons and the letter
/// activity are simplified copies. Nothing in the picture can be tapped.
///
/// It is opened by a tap ("Watch how" on who-is-learning, or the start
/// screen's helper menu), so speech is allowed; if the browser page has had
/// no tap yet (a reload straight onto it), it waits behind a big play button
/// instead of speaking (rule 22). Skip is always on screen, sound can be
/// turned off, and the end screen says "Now it's your turn." with "My turn"
/// and "Watch again", because the study's benefit faded within hours.
class WatchHowScreen extends ConsumerStatefulWidget {
  const WatchHowScreen({
    super.key,
    this.track = PreReaderTrack.adult,
    this.hasBeenActivated = PwaAudioUnlockBanner.pageActivated,
  });

  /// Grown-up or child: who the hand belongs to and which picture it taps.
  final PreReaderTrack track;

  /// Whether the page has been tapped (tests replace it).
  final bool Function() hasBeenActivated;

  static const String path = '/literacy/watch';

  /// The demo's address for [track]: the child path shows a child.
  static String pathFor(PreReaderTrack track) =>
      track == PreReaderTrack.youth ? '$path?who=child' : path;

  /// The words on the buttons that open it.
  static const String label = 'Watch how';

  /// The hand-over line at the end (rule 33).
  static const String turnLine = "Now it's your turn.";

  /// Spoken lines start a moment after their screen fades in.
  static const Duration speechDelay = Duration(milliseconds: 300);

  /// The steps for [track]. Lengths leave time for each line at the
  /// pictures path's slower speech rate, with the tap at the end of the
  /// instruction ("…tap the big picture of the book").
  static List<WatchHowStep> stepsFor(PreReaderTrack track) {
    final item = foundationalPhonicsCatalog.first;
    final right = item.anchorsFor(track).firstWhere((a) => a.isCorrect);
    return [
      const WatchHowStep(
        id: 'learn',
        length: Duration(milliseconds: 10000),
        tapAt: 0.88,
        line: PreReaderEntryBanner.entryInstructions,
      ),
      const WatchHowStep(
        id: 'who',
        length: Duration(milliseconds: 6500),
        tapAt: 0.8,
        line: WhoIsLearningScreen.question,
      ),
      const WatchHowStep(
        id: 'your-turn',
        length: Duration(milliseconds: 5000),
        tapAt: 0.72,
        line: WhoIsLearningScreen.handOver,
      ),
      WatchHowStep(
        id: 'start',
        length: const Duration(milliseconds: 5000),
        tapAt: 0.76,
        line: track == PreReaderTrack.youth
            ? FoundationalLiteracyScreen.startPromptYouth
            : FoundationalLiteracyScreen.startPrompt,
      ),
      WatchHowStep(
        id: 'letter',
        length: const Duration(milliseconds: 12500),
        tapAt: 0.66,
        line: AudioPhonicsWidget.promptFor(item),
        afterTapLine: AudioPhonicsWidget.praiseFor(
          item,
          right,
          youth: track == PreReaderTrack.youth,
        ),
      ),
    ];
  }

  /// The whole demonstration, before the end screen.
  static Duration lengthFor(PreReaderTrack track) =>
      stepsFor(track).fold(Duration.zero, (sum, s) => sum + s.length);

  @override
  ConsumerState<WatchHowScreen> createState() => _WatchHowScreenState();
}

/// A line and when it is spoken, from the start of the demo.
typedef _Cue = ({Duration at, String line});

class _WatchHowScreenState extends ConsumerState<WatchHowScreen>
    with SingleTickerProviderStateMixin {
  /// The drawn phone: every position in the demo is in these units, and the
  /// whole phone is scaled to fit the screen.
  static const Size _phone = Size(360, 640);

  late final List<WatchHowStep> _steps;
  late final List<_Cue> _cues;
  late final AnimationController _clock;
  late final PreReaderNotifier _speech;

  final GlobalKey _stageKey = GlobalKey();
  final Map<String, GlobalKey> _sceneKeys = {};

  bool _started = false;
  bool _done = false;
  bool _soundOn = true;
  bool _spoke = false;
  int _nextCue = 0;

  /// Where the hand taps on the current step, in phone units.
  String? _targetStep;
  Rect? _target;
  String? _measuring;

  bool get _youth => widget.track == PreReaderTrack.youth;

  @override
  void initState() {
    super.initState();
    _speech = ref.read(preReaderProvider.notifier);
    _steps = WatchHowScreen.stepsFor(widget.track);
    for (final s in _steps) {
      _sceneKeys[s.id] = GlobalKey(debugLabel: 'watch-how-${s.id}');
    }
    final cues = <_Cue>[];
    var start = Duration.zero;
    for (final s in _steps) {
      cues.add((at: start + WatchHowScreen.speechDelay, line: s.line));
      final after = s.afterTapLine;
      if (after != null) {
        cues.add((
          at: start + s.tapTime + WatchHowScreen.speechDelay,
          line: after,
        ));
      }
      start += s.length;
    }
    _cues = cues;
    _clock =
        AnimationController(
            vsync: this,
            duration: WatchHowScreen.lengthFor(widget.track),
          )
          ..addListener(_onTick)
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed && mounted) {
              setState(() => _done = true);
              _say(WatchHowScreen.turnLine);
            }
          });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // The tap that opened the demo lets it speak. After a reload straight
      // onto this page it has not, so wait for a tap on the play button.
      if (PwaAudioUnlockBanner.unlockedThisVisit || widget.hasBeenActivated()) {
        _play();
      } else {
        _measureTarget();
      }
    });
  }

  @override
  void dispose() {
    _clock.dispose();
    if (_spoke) _speech.stop();
    super.dispose();
  }

  Duration get _elapsed => _clock.duration! * _clock.value;

  /// The current step and how far through it the demo is (0 to 1).
  (int, double) get _position {
    var start = Duration.zero;
    final now = _elapsed;
    for (var i = 0; i < _steps.length; i++) {
      final end = start + _steps[i].length;
      if (now < end || i == _steps.length - 1) {
        final t =
            (now - start).inMicroseconds / _steps[i].length.inMicroseconds;
        return (i, t.clamp(0.0, 1.0));
      }
      start = end;
    }
    return (0, 0);
  }

  void _play() {
    setState(() {
      _started = true;
      _done = false;
      _nextCue = 0;
      _targetStep = null;
      _target = null;
    });
    _clock.forward(from: 0);
    _onTick();
  }

  void _onTick() {
    final now = _elapsed;
    while (_nextCue < _cues.length && _cues[_nextCue].at <= now) {
      _say(_cues[_nextCue].line);
      _nextCue++;
    }
    final step = _steps[_position.$1];
    if (_targetStep != step.id && _measuring != step.id) _measureTarget();
  }

  void _say(String line) {
    if (!_soundOn) return;
    _spoke = true;
    _speech.speak(line);
  }

  void _toggleSound() {
    setState(() => _soundOn = !_soundOn);
    if (!_soundOn) _speech.stop();
  }

  void _close() {
    _clock.stop();
    _speech.stop();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(
        ref.read(preReaderProvider).enabled ? '/literacy' : '/literacy/who',
      );
    }
  }

  /// Finds the thing the hand taps on the current step, after the frame
  /// that drew it. The phone is always the same size, so its position only
  /// changes when the step does.
  void _measureTarget([int tries = 3]) {
    final step = _steps[_position.$1];
    _measuring = step.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _measuring = null;
      if (_steps[_position.$1].id != step.id) return;
      final rect = _findTarget(step.id);
      if (rect == null) {
        if (tries > 0) _measureTarget(tries - 1);
        return;
      }
      setState(() {
        _targetStep = step.id;
        _target = rect;
      });
    });
  }

  Rect? _findTarget(String stepId) {
    final scene = _sceneKeys[stepId]?.currentContext;
    final stage = _stageKey.currentContext?.findRenderObject();
    if (scene == null || stage is! RenderBox) return null;
    final key = _targetKeys[stepId];
    Element? found;
    void visit(Element e) {
      if (found != null) return;
      if (e.widget.key == key) {
        found = e;
        return;
      }
      e.visitChildElements(visit);
    }

    scene.visitChildElements(visit);
    final box = found?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero, ancestor: stage) & box.size;
  }

  Map<String, Key> get _targetKeys => {
    'learn': const Key('pre-reader-open-button'),
    'who': ValueKey(_youth ? 'watch-how-child' : 'watch-how-grown-up'),
    'your-turn': const Key('who-your-turn'),
    'start': const Key('literacy-tile-letters'),
    'letter': const ValueKey('watch-how-right-picture'),
  };

  @override
  Widget build(BuildContext context) {
    return HidesGlobalNarrationControls(
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leadingWidth: 120,
          leading: Padding(
            padding: const EdgeInsets.only(left: DesignTokens.space2),
            child: TextButton.icon(
              key: const Key('watch-how-skip'),
              onPressed: _close,
              icon: const Icon(Icons.close_rounded, size: 28),
              label: const Text('Skip'),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          actions: [
            IconButton(
              key: const Key('watch-how-sound'),
              tooltip: _soundOn ? 'Sound off' : 'Sound on',
              iconSize: 28,
              icon: Icon(
                _soundOn ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              ),
              onPressed: _toggleSound,
            ),
            const HelpAction(),
            const SizedBox(width: DesignTokens.space1),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: _done ? _turnPanel(context) : _player(context),
          ),
        ),
      ),
    );
  }

  Widget _player(BuildContext context) {
    final colors = ReadingPathColors.of(context);
    return Column(
      children: [
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(child: _stage(context)),
              if (!_started)
                SizedBox(
                  width: 112,
                  height: 112,
                  child: IconButton.filled(
                    key: const Key('watch-how-play'),
                    tooltip: 'Play',
                    iconSize: 72,
                    style: IconButton.styleFrom(
                      backgroundColor: colors.button,
                      foregroundColor: colors.onButton,
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    onPressed: _play,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: DesignTokens.space3),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: AnimatedBuilder(
            animation: _clock,
            builder: (context, _) => ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                key: const Key('watch-how-progress'),
                value: _clock.value,
                minHeight: 8,
                color: colors.button,
                backgroundColor: colors.card,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _stage(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ReadingPathColors.of(context);
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Semantics(
      key: const Key('watch-how-stage'),
      container: true,
      label: _youth
          ? 'Watch how: a child taps the book, the children, Letters, '
                'and the picture that starts with A.'
          : 'Watch how: a grown-up taps the book, the grown-ups, Letters, '
                'and the picture that starts with A.',
      excludeSemantics: true,
      child: IgnorePointer(
        child: FittedBox(
          child: Container(
            width: _phone.width,
            height: _phone.height,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: colors.border, width: 3),
            ),
            clipBehavior: Clip.antiAlias,
            child: AnimatedBuilder(
              animation: _clock,
              builder: (context, _) {
                final (index, t) = _position;
                final step = _steps[index];
                final tapped = _started && t >= step.tapAt;
                return Stack(
                  key: _stageKey,
                  children: [
                    Positioned.fill(
                      child: AnimatedSwitcher(
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 250),
                        child: KeyedSubtree(
                          key: _sceneKeys[step.id],
                          child: _scene(context, step.id, tapped),
                        ),
                      ),
                    ),
                    if (_started && _targetStep == step.id && _target != null)
                      ..._hand(
                        context,
                        step,
                        t,
                        _target!,
                        reduceMotion: reduceMotion,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// The hand, the press ring and the outline left on what was tapped.
  List<Widget> _hand(
    BuildContext context,
    WatchHowStep step,
    double t,
    Rect target, {
    required bool reduceMotion,
  }) {
    final colors = ReadingPathColors.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    final halo = Theme.of(context).brightness == Brightness.dark
        ? Colors.black
        : Colors.white;
    // A child's hand is drawn smaller.
    final size = _youth ? 60.0 : 76.0;
    // The fingertip of `touch_app`, as a share of the icon's box.
    const tip = Offset(0.40, 0.12);

    const appear = 0.12;
    final arrive = step.tapAt - 0.08;
    if (t < appear) return const [];

    final rest = Offset(_phone.width * 0.78, _phone.height + size * 0.2);
    final aim = target.center;
    double move;
    if (reduceMotion) {
      move = 1;
    } else {
      move = ((t - appear) / (arrive - appear)).clamp(0.0, 1.0);
      move = Curves.easeInOut.transform(move);
    }
    final point = Offset.lerp(rest, aim, move)!;

    // Pressed for a moment at the tap.
    final pressing = (t - step.tapAt).abs() < 0.03;
    final scale = reduceMotion ? 1.0 : (pressing ? 0.86 : 1.0);

    final ring = (t - step.tapAt) / 0.12;
    final tapped = t >= step.tapAt;

    return [
      if (tapped)
        Positioned.fromRect(
          rect: target.inflate(4),
          child: DecoratedBox(
            key: const Key('watch-how-tapped'),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(DesignTokens.radiusXl),
              border: Border.all(color: accent, width: 4),
            ),
          ),
        ),
      if (ring >= 0 && ring <= 1 && !reduceMotion)
        Positioned(
          left: aim.dx - 44 * ring,
          top: aim.dy - 44 * ring,
          width: 88 * ring,
          height: 88 * ring,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: accent.withValues(alpha: 0.35 * (1 - ring)),
            ),
          ),
        ),
      Positioned(
        key: const Key('watch-how-hand'),
        left: point.dx - size * tip.dx,
        top: point.dy - size * tip.dy,
        child: Transform.scale(
          scale: scale,
          alignment: Alignment(tip.dx * 2 - 1, tip.dy * 2 - 1),
          child: Icon(
            Icons.touch_app_rounded,
            size: size,
            color: colors.text,
            // A halo in the page colour keeps the hand visible on the
            // beige pictures in both light and dark themes.
            shadows: [
              Shadow(color: halo, blurRadius: 8),
              Shadow(color: halo, blurRadius: 3),
              Shadow(color: halo, blurRadius: 1),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _scene(BuildContext context, String id, bool tapped) {
    switch (id) {
      case 'learn':
        return _learnScene(context);
      case 'who':
        return _whoScene(context);
      case 'your-turn':
        return _yourTurnScene(context);
      case 'start':
        return _startScene(context);
      default:
        return _letterScene(context, tapped);
    }
  }

  /// Learn home, with its main buttons drawn as plain blocks and the real
  /// reading card.
  Widget _learnScene(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget block({required bool filled}) => Container(
      height: 56,
      decoration: BoxDecoration(
        color: filled ? scheme.primary.withValues(alpha: 0.85) : null,
        borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
        border: filled ? null : Border.all(color: scheme.outline),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 120,
        height: 10,
        decoration: BoxDecoration(
          color: filled
              ? scheme.onPrimary.withValues(alpha: 0.6)
              : scheme.outlineVariant,
          borderRadius: BorderRadius.circular(5),
        ),
      ),
    );

    return ColoredBox(
      color: scheme.surface,
      child: Column(
        children: [
          const _DemoBar(
            title: 'Learn',
            actions: [
              Icons.help_outline_rounded,
              Icons.account_circle_outlined,
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.space4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  block(filled: true),
                  const SizedBox(height: DesignTokens.space3),
                  block(filled: false),
                  const SizedBox(height: DesignTokens.space4),
                  PreReaderEntryBanner(hasBeenActivated: () => true),
                ],
              ),
            ),
          ),
          const _DemoNavBar(),
        ],
      ),
    );
  }

  Widget _whoScene(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ReadingPathColors.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          const _DemoBar(
            leading: Icons.arrow_back_rounded,
            actions: [Icons.volume_up_rounded, Icons.help_outline_rounded],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.space4),
              child: Column(
                children: [
                  Expanded(
                    child: WhoIsLearningPicture(
                      key: const ValueKey('watch-how-grown-up'),
                      semanticLabel: 'Grown-up',
                      icons: WhoIsLearningScreen.adultIcons,
                      iconSize: WhoIsLearningScreen.adultIconSize,
                      colors: colors,
                      onTap: () {},
                    ),
                  ),
                  const SizedBox(height: DesignTokens.space4),
                  Expanded(
                    child: WhoIsLearningPicture(
                      key: const ValueKey('watch-how-child'),
                      semanticLabel: 'Child',
                      icons: WhoIsLearningScreen.childIcons,
                      iconSize: WhoIsLearningScreen.childIconSize,
                      colors: colors,
                      onTap: () {},
                    ),
                  ),
                  const SizedBox(height: DesignTokens.space3),
                  Text(
                    WhoIsLearningScreen.helperLine,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The real hand-over page ("Now it's your turn", rule 33).
  Widget _yourTurnScene(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          const _DemoBar(
            leading: Icons.arrow_back_rounded,
            actions: [Icons.volume_up_rounded, Icons.help_outline_rounded],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(DesignTokens.space4),
              child: WhoIsLearningHandOver(
                colors: ReadingPathColors.of(context),
                glow: false,
                onTap: () {},
                helper: Text(
                  WhoIsLearningScreen.handOverHelperLine,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The real start page, first visit (no "Carry on").
  Widget _startScene(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          const _DemoBar(
            leading: Icons.home_rounded,
            actions: [
              Icons.volume_up_rounded,
              Icons.help_outline_rounded,
              Icons.more_vert_rounded,
            ],
            filledFirstAction: true,
          ),
          Expanded(
            child: LiteracyPicturePage(
              tiles: literacyHubMain[widget.track]!,
              firstIsCarryOn: false,
              youth: _youth,
              onOpen: (_) {},
              onMore: () {},
              onSpeakTile: (_, _) {},
              glowing: (_) => false,
            ),
          ),
        ],
      ),
    );
  }

  /// The letter activity, simplified: the letter, and its three pictures.
  /// After the tap the right one turns green with a tick, as in the real
  /// activity.
  Widget _letterScene(BuildContext context, bool tapped) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final item = foundationalPhonicsCatalog.first;
    final anchors = item.anchorsFor(widget.track);

    Widget picture(PhonicsAnchor anchor) {
      final shown = tapped && anchor.isCorrect;
      return Material(
        key: anchor.isCorrect
            ? const ValueKey('watch-how-right-picture')
            : null,
        color: shown
            ? Colors.green.withValues(alpha: 0.15)
            : scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
          side: BorderSide(
            color: shown ? Colors.green : scheme.outlineVariant,
            width: shown ? 2 : 1,
          ),
        ),
        child: SizedBox(
          height: 128,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(anchor.emoji, style: const TextStyle(fontSize: 52)),
              const SizedBox(height: DesignTokens.space2),
              SizedBox(
                height: 24,
                child: shown
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.check_circle,
                            size: 20,
                            color: Colors.green,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            anchor.label,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: theme.brightness == Brightness.dark
                                  ? Colors.green.shade300
                                  : Colors.green.shade800,
                            ),
                          ),
                        ],
                      )
                    : null,
              ),
            ],
          ),
        ),
      );
    }

    const gap = DesignTokens.space3;
    return ColoredBox(
      color: scheme.surface,
      child: Column(
        children: [
          const _DemoBar(
            leading: Icons.arrow_back_rounded,
            actions: [
              Icons.volume_up_rounded,
              Icons.help_outline_rounded,
              Icons.more_vert_rounded,
            ],
            filledFirstAction: true,
          ),
          Padding(
            padding: const EdgeInsets.all(DesignTokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(
                          DesignTokens.radiusLg,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        item.letter,
                        style: theme.textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const Spacer(),
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: scheme.primary,
                      child: Icon(
                        Icons.volume_up,
                        size: 28,
                        color: scheme.onPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: DesignTokens.space5),
                Row(
                  children: [
                    Expanded(child: picture(anchors[0])),
                    const SizedBox(width: gap),
                    Expanded(child: picture(anchors[1])),
                  ],
                ),
                const SizedBox(height: gap),
                Row(
                  children: [
                    Expanded(child: picture(anchors[2])),
                    const SizedBox(width: gap),
                    const Expanded(child: SizedBox()),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Now it's your turn": who is learning, then My turn and Watch again.
  Widget _turnPanel(BuildContext context) {
    final colors = ReadingPathColors.of(context);
    final icons = _youth
        ? WhoIsLearningScreen.childIcons
        : WhoIsLearningScreen.adultIcons;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
    );
    const text = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final icon in icons)
                  Icon(icon, size: _youth ? 96 : 128, color: colors.text),
                Icon(Icons.touch_app_rounded, size: 72, color: colors.text),
              ],
            ),
            const SizedBox(height: DesignTokens.space5),
            SizedBox(
              height: 72,
              child: FilledButton.icon(
                key: const Key('watch-how-my-turn'),
                onPressed: _close,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.button,
                  foregroundColor: colors.onButton,
                  shape: shape,
                  textStyle: text,
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 36),
                label: const Text('My turn'),
              ),
            ),
            const SizedBox(height: DesignTokens.space3),
            SizedBox(
              height: 64,
              child: OutlinedButton.icon(
                key: const Key('watch-how-again'),
                onPressed: _play,
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.text,
                  side: BorderSide(color: colors.border, width: 1.5),
                  shape: shape,
                  textStyle: text,
                ),
                icon: const Icon(Icons.replay_rounded, size: 32),
                label: const Text('Watch again'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A drawn app bar: icons where the real screen has buttons.
class _DemoBar extends StatelessWidget {
  final IconData? leading;
  final String? title;
  final List<IconData> actions;
  final bool filledFirstAction;

  const _DemoBar({
    this.leading,
    this.title,
    this.actions = const [],
    this.filledFirstAction = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          const SizedBox(width: DesignTokens.space2),
          if (leading != null)
            SizedBox(width: 48, child: Icon(leading, size: 28)),
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(left: DesignTokens.space2),
              child: Text(title!, style: theme.textTheme.titleLarge),
            ),
          const Spacer(),
          for (var i = 0; i < actions.length; i++)
            SizedBox(
              width: 48,
              height: 48,
              child: filledFirstAction && i == 0
                  ? CircleAvatar(
                      backgroundColor: scheme.secondaryContainer,
                      child: Icon(
                        actions[i],
                        size: 26,
                        color: scheme.onSecondaryContainer,
                      ),
                    )
                  : Icon(actions[i], size: 26),
            ),
          const SizedBox(width: DesignTokens.space2),
        ],
      ),
    );
  }
}

/// The three destinations, drawn, with Learn selected.
class _DemoNavBar extends StatelessWidget {
  const _DemoNavBar();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 64,
      color: scheme.surfaceContainer,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Container(
            width: 64,
            height: 32,
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(Icons.school),
          ),
          const Icon(Icons.grid_view_outlined),
          const Icon(Icons.insights_outlined),
        ],
      ),
    );
  }
}
