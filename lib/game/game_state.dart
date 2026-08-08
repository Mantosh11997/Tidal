/// Every phase the game can be in.
///
/// This replaces the scattered `isPlaying` / `isPaused` / `isGameOver` booleans
/// a prototype accumulates: with one enum there is exactly one source of truth
/// and impossible combinations (paused *and* on the menu) cannot be expressed.
enum GameState {
  /// Title screen. The ocean animates; nothing spawns.
  menu,

  /// The tutorial cards.
  howToPlay,

  /// The settings panel.
  settings,

  /// Beat-synced 3 / 2 / 1 / GO before a run.
  countdown,

  /// A live run.
  playing,

  /// Paused mid-run. The engine is frozen, so no timer advances.
  paused,

  /// The boat has been hit; the death animation is playing.
  dying,

  /// The results panel.
  results,
}

extension GameStateX on GameState {
  /// States in which the beat clock should advance.
  ///
  /// It keeps running on the menu so the title can pulse in time, which sells
  /// the rhythm premise before the player has pressed anything.
  bool get clockRuns => this != GameState.paused;

  /// States in which the world simulates (obstacles move, spawner runs).
  bool get worldRuns =>
      this == GameState.countdown ||
      this == GameState.playing ||
      this == GameState.dying;

  /// States in which a tap on the play area is a gameplay input rather than
  /// something the interface should handle.
  bool get acceptsGameplayTap =>
      this == GameState.playing || this == GameState.countdown;

  /// States that show a full-screen interface panel.
  bool get showsPanel =>
      this == GameState.menu ||
      this == GameState.howToPlay ||
      this == GameState.settings ||
      this == GameState.paused ||
      this == GameState.results;

  /// The in-game HUD is visible during a run and while dying, so the score you
  /// finished on stays on screen through the death animation.
  bool get showsHud =>
      this == GameState.countdown ||
      this == GameState.playing ||
      this == GameState.paused ||
      this == GameState.dying;
}

/// Grade for a single tap, measured against the nearest beat.
enum Timing { perfect, good, miss }

extension TimingX on Timing {
  String get label => switch (this) {
        Timing.perfect => 'PERFECT',
        Timing.good => 'GOOD',
        Timing.miss => 'MISS',
      };

  /// Whether this grade keeps a combo alive.
  bool get keepsCombo => this != Timing.miss;
}
