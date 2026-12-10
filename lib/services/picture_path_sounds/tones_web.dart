import 'package:learning_pwa/services/picture_path_sounds/tones_stub.dart'
    show ToneNote;
import 'package:web/web.dart' as web;

export 'package:learning_pwa/services/picture_path_sounds/tones_stub.dart'
    show ToneNote;

web.AudioContext? _context;

/// Plays [notes] through one reused Web Audio context. Tones are made on the
/// spot, so there are no sound files to download and no service to pay for.
/// The context is made on the first tap, which is when browsers allow sound;
/// any failure is silent, because the visible change still shows.
void playTone(List<ToneNote> notes) {
  try {
    final ctx = _context ??= web.AudioContext();
    if (ctx.state == 'suspended') ctx.resume();
    final now = ctx.currentTime;
    for (final note in notes) {
      final start = now + note.delay;
      final end = start + note.seconds;
      final osc = ctx.createOscillator();
      osc.type = note.wave;
      osc.frequency.setValueAtTime(note.startHz, start);
      final endHz = note.endHz;
      if (endHz != null) osc.frequency.exponentialRampToValueAtTime(endHz, end);
      final gain = ctx.createGain();
      // A quick rise and a soft fade, so the tone never clicks.
      gain.gain.setValueAtTime(0.0001, start);
      gain.gain.exponentialRampToValueAtTime(note.volume, start + 0.012);
      gain.gain.exponentialRampToValueAtTime(0.0001, end);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(start);
      osc.stop(end + 0.02);
    }
  } catch (_) {
    // No Web Audio here (or the browser refused): stay silent.
  }
}
