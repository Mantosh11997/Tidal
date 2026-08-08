import 'package:flutter_test/flutter_test.dart';
import 'package:tidal/game/game_config.dart';
import 'package:tidal/game/game_state.dart';
import 'package:tidal/systems/beat_clock.dart';

void main() {
  group('BeatClock position', () {
    test('advances one beat per interval at 120 BPM', () {
      final clock = BeatClock(bpm: 120);
      expect(clock.interval, closeTo(0.5, 1e-9));

      // dt of 1/64 rather than 1/60 purely so the test's own arithmetic is
      // exact in binary floating point and the assertion can be an equality.
      for (int i = 0; i < 256; i++) {
        clock.update(1 / 64);
      }
      expect(clock.position, closeTo(8.0, 1e-9));
      expect(clock.beat, 8);
      expect(clock.bar, 2);
    });

    test('fires every whole beat, in order', () {
      final beats = <int>[];
      final clock = BeatClock(bpm: 120)..addBeatListener(beats.add);
      for (int i = 0; i < 256; i++) {
        clock.update(1 / 64);
      }
      expect(beats, <int>[1, 2, 3, 4, 5, 6, 7, 8]);
    });

    test('fires a bar every four beats', () {
      final bars = <int>[];
      final clock = BeatClock(bpm: 120)..addBarListener(bars.add);
      for (int i = 0; i < 256; i++) {
        clock.update(1 / 64);
      }
      expect(bars, <int>[1, 2]);
    });

    test('catches up when one frame spans several beats', () {
      final beats = <int>[];
      final clock = BeatClock(bpm: 120)..addBeatListener(beats.add);
      // The app was backgrounded for two seconds.
      clock.update(2.0);
      expect(beats, <int>[1, 2, 3, 4]);
      expect(clock.position, closeTo(4.0, 1e-9));
    });

    test('does not drift over ten minutes', () {
      var count = 0;
      final clock = BeatClock(bpm: 137)..addBeatListener((_) => count++);
      const dt = 1 / 64;
      const steps = 64 * 600;
      for (int i = 0; i < steps; i++) {
        clock.update(dt);
      }
      final expected = (steps * dt / clock.interval).floor();
      expect((count - expected).abs(), lessThanOrEqualTo(1));
      expect(clock.position, closeTo(600 / clock.interval, 0.01));
    });

    test('does not run while stopped', () {
      final clock = BeatClock(bpm: 120)..running = false;
      clock.update(5.0);
      expect(clock.position, 0);
      clock.running = true;
      clock.update(0.5);
      expect(clock.position, closeTo(1.0, 1e-9));
    });

    test('a tempo change preserves position and only changes the rate', () {
      final clock = BeatClock(bpm: 120);
      clock.update(1.0); // two beats
      expect(clock.position, closeTo(2.0, 1e-9));

      clock.bpm = 240; // twice as fast
      expect(clock.position, closeTo(2.0, 1e-9), reason: 'no jump on change');
      clock.update(1.0); // now four beats per second
      expect(clock.position, closeTo(6.0, 1e-9));
    });

    test('reset clears position and beat count', () {
      var count = 0;
      final clock = BeatClock(bpm: 120)..addBeatListener((_) => count++);
      clock.update(1.2);
      clock.reset();
      expect(clock.beat, 0);
      expect(clock.position, 0);
      count = 0;
      clock.update(0.49);
      expect(count, 0);
      clock.update(0.02);
      expect(count, 1);
    });

    test('syncToAudio aligns position to a playhead', () {
      final clock = BeatClock(bpm: 120);
      clock.syncToAudio(3.25);
      expect(clock.position, closeTo(6.5, 1e-9));
      expect(clock.beat, 6);
      expect(clock.phase, closeTo(0.5, 1e-9));
    });
  });

  group('Timing windows', () {
    test('grade the tap against the nearest beat', () {
      final clock = BeatClock(bpm: 120);
      expect(clock.grade(), Timing.perfect, reason: 'exactly on the beat');

      // The windows are measured in beats, so convert before advancing.
      clock.update(clock.interval * GameConfig.perfectWindowBeats * 0.5);
      expect(clock.grade(), Timing.perfect);

      clock.reset();
      clock.update(clock.interval *
          (GameConfig.perfectWindowBeats + GameConfig.goodWindowBeats) *
          0.5); // between the two windows
      expect(clock.grade(), Timing.good);

      clock.reset();
      clock.update(clock.interval * 0.5); // as far off a beat as is possible
      expect(clock.grade(), Timing.miss);
    });

    test('are equally forgiving at every tempo', () {
      // The same *musical* error - an eighth of a beat early - must grade the
      // same at 90 and at 180 BPM. Windows measured in seconds would not.
      for (final bpm in <double>[90, 120, 180]) {
        final clock = BeatClock(bpm: bpm);
        clock.update(clock.interval * 0.125);
        expect(
          clock.grade(),
          Timing.perfect,
          reason: 'an eighth of a beat should be perfect at $bpm BPM',
        );
        clock.reset();
        clock.update(clock.interval * 0.42);
        expect(
          clock.grade(),
          Timing.miss,
          reason: 'nearly half a beat should miss at $bpm BPM',
        );
      }
    });

    test('a tap just after a beat grades the same as just before', () {
      final clock = BeatClock(bpm: 120);
      clock.update(clock.interval * 0.1);
      final justAfter = clock.grade();
      clock.reset();
      clock.update(clock.interval * 0.9);
      expect(clock.grade(), justAfter, reason: 'symmetric around the beat');
    });
  });

  group('DerivedHop', () {
    test('gives an arc lasting exactly one beat with the configured apex', () {
      for (final bpm in <double>[80, 108, 142, 180]) {
        final interval = 60.0 / bpm;
        final hop = DerivedHop.forBeat(interval);

        // Airtime for a launch at v under gravity g is 2v/g.
        expect(
          2 * hop.velocity / hop.gravity,
          closeTo(interval, 1e-9),
          reason: 'airtime should be one beat at $bpm BPM',
        );
        // Apex height is v^2 / 2g.
        expect(
          hop.velocity * hop.velocity / (2 * hop.gravity),
          closeTo(GameConfig.hopApex, 1e-9),
          reason: 'apex should be constant at $bpm BPM',
        );
      }
    });

    test('scales apex with the layout scale but keeps the timing', () {
      final hop = DerivedHop.forBeat(0.5, scale: 1.5);
      expect(2 * hop.velocity / hop.gravity, closeTo(0.5, 1e-9));
      expect(
        hop.velocity * hop.velocity / (2 * hop.gravity),
        closeTo(GameConfig.hopApex * 1.5, 1e-9),
      );
    });

    test('numerically integrating the arc lands on the beat', () {
      // The formula is one thing; stepping it like the game does is another.
      const interval = 0.5;
      final hop = DerivedHop.forBeat(interval);
      const dt = 1 / 2000;
      var y = 0.0;
      var v = -hop.velocity;
      var t = 0.0;
      var peak = 0.0;
      while (t < 2.0) {
        v += hop.gravity * dt;
        y += v * dt;
        t += dt;
        peak = peak < -y ? -y : peak;
        if (v >= 0 && y >= 0) break;
      }
      expect(t, closeTo(interval, 0.01), reason: 'lands one beat later');
      expect(peak, closeTo(GameConfig.hopApex, 1.0));
    });
  });
}
