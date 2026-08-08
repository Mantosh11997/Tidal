import 'dart:math' as math;

import 'package:flame/components.dart';

import '../entities/obstacle.dart';
import '../game/difficulty_manager.dart';
import '../game/game_config.dart';
import '../game/game_state.dart';
import '../game/tidal_game.dart';

/// Turns rhythm patterns into hazards.
///
/// HOW SCHEDULING WORKS
/// --------------------
/// A pattern slot describes the beat a hazard **arrives** on, not the beat it
/// is created on. That is the only way a pattern can mean anything musically:
/// `[surface, rest, overhead, rest]` has to say "hop on beat 1, hold on beat 3"
/// from the player's seat, regardless of how much warning the level gives.
///
/// So on beat `S` the spawner looks ahead to arrival beat `A = S + leadBeats`,
/// reads the slot for `A`, and if it is not a rest, creates a hazard that will
/// reach the boat at `A + arrivalOffsetBeats`. The hazard's own motion is
/// defined in beats (see [Obstacle]), so it keeps that appointment exactly.
///
/// Patterns for future bars are therefore needed before those bars begin, and
/// are generated lazily and cached per bar. Caching (rather than re-rolling)
/// matters: the same bar is queried on several consecutive beats, and a re-roll
/// would produce a bar that contradicts itself.
class ObstacleSpawner extends Component with HasGameReference<TidalGame> {
  ObstacleSpawner({math.Random? random}) : _random = random ?? math.Random();

  final math.Random _random;

  /// Chosen pattern per bar index. Pruned as bars pass, so it stays small.
  final Map<int, List<Slot>> _patterns = <int, List<Slot>>{};

  /// Beats of countdown before a run begins, reserved so nothing can arrive
  /// during "3, 2, 1, GO".
  static const int countdownBeats = GameConfig.beatsPerBar;

  /// The earliest beat a hazard may arrive on.
  static int get firstArrivalBeat => countdownBeats + GameConfig.leadInBeats;

  /// Hooked to the clock by [TidalGame].
  void onBeat(int beat) {
    if (!game.state.worldRuns) return;

    final lead = game.currentLevel.leadBeats;
    final arrivalBeat = beat + lead;
    if (arrivalBeat < firstArrivalBeat) return;

    final slot = _slotFor(arrivalBeat);
    if (slot == Slot.rest) return;

    _spawn(slot, spawnBeat: game.beatClock.position, arrivalBeat: arrivalBeat);
    _prune(beat);
  }

  Slot _slotFor(int beat) {
    final bar = beat ~/ GameConfig.beatsPerBar;
    final pattern = _patterns.putIfAbsent(
      bar,
      () => game.difficulty.patternFor(game.levelIndexForBar(bar)),
    );
    return pattern[beat % GameConfig.beatsPerBar];
  }

  void _spawn(Slot slot, {required double spawnBeat, required int arrivalBeat}) {
    final kind = switch (slot) {
      Slot.overhead => ObstacleKind.barrier,
      // Whirlpools are the same gameplay verb as rocks; they exist so a long
      // run of hops does not become visually monotonous. Their share grows
      // slowly, so the player's first hazards are always the plainest one.
      Slot.surface => _random.nextDouble() < 0.28 + game.intensity * 0.22
          ? ObstacleKind.whirlpool
          : ObstacleKind.rock,
      Slot.rest => ObstacleKind.rock,
    };

    game.worldLayer.add(
      Obstacle(
        kind: kind,
        spawnBeat: spawnBeat,
        // Hazards land half a beat after the beat they are written on, which
        // is the apex of a hop launched on that beat.
        arrivalBeat: arrivalBeat + GameConfig.arrivalOffsetBeats,
        spawnX: game.playfield.right + GameConfig.spawnMargin * game.uiScale,
        arrivalX: game.boat?.restX ?? game.playfield.left,
        scale: game.uiScale,
      ),
    );
  }

  void _prune(int beat) {
    final oldest = beat ~/ GameConfig.beatsPerBar - 1;
    _patterns.removeWhere((bar, _) => bar < oldest);
  }

  /// Look ahead at what the next [count] beats will ask for. Used by the
  /// tutorial to show a real, playable pattern rather than a mock-up.
  List<Slot> upcoming(int fromBeat, int count) => List<Slot>.generate(
        count,
        (i) => _slotFor(fromBeat + i),
      );

  void reset() => _patterns.clear();
}
