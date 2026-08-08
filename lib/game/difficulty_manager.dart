import 'dart:math' as math;

import 'game_config.dart';

/// What a single beat of a bar asks of the player.
///
/// This enum is the reason Tidal is a game rather than a tap-as-fast-as-you-can
/// toy. With only [surface] hazards the optimal strategy is to hop on every
/// beat; [overhead] hazards make *not* tapping the correct move on some beats,
/// so every beat becomes a decision.
enum Slot {
  /// Nothing arrives on this beat.
  rest,

  /// A hazard on the waterline. Hop it: tap on this beat.
  surface,

  /// A hazard hanging in the airspace a hop passes through. Duck it by staying
  /// on the water: do *not* tap on this beat.
  overhead,
}

const Slot _r = Slot.rest;
const Slot _s = Slot.surface;
const Slot _o = Slot.overhead;

/// One rung of the difficulty ladder.
class DifficultyLevel {
  const DifficultyLevel({
    required this.name,
    required this.bpm,
    required this.leadBeats,
    required this.patterns,
  });

  /// Shown briefly when the level engages.
  final String name;

  /// Tempo. Everything else re-times itself around this.
  final double bpm;

  /// Beats of warning before a hazard reaches the boat. A whole number of
  /// beats, because the spawner reads a pattern slot that many beats ahead and
  /// a fractional lead would land between slots. Lower is harder, and it is a
  /// far sharper dial than tempo, so it moves only twice in the whole ladder.
  final int leadBeats;

  /// Bar-length rhythm patterns this level draws from, one entry per beat.
  final List<List<Slot>> patterns;
}

/// Owns the difficulty ladder and reports which rung a run is on.
///
/// Levels advance on *bars survived* rather than seconds, so the step always
/// lands on a musical boundary and never mid-phrase.
class DifficultyManager {
  DifficultyManager({math.Random? random}) : _random = random ?? math.Random();

  final math.Random _random;

  /// The authored ladder. Past the end, [levelFor] extrapolates endlessly.
  static const List<DifficultyLevel> levels = <DifficultyLevel>[
    // Teach the core verb: some beats want a hop, most do not.
    DifficultyLevel(
      name: 'CALM',
      bpm: 108,
      leadBeats: 4,
      patterns: <List<Slot>>[
        <Slot>[_s, _r, _r, _r],
        <Slot>[_r, _r, _s, _r],
        <Slot>[_s, _r, _s, _r],
      ],
    ),
    // Density up. Still hop-only, so the player builds confidence.
    DifficultyLevel(
      name: 'SWELL',
      bpm: 116,
      leadBeats: 4,
      patterns: <List<Slot>>[
        <Slot>[_s, _r, _s, _r],
        <Slot>[_s, _r, _s, _s],
        <Slot>[_s, _s, _r, _r],
        <Slot>[_r, _s, _r, _s],
      ],
    ),
    // The turn: overhead hazards arrive, and holding still becomes a move.
    DifficultyLevel(
      name: 'CURRENT',
      bpm: 124,
      leadBeats: 4,
      patterns: <List<Slot>>[
        <Slot>[_s, _r, _o, _r],
        <Slot>[_o, _r, _s, _r],
        <Slot>[_s, _r, _s, _r],
        <Slot>[_r, _o, _r, _s],
      ],
    ),
    DifficultyLevel(
      name: 'SQUALL',
      bpm: 132,
      leadBeats: 4,
      patterns: <List<Slot>>[
        <Slot>[_s, _o, _s, _r],
        <Slot>[_o, _r, _o, _r],
        <Slot>[_s, _s, _o, _r],
        <Slot>[_o, _s, _r, _s],
      ],
    ),
    DifficultyLevel(
      name: 'STORM',
      bpm: 142,
      leadBeats: 3,
      patterns: <List<Slot>>[
        <Slot>[_s, _o, _s, _o],
        <Slot>[_o, _s, _o, _s],
        <Slot>[_s, _s, _s, _s],
        <Slot>[_s, _o, _r, _o],
      ],
    ),
    DifficultyLevel(
      name: 'MAELSTROM',
      bpm: 152,
      leadBeats: 3,
      patterns: <List<Slot>>[
        <Slot>[_s, _s, _o, _s],
        <Slot>[_o, _s, _s, _o],
        <Slot>[_s, _o, _s, _o],
        <Slot>[_s, _s, _s, _o],
      ],
    ),
  ];

  /// Level index for a number of bars survived.
  int levelIndexForBars(int bars) => bars ~/ GameConfig.barsPerLevel;

  /// The level for a given index, extrapolating past the authored ladder.
  ///
  /// Endless scaling only raises tempo, and caps it: past a point, faster stops
  /// being harder and starts being unreadable, and the game should stay a test
  /// of rhythm rather than of reflexes.
  DifficultyLevel levelFor(int index) {
    if (index < levels.length) return levels[index];
    final last = levels.last;
    final extra = index - levels.length + 1;
    return DifficultyLevel(
      name: 'MAELSTROM ${extra + 1}',
      bpm: math.min(180.0, last.bpm + extra * 4.0),
      leadBeats: last.leadBeats,
      patterns: last.patterns,
    );
  }

  /// Pick the rhythm pattern for the next bar.
  List<Slot> patternFor(int levelIndex) {
    final level = levelFor(levelIndex);
    return level.patterns[_random.nextInt(level.patterns.length)];
  }

  /// 0 at the start of the ladder, 1 once the authored levels are exhausted.
  /// Used to scale cosmetic intensity, never gameplay.
  double intensityFor(int levelIndex) =>
      (levelIndex / (levels.length - 1)).clamp(0.0, 1.0);
}
