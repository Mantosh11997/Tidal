import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';

import '../game/game_config.dart';
import '../game/tidal_game.dart';
import '../utils/palette.dart';
import 'obstacle.dart';

/// The player.
///
/// One verb, two states: riding the swell, or in the air for exactly one beat.
///
/// WHY THE HOP LASTS EXACTLY ONE BEAT
/// ----------------------------------
/// Gravity and launch impulse are not constants. They are derived at the moment
/// of the hop from the current beat interval (see [DerivedHop]), solving for an
/// arc whose airtime is one beat and whose apex is [GameConfig.hopApex]. So:
///
///   * a hop launched on a beat lands exactly on the next beat, which lets the
///     player hop continuously in time with the music;
///   * its apex falls exactly on the half-beat, which is where hazards are
///     timed to arrive;
///   * raising the tempo makes the boat snappier automatically, with no second
///     table of per-level physics values to keep in sync.
///
/// The derived values are captured *at launch* and kept for the duration of the
/// hop, so a tempo change mid-arc cannot alter an arc already in progress.
class Boat extends PositionComponent
    with HasGameReference<TidalGame>, CollisionCallbacks {
  Boat()
      : super(
          size: Vector2(GameConfig.boatWidth, GameConfig.boatHeight),
          anchor: Anchor.center,
          priority: 20,
        );

  /// Vertical velocity, px/s. Positive is downward (screen coordinates).
  double velocityY = 0.0;

  /// True while riding the surface.
  bool onWater = true;

  /// Set once the boat has been hit; drives the death animation.
  bool dying = false;

  /// Seconds since death began.
  double deathTime = 0.0;

  /// Counts down after a well-timed tap, driving the accent ring.
  double beatGlow = 0.0;

  /// Squash/stretch amount: >0 stretches vertically (launch), <0 squashes
  /// (landing). Decays back to 0.
  double _stretch = 0.0;

  /// Gravity and impulse for the hop currently in progress.
  double _gravity = 0.0;

  double _bob = 0.0;
  double _wakeAccumulator = 0.0;
  double _spinRate = 0.0;

  /// Seconds into the current hop, and how long that hop lasts. Used to shape
  /// the forward surge; the vertical motion is pure physics.
  double _hopElapsed = 0.0;
  double _hopDuration = 1.0;

  /// Where the boat sits horizontally. Read by the spawner, since every hazard
  /// is aimed at exactly this x.
  double get restX => game.playfield.left + game.playfield.width * GameConfig.boatXFactor;

  /// Y of the boat's centre when riding the swell.
  double get restY =>
      game.ocean.surfaceYAt(position.x) - size.y / 2 + GameConfig.boatDraft * game.uiScale;

  /// Forward offset from [restX] at this point in the hop.
  ///
  /// sin(pi * t) is zero at both ends, so the boat is back on the line hazards
  /// are aimed at whenever it is at water level.
  double get _lunge {
    if (onWater || dying) return 0.0;
    final t = (_hopElapsed / _hopDuration).clamp(0.0, 1.0);
    return math.sin(math.pi * t) *
        GameConfig.hopForwardLunge *
        GameConfig.hopApex *
        game.uiScale;
  }

  @override
  Future<void> onLoad() async {
    const inset = 0.18;
    add(
      RectangleHitbox(
        size: Vector2(size.x * (1 - inset * 2), size.y * 0.5),
        position: Vector2(size.x * inset, size.y * 0.3),
      ),
    );
    position = Vector2(restX, 0);
    position.y = restY;
  }

  /// Launch. Returns false if the boat was not on the water, in which case the
  /// tap did nothing and must not be graded - punishing a player for a tap that
  /// had no effect would be unfair.
  bool hop() {
    if (dying || !onWater) return false;
    final derived = DerivedHop.forBeat(
      game.beatClock.interval,
      scale: game.uiScale,
    );
    _gravity = derived.gravity;
    velocityY = -derived.velocity;
    onWater = false;
    _stretch = 1.0;
    _hopElapsed = 0.0;
    _hopDuration = game.beatClock.interval;
    game.particles.emitWake(
      Offset(position.x, game.ocean.surfaceYAt(position.x)),
      strength: 1.4,
    );
    return true;
  }

  /// A tap that landed inside a timing window.
  void celebrate(bool isPerfect) {
    beatGlow = isPerfect ? 0.34 : 0.22;
  }

  void die() {
    if (dying) return;
    dying = true;
    deathTime = 0.0;
    onWater = false;
    velocityY = -GameConfig.hopApex * 1.6;
    _gravity = DerivedHop.forBeat(game.beatClock.interval, scale: game.uiScale).gravity * 0.5;
    // Tumble direction is arbitrary but consistent within a death.
    _spinRate = 3.4;
  }

  @override
  void update(double dt) {
    super.update(dt);

    if (beatGlow > 0) beatGlow -= dt;
    if (_stretch != 0) {
      _stretch *= math.max(0.0, 1.0 - dt * 9.0);
      if (_stretch.abs() < 0.01) _stretch = 0.0;
    }
    _bob += dt;

    if (dying) {
      _updateDying(dt);
      return;
    }

    if (onWater) {
      position.x = restX;
      position.y = restY;
      velocityY = 0.0;
      _emitIdleWake(dt);
    } else {
      _hopElapsed += dt;
      // Surge forward through the arc, so a hop reads as travelling rather
      // than as bouncing on the spot.
      position.x = restX + _lunge;
      velocityY += _gravity * dt;
      position.y += velocityY * dt;
      final rest = restY;
      // Only re-attach while descending, so the launch frame cannot instantly
      // re-ground the boat.
      if (velocityY >= 0 && position.y >= rest) {
        position
          ..x = restX
          ..y = rest;
        velocityY = 0.0;
        onWater = true;
        _stretch = -0.8;
        game.particles.emitSplash(
          Offset(position.x, rest + size.y / 2),
          count: 8,
          tint: Tints.foam,
        );
      }
    }

    _updateRotation(dt);
  }

  void _updateDying(double dt) {
    deathTime += dt;
    velocityY += _gravity * dt;
    position.y += velocityY * dt;
    angle += _spinRate * dt;
    // Sink below the waterline rather than resting on it.
    final floor = game.ocean.surfaceYAt(position.x) + size.y * 1.6;
    if (position.y > floor) {
      position.y = floor;
      velocityY = 0.0;
      _spinRate *= math.max(0.0, 1.0 - dt * 4.0);
    }
  }

  void _updateRotation(double dt) {
    final slope = game.ocean.surfaceSlopeAt(position.x);
    final target = onWater
        // Riding: match the wave's slope, plus a slow idle roll.
        ? math.atan(slope) + math.sin(_bob * 2.1) * 0.035
        // Airborne: pitch with vertical velocity, nose up on the way out.
        : (velocityY / (GameConfig.hopApex * 8)).clamp(-0.45, 0.45);
    angle += (target - angle) * math.min(1.0, dt * 12.0);
  }

  void _emitIdleWake(double dt) {
    _wakeAccumulator += dt;
    if (_wakeAccumulator < 0.09) return;
    _wakeAccumulator = 0.0;
    game.particles.emitWake(
      Offset(position.x - size.x * 0.4, game.ocean.surfaceYAt(position.x)),
      strength: 0.5,
    );
  }

  @override
  void onCollisionStart(
    Set<Vector2> intersectionPoints,
    PositionComponent other,
  ) {
    super.onCollisionStart(intersectionPoints, other);
    if (other is Obstacle) {
      game.onBoatCollision(other);
    }
  }

  @override
  void render(Canvas canvas) {
    final fade = dying
        ? math.max(0.0, 1.0 - deathTime / GameConfig.deathAnimationSeconds)
        : 1.0;
    if (fade <= 0.0) return;

    if (beatGlow > 0 && !dying) {
      final t = (beatGlow / 0.34).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset(size.x / 2, size.y / 2),
        size.x * (0.5 + (1 - t) * 0.6),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = accentA(t * 0.85),
      );
    }

    // Squash and stretch, applied around the hull's base so the boat appears to
    // push off the water rather than scale about its middle.
    canvas.save();
    final sy = 1.0 + _stretch * 0.16;
    final sx = 1.0 - _stretch * 0.10;
    canvas.translate(size.x / 2, size.y);
    canvas.scale(sx, sy);
    canvas.translate(-size.x / 2, -size.y);

    _paintBoat(canvas, fade);
    canvas.restore();
  }

  void _paintBoat(Canvas canvas, double fade) {
    final w = size.x;
    final h = size.y;
    final a = fade;

    canvas.drawRect(
      Rect.fromLTWH(w * 0.46, h * 0.04, 3, h * 0.60),
      Paint()..color = rgba(154, 111, 58, a),
    );

    final sail = Path()
      ..moveTo(w * 0.50, h * 0.04)
      ..lineTo(w * 0.50, h * 0.58)
      ..lineTo(w * 0.88, h * 0.50)
      ..close();
    canvas.drawPath(sail, Paint()..color = rgba(251, 253, 255, a));
    canvas.drawPath(
      sail,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = blackA(0.2 * a),
    );

    final hull = Path()
      ..moveTo(w * 0.02, h * 0.62)
      ..lineTo(w * 0.98, h * 0.62)
      ..lineTo(w * 0.82, h * 0.98)
      ..lineTo(w * 0.16, h * 0.98)
      ..close();
    canvas.drawPath(hull, Paint()..color = rgba(240, 201, 141, a));

    canvas.drawRect(
      Rect.fromLTWH(w * 0.05, h * 0.70, w * 0.90, 4),
      Paint()..color = rgba(154, 111, 58, a),
    );
  }
}
