import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:learning_pwa/services/picture_path_sounds/tones_stub.dart'
    if (dart.library.js_interop) 'package:learning_pwa/services/picture_path_sounds/tones_web.dart';

/// The pictures path's three wordless sounds
/// (docs/ui/accessibility/non-reader-research.md rule 18): a soft tick on
/// every tap, a gentle rising "right" and a low, soft "try again". They are
/// generated tones, not recordings, and never words, so they mean the same
/// thing to a grown-up and to a child.
class PicturePathSounds {
  const PicturePathSounds();

  /// A short, quiet tick: "I felt your tap".
  void tap() => playTone(const [
    ToneNote(startHz: 1200, endHz: 900, seconds: 0.045, volume: 0.06),
  ]);

  /// Two rising notes, like a small bell.
  void right() => playTone(const [
    ToneNote(startHz: 784, seconds: 0.16, volume: 0.13),
    ToneNote(startHz: 1047, seconds: 0.32, delay: 0.11, volume: 0.13),
  ]);

  /// One low note that slides down a little: not a buzzer.
  void tryAgain() => playTone(const [
    ToneNote(
      startHz: 330,
      endHz: 247,
      seconds: 0.36,
      volume: 0.14,
      wave: 'triangle',
    ),
  ]);
}

final picturePathSoundsProvider = Provider<PicturePathSounds>(
  (ref) => const PicturePathSounds(),
);
