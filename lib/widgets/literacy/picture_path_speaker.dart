import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/models/audio_state.dart';
import 'package:learning_pwa/providers/pre_reader_provider.dart';
import 'package:learning_pwa/services/picture_path_sounds/picture_path_sounds.dart';
import 'package:learning_pwa/services/audio_service.dart';

/// The one speaker in the pictures path's app bar
/// (docs/ui/accessibility/non-reader-research.md rule 14): "hear this again"
/// while it is quiet, Stop while it is talking. The pictures path hides the
/// floating narration controls, which would cover the pictures there, so this
/// button is also how a learner stops speech.
class PicturePathSpeaker extends ConsumerStatefulWidget {
  const PicturePathSpeaker({
    super.key,
    required this.onHearAgain,
    this.filled = false,
    this.hearTooltip = 'Hear this again',
    this.audioService,
  });

  final VoidCallback onHearAgain;

  /// Tonal fill, for the start screen where the button also pulses.
  final bool filled;

  /// The tooltip while it is quiet. Help me figure it out's speaker reads
  /// the screen for the first time, so it says "Read this aloud".
  final String hearTooltip;

  final AudioService? audioService;

  @override
  ConsumerState<PicturePathSpeaker> createState() => _PicturePathSpeakerState();
}

class _PicturePathSpeakerState extends ConsumerState<PicturePathSpeaker> {
  late final AudioService _audio;
  StreamSubscription<AudioState>? _events;
  bool _talking = false;

  static bool _isTalking(AudioState s) => s.isPlaying || s.isLoading;

  @override
  void initState() {
    super.initState();
    _audio = widget.audioService ?? AudioService();
    _talking = _isTalking(_audio.currentState);
    _events = _audio.stateStream.listen((next) {
      final talking = _isTalking(next);
      if (mounted && talking != _talking) setState(() => _talking = talking);
    });
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final icon = Icon(_talking ? Icons.stop_rounded : Icons.volume_up_rounded);
    final tooltip = _talking ? 'Stop' : widget.hearTooltip;
    void onPressed() {
      ref.read(picturePathSoundsProvider).tap();
      if (_talking) {
        ref.read(preReaderProvider.notifier).stop();
      } else {
        widget.onHearAgain();
      }
    }

    return widget.filled
        ? IconButton.filledTonal(
            tooltip: tooltip,
            iconSize: 28,
            icon: icon,
            onPressed: onPressed,
          )
        : IconButton(
            tooltip: tooltip,
            iconSize: 28,
            icon: icon,
            onPressed: onPressed,
          );
  }
}
