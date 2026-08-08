import 'package:flutter_test/flutter_test.dart';
import 'package:tidal/beat_clock.dart';
import 'package:tidal/config.dart';

void main() {
  group('BeatClock', () {
    test('fires one beat per interval at 120 BPM', () {
      final beats = <int>[];
      final clock = BeatClock(bpm: 120, onBeat: beats.add);
      expect(clock.interval, closeTo(0.5, 1e-9));

      // Four seconds of frames = 8 beats at 120 BPM. dt is 1/64 rather than
      // 1/60 purely so the test's own arithmetic is exact in binary floating
      // point and the assertion below can be an equality.
      for (int i = 0; i < 256; i++) {
        clock.update(1 / 64);
      }
      expect(beats.length, 8);
      expect(beats, <int>[1, 2, 3, 4, 5, 6, 7, 8]);
    });

    test('does not drift over a long run', () {
      var count = 0;
      final clock = BeatClock(bpm: 137, onBeat: (_) => count++);
      // An awkward BPM over ten minutes of frames. Because the accumulator
      // subtracts one interval per beat rather than resetting to zero, error
      // cannot pile up: an implementation that zeroed the accumulator would be
      // hundreds of beats short by the end, not one.
      const dt = 1 / 64;
      const steps = 64 * 600;
      for (int i = 0; i < steps; i++) {
        clock.update(dt);
      }
      final expected = (steps * dt / clock.interval).floor();
      expect((count - expected).abs(), lessThanOrEqualTo(1));
    });

    test('catches up when a single frame spans several beats', () {
      final beats = <int>[];
      final clock = BeatClock(bpm: 120, onBeat: beats.add);
      // e.g. the app was backgrounded for two seconds.
      clock.update(2.0);
      expect(beats, <int>[1, 2, 3, 4]);
    });

    test('reports distance to the nearest beat for tap scoring', () {
      final clock = BeatClock(bpm: 120, onBeat: (_) {});
      clock.update(0.05);
      expect(clock.offsetFromNearestBeat, closeTo(0.05, 1e-9));
      clock.update(0.40); // 0.45s in - nearest beat is the next one, 0.05 away.
      expect(clock.offsetFromNearestBeat, closeTo(0.05, 1e-9));
      expect(clock.offsetFromNearestBeat, lessThanOrEqualTo(GameConfig.beatWindow));
    });

    test('reset clears phase and beat count', () {
      var count = 0;
      final clock = BeatClock(bpm: 120, onBeat: (_) => count++);
      clock.update(1.2);
      clock.reset();
      expect(clock.beat, 0);
      expect(clock.phase, 0);
      count = 0;
      clock.update(0.49);
      expect(count, 0);
      clock.update(0.02);
      expect(count, 1);
    });

    test('syncToAudio aligns phase to a playhead position', () {
      final clock = BeatClock(bpm: 120, onBeat: (_) {});
      clock.syncToAudio(3.25);
      expect(clock.beat, 6); // 3.25s / 0.5s
      expect(clock.phase, closeTo(0.5, 1e-9)); // 0.25s into the 7th beat
    });
  });
}
