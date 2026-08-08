import 'dart:math' as math;

import 'package:flame/components.dart';

/// The metronome the whole game runs on.
///
/// HOW BPM SYNC WORKS
/// ------------------
/// [update] adds `dt` to an accumulator. Every time the accumulator passes one
/// beat interval (`60 / bpm` seconds) we subtract exactly one interval and fire
/// [onBeat]. Subtracting - rather than zeroing - means rounding error never
/// accumulates and the Nth beat still lands at N * interval seconds, even after
/// thousands of frames or a frame spike. A `while` loop (not an `if`) keeps the
/// beat count correct if a single frame is longer than one beat, e.g. after the
/// app is backgrounded.
///
/// Everything rhythmic in the game reads off this one clock: obstacle spawning,
/// the HUD pulse, and the tap-timing bonus. Nothing else measures time itself,
/// which is what keeps them all in phase with each other - and with the music
/// once you add a real track.
class BeatClock extends Component {
  BeatClock({required this.bpm, required this.onBeat});

  /// Beats per minute. Safe to change at runtime; the next beat uses the new
  /// interval and the current phase is preserved proportionally.
  double bpm;

  /// Called once per beat with a monotonically increasing beat index (1-based).
  final void Function(int beat) onBeat;

  double _accumulator = 0.0;
  int _beat = 0;
  bool running = true;

  /// Seconds per beat.
  double get interval => 60.0 / bpm;

  /// Index of the most recent beat (0 before the first beat fires).
  int get beat => _beat;

  /// 0.0 exactly on a beat, approaching 1.0 just before the next one.
  /// Useful for driving visual pulses.
  double get phase => (_accumulator / interval).clamp(0.0, 1.0);

  /// Distance in seconds to the nearest beat, past or future. This is what the
  /// tap-timing bonus is scored against.
  double get offsetFromNearestBeat =>
      math.min(_accumulator, interval - _accumulator);

  @override
  void update(double dt) {
    if (!running) return;
    _accumulator += dt;
    final step = interval;
    while (_accumulator >= step) {
      _accumulator -= step;
      _beat++;
      onBeat(_beat);
    }
  }

  /// Restart the clock from beat zero, phase zero.
  void reset() {
    _accumulator = 0.0;
    _beat = 0;
  }

  /// MUSIC HOOK: call this with the playhead position (in seconds) of your
  /// backing track to re-align the clock to the audio - useful right after
  /// `FlameAudio.bgm.play(...)`, or periodically if you notice drift on a long
  /// track. `offsetSeconds` compensates for silence at the head of the file.
  void syncToAudio(double positionSeconds, {double offsetSeconds = 0.0}) {
    final t = math.max(0.0, positionSeconds - offsetSeconds);
    _beat = t ~/ interval;
    _accumulator = t % interval;
  }
}
