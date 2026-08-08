import 'dart:ui';

/// Central tuning knobs. Everything that affects "feel" lives here so the game
/// can be re-tuned without touching component code.
class GameConfig {
  GameConfig._();

  // ---------------------------------------------------------------------------
  // RHYTHM
  // ---------------------------------------------------------------------------

  /// Beats per minute driving the whole game. Change this one number and the
  /// spawner, the HUD pulse and the tap-bonus window all follow.
  ///
  /// When you add a real music track, set this to the track's actual BPM.
  static const double bpm = 120.0;

  /// Seconds between beats. This is the single source of truth for the beat
  /// clock; obstacles are spawned off it so they stay locked to the music.
  static double get beatInterval => 60.0 / bpm;

  /// Looping spawn pattern, one entry per beat. `1` = spawn, `0` = rest.
  /// At 120 BPM this reads as: spawn, rest, spawn, spawn, rest (2.5s loop).
  ///
  /// Retune this against your track's drum pattern once music is in.
  static const List<int> spawnPattern = <int>[1, 0, 1, 1, 0];

  /// How close (in seconds) a tap must land to a beat to earn the rhythm bonus.
  /// Roughly a 1/4 beat window at 120 BPM.
  static const double beatWindow = 0.12;

  /// Points awarded for a tap that lands inside [beatWindow].
  static const int beatBonus = 2;

  // ---------------------------------------------------------------------------
  // BOAT PHYSICS
  // ---------------------------------------------------------------------------

  /// Downward acceleration in px/s^2.
  static const double gravity = 1500.0;

  /// Upward impulse applied on a hop, in px/s.
  /// Airtime = 2 * hopVelocity / gravity ~= 0.75s, peak height ~= 105px.
  static const double hopVelocity = 560.0;

  /// The boat rides this many pixels below the wave surface when at rest.
  static const double boatDraft = 8.0;

  /// Boat horizontal position as a fraction of screen width (left third).
  static const double boatXFactor = 0.22;

  /// Seconds of invulnerability (and flashing) after taking a hit, so a single
  /// obstacle can never cost more than one life.
  static const double invulnerableTime = 1.2;

  // ---------------------------------------------------------------------------
  // OBSTACLES / DIFFICULTY
  // ---------------------------------------------------------------------------

  static const double baseScrollSpeed = 240.0;
  static const double maxExtraScrollSpeed = 200.0;

  /// Seconds of play to reach maximum difficulty.
  static const double difficultyRampSeconds = 45.0;

  /// Minimum seconds between two spawns, a floor that survives the difficulty
  /// ramp adding extra off-beat spawns.
  static const double minSpawnGap = 0.28;

  static const int startingLives = 3;

  /// Ignore taps for this long after a game over, so the tap that killed you
  /// does not immediately restart the run.
  static const double gameOverInputLock = 0.6;

  // ---------------------------------------------------------------------------
  // PALETTE
  // ---------------------------------------------------------------------------

  static const Color skyTop = Color(0xFF0B1D3A);
  static const Color skyMid = Color(0xFF1B3B6F);
  static const Color skyBottom = Color(0xFF2E6E9E);
  static const Color waterFar = Color(0xFF10456B);
  static const Color waterNear = Color(0xFF0A2B4A);
  static const Color foam = Color(0xFFBFE9FF);
  static const Color hull = Color(0xFFE8C58A);
  static const Color hullDark = Color(0xFF9C7A45);
  static const Color sail = Color(0xFFF5F7FA);
  static const Color rock = Color(0xFF3C4A57);
  static const Color rockLight = Color(0xFF5B6D7C);
  static const Color whirlpool = Color(0xFF6FD3E8);
  static const Color accent = Color(0xFF4EE1C1);
  static const Color danger = Color(0xFFFF5A6E);
}

/// Colour with a runtime alpha.
///
/// Deliberately not `Color.withOpacity` (deprecated on newer Flutter) nor
/// `Color.withValues` / `Color.r` (absent on older Flutter) - `fromRGBO` is
/// stable across every 3.x, which keeps this project buildable on whatever
/// stable channel you happen to be on.
Color rgba(int r, int g, int b, double a) =>
    Color.fromRGBO(r, g, b, a.clamp(0.0, 1.0));

/// Alpha variants of the palette entries that get drawn translucent.
Color foamA(double a) => rgba(191, 233, 255, a);
Color whiteA(double a) => rgba(255, 255, 255, a);
Color blackA(double a) => rgba(0, 0, 0, a);
Color accentA(double a) => rgba(78, 225, 193, a);
Color dangerA(double a) => rgba(255, 90, 110, a);
Color whirlA(double a) => rgba(111, 211, 232, a);
