import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tidal/components/boat.dart';
import 'package:tidal/components/obstacle.dart';
import 'package:tidal/config.dart';
import 'package:tidal/tidal_game.dart';

/// Steps the game forward by [seconds] in fixed 1/60s frames, the way the real
/// loop would.
///
/// The `await game.ready()` inside the loop matters: Flame mounts components
/// asynchronously (a component's `onLoad` has to finish first), so a batch of
/// synchronous `update` calls would never let anything added mid-run actually
/// join the tree. The real game loop yields between frames; this mirrors that.
Future<void> tick(TidalGame game, double seconds) async {
  const dt = 1 / 60;
  final frames = (seconds / dt).round();
  for (int i = 0; i < frames; i++) {
    game.update(dt);
    await game.ready();
  }
}

/// Runs the full render tree onto a throwaway canvas, so painting code is
/// actually executed rather than merely compiled.
void renderOnce(TidalGame game) {
  final recorder = PictureRecorder();
  game.render(Canvas(recorder));
  recorder.endRecording().dispose();
}

/// Takes the boat out of the run so obstacles can cross the screen untouched.
/// Used by the scoring tests, which are about the clear-and-score path rather
/// than about collisions.
Future<void> clearTheWay(TidalGame game) async {
  game.boat?.removeFromParent();
  game.boat = null;
  await game.ready();
}

Iterable<Obstacle> obstaclesIn(TidalGame game) =>
    game.children.whereType<Obstacle>();

/// Boots a game the way the real app does - size it, load it, mount the tree -
/// without pulling in a test-only package that has to be kept version-locked to
/// Flame. This is the same sequence `flame_test`'s `testWithGame` performs.
Future<TidalGame> bootGame() async {
  final game = TidalGame();
  game.onGameResize(Vector2(800, 600));
  // ignore: invalid_use_of_internal_member
  await game.load();
  // ignore: invalid_use_of_internal_member
  game.mount();
  game.update(0);
  return game;
}

void gameTest(String name, Future<void> Function(TidalGame game) body) {
  test(name, () async {
    final game = await bootGame();
    try {
      await body(game);
    } finally {
      game.onRemove();
    }
  });
}

void main() {
  group('TidalGame', () {
    gameTest('boots into the menu with no boat and no obstacles', (game) async {
      expect(game.state, GameState.menu);
      expect(game.boat, isNull);
      expect(obstaclesIn(game), isEmpty);
      renderOnce(game);
    });

    gameTest('a tap starts a run and spawns a boat', (game) async {
      game.handleTap();
      await game.ready();
      expect(game.state, GameState.playing);
      expect(game.boat, isNotNull);
      expect(game.score, 0);
      expect(game.lives, GameConfig.startingLives);
    });

    gameTest('obstacles spawn on the beat, never between beats', (game) async {
      game.handleTap();
      await game.ready();

      // spawnPattern[0] is a spawn beat, and the first beat lands exactly one
      // interval after startGame() resets the clock.
      await tick(game, GameConfig.beatInterval - 0.05);
      expect(
        obstaclesIn(game),
        isEmpty,
        reason: 'nothing may spawn before the first beat',
      );

      await tick(game, 0.1);
      expect(
        obstaclesIn(game).length,
        1,
        reason: 'exactly one spawn, on the first beat',
      );
    });

    gameTest('an obstacle that leaves the screen scores a point', (game) async {
      game.handleTap();
      await game.ready();
      await clearTheWay(game);

      final obstacle =
          Obstacle(kind: ObstacleKind.rock, speed: 400, spawnX: 100);
      await game.add(obstacle);
      await game.ready();

      // 100px plus half its width to travel, at 400px/s.
      await tick(game, 0.5);
      expect(
        obstacle.isMounted,
        isFalse,
        reason: 'it should have removed itself',
      );
      // Anything the spawner produced in that window started off-screen right
      // and cannot have crossed yet, so the point is unambiguously this one's.
      expect(game.score, 1);
    });

    gameTest('the boat rests on the wave surface and returns after a hop',
        (game) async {
      game.handleTap();
      await tick(game, 1);
      final boat = game.boat!;

      final surface = game.ocean.surfaceYAt(boat.position.x);
      expect(boat.onWater, isTrue);
      expect(
        boat.position.y,
        closeTo(surface - boat.size.y / 2 + GameConfig.boatDraft, 0.5),
      );

      final restY = boat.position.y;
      boat.hop();
      game.update(1 / 60);
      expect(boat.position.y, lessThan(restY), reason: 'a hop moves it up');
      expect(boat.onWater, isFalse);

      // Airtime is 2 * hopVelocity / gravity ~= 0.75s; one second is plenty.
      await tick(game, 1);
      expect(boat.onWater, isTrue, reason: 'gravity should have landed it');
    });

    gameTest('one obstacle costs exactly one life', (game) async {
      game.handleTap();
      await tick(game, 0.4);
      final obstacle = Obstacle(
        kind: ObstacleKind.rock,
        speed: 0,
        spawnX: game.boat!.position.x,
      );
      await game.add(obstacle);
      await game.ready();

      // Many frames of overlap: the consumed flag plus the invulnerability
      // window have to keep this to a single life.
      await tick(game, 0.4);
      expect(game.lives, GameConfig.startingLives - 1);
      expect(obstacle.consumed, isTrue);
    });

    gameTest('losing every life ends the run', (game) async {
      game.handleTap();
      await game.ready();

      for (int i = 0; i < GameConfig.startingLives; i++) {
        final obstacle = Obstacle(
          kind: ObstacleKind.rock,
          speed: 0,
          spawnX: game.boat?.position.x ?? 100,
        );
        await game.add(obstacle);
        await game.ready();
        await tick(game, 0.1);
        game.remove(obstacle);
        await game.ready();
        if (game.state == GameState.gameOver) break;
        // Let the invulnerability window expire before the next one.
        await tick(game, GameConfig.invulnerableTime + 0.05);
      }

      expect(game.state, GameState.gameOver);
      expect(game.lives, 0);
      expect(game.boat, isNull, reason: 'the boat is a per-run component');
      renderOnce(game);
    });

    gameTest('input is locked briefly after a game over', (game) async {
      game.handleTap();
      await game.ready();
      game.lives = 1; // so a single hit ends the run

      await game.add(
        Obstacle(
          kind: ObstacleKind.rock,
          speed: 0,
          spawnX: game.boat!.position.x,
        ),
      );
      await game.ready();
      await tick(game, 0.1);

      expect(game.state, GameState.gameOver);
      expect(game.inputLock, greaterThan(0));

      // The tap that killed you must not immediately restart the run.
      game.handleTap();
      expect(game.state, GameState.gameOver);

      await tick(game, GameConfig.gameOverInputLock + 0.05);
      game.handleTap();
      await game.ready();
      expect(game.state, GameState.playing);
    });

    gameTest('restarting leaves no state from the previous run', (game) async {
      game.handleTap();
      await game.ready();
      await clearTheWay(game);
      await tick(game, 6);

      expect(obstaclesIn(game), isNotEmpty);
      final scored = game.score;
      expect(scored, greaterThan(0));

      game.state = GameState.gameOver;
      game.startGame();
      await game.ready();

      expect(obstaclesIn(game), isEmpty);
      expect(game.children.whereType<Boat>().length, 1);
      expect(game.score, 0);
      expect(game.lives, GameConfig.startingLives);
      expect(game.elapsed, 0);
      expect(game.beatClock.beat, 0);
      expect(
        game.highScore,
        scored,
        reason: 'the high score survives a restart',
      );
    });

    gameTest('a tap on the beat scores the rhythm bonus', (game) async {
      game.handleTap();
      await game.ready();
      // startGame resets the clock, so we are sitting exactly on a beat.
      expect(game.beatClock.offsetFromNearestBeat, 0);
      game.handleTap();
      expect(game.score, GameConfig.beatBonus);

      // Half a beat later is as far off-beat as it gets: no bonus.
      game.update(GameConfig.beatInterval / 2);
      final before = game.score;
      game.handleTap();
      expect(game.score, before);
    });

    gameTest('difficulty ramps and then stops at 1.0', (game) async {
      game.handleTap();
      expect(game.difficulty, 0);
      expect(game.scrollSpeed, GameConfig.baseScrollSpeed);

      game.elapsed = GameConfig.difficultyRampSeconds * 2;
      expect(game.difficulty, 1.0);
      expect(
        game.scrollSpeed,
        GameConfig.baseScrollSpeed + GameConfig.maxExtraScrollSpeed,
      );
    });

    gameTest('renders every screen without throwing', (game) async {
      renderOnce(game); // menu
      game.handleTap();
      await tick(game, 3);
      renderOnce(game); // playing, with obstacles and a boat
      game.state = GameState.gameOver;
      renderOnce(game); // game over
    });
  });
}
