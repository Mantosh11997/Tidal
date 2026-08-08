/// Every tuning constant in Tidal, in one place.
///
/// Nothing else in the codebase should contain a gameplay magic number. If you
/// want to change how the game feels, you change it here.
class GameConfig {
  GameConfig._();

  // ---------------------------------------------------------------------------
  // RHYTHM
  //
  // The beat is the unit of everything. Obstacle travel, hop airtime, the
  // countdown and the difficulty ramp are all measured in beats and bars, never
  // in seconds, so the whole game re-times itself when the tempo changes.
  // ---------------------------------------------------------------------------

  /// Tempo of the opening level. Later levels raise it (see DifficultyManager).
  static const double baseBpm = 108.0;

  /// A bar is the pattern unit: the spawner picks one rhythm pattern per bar.
  static const int beatsPerBar = 4;

  /// Timing windows, as a fraction of a beat rather than in seconds, so a tap
  /// that is "musically early" stays equally forgiving at every tempo.
  static const double perfectWindowBeats = 0.16;
  static const double goodWindowBeats = 0.34;

  // ---------------------------------------------------------------------------
  // OBSTACLE TRAVEL
  //
  // An obstacle is not moved by dt. It is positioned by interpolating between
  // its spawn beat and its arrival beat, so it reaches the boat at an exact
  // musical moment no matter what the frame rate does or how the tempo changes
  // while it is in flight.
  // ---------------------------------------------------------------------------

  /// Beats of warning between a hazard appearing and reaching the boat. This is
  /// the player's reading time, and the main "reaction difficulty" dial. A
  /// whole number, because the spawner reads a pattern slot this far ahead.
  static const int defaultLeadBeats = 4;

  /// Obstacles arrive half a beat after a beat - which is exactly when a hop
  /// started on that beat reaches its apex. Tapping *on* the beat is therefore
  /// the correct action, which is the whole point of the game.
  static const double arrivalOffsetBeats = 0.5;

  /// How far past the right edge obstacles are spawned, so nothing pops in.
  static const double spawnMargin = 70.0;

  /// Beats of calm after the countdown before the first obstacle can arrive.
  static const int leadInBeats = 4;

  // ---------------------------------------------------------------------------
  // BOAT
  //
  // Gravity and hop impulse are *derived* from the beat interval so that a hop
  // takes exactly one beat, apex to apex. See DerivedHop below.
  // ---------------------------------------------------------------------------

  /// Peak height of a hop above the resting waterline, in logical pixels.
  static const double hopApex = 120.0;

  /// Boat's horizontal position as a fraction of the playable width.
  static const double boatXFactor = 0.26;

  /// How far forward the boat surges mid-hop, as a fraction of [hopApex].
  ///
  /// The offset follows sin(pi * t): zero at launch, peak at the apex, zero
  /// again on landing. That shape is deliberate. The boat is at its resting x
  /// at exactly the two moments that matter - the launch frame, when an
  /// incoming hazard is only a few pixels away and any forward motion would
  /// clip it, and the landing frame, when it must be back on the line hazards
  /// are aimed at. In between it is over a hundred pixels in the air, where a
  /// horizontal offset cannot touch anything.
  static const double hopForwardLunge = 0.32;

  /// How deep the hull sits below the wave surface at rest.
  static const double boatDraft = 7.0;

  static const double boatWidth = 62.0;
  static const double boatHeight = 42.0;

  /// One mistake and you are gone. Raise this if you want a gentler game.
  static const int startingLives = 1;

  /// Seconds the death animation plays before the results appear.
  static const double deathAnimationSeconds = 1.1;

  // ---------------------------------------------------------------------------
  // HAZARD GEOMETRY
  //
  // Surface hazards sit on the waterline and must be hopped. Overhead hazards
  // hang in the airspace a hop passes through and must be ducked by *not*
  // hopping. Their bands must not overlap, or a beat would be unsurvivable.
  // ---------------------------------------------------------------------------

  /// Bottom edge of an overhead hazard, above the resting waterline. Must stay
  /// clear of the resting boat's hitbox top (~boatHeight/2 - boatDraft).
  static const double overheadClearance = 40.0;

  /// Vertical extent of an overhead hazard, upward from [overheadClearance].
  static const double overheadHeight = 130.0;

  static const double surfaceHazardWidth = 52.0;
  static const double surfaceHazardHeight = 60.0;

  /// Hitboxes are inset from the drawn shape by this fraction on each axis.
  /// Generous collisions feel fair; pixel-exact ones feel cheap.
  static const double hitboxInset = 0.22;

  // ---------------------------------------------------------------------------
  // SCORING
  // ---------------------------------------------------------------------------

  static const int perfectPoints = 25;
  static const int goodPoints = 10;

  /// Awarded for each hazard that leaves the screen without touching you.
  static const int clearPoints = 5;

  /// Combo steps at which the game makes a fuss.
  static const List<int> comboMilestones = <int>[5, 10, 20, 35, 50, 75, 100];

  /// Multiplier = 1 + combo ~/ comboPerMultiplier, capped at maxMultiplier.
  static const int comboPerMultiplier = 5;
  static const int maxMultiplier = 8;

  // ---------------------------------------------------------------------------
  // DIFFICULTY
  // ---------------------------------------------------------------------------

  /// Bars survived before the next difficulty level engages. Levelling on bars
  /// rather than seconds means the step always lands on a musical boundary.
  static const int barsPerLevel = 8;

  // ---------------------------------------------------------------------------
  // FEEL
  // ---------------------------------------------------------------------------

  /// Camera shake decays exponentially at this rate (per second).
  static const double shakeDecay = 7.0;
  static const double shakeOnHit = 16.0;
  static const double shakeOnPerfect = 2.0;

  /// Hard cap on live particles. Bounded so a long session cannot degrade.
  static const int maxParticles = 220;

  /// Hard cap on floating score popups.
  static const int maxPopups = 12;

  // ---------------------------------------------------------------------------
  // INPUT
  // ---------------------------------------------------------------------------

  /// Ignore taps for this long after the results appear, so the tap that killed
  /// you cannot also dismiss the score you just earned.
  static const double resultsInputLockSeconds = 0.7;

  // ---------------------------------------------------------------------------
  // LAYOUT
  //
  // The game is authored against this reference height and scaled to fit, so a
  // tall 19.5:9 phone and a short 16:9 phone show the same amount of gameplay.
  // ---------------------------------------------------------------------------

  static const double referenceHeight = 720.0;
  static const double minScale = 0.75;
  static const double maxScale = 1.6;

  /// Waterline as a fraction of the playable height.
  static const double waterlineFactor = 0.68;

  /// Font family for the canvas-drawn HUD, or null for the platform default.
  ///
  /// FONT HOOK: Flame's TextPaint has no theme to inherit from, so this is the
  /// one place the in-game type is chosen. Leaving it null uses the system font
  /// (Roboto on Android), which is why the game ships with no font asset. Set
  /// it - and add the family to pubspec.yaml - to match the HUD to the menus
  /// with a font of your own.
  static const String? hudFontFamily = null;
}

/// Hop physics derived from the current beat interval.
///
/// Solving `airtime = beatInterval` and `apex = hopApex` for a constant
/// acceleration arc gives `g = 8*apex/T^2` and `v = 4*apex/T`. The consequence
/// is that a hop launched on a beat lands exactly on the next beat and peaks
/// exactly on the half-beat - which is where hazards are timed to arrive.
class DerivedHop {
  const DerivedHop(this.gravity, this.velocity);

  final double gravity;
  final double velocity;

  factory DerivedHop.forBeat(double beatInterval, {double scale = 1.0}) {
    final apex = GameConfig.hopApex * scale;
    final t = beatInterval;
    return DerivedHop(8.0 * apex / (t * t), 4.0 * apex / t);
  }
}
