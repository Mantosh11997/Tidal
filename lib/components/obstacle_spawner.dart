import 'dart:math' as math;

import 'package:flame/components.dart';

import '../config.dart';
import '../tidal_game.dart';
import 'obstacle.dart';

/// Turns beats into obstacles.
///
/// This component owns *all* spawn timing and it only ever acts inside
/// [onBeat] - it never measures time itself. That is the whole trick behind
/// keeping the level in sync with the music: there is one clock ([BeatClock]),
/// and the level is a function of the beat index, not of wall time.
///
/// The pattern in [GameConfig.spawnPattern] loops over beats, one entry per
/// beat: `1` spawns, `0` rests. As difficulty climbs, rest beats gain a chance
/// to spawn too - so the level gets denser without ever going off-grid.
class ObstacleSpawner extends Component with HasGameReference<TidalGame> {
  final math.Random _random = math.Random();

  /// Seconds since the last spawn, used only as a safety floor so the extra
  /// difficulty spawns can never stack two obstacles on top of each other.
  double _sinceLastSpawn = 999.0;

  @override
  void update(double dt) {
    _sinceLastSpawn += dt;
  }

  /// Called by [TidalGame] once per beat.
  void onBeat(int beat) {
    if (game.state != GameState.playing) return;

    const pattern = GameConfig.spawnPattern;
    // beat is 1-based; subtract 1 so the first beat reads pattern[0].
    final slot = pattern[(beat - 1) % pattern.length];
    final difficulty = game.difficulty;

    // Rest beats start filling in as the run gets harder (up to 40% of them).
    final shouldSpawn = slot == 1 || _random.nextDouble() < difficulty * 0.4;
    if (!shouldSpawn) return;
    if (_sinceLastSpawn < GameConfig.minSpawnGap) return;

    _spawn(difficulty);
  }

  void _spawn(double difficulty) {
    // Whirlpools become more common later; they sit lower and read differently
    // from rocks, so mixing them in keeps the pattern from getting stale.
    final kind = _random.nextDouble() < 0.30 + difficulty * 0.2
        ? ObstacleKind.whirlpool
        : ObstacleKind.rock;

    game.add(
      Obstacle(
        kind: kind,
        speed: game.scrollSpeed,
        spawnX: game.size.x + 60,
      ),
    );
    _sinceLastSpawn = 0.0;
  }

  void reset() {
    _sinceLastSpawn = 999.0;
  }
}
