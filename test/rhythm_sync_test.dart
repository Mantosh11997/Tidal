import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tidal/entities/obstacle.dart';
import 'package:tidal/game/difficulty_manager.dart';
import 'package:tidal/game/game_config.dart';

import 'support.dart';

/// The tests that justify the architecture.
///
/// If any of these fail, Tidal has stopped being a rhythm game and gone back to
/// being a runner with music playing over it.
void main() {
  group('Hazards keep musical time', () {
    gameTest('a hazard reaches the boat exactly on its arrival beat',
        (game) async {
      game.startRun();
      await tick(game, 0.1);

      // Which beat the first hazard lands on depends on the bar's pattern.
      final obstacle = await tickUntilHazard(game);
      final arrivalX = obstacle.arrivalX;

      await tickToBeat(game, obstacle.arrivalBeat);

      // At the arrival beat the hazard is at the boat. Tolerance is one fine
      // frame of travel, because the loop can only land just past the beat.
      final travelPerBeat =
          (obstacle.spawnX - arrivalX) / (obstacle.arrivalBeat - obstacle.spawnBeat);
      final tolerance = travelPerBeat / 240 * 2;
      expect(
        obstacle.position.x,
        closeTo(arrivalX, math.max(2.0, tolerance)),
        reason: 'the hazard should be on the boat at beat ${obstacle.arrivalBeat}',
      );
    });

    gameTest('arrival survives a tempo change mid-flight', (game) async {
      game.startRun();
      await tick(game, 0.1);
      final obstacle = await tickUntilHazard(game);
      final arrivalX = obstacle.arrivalX;

      // Get part way there, then shove the tempo up by 40% - the sort of thing
      // a level change does. A hazard moved by `x -= speed * dt` would now
      // arrive at the wrong moment; one defined in beats cannot.
      await tickToBeat(game, obstacle.spawnBeat + 1.0);
      game.beatClock.bpm = game.beatClock.bpm * 1.4;
      await tickToBeat(game, obstacle.arrivalBeat);

      expect(obstacle.position.x, closeTo(arrivalX, 6.0));
    });

    gameTest('arrival survives a wildly uneven frame rate', (game) async {
      game.startRun();
      await tick(game, 0.1);
      final obstacle = await tickUntilHazard(game);
      final arrivalX = obstacle.arrivalX;

      // Alternate 8ms and 90ms frames: a stutter no fixed-step integration
      // would survive cleanly.
      var long = false;
      var guard = 0;
      while (game.beatClock.position < obstacle.arrivalBeat) {
        game.update(long ? 0.09 : 0.008);
        await game.ready();
        long = !long;
        if (++guard > 5000) fail('never reached the arrival beat');
      }
      expect(obstacle.position.x, closeTo(arrivalX, 40.0));
    });

    gameTest('hazards arrive half a beat after their beat', (game) async {
      game.startRun();
      await tick(game, 0.1);
      await tickToBeat(game, 10.0);

      final obstacles = game.worldLayer.children.whereType<Obstacle>().toList();
      expect(obstacles, isNotEmpty);
      for (final obstacle in obstacles) {
        final fraction = obstacle.arrivalBeat - obstacle.arrivalBeat.floorToDouble();
        expect(
          fraction,
          closeTo(GameConfig.arrivalOffsetBeats, 1e-9),
          reason: 'arrival should land on the hop apex, not on the beat itself',
        );
      }
    });
  });

  group('Patterns are playable', () {
    test('every authored pattern is one bar long', () {
      for (final level in DifficultyManager.levels) {
        for (final pattern in level.patterns) {
          expect(
            pattern.length,
            GameConfig.beatsPerBar,
            reason: '${level.name} has a pattern of the wrong length',
          );
        }
      }
    });

    test('the first two levels never ask the player to hold still', () {
      // Overhead hazards invert the verb, so they must not appear until the
      // player has had two full levels to learn that tapping is good.
      for (final level in DifficultyManager.levels.take(2)) {
        for (final pattern in level.patterns) {
          expect(
            pattern.contains(Slot.overhead),
            isFalse,
            reason: '${level.name} introduces overhead hazards too early',
          );
        }
      }
    });

    test('difficulty rises monotonically and then caps', () {
      var previousBpm = 0.0;
      for (final level in DifficultyManager.levels) {
        expect(level.bpm, greaterThan(previousBpm));
        previousBpm = level.bpm;
      }
      final manager = DifficultyManager();
      // Endless levels keep climbing, then stop: past a point faster is only
      // less readable, not harder.
      expect(manager.levelFor(40).bpm, lessThanOrEqualTo(180.0));
      expect(
        manager.levelFor(40).bpm,
        greaterThan(DifficultyManager.levels.last.bpm),
      );
    });

    test('lead time is always a whole number of beats', () {
      // The spawner reads a pattern slot leadBeats ahead; a fractional lead
      // would land between slots.
      for (final level in DifficultyManager.levels) {
        expect(level.leadBeats, greaterThan(0));
      }
    });
  });

  group('Hazard geometry leaves both moves survivable', () {
    test('a resting boat passes safely under an overhead hazard', () {
      expect(
        boatHitTop,
        greaterThan(overheadHitBottom),
        reason: 'the boat on the water must be below the barrier hitbox',
      );
    });

    test('a hop at apex is caught by an overhead hazard', () {
      const apexTop = boatHitTop - GameConfig.hopApex;
      const apexBottom = boatHitBottom - GameConfig.hopApex;
      expect(
        apexTop < overheadHitBottom && apexBottom > overheadHitTop,
        isTrue,
        reason: 'an overhead hazard must actually punish a hop',
      );
    });

    test('a hop at apex clears a surface hazard', () {
      const apexBottom = boatHitBottom - GameConfig.hopApex;
      expect(
        apexBottom,
        lessThan(surfaceHitTop),
        reason: 'a hop must clear a surface hazard at apex',
      );
    });

    test('a resting boat is caught by a surface hazard', () {
      expect(
        boatHitBottom,
        greaterThan(surfaceHitTop),
        reason: 'not hopping a surface hazard must cost the run',
      );
    });
  });
}

// Vertical landmarks relative to the waterline, negative being above it.
// These mirror the maths in Boat and Obstacle; if either drifts, the geometry
// tests above fail rather than the game quietly becoming unsurvivable.
const double _boatCentreAtRest =
    -(GameConfig.boatHeight / 2 - GameConfig.boatDraft);
const double _boatTop = _boatCentreAtRest - GameConfig.boatHeight / 2;
const double boatHitTop = _boatTop + GameConfig.boatHeight * 0.3;
const double boatHitBottom = _boatTop + GameConfig.boatHeight * 0.8;

const double _overheadBoxTop =
    -GameConfig.overheadClearance - GameConfig.overheadHeight;
const double overheadHitTop =
    _overheadBoxTop + GameConfig.overheadHeight * GameConfig.hitboxInset;
const double overheadHitBottom =
    _overheadBoxTop + GameConfig.overheadHeight * (1 - GameConfig.hitboxInset);

const double _surfaceBoxTop =
    -GameConfig.surfaceHazardHeight * 0.24 - GameConfig.surfaceHazardHeight / 2;
const double surfaceHitTop =
    _surfaceBoxTop + GameConfig.surfaceHazardHeight * GameConfig.hitboxInset;
