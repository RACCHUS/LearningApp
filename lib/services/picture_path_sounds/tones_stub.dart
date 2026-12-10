/// Outside a browser the pictures path plays no feedback tones; the visible
/// change on each tap still shows.
void playTone(List<ToneNote> notes) {}

/// One note of a feedback sound.
class ToneNote {
  const ToneNote({
    required this.startHz,
    this.endHz,
    required this.seconds,
    this.delay = 0,
    this.volume = 0.12,
    this.wave = 'sine',
  });

  final double startHz;

  /// Slides to this pitch by the end of the note, if set.
  final double? endHz;
  final double seconds;

  /// Seconds after the sound starts.
  final double delay;
  final double volume;

  /// A Web Audio oscillator type: sine or triangle.
  final String wave;
}
