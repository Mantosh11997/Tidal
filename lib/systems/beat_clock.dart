import 'dart:math' as math;

import 'package:flame/components.dart';

import '../game/game_config.dart';
import '../game/game_state.dart';

/// The authoritative gameplay clock.
///
/// WHY THIS EXISTS
/// ---------------
/// In the prototype, obstacles moved by `x -= speed * dt` and the beat only
/// decided *when* they were created. That makes the rhythm decorative: an
/// obstacle spawned on a beat arrives at the boat at whatever moment its
/// velocity happens to deliver it, so "tap on the beat" corresponds to no
/// correct action.
///
/// Here the clock publishes a continuous [position] in beats, and every
/// rhythm-critical thing in the game is a *function of that position* rather
/// than an integration of dt:
///
///   * an obstacle interpolates from its spawn beat to its arrival beat, so it
///     lands on the boat at an exact musical instant;
///   * a hop's gravity is derived from [interval], so airtime is one beat;
///   * the countdown, ocean pulse and HUD all read [phase].
///
/// The consequences are worth spelling out. Frame rate cannot desynchronise the
/// level, because nothing accumulates frame error. A tempo change cannot
/// desynchronise obstacles already in flight, because their motion is defined
/// in beats, not pixels per second. And a long frame - an app returning from
/// the background - cannot drop beats, because [update] advances position by a
/// real amount and fires every whole beat it crossed.
class BeatClock extends Component {
  BeatClock({double bpm = GameConfig.baseBpm}) : _bpm = bpm;

  double _bpm;

  /// Continuous position in beats since [reset]. The single source of truth.
  double _position = 0.0;

  /// Index of the last whole beat that fired, so [update] can detect crossings.
  int _lastFiredBeat = 0;

  /// Listeners called once per whole beat, with the 1-based beat number.
  final List<void Function(int beat)> _beatListeners = <void Function(int)>[];

  /// Listeners called once per bar, with the 0-based bar number.
  final List<void Function(int bar)> _barListeners = <void Function(int)>[];

  bool running = true;

  double get bpm => _bpm;

  /// Changing tempo preserves the current position, so the level does not jump.
  /// Only the *rate* at which position advances changes from here on.
  set bpm(double value) {
    _bpm = value.clamp(30.0, 300.0);
  }

  /// Seconds per beat.
  double get interval => 60.0 / _bpm;

  /// Continuous position in beats. Fractional part is the position within the
  /// current beat.
  double get position => _position;

  /// Number of whole beats elapsed.
  int get beat => _position.floor();

  /// 0.0 exactly on a beat, approaching 1.0 just before the next.
  double get phase => _position - _position.floorToDouble();

  /// Number of whole bars elapsed.
  int get bar => beat ~/ GameConfig.beatsPerBar;

  /// Which beat of the current bar we are on, 0-based.
  int get beatInBar => beat % GameConfig.beatsPerBar;

  /// Distance in *beats* to the nearest whole beat, past or future. This is
  /// what taps are graded against, and being in beats rather than seconds keeps
  /// the windows equally forgiving at every tempo.
  double get offsetFromNearestBeatInBeats => math.min(phase, 1.0 - phase);

  /// Same distance in seconds, for display and for audio scheduling.
  double get offsetFromNearestBeatSeconds =>
      offsetFromNearestBeatInBeats * interval;

  /// A 1 -> 0 ramp that resets on every beat, for driving visual pulses.
  /// [sharpness] above 1 makes the pulse decay before the next beat lands.
  double pulse({double sharpness = 2.6}) =>
      math.max(0.0, 1.0 - phase * sharpness);

  void addBeatListener(void Function(int beat) listener) =>
      _beatListeners.add(listener);

  void addBarListener(void Function(int bar) listener) =>
      _barListeners.add(listener);

  @override
  void update(double dt) {
    if (!running) return;
    // Position advances in beats. dt is the only place seconds appear.
    _position += dt / interval;

    // Fire every whole beat crossed. A `while` (not an `if`) means a single
    // long frame catches up rather than silently dropping the beats it skipped,
    // which would shift the whole level relative to the music.
    while (_lastFiredBeat < _position.floor()) {
      _lastFiredBeat++;
      final beatNumber = _lastFiredBeat;
      for (final listener in _beatListeners) {
        listener(beatNumber);
      }
      if (beatNumber % GameConfig.beatsPerBar == 0) {
        final barNumber = beatNumber ~/ GameConfig.beatsPerBar;
        for (final listener in _barListeners) {
          listener(barNumber);
        }
      }
    }
  }

  /// Restart from position zero. Listeners are kept.
  void reset() {
    _position = 0.0;
    _lastFiredBeat = 0;
  }

  /// Drop all listeners - used when tearing a run down.
  void clearListeners() {
    _beatListeners.clear();
    _barListeners.clear();
  }

  /// Grade a tap that happened now.
  ///
  /// Windows are expressed in beats (see [GameConfig.perfectWindowBeats]), so a
  /// tap that is musically early by a sixteenth is graded the same whether the
  /// track is at 100 or 160 BPM.
  Timing grade() {
    final offset = offsetFromNearestBeatInBeats;
    if (offset <= GameConfig.perfectWindowBeats) return Timing.perfect;
    if (offset <= GameConfig.goodWindowBeats) return Timing.good;
    return Timing.miss;
  }

  /// MUSIC HOOK: re-align the clock to a backing track's playhead.
  ///
  /// Call with the player's reported position in seconds; [offsetSeconds]
  /// compensates for silence at the head of the file so beat 1 lands on the
  /// track's first downbeat. Useful once after starting playback, and
  /// occasionally on a long track if you measure drift.
  ///
  /// Note the direction of authority: the clock is corrected *to* the audio,
  /// and gameplay always reads the clock. Gameplay never waits on the audio
  /// layer, so a missing or stuttering track can never stall the game.
  void syncToAudio(double positionSeconds, {double offsetSeconds = 0.0}) {
    final t = math.max(0.0, positionSeconds - offsetSeconds);
    _position = t / interval;
    _lastFiredBeat = _position.floor();
  }
}
