import 'dart:math' as math;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:flutter_test/flutter_test.dart';
import 'package:tidal/entities/boat.dart';
import 'package:tidal/entities/obstacle.dart';
import 'package:tidal/game/game_config.dart';
import 'package:tidal/game/game_state.dart';
import 'package:tidal/game/tidal_game.dart';
import 'package:tidal/systems/combo_system.dart';
import 'package:tidal/systems/score_system.dart';

import 'support.dart';

Iterable<Obstacle> hazardsIn(TidalGame game) =>
    game.worldLayer.children.whereType<Obstacle>();

void main() {
  group('State machine', () {
    gameTest('boots to the menu with nothing running', (game) async {
      expect(game.state, GameState.menu);
      expect(game.boat, isNull);
      expect(hazardsIn(game), isEmpty);
      expect(game.overlays.isActive(Overlays.menu), isTrue);
      renderOnce(game);
    });

    gameTest('PLAY runs a countdown before gameplay', (game) async {
      game.startRun();
      await game.ready();
      expect(game.state, GameState.countdown);
      expect(game.boat, isNotNull);
      expect(game.countdownLabel, '3');
      expect(game.overlays.isActive(Overlays.input), isTrue);

      // Four beats of countdown, then play.
      await tickToBeat(game, 1.0);
      expect(game.countdownLabel, '2');
      await tickToBeat(game, 3.0);
      expect(game.countdownLabel, 'GO!');
      await tickToBeat(game, 4.0);
      expect(game.state, GameState.playing);
      expect(game.countdownLabel, isNull);
    });

    gameTest('nothing can arrive during the countdown', (game) async {
      game.startRun();
      await tickToBeat(game, 4.0);
      for (final hazard in hazardsIn(game)) {
        expect(
          hazard.arrivalBeat,
          greaterThanOrEqualTo(GameConfig.beatsPerBar.toDouble()),
          reason: 'the countdown must be safe',
        );
      }
    });

    gameTest('menu and tutorial navigation swap exactly one panel',
        (game) async {
      game.openHowToPlay();
      expect(game.state, GameState.howToPlay);
      expect(game.overlays.isActive(Overlays.menu), isFalse);
      expect(game.overlays.isActive(Overlays.howToPlay), isTrue);

      game.openSettings();
      expect(game.overlays.isActive(Overlays.howToPlay), isFalse);
      expect(game.overlays.isActive(Overlays.settings), isTrue);

      game.openMenu();
      expect(game.overlays.isActive(Overlays.settings), isFalse);
      expect(game.overlays.isActive(Overlays.menu), isTrue);
    });
  });

  group('Input', () {
    gameTest('a tap hops the boat', (game) async {
      game.startRun();
      await tickToBeat(game, 4.2);
      final boat = game.boat!;
      expect(boat.onWater, isTrue);

      final restY = boat.position.y;
      game.handleTap();
      await tick(game, 1 / 60);
      expect(boat.onWater, isFalse);
      expect(boat.position.y, lessThan(restY));
    });

    gameTest('a hop lands one beat later', (game) async {
      game.startRun();
      await tickToBeat(game, 5.0);
      final boat = game.boat!;
      final launchBeat = game.beatClock.position;
      game.handleTap();

      var guard = 0;
      while (!boat.onWater) {
        game.update(1 / 240);
        await game.ready();
        if (++guard > 10000) fail('the boat never landed');
      }
      expect(
        game.beatClock.position - launchBeat,
        closeTo(1.0, 0.06),
        reason: 'the hop is a musical unit, not an arbitrary arc',
      );
    });

    gameTest('a hop carries the boat forward and back to the line',
        (game) async {
      game.startRun();
      await tickToBeat(game, 5.0);
      final boat = game.boat!;
      final line = boat.restX;
      expect(boat.position.x, closeTo(line, 0.01));

      game.handleTap();
      // Sample the arc. The boat must genuinely travel forward, or a hop reads
      // as bouncing on the spot.
      var furthest = 0.0;
      var guard = 0;
      while (!boat.onWater) {
        game.update(1 / 240);
        await game.ready();
        furthest = math.max(furthest, boat.position.x - line);
        if (++guard > 10000) fail('the boat never landed');
      }

      expect(
        furthest,
        greaterThan(GameConfig.hopApex * GameConfig.hopForwardLunge * 0.8),
        reason: 'the hop must visibly move forward',
      );
      expect(
        boat.position.x,
        closeTo(line, 0.5),
        reason: 'and must land back on the line hazards are aimed at',
      );
    });

    gameTest('the boat is on its line at the launch frame', (game) async {
      // The forward surge must be zero at launch: an incoming hazard is only a
      // few pixels away at that moment, and any offset would clip it.
      game.startRun();
      await tickToBeat(game, 5.0);
      final boat = game.boat!;
      final line = boat.restX;
      game.handleTap();
      game.update(1 / 600);
      expect(boat.position.x - line, lessThan(2.0));
    });

    gameTest('a tap while airborne is ignored, not punished', (game) async {
      game.startRun();
      await tickToBeat(game, 4.0);
      game.handleTap();
      await tick(game, 1 / 60);

      final scoreBefore = game.score.score;
      final missesBefore = game.score.misses;
      game.handleTap(); // mid-air
      expect(game.score.score, scoreBefore);
      expect(
        game.score.misses,
        missesBefore,
        reason: 'an input that did nothing must not break a combo',
      );
    });

    gameTest('taps do nothing on the menu or the results panel', (game) async {
      game.handleTap();
      expect(game.state, GameState.menu);
      expect(game.boat, isNull);
    });
  });

  group('Scoring and combo', () {
    gameTest('an on-beat tap scores and builds combo', (game) async {
      game.startRun();
      await tickToBeat(game, 5.0); // exactly on a beat, in the playing state
      expect(game.state, GameState.playing);

      game.handleTap();
      expect(game.score.perfects, 1);
      expect(game.combo.combo, 1);
      expect(game.score.score, GameConfig.perfectPoints);
    });

    gameTest('an off-beat tap misses and resets combo', (game) async {
      game.startRun();
      await tickToBeat(game, 5.0);
      game.handleTap(); // perfect
      expect(game.combo.combo, 1);

      // Land on the water, then tap half a beat off.
      await tickToBeat(game, 6.5);
      game.handleTap();
      expect(game.score.misses, 1);
      expect(game.combo.combo, 0, reason: 'breaking the rhythm resets combo');
    });

    test('the multiplier steps with combo and caps', () {
      final combo = ComboSystem();
      expect(combo.multiplier, 1);
      for (int i = 0; i < GameConfig.comboPerMultiplier; i++) {
        combo.hit();
      }
      expect(combo.multiplier, 2);
      for (int i = 0; i < 500; i++) {
        combo.hit();
      }
      expect(combo.multiplier, GameConfig.maxMultiplier);
      expect(combo.best, 500 + GameConfig.comboPerMultiplier);

      combo.breakCombo();
      expect(combo.combo, 0);
      expect(combo.multiplier, 1);
      expect(combo.best, 500 + GameConfig.comboPerMultiplier,
          reason: 'the best combo survives a break');
    });

    test('milestones fire exactly once each', () {
      final combo = ComboSystem();
      final reached = <int>[];
      for (int i = 0; i < 60; i++) {
        combo.hit();
        if (combo.justReachedMilestone != null) {
          reached.add(combo.justReachedMilestone!);
        }
      }
      expect(
        reached,
        GameConfig.comboMilestones.where((m) => m <= 60).toList(),
      );
    });

    test('score applies the multiplier and counts each grade', () {
      final score = ScoreSystem();
      expect(score.awardTiming(Timing.perfect, 3), GameConfig.perfectPoints * 3);
      expect(score.awardTiming(Timing.good, 2), GameConfig.goodPoints * 2);
      expect(score.awardTiming(Timing.miss, 4), 0);
      expect(score.perfects, 1);
      expect(score.goods, 1);
      expect(score.misses, 1);

      final stats = score.snapshot(bestCombo: 7, bars: 3, level: 2);
      expect(stats.accuracy, closeTo(2 / 3, 1e-9));
    });

    test('accuracy is null when the player never tapped', () {
      final stats = ScoreSystem().snapshot(bestCombo: 0, bars: 0, level: 1);
      expect(stats.accuracy, isNull);
    });
  });

  group('Collision and death', () {
    gameTest('hitting a hazard ends the run and shows results', (game) async {
      game.startRun();
      await tickToBeat(game, 5.0);
      final boat = game.boat!;

      await game.worldLayer.add(
        Obstacle(
          kind: ObstacleKind.rock,
          spawnBeat: game.beatClock.position,
          arrivalBeat: game.beatClock.position + 1,
          spawnX: boat.restX,
          arrivalX: boat.restX,
          scale: game.uiScale,
        ),
      );
      await game.ready();
      await tick(game, 0.1);

      expect(game.state, GameState.dying);
      expect(boat.dying, isTrue);
      renderOnce(game);

      // The death animation plays out, then the results appear.
      await tick(game, GameConfig.deathAnimationSeconds + 0.1);
      expect(game.state, GameState.results);
      expect(game.lastRun, isNotNull);
      expect(game.overlays.isActive(Overlays.results), isTrue);
      renderOnce(game);
    });

    gameTest('the results panel ignores the tap that killed you', (game) async {
      game.startRun();
      await tickToBeat(game, 5.0);
      final boat = game.boat!;
      await game.worldLayer.add(
        Obstacle(
          kind: ObstacleKind.rock,
          spawnBeat: game.beatClock.position,
          arrivalBeat: game.beatClock.position + 1,
          spawnX: boat.restX,
          arrivalX: boat.restX,
          scale: game.uiScale,
        ),
      );
      await game.ready();
      await tick(game, GameConfig.deathAnimationSeconds + 0.2);
      expect(game.state, GameState.results);

      expect(game.resultsReady, isFalse);
      game.retry();
      expect(game.state, GameState.results, reason: 'input is still locked');

      await tick(game, GameConfig.resultsInputLockSeconds + 0.05);
      expect(game.resultsReady, isTrue);
      game.retry();
      expect(game.state, GameState.countdown);
    });

    gameTest('a record run is flagged as a new best', (game) async {
      game.startRun();
      await tickToBeat(game, 5.0);
      game.handleTap(); // bank some points
      expect(game.score.score, greaterThan(0));

      final boat = game.boat!;
      await game.worldLayer.add(
        Obstacle(
          kind: ObstacleKind.whirlpool,
          spawnBeat: game.beatClock.position,
          arrivalBeat: game.beatClock.position + 1,
          spawnX: boat.restX,
          arrivalX: boat.restX,
          scale: game.uiScale,
        ),
      );
      await game.ready();
      await tick(game, GameConfig.deathAnimationSeconds + 0.2);

      expect(game.lastRunWasRecord, isTrue);
      expect(game.settings.bestScore, game.lastRun!.score);
    });
  });

  group('Pause', () {
    gameTest('freezes the clock and the world, and resumes cleanly',
        (game) async {
      game.startRun();
      await tickToBeat(game, 6.0);
      await tick(game, 0.4);

      final hazard = hazardsIn(game).first;
      final beatBefore = game.beatClock.position;
      final xBefore = hazard.position.x;

      game.pause();
      expect(game.state, GameState.paused);
      await tick(game, 1.0);

      expect(
        game.beatClock.position,
        beatBefore,
        reason: 'a paused run must not advance musical time',
      );
      expect(
        hazard.position.x,
        xBefore,
        reason: 'hazards must hold their positions while paused',
      );
      renderOnce(game);

      game.resume();
      expect(game.state, GameState.playing);
      await tick(game, 0.2);
      expect(game.beatClock.position, greaterThan(beatBefore));
      expect(hazard.position.x, lessThan(xBefore));
    });

    gameTest('pausing during the countdown resumes into the countdown',
        (game) async {
      game.startRun();
      await tickToBeat(game, 1.0);
      game.pause();
      expect(game.state, GameState.paused);
      game.resume();
      expect(game.state, GameState.countdown);
    });

    gameTest('losing app focus pauses a live run', (game) async {
      game.startRun();
      await tickToBeat(game, 5.0);
      game.handleAppPaused();
      expect(game.state, GameState.paused);
      game.handleAppResumed();
      // Resuming the app does not resume the run: the player chooses when.
      expect(game.state, GameState.paused);
    });
  });

  group('Restart hygiene', () {
    gameTest('a restart inherits nothing from the previous run', (game) async {
      game.startRun();
      // Beat 6: hazards are in flight but the first cannot have arrived yet,
      // so the run is definitely still alive and worth banking a tap on.
      await tickToBeat(game, 6.0);
      game.handleTap();
      expect(hazardsIn(game), isNotEmpty);
      final previousScore = game.score.score;
      expect(previousScore, greaterThan(0));

      game.startRun();
      await game.ready();

      expect(hazardsIn(game), isEmpty);
      expect(game.worldLayer.children.whereType<Boat>().length, 1);
      expect(game.score.score, 0);
      expect(game.combo.combo, 0);
      expect(game.combo.best, 0);
      expect(game.beatClock.position, 0);
      expect(game.state, GameState.countdown);
      expect(game.lastRun, isNull);
      expect(
        game.settings.bestScore,
        greaterThanOrEqualTo(0),
        reason: 'records live in settings and survive',
      );
    });

    gameTest('going home from a run tears it down', (game) async {
      game.startRun();
      await tickToBeat(game, 6.0);
      expect(hazardsIn(game), isNotEmpty);

      game.openMenu();
      await game.ready();
      expect(game.state, GameState.menu);
      expect(game.boat, isNull);
      expect(hazardsIn(game), isEmpty);
      renderOnce(game);
    });

    gameTest('repeated restarts do not accumulate components', (game) async {
      var baseline = 0;
      for (int i = 0; i < 6; i++) {
        game.startRun();
        await tickToBeat(game, 6.0);
        game.handleTap();
        if (i == 0) baseline = game.descendants().length;
      }
      game.openMenu();
      await game.ready();
      await tick(game, 1.0);
      expect(
        game.descendants().length,
        lessThanOrEqualTo(baseline),
        reason: 'six runs must not leave a component behind',
      );
    });
  });

  group('World motion', () {
    gameTest('the ocean scrolls at the speed hazards approach', (game) async {
      game.startRun();
      await tickToBeat(game, 5.0);

      final hazard = Obstacle(
        kind: ObstacleKind.rock,
        spawnBeat: game.beatClock.position,
        arrivalBeat: game.beatClock.position + 4.5,
        spawnX: game.playfield.right + 70,
        arrivalX: game.boat!.restX,
        scale: game.uiScale,
      );
      await game.worldLayer.add(hazard);
      await game.ready();

      final before = hazard.position.x;
      await tick(game, 0.25);
      final hazardSpeed = (before - hazard.position.x) / 0.25;

      expect(
        game.worldScrollSpeed,
        closeTo(hazardSpeed, hazardSpeed * 0.06),
        reason: 'water and hazards must travel together, or the sea reads as '
            'standing still while the world slides past',
      );
    });

    gameTest('the world speeds up with the tempo', (game) async {
      game.startRun();
      await tickToBeat(game, 5.0);
      final slow = game.worldScrollSpeed;
      game.beatClock.bpm = game.beatClock.bpm * 1.5;
      expect(game.worldScrollSpeed, closeTo(slow * 1.5, slow * 0.02));
    });
  });

  group('Difficulty', () {
    gameTest('the level advances on a bar line and raises the tempo',
        (game) async {
      game.startRun();
      expect(game.currentLevel.name, 'CALM');
      final startingBpm = game.beatClock.bpm;

      // One countdown bar plus a full level of bars. Hazards are culled so the
      // run survives that long without the test having to play the game.
      await tickInvincible(
        game,
        (1 + GameConfig.barsPerLevel) * GameConfig.beatsPerBar.toDouble() + 0.5,
      );

      expect(game.currentLevel.name, isNot('CALM'));
      expect(game.beatClock.bpm, greaterThan(startingBpm));
      expect(game.levelBanner, greaterThan(0), reason: 'the change is announced');
      expect(game.ocean.intensity, greaterThan(0));
      renderOnce(game);
    });
  });

  group('Responsive layout', () {
    test('the playfield honours safe-area insets on any aspect ratio', () async {
      for (final size in <List<double>>[
        <double>[360, 640], // 16:9
        <double>[360, 800], // 20:9
        <double>[412, 915], // 20:9 large
        <double>[768, 1024], // tablet
      ]) {
        final game = await bootGame(size: Vector2(size[0], size[1]));
        game.safeArea = const EdgeInsets.only(top: 44, bottom: 34);
        game.startRun();
        await tick(game, 0.2);

        expect(game.playfield.top, 44);
        expect(game.playfield.bottom, size[1] - 34);
        expect(game.uiScale, greaterThanOrEqualTo(GameConfig.minScale));
        expect(game.uiScale, lessThanOrEqualTo(GameConfig.maxScale));

        final boat = game.boat!;
        expect(boat.restX, greaterThan(game.playfield.left));
        expect(boat.restX, lessThan(game.playfield.right));
        renderOnce(game);
        game.onRemove();
      }
    });
  });

  group('Performance guards', () {
    gameTest('the particle pool is bounded under sustained play', (game) async {
      game.startRun();
      await tickToBeat(game, 6.0);
      for (int i = 0; i < 400; i++) {
        game.particles.emitDebris(const Offset(100, 100));
        game.particles.emitSplash(const Offset(100, 100), count: 20);
      }
      expect(game.particles.liveCount, lessThanOrEqualTo(GameConfig.maxParticles));
      await tick(game, 0.5);
      expect(game.particles.liveCount, lessThanOrEqualTo(GameConfig.maxParticles));
    });

    gameTest('hazards are removed once they leave the screen', (game) async {
      game.startRun();
      // Play out thirty-odd bars without culling: hazards must be retired by
      // the game itself once they leave the screen.
      var guard = 0;
      while (game.beatClock.position < 60.0) {
        game.update(1 / 90);
        // Keep the boat alive by hopping every beat; surface hazards are then
        // cleared and overheads are the only risk, which this level has none of.
        if (game.boat != null && game.boat!.onWater) game.handleTap();
        await game.ready();
        if (++guard > 200000) fail('never reached beat 60');
      }
      expect(
        hazardsIn(game).length,
        lessThan(14),
        reason: 'off-screen hazards must not pile up',
      );
    });
  });
}
