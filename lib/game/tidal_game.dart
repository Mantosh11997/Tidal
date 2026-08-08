import 'dart:math' as math;
import 'dart:ui' show Color, Offset, Rect;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/painting.dart' show EdgeInsets;

import '../entities/boat.dart';
import '../entities/effects.dart';
import '../entities/obstacle.dart';
import '../environment/ocean_background.dart';
import '../systems/audio_manager.dart';
import '../systems/beat_clock.dart';
import '../systems/combo_system.dart';
import '../systems/haptics.dart';
import '../systems/obstacle_spawner.dart';
import '../systems/score_system.dart';
import '../systems/settings_store.dart';
import '../ui/hud.dart';
import '../utils/palette.dart';
import 'difficulty_manager.dart';
import 'game_config.dart';
import 'game_state.dart';

/// Names of the Flutter overlays this game drives.
class Overlays {
  Overlays._();
  static const String menu = 'menu';
  static const String howToPlay = 'howToPlay';
  static const String settings = 'settings';
  static const String pause = 'pause';
  static const String results = 'results';
  static const String pauseButton = 'pauseButton';

  /// The gameplay tap surface. Stacked below [pauseButton] so button taps
  /// never reach it - see GameInputOverlay for why that ordering matters.
  static const String input = 'input';
}

/// Tidal.
///
/// LAYERING
/// --------
/// Two nested layers, each earning its place:
///
///   gameLayer   - everything that shakes. Camera shake is one assignment to
///                 this layer's position, and the HUD (on the game root) stays
///                 rock steady, because shaking the score makes it unreadable
///                 at exactly the moment the player wants to read it.
///     ocean     - always animating, so the sea is alive behind every menu.
///     worldLayer- boat, hazards and effects. Frozen whenever the state says
///                 the world should not run.
///
/// PAUSING
/// -------
/// Pausing freezes [worldLayer] and stops [beatClock], rather than calling
/// `pauseEngine()`. That distinction matters: hazards are positioned from the
/// clock's beat position, so stopping the clock holds every hazard at its exact
/// musical position and the run resumes seamlessly - while the ocean, which is
/// outside the frozen layer, keeps moving behind the panel.
///
/// STATE
/// -----
/// One [GameState] enum, one transition method. [_enter] is the only place that
/// touches overlays, the freeze, and music, so a state can never be half
/// applied.
class TidalGame extends FlameGame with HasCollisionDetection {
  TidalGame({math.Random? random})
      : difficulty = DifficultyManager(random: random),
        _spawnerRandom = random;

  final math.Random? _spawnerRandom;

  // --- Layers ---------------------------------------------------------------

  /// Everything that shakes.
  late final PositionComponent gameLayer;

  /// Everything that stops when the run stops.
  late final WorldLayer worldLayer;

  late final OceanBackground ocean;
  late final ParticleField particles;
  late final PopupField popups;
  late final Hud hud;

  // --- Systems --------------------------------------------------------------

  late final BeatClock beatClock;
  late final ObstacleSpawner spawner;
  final DifficultyManager difficulty;
  final ScoreSystem score = ScoreSystem();
  final ComboSystem combo = ComboSystem();
  final SettingsStore settings = SettingsStore.instance;

  /// Null outside a run.
  Boat? boat;

  // --- State ----------------------------------------------------------------

  GameState _state = GameState.menu;
  GameState get state => _state;

  int lives = GameConfig.startingLives;
  int _levelIndex = 0;

  /// Stats for the run that just ended, shown on the results panel.
  RunStats? lastRun;
  bool lastRunWasRecord = false;

  // --- Presentation timers --------------------------------------------------

  static const double levelBannerSeconds = 1.8;

  double hitFlash = 0.0;
  double beatFlash = 0.0;
  Rgb beatFlashTint = Tints.accent;
  double levelBanner = 0.0;
  double _deathTimer = 0.0;
  double _inputLock = 0.0;

  final Vector2 _shake = Vector2.zero();
  double _shakeMagnitude = 0.0;
  final math.Random _shakeRandom = math.Random();

  // --- Layout ---------------------------------------------------------------

  /// Device safe-area insets, pushed in from the widget layer.
  EdgeInsets safeArea = EdgeInsets.zero;

  /// The rectangle gameplay and the HUD are laid out inside: the screen minus
  /// notches, rounded corners and gesture bars.
  Rect get playfield => Rect.fromLTRB(
        safeArea.left,
        safeArea.top,
        math.max(safeArea.left + 1, size.x - safeArea.right),
        math.max(safeArea.top + 1, size.y - safeArea.bottom),
      );

  /// Uniform scale from the reference design height, clamped so the game is
  /// neither microscopic on a small phone nor cartoonish on a tablet. Every
  /// drawn size and offset multiplies by this rather than assuming pixels.
  double get uiScale => (playfield.height / GameConfig.referenceHeight)
      .clamp(GameConfig.minScale, GameConfig.maxScale);

  // --- Derived difficulty ---------------------------------------------------

  /// Level index for a given bar. Bar 0 is the countdown, so gameplay bars
  /// start at 1 and the first level lasts a full [GameConfig.barsPerLevel].
  int levelIndexForBar(int bar) =>
      math.max(0, bar - 1) ~/ GameConfig.barsPerLevel;

  DifficultyLevel get currentLevel => difficulty.levelFor(_levelIndex);

  /// Cosmetic intensity, 0..1. Never affects anything the player collides with.
  double get intensity => difficulty.intensityFor(_levelIndex);

  int get bestScoreForDisplay => math.max(settings.bestScore, score.score);

  /// How fast the world travels past the boat, in pixels per second.
  ///
  /// Derived from the same three numbers the spawner uses - the distance a
  /// hazard covers, the beats it is given to cover it, and the current beat
  /// interval - so the ocean scrolls at *exactly* the speed hazards approach,
  /// and speeds up with the tempo without a second constant to keep in sync.
  double get worldScrollSpeed {
    final beats = currentLevel.leadBeats + GameConfig.arrivalOffsetBeats;
    final from = playfield.right + GameConfig.spawnMargin * uiScale;
    final to = boat?.restX ?? playfield.left + playfield.width * GameConfig.boatXFactor;
    return (from - to) / (beats * beatClock.interval);
  }

  /// The label shown during the countdown, or null once it is over.
  String? get countdownLabel {
    final beat = beatClock.beat;
    if (beat >= ObstacleSpawner.countdownBeats) return null;
    return const <String>['3', '2', '1', 'GO!'][beat.clamp(0, 3)];
  }

  @override
  Color backgroundColor() => Palette.skyTop;

  // --- Lifecycle ------------------------------------------------------------

  @override
  Future<void> onLoad() async {
    beatClock = BeatClock(bpm: GameConfig.baseBpm);
    spawner = ObstacleSpawner(random: _spawnerRandom);
    ocean = OceanBackground();
    particles = ParticleField();
    popups = PopupField();
    hud = Hud();

    gameLayer = PositionComponent(priority: 0);
    worldLayer = WorldLayer();

    // Order matters. Components update in the order they were added, and
    // hazards, the ocean scroll and the HUD are all functions of the clock's
    // beat position - so the clock has to advance first. Adding it after the
    // world would leave everything it drives reading a one-frame-old position,
    // a systematic ~16ms lag between the music and the level.
    await addAll(<Component>[beatClock, spawner]);
    await add(gameLayer);
    await gameLayer.addAll(<Component>[ocean, worldLayer]);
    await worldLayer.addAll(<Component>[particles, popups]);
    await add(hud);

    beatClock.addBeatListener(_onBeat);
    beatClock.addBarListener(_onBar);

    // The game owns the overlay for its own initial state rather than relying
    // on the widget layer to declare it, so the two can never disagree.
    overlays.add(Overlays.menu);

    await AudioManager.warmUp();
  }

  @override
  void update(double dt) {
    super.update(dt);

    if (hitFlash > 0) hitFlash -= dt * 2.2;
    if (beatFlash > 0) beatFlash -= dt * 3.6;
    if (levelBanner > 0) levelBanner -= dt;
    if (_inputLock > 0) _inputLock -= dt;

    _updateShake(dt);

    if (_state == GameState.playing) {
      score.tick(dt);
    } else if (_state == GameState.dying) {
      _deathTimer += dt;
      if (_deathTimer >= GameConfig.deathAnimationSeconds) {
        _finishRun();
      }
    }
  }

  void _updateShake(double dt) {
    if (_shakeMagnitude > 0.01) {
      _shakeMagnitude *= math.max(0.0, 1.0 - GameConfig.shakeDecay * dt);
      _shake.setValues(
        (_shakeRandom.nextDouble() * 2 - 1) * _shakeMagnitude,
        (_shakeRandom.nextDouble() * 2 - 1) * _shakeMagnitude,
      );
    } else {
      _shakeMagnitude = 0.0;
      _shake.setZero();
    }
    gameLayer.position.setFrom(_shake);
  }

  void addShake(double magnitude) {
    _shakeMagnitude = math.max(_shakeMagnitude, magnitude * uiScale);
  }

  // --- Beat plumbing --------------------------------------------------------

  void _onBeat(int beat) {
    spawner.onBeat(beat);
    if (_state == GameState.countdown &&
        beat >= ObstacleSpawner.countdownBeats) {
      _enter(GameState.playing);
    }
  }

  void _onBar(int bar) {
    if (!_state.worldRuns) return;
    final index = levelIndexForBar(bar);
    if (index == _levelIndex) return;
    _levelIndex = index;
    // Tempo changes only on a bar line, so the step always lands musically.
    beatClock.bpm = currentLevel.bpm;
    ocean.intensity = intensity;
    levelBanner = levelBannerSeconds;
  }

  // --- State machine --------------------------------------------------------

  /// The single place a state transition is applied.
  void _enter(GameState next) {
    if (_state == next) return;
    final previous = _state;
    _state = next;

    overlays
      ..remove(Overlays.menu)
      ..remove(Overlays.howToPlay)
      ..remove(Overlays.settings)
      ..remove(Overlays.pause)
      ..remove(Overlays.results)
      ..remove(Overlays.pauseButton)
      ..remove(Overlays.input);

    switch (next) {
      case GameState.menu:
        overlays.add(Overlays.menu);
      case GameState.howToPlay:
        overlays.add(Overlays.howToPlay);
      case GameState.settings:
        overlays.add(Overlays.settings);
      case GameState.countdown:
      case GameState.playing:
        // Input first, so the pause button stacks above it.
        overlays.add(Overlays.input);
        overlays.add(Overlays.pauseButton);
      case GameState.paused:
        overlays.add(Overlays.pause);
      case GameState.dying:
        break;
      case GameState.results:
        overlays.add(Overlays.results);
        _inputLock = GameConfig.resultsInputLockSeconds;
    }

    // The clock stops only when paused, so hazards hold their musical
    // positions and everything else (ocean, title pulse) keeps breathing.
    beatClock.running = next.clockRuns;

    if (previous == GameState.paused && next != GameState.paused) {
      AudioManager.resumeMusic();
    }
    if (next == GameState.paused) {
      AudioManager.pauseMusic();
    }
  }

  // --- Navigation (called by the overlays) ----------------------------------

  void openMenu() {
    _teardownRun();
    _enter(GameState.menu);
  }

  void openHowToPlay() => _enter(GameState.howToPlay);

  void openSettings() => _enter(GameState.settings);

  void pause() {
    if (_state != GameState.playing && _state != GameState.countdown) return;
    _enter(GameState.paused);
  }

  void resume() {
    if (_state != GameState.paused) return;
    // Return to the phase we were in. A countdown that was interrupted
    // restarts as a countdown rather than dropping the player straight in.
    _enter(beatClock.beat < ObstacleSpawner.countdownBeats
        ? GameState.countdown
        : GameState.playing);
  }

  /// Called from the widget layer when the app loses focus.
  void handleAppPaused() {
    if (_state == GameState.playing || _state == GameState.countdown) {
      pause();
    } else {
      AudioManager.pauseMusic();
    }
  }

  void handleAppResumed() {
    if (_state != GameState.paused) AudioManager.resumeMusic();
  }

  // --- Run lifecycle --------------------------------------------------------

  /// Start a fresh run from any state.
  ///
  /// Everything per-run is destroyed and rebuilt here, and everything
  /// long-lived (ocean, clock, spawner, HUD, pools) is only reset. That split
  /// is what makes a restart provably clean: there is no third category that
  /// might carry state across.
  void startRun() {
    _teardownRun();

    score.reset();
    combo.reset();
    lives = GameConfig.startingLives;
    _levelIndex = 0;
    _deathTimer = 0.0;
    hitFlash = 0.0;
    beatFlash = 0.0;
    levelBanner = 0.0;
    _shakeMagnitude = 0.0;
    lastRun = null;
    lastRunWasRecord = false;

    beatClock
      ..reset()
      ..bpm = currentLevel.bpm
      ..running = true;
    spawner.reset();
    ocean.intensity = 0.0;

    final b = Boat();
    boat = b;
    worldLayer.add(b);

    _enter(GameState.countdown);
    AudioManager.startMusic();
  }

  /// Remove every per-run component and clear the effect pools.
  void _teardownRun() {
    worldLayer.removeAll(worldLayer.children.whereType<Obstacle>().toList());
    boat?.removeFromParent();
    boat = null;
    particles.clear();
    popups.clear();
  }

  // --- Gameplay input -------------------------------------------------------

  /// The game's one verb. Routed here from tap, click and the space bar.
  void handleTap() {
    if (!_state.acceptsGameplayTap) return;
    final b = boat;
    if (b == null) return;

    // A tap while airborne does nothing, and is deliberately *not* graded:
    // penalising an input that had no effect is the kind of unfairness players
    // feel immediately and cannot diagnose.
    if (!b.hop()) return;
    AudioManager.hop();

    // Hops during the countdown are free practice - they let the player find
    // the tempo before anything can kill them.
    if (_state != GameState.playing) return;

    _applyTiming(beatClock.grade());
  }

  void _applyTiming(Timing timing) {
    final b = boat;
    if (b == null) return;
    final at = Offset(b.position.x, b.position.y - b.size.y);

    if (!timing.keepsCombo) {
      final lost = combo.breakCombo();
      score.awardTiming(timing, 1);
      if (lost >= GameConfig.comboPerMultiplier) {
        popups.show('COMBO LOST', at, tint: Tints.danger, scale: 0.8, life: 0.7);
      }
      return;
    }

    combo.hit();
    final points = score.awardTiming(timing, combo.multiplier);
    final isPerfect = timing == Timing.perfect;

    b.celebrate(isPerfect);
    beatFlash = isPerfect ? 0.42 : 0.26;
    beatFlashTint = isPerfect ? Tints.perfect : Tints.good;
    popups.show(
      '+$points',
      at,
      tint: isPerfect ? Tints.perfect : Tints.good,
      scale: isPerfect ? 1.15 : 0.95,
    );
    particles.emitBurst(
      at,
      isPerfect ? Tints.perfect : Tints.good,
      count: isPerfect ? 14 : 8,
      power: isPerfect ? 1.2 : 0.8,
    );

    if (isPerfect) {
      addShake(GameConfig.shakeOnPerfect);
      Haptics.perfect();
      AudioManager.perfect();
    } else {
      Haptics.good();
    }

    final milestone = combo.justReachedMilestone;
    if (milestone != null) {
      popups.show(
        '$milestone COMBO!',
        at.translate(0, -34 * uiScale),
        tint: Tints.accent,
        scale: 1.2,
        life: 1.0,
      );
      particles.emitRing(at, Tints.accent);
      Haptics.milestone();
      AudioManager.milestone();
    }
  }

  // --- Gameplay events ------------------------------------------------------

  /// A hazard has passed the boat untouched.
  void onObstacleCleared(Obstacle obstacle) {
    if (_state != GameState.playing) return;
    score.awardClear(combo.multiplier);
  }

  /// The boat has touched a hazard.
  void onBoatCollision(Obstacle obstacle) {
    if (_state != GameState.playing) return;
    final b = boat;
    if (b == null || b.dying || obstacle.consumed) return;

    obstacle.consumed = true;
    combo.breakCombo();
    lives--;
    hitFlash = 1.0;
    addShake(GameConfig.shakeOnHit);
    Haptics.crash();
    AudioManager.crash();
    particles
      ..emitDebris(Offset(b.position.x, b.position.y))
      ..emitSplash(
        Offset(b.position.x, ocean.surfaceYAt(b.position.x)),
        count: 18,
        power: 1.4,
      );

    if (lives <= 0) {
      lives = 0;
      _beginDeath();
    }
  }

  void _beginDeath() {
    _deathTimer = 0.0;
    boat?.die();
    _enter(GameState.dying);
  }

  void _finishRun() {
    final stats = score.snapshot(
      bestCombo: combo.best,
      bars: math.max(0, beatClock.bar - 1),
      level: _levelIndex + 1,
    );
    lastRun = stats;
    lastRunWasRecord =
        settings.recordRun(score: stats.score, combo: stats.bestCombo);
    _enter(GameState.results);
  }

  /// True once the results panel will accept a tap.
  bool get resultsReady => _inputLock <= 0;

  /// Retry straight from the results panel.
  void retry() {
    if (!resultsReady) return;
    startRun();
  }
}


/// A layer that stops updating when the game state says the world is not
/// running.
///
/// Freezing here rather than at the engine level is what lets the ocean carry
/// on behind a pause panel while every hazard holds its position exactly.
class WorldLayer extends PositionComponent with HasGameReference<TidalGame> {
  WorldLayer() : super(priority: 0);

  @override
  void updateTree(double dt) {
    if (!game.state.worldRuns) return;
    super.updateTree(dt);
  }
}
