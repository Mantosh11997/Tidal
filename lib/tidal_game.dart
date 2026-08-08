import 'dart:ui' show Color;

import 'package:flame/components.dart';
import 'package:flame/game.dart';

import 'audio.dart';
import 'beat_clock.dart';
import 'components/boat.dart';
import 'components/hud.dart';
import 'components/obstacle.dart';
import 'components/obstacle_spawner.dart';
import 'components/ocean_background.dart';
import 'config.dart';

enum GameState { menu, playing, gameOver }

/// Tidal: tap on the beat, hop the swell, survive.
///
/// The component tree is flat and lives in screen space (no camera movement),
/// which keeps the wave maths, the collision boxes and the HUD all in the same
/// coordinate system.
///
/// Long-lived components - ocean, beat clock, spawner, HUD - are added once in
/// [onLoad] and never removed. Only the boat and the obstacles are per-run, so
/// [startGame] can guarantee a clean reset by throwing away exactly those and
/// zeroing the run counters.
class TidalGame extends FlameGame with HasCollisionDetection {
  late final OceanBackground ocean;
  late final BeatClock beatClock;
  late final ObstacleSpawner spawner;
  late final Hud hud;

  /// Null between runs.
  Boat? boat;

  GameState state = GameState.menu;

  int score = 0;
  int highScore = 0;
  int lives = GameConfig.startingLives;

  /// Seconds of play in the current run - drives the difficulty ramp.
  double elapsed = 0.0;

  /// Screen-effect timers.
  double hitFlash = 0.0;
  double beatFlash = 0.0;

  /// Blocks input briefly after a game over.
  double inputLock = 0.0;

  // ---------------------------------------------------------------------------
  // ASSET HOOK: hold shared sprites here so they are loaded once, not per
  // spawn, then render them from the components.
  //
  //   late final Sprite rockSprite;
  //   late final Sprite whirlpoolSprite;
  //   late final SpriteAnimation boatAnimation;
  //
  //   @override
  //   Future<void> onLoad() async {
  //     rockSprite = await Sprite.load('rock.png');
  //     whirlpoolSprite = await Sprite.load('whirlpool.png');
  //     boatAnimation = SpriteAnimation.fromFrameData(
  //       await images.load('boat_sheet.png'),
  //       SpriteAnimationData.sequenced(
  //         amount: 4,
  //         // One full animation loop per beat keeps art on the grid.
  //         stepTime: GameConfig.beatInterval / 4,
  //         textureSize: Vector2(64, 48),
  //       ),
  //     );
  //     ...
  //   }
  // ---------------------------------------------------------------------------

  @override
  Color backgroundColor() => GameConfig.skyTop;

  @override
  Future<void> onLoad() async {
    ocean = OceanBackground();
    beatClock = BeatClock(bpm: GameConfig.bpm, onBeat: _onBeat);
    spawner = ObstacleSpawner();
    hud = Hud();
    await addAll(<Component>[ocean, beatClock, spawner, hud]);

    // No-op unless AudioKit.enabled is true and the files exist.
    await AudioKit.warmUp();
  }

  /// 0.0 at the start of a run, 1.0 once fully ramped.
  double get difficulty =>
      (elapsed / GameConfig.difficultyRampSeconds).clamp(0.0, 1.0);

  /// Obstacle scroll speed for *newly spawned* obstacles.
  double get scrollSpeed =>
      GameConfig.baseScrollSpeed + GameConfig.maxExtraScrollSpeed * difficulty;

  /// Fired by [beatClock] once per beat. The beat clock runs in every state, so
  /// the menu can pulse in time too; the spawner is the part that checks state.
  void _onBeat(int beat) {
    spawner.onBeat(beat);
  }

  @override
  void update(double dt) {
    super.update(dt);

    if (hitFlash > 0) hitFlash -= dt * 2.0;
    if (beatFlash > 0) beatFlash -= dt * 4.0;
    if (inputLock > 0) inputLock -= dt;

    if (state == GameState.playing) {
      elapsed += dt;
    }
  }

  // ---------------------------------------------------------------------------
  // INPUT
  // ---------------------------------------------------------------------------

  /// The game's single input verb. Wired to tap/click and to the space bar in
  /// `main.dart`; everything else is derived from game state.
  void handleTap() {
    switch (state) {
      case GameState.menu:
        startGame();
        break;
      case GameState.playing:
        _hop();
        break;
      case GameState.gameOver:
        if (inputLock <= 0) startGame();
        break;
    }
  }

  void _hop() {
    final b = boat;
    if (b == null) return;
    b.hop();

    // RHYTHM REWARD: a tap that lands within GameConfig.beatWindow of a beat
    // scores a bonus. Measured off the same clock that spawns obstacles, so
    // "on the beat" means the same thing to the player and to the level.
    if (beatClock.offsetFromNearestBeat <= GameConfig.beatWindow) {
      score += GameConfig.beatBonus;
      beatFlash = 0.4;
      b.celebrateBeat();
      AudioKit.perfect();
    }
  }

  // ---------------------------------------------------------------------------
  // RUN LIFECYCLE
  // ---------------------------------------------------------------------------

  /// Starts a fresh run from any state. Removes every per-run component and
  /// resets every per-run counter, so a restart can never inherit obstacles,
  /// score or beat phase from the previous attempt.
  void startGame() {
    // toList() first: removing while iterating the live children list is unsafe.
    removeAll(children.whereType<Obstacle>().toList());
    boat?.removeFromParent();
    boat = null;

    score = 0;
    lives = GameConfig.startingLives;
    elapsed = 0.0;
    hitFlash = 0.0;
    beatFlash = 0.0;
    inputLock = 0.0;

    beatClock.reset();
    spawner.reset();

    final b = Boat();
    boat = b;
    add(b);

    state = GameState.playing;

    // MUSIC HOOK: start the track here, and if you want tight sync, follow up
    // with beatClock.syncToAudio(<track position in seconds>) once the player
    // reports it is actually playing.
    AudioKit.startBgm();
  }

  /// Called by [Obstacle] when it scrolls off the left edge un-hit.
  void onObstacleCleared() {
    if (state != GameState.playing) return;
    score += 1;
    if (score > highScore) highScore = score;
  }

  /// Called by [Boat] on a collision. The obstacle is marked consumed so the
  /// same rock cannot bill you twice, and the boat gets an invulnerability
  /// window so overlapping hitboxes in one frame cost only one life.
  void onBoatCollision(Obstacle obstacle) {
    if (state != GameState.playing) return;
    final b = boat;
    if (b == null || b.invulnerable > 0 || obstacle.consumed) return;

    obstacle.consumed = true;
    b.takeHit();
    lives -= 1;
    hitFlash = 1.0;
    AudioKit.hit();

    if (lives <= 0) {
      lives = 0;
      _gameOver();
    }
  }

  void _gameOver() {
    state = GameState.gameOver;
    inputLock = GameConfig.gameOverInputLock;
    if (score > highScore) highScore = score;
    boat?.removeFromParent();
    boat = null;
    // Obstacles are intentionally left on screen: they keep scrolling behind
    // the game-over panel, and startGame() clears them on the next run.
  }
}
