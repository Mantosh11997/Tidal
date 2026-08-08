import '../game/game_config.dart';

/// Tracks the unbroken run of well-timed taps and turns it into a multiplier.
///
/// Kept separate from scoring so the rule "what breaks a combo" lives in one
/// obvious place - it is the knob most likely to need retuning, and it is very
/// easy to accidentally scatter across a codebase.
class ComboSystem {
  int _combo = 0;
  int _best = 0;

  /// Set for one frame when a milestone is crossed, so the presentation layer
  /// can react without the combo system knowing anything about presentation.
  int? justReachedMilestone;

  int get combo => _combo;
  int get best => _best;

  /// 1 + one step per [GameConfig.comboPerMultiplier] hits, capped.
  int get multiplier =>
      (1 + _combo ~/ GameConfig.comboPerMultiplier)
          .clamp(1, GameConfig.maxMultiplier);

  /// Progress toward the next multiplier step, 0..1. Drives the HUD meter, so
  /// the player can see the next reward approaching.
  double get progressToNextMultiplier {
    if (multiplier >= GameConfig.maxMultiplier) return 1.0;
    return (_combo % GameConfig.comboPerMultiplier) /
        GameConfig.comboPerMultiplier;
  }

  void hit() {
    _combo++;
    if (_combo > _best) _best = _combo;
    justReachedMilestone =
        GameConfig.comboMilestones.contains(_combo) ? _combo : null;
  }

  /// Mistimed tap or collision. Returns the combo that was lost, so the caller
  /// can decide whether it was worth telling the player about.
  int breakCombo() {
    final lost = _combo;
    _combo = 0;
    justReachedMilestone = null;
    return lost;
  }

  void reset() {
    _combo = 0;
    _best = 0;
    justReachedMilestone = null;
  }
}
