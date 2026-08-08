import '../game/game_config.dart';
import '../game/game_state.dart';

/// Everything a finished run is judged on.
class RunStats {
  const RunStats({
    required this.score,
    required this.bestCombo,
    required this.perfects,
    required this.goods,
    required this.misses,
    required this.survivedSeconds,
    required this.bars,
    required this.level,
  });

  final int score;
  final int bestCombo;
  final int perfects;
  final int goods;
  final int misses;
  final double survivedSeconds;
  final int bars;
  final int level;

  /// Share of graded taps that landed in a timing window. Null when the player
  /// never tapped, which is a real case (walking into the first hazard).
  double? get accuracy {
    final total = perfects + goods + misses;
    if (total == 0) return null;
    return (perfects + goods) / total;
  }
}

/// Accumulates score and the statistics the results screen reports.
class ScoreSystem {
  int _score = 0;
  int _perfects = 0;
  int _goods = 0;
  int _misses = 0;
  double _survived = 0.0;

  int get score => _score;
  int get perfects => _perfects;
  int get goods => _goods;
  int get misses => _misses;
  double get survivedSeconds => _survived;

  void tick(double dt) => _survived += dt;

  /// Award a graded tap. Returns the points added, which the caller turns into
  /// a floating popup - the score system itself stays presentation-free.
  int awardTiming(Timing timing, int multiplier) {
    switch (timing) {
      case Timing.perfect:
        _perfects++;
        return _add(GameConfig.perfectPoints * multiplier);
      case Timing.good:
        _goods++;
        return _add(GameConfig.goodPoints * multiplier);
      case Timing.miss:
        _misses++;
        return 0;
    }
  }

  /// Award surviving a hazard that has left the screen.
  int awardClear(int multiplier) => _add(GameConfig.clearPoints * multiplier);

  int _add(int points) {
    _score += points;
    return points;
  }

  void reset() {
    _score = 0;
    _perfects = 0;
    _goods = 0;
    _misses = 0;
    _survived = 0.0;
  }

  RunStats snapshot({
    required int bestCombo,
    required int bars,
    required int level,
  }) =>
      RunStats(
        score: _score,
        bestCombo: bestCombo,
        perfects: _perfects,
        goods: _goods,
        misses: _misses,
        survivedSeconds: _survived,
        bars: bars,
        level: level,
      );
}
