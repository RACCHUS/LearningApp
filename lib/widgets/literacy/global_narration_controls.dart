import 'dart:async';

import 'package:flutter/material.dart';
import 'package:learning_pwa/models/audio_state.dart';
import 'package:learning_pwa/services/audio_service.dart';

/// One shared set of controls for *all* spoken guidance, including Home,
/// onboarding dialogs, literacy lessons and learning activities.
/// Lives above the router so it survives navigation between screens.
class GlobalNarrationControls extends StatefulWidget {
  final Widget child;
  final AudioService? audioService;
  const GlobalNarrationControls({
    super.key,
    required this.child,
    this.audioService,
  });

  /// How many screens are showing that bring their own speaker and stop
  /// button (the pictures path). While it is above zero the floating
  /// controls stay hidden: on screens without the bottom navigation they
  /// would sit on top of the pictures. See [HidesGlobalNarrationControls].
  static final ValueNotifier<int> hiddenBy = ValueNotifier<int>(0);

  @override
  State<GlobalNarrationControls> createState() =>
      _GlobalNarrationControlsState();
}

/// Hides [GlobalNarrationControls] while [child] is on screen. Use it only on
/// a screen that has its own way to stop speech (see `PicturePathSpeaker`).
class HidesGlobalNarrationControls extends StatefulWidget {
  final Widget child;
  const HidesGlobalNarrationControls({super.key, required this.child});

  @override
  State<HidesGlobalNarrationControls> createState() =>
      _HidesGlobalNarrationControlsState();
}

class _HidesGlobalNarrationControlsState
    extends State<HidesGlobalNarrationControls> {
  @override
  void initState() {
    super.initState();
    // Not during build or tree finalisation: the controls rebuild on change.
    scheduleMicrotask(() => GlobalNarrationControls.hiddenBy.value++);
  }

  @override
  void dispose() {
    scheduleMicrotask(() => GlobalNarrationControls.hiddenBy.value--);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _GlobalNarrationControlsState extends State<GlobalNarrationControls> {
  late final AudioService _audio;
  StreamSubscription<AudioState>? _audioEvents;
  AudioState _state = const AudioState();
  bool _hasNarration = false;

  @override
  void initState() {
    super.initState();
    _audio = widget.audioService ?? AudioService();
    _state = _audio.currentState;
    _hasNarration = _state.isPlaying || _state.isPaused || _state.isLoading;
    _audioEvents = _audio.stateStream.listen((next) {
      if (!mounted) return;
      setState(() {
        _state = next;
        if (next.isPlaying || next.isPaused || next.isLoading) {
          _hasNarration = true;
        }
      });
    });
  }

  @override
  void dispose() {
    _audioEvents?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ValueListenableBuilder<int>(
      valueListenable: GlobalNarrationControls.hiddenBy,
      builder: (context, hiddenBy, child) => Stack(
        children: [
          child!,
          if (_hasNarration && hiddenBy == 0)
            Positioned(
              // Stay clear of the three-destination bottom navigation.
              right: 12,
              bottom: MediaQuery.viewInsetsOf(context).bottom + 92,
              child: SafeArea(
                child: Material(
                  elevation: 8,
                  color: colors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: colors.primary, width: 2),
                  ),
                  child: Semantics(
                    container: true,
                    label: 'Spoken guidance playback controls',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.record_voice_over_rounded,
                            color: colors.primary,
                            size: 25,
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            key: const Key('narration-pause'),
                            icon: const Icon(
                              Icons.pause_circle_filled,
                              size: 31,
                            ),
                            tooltip: 'Pause spoken guidance',
                            onPressed: _state.isPlaying ? _audio.pause : null,
                          ),
                          IconButton(
                            key: const Key('narration-resume'),
                            icon: const Icon(Icons.play_circle_fill, size: 31),
                            tooltip: 'Resume spoken guidance',
                            onPressed: _state.isPaused ? _audio.resume : null,
                          ),
                          IconButton(
                            key: const Key('narration-restart'),
                            icon: const Icon(
                              Icons.replay_circle_filled,
                              size: 31,
                            ),
                            tooltip:
                                'Restart spoken guidance from the beginning',
                            onPressed: _audio.restart,
                          ),
                          IconButton(
                            key: const Key('narration-stop'),
                            icon: const Icon(Icons.stop_circle, size: 31),
                            tooltip: 'Stop spoken guidance',
                            onPressed: _audio.stop,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      child: widget.child,
    );
  }
}
