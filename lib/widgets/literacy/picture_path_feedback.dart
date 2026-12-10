import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/audio_state.dart';
import 'package:learning_pwa/models/pre_reader_profile.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/services/audio_service.dart';

// Feedback rules for the pictures path
// (docs/ui/accessibility/non-reader-research.md rules 17–19), shared by the
// start screen and the activities.

bool _talking(AudioState s) => s.isPlaying || s.isLoading;

/// Rule 17: light up whatever is being talked about while it is spoken.
///
/// Call [speakHighlighted] with an id for the thing being described; the id
/// stays in [spokenTarget] until the speech ends. If the browser blocks
/// speech, or never says it finished, the light goes out after about as
/// long as the words would take to say.
mixin SpokenHighlight<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  String? _spokenTarget;
  StreamSubscription<AudioState>? _spokenEvents;
  Timer? _spokenFallback;
  bool _spokenStarted = false;

  /// The id of what is being spoken about, or null.
  String? get spokenTarget => _spokenTarget;

  void speakHighlighted(String id, String text) {
    _spokenEvents ??= AudioService().stateStream.listen((state) {
      if (_talking(state)) {
        _spokenStarted = true;
      } else if (_spokenStarted) {
        _clearSpoken();
      }
    });
    _spokenFallback?.cancel();
    _spokenStarted = false;
    setState(() => _spokenTarget = id);
    final ms = (text.length * 90).clamp(1500, 12000);
    _spokenFallback = Timer(Duration(milliseconds: ms), _clearSpoken);
    ref.read(preReaderProvider.notifier).speak(text);
  }

  /// Lights up [id] for a moment without speaking: the visual half of a
  /// re-prompt when the learner wants sound only on tap.
  void flashHighlight(String id) {
    _spokenFallback?.cancel();
    setState(() => _spokenTarget = id);
    _spokenFallback = Timer(const Duration(milliseconds: 1500), _clearSpoken);
  }

  void _clearSpoken() {
    _spokenFallback?.cancel();
    _spokenStarted = false;
    if (mounted && _spokenTarget != null) setState(() => _spokenTarget = null);
  }

  @override
  void dispose() {
    _spokenFallback?.cancel();
    _spokenEvents?.cancel();
    super.dispose();
  }
}

/// A bright ring around [child] while [on]: what is being spoken about, or
/// the right answer after two wrong tries. The ring is drawn only outside
/// the child, so see-through cards keep their colour, and it doesn't move
/// or loop, so big tiles never overlap and it never distracts.
class PicturePathGlow extends StatelessWidget {
  const PicturePathGlow({
    super.key,
    required this.on,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
  });

  final bool on;
  final Widget child;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final ring = Theme.of(context).colorScheme.primary;
    const width = 4.0;
    return Stack(
      // The child keeps exactly the size it would have without the ring.
      fit: StackFit.passthrough,
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          left: -width,
          top: -width,
          right: -width,
          bottom: -width,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: on ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: ring, width: width),
                  borderRadius: borderRadius + BorderRadius.circular(width),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Which help a wrong answer gets (rule 18).
enum TryAgainStep {
  /// "Not that one. Try again."
  tryAgain,

  /// Say the goal again, with a hint.
  hint,

  /// Say the goal and the hint, and light up the right answer until it is
  /// chosen.
  showAnswer,
}

/// Counts wrong tries on one question and says which help comes next:
/// try again, then a hint, then the answer lit up. There is never a
/// "failed" screen; the question stays until it is answered.
class TryAgainHelp {
  int _wrong = 0;

  int get wrongTries => _wrong;

  /// True once the right answer should glow.
  bool get showingAnswer => _wrong >= 3;

  TryAgainStep wrong() {
    _wrong++;
    if (_wrong == 1) return TryAgainStep.tryAgain;
    if (_wrong == 2) return TryAgainStep.hint;
    return TryAgainStep.showAnswer;
  }

  /// A new question.
  void reset() => _wrong = 0;
}

/// How long to wait in silence before saying the instruction again, and how
/// many times (rule 19).
class RepromptTiming {
  const RepromptTiming(this.wait, this.times);

  final Duration wait;
  final int times;

  /// Children in an activity: about 6 to 8 seconds, a few times
  /// (Sesame Workshop's advice for games).
  static const RepromptTiming child = RepromptTiming(Duration(seconds: 7), 3);

  /// Grown-ups, and children choosing from the pictures: a longer wait, and
  /// only once. No study gives a figure for adults; test it with people.
  static const RepromptTiming calm = RepromptTiming(Duration(seconds: 20), 1);

  static RepromptTiming of(PreReaderTrack track, {required bool inActivity}) =>
      track == PreReaderTrack.youth && inActivity ? child : calm;
}

/// Calls [onReprompt] after [timing]'s wait with no tap and no speech
/// (rule 19). Any touch inside [child] starts the count again; speech
/// pauses it, so the wait starts when the talking stops. Nothing happens
/// while a dialog or sheet covers the screen.
class IdleReprompt extends StatefulWidget {
  const IdleReprompt({
    super.key,
    required this.timing,
    required this.onReprompt,
    required this.child,
    this.enabled = true,
    this.page,
    this.audioService,
  });

  final RepromptTiming timing;
  final VoidCallback onReprompt;
  final Widget child;
  final bool enabled;

  /// Changing this (a new page or activity) starts the count again.
  final Object? page;
  final AudioService? audioService;

  @override
  State<IdleReprompt> createState() => _IdleRepromptState();
}

class _IdleRepromptState extends State<IdleReprompt> {
  late final AudioService _audio;
  StreamSubscription<AudioState>? _events;
  Timer? _timer;
  int _count = 0;
  bool _speaking = false;

  @override
  void initState() {
    super.initState();
    _audio = widget.audioService ?? AudioService();
    _speaking = _talking(_audio.currentState);
    _events = _audio.stateStream.listen((state) {
      final talking = _talking(state);
      if (talking == _speaking) return;
      _speaking = talking;
      talking ? _timer?.cancel() : _arm();
    });
    _arm();
  }

  @override
  void didUpdateWidget(IdleReprompt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.page != widget.page ||
        oldWidget.enabled != widget.enabled ||
        oldWidget.timing != widget.timing) {
      _count = 0;
      _arm();
    }
  }

  void _arm() {
    _timer?.cancel();
    if (!widget.enabled || _speaking || _count >= widget.timing.times) return;
    _timer = Timer(widget.timing.wait, _fire);
  }

  void _fire() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      _arm();
      return;
    }
    _count++;
    widget.onReprompt();
    _arm();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _events?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        _count = 0;
        _arm();
      },
      child: widget.child,
    );
  }
}
