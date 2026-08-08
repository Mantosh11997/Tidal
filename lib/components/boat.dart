import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';

import '../audio.dart';
import '../config.dart';
import '../tidal_game.dart';
import 'obstacle.dart';

/// The player's boat: a code-drawn hull, mast and sail.
///
/// It rides the wave surface published by [OceanBackground.surfaceYAt]. A tap
/// applies an upward impulse; gravity brings it back down until it lands on the
/// water again, at which point it re-attaches to the surface and bobs with it.
///
/// SPRITE HOOK: swap the code drawing for real art by loading a sprite in
/// [onLoad] and rendering it instead of calling [_paintBoat]:
///   late final SpriteAnimation sail;
///   @override Future<void> onLoad() async {
///     final sheet = await game.images.load('boat_sheet.png');
///     sail = SpriteAnimation.fromFrameData(
///       sheet,
///       SpriteAnimationData.sequenced(
///         amount: 4, stepTime: GameConfig.beatInterval / 4, // 1 loop per beat
///         textureSize: Vector2(64, 48),
///       ),
///     );
///   }
/// Ticking the animation at a fraction of `beatInterval` is what makes animated
/// art look like it is dancing to the track instead of running on its own timer.
class Boat extends PositionComponent
    with HasGameReference<TidalGame>, CollisionCallbacks {
  Boat() : super(size: Vector2(58, 40), anchor: Anchor.center, priority: 20);

  /// Vertical velocity in px/s. Positive is downward (screen coordinates).
  double velocityY = 0.0;

  /// True while resting on the water surface.
  bool onWater = true;

  /// Counts down after a hit; the boat cannot be hit again while positive.
  double invulnerable = 0.0;

  /// Counts down after an on-beat tap, driving the ring flash.
  double beatGlow = 0.0;

  /// Rocking phase used when idling on the water.
  double _bob = 0.0;

  @override
  Future<void> onLoad() async {
    // Hitbox is deliberately smaller than the drawn boat - forgiving collisions
    // feel fair, pixel-exact ones feel cheap.
    add(
      RectangleHitbox(
        size: Vector2(38, 22),
        position: Vector2(10, 12),
      ),
    );
    position = Vector2(
      game.size.x * GameConfig.boatXFactor,
      game.ocean.surfaceYAt(game.size.x * GameConfig.boatXFactor),
    );
  }

  /// Water level the boat's centre sits at when at rest.
  double get _restY =>
      game.ocean.surfaceYAt(position.x) - size.y / 2 + GameConfig.boatDraft;

  void hop() {
    velocityY = -GameConfig.hopVelocity;
    onWater = false;
    AudioKit.hop();
  }

  /// Called by the game when a tap landed inside the on-beat window.
  void celebrateBeat() {
    beatGlow = 0.30;
  }

  void takeHit() {
    invulnerable = GameConfig.invulnerableTime;
    // A small kick upward so the hit reads physically, not just as a flash.
    velocityY = -GameConfig.hopVelocity * 0.45;
    onWater = false;
  }

  @override
  void update(double dt) {
    super.update(dt);

    if (invulnerable > 0) invulnerable -= dt;
    if (beatGlow > 0) beatGlow -= dt;
    _bob += dt;

    // Keep the boat pinned to its share of the screen even if the window is
    // resized mid-run.
    position.x = game.size.x * GameConfig.boatXFactor;

    final rest = _restY;
    if (onWater) {
      // Glued to the swell: follow the surface exactly.
      position.y = rest;
      velocityY = 0.0;
    } else {
      velocityY += GameConfig.gravity * dt;
      position.y += velocityY * dt;
      // Landing: only re-attach while moving downward, so the launch frame
      // cannot immediately re-ground the boat.
      if (velocityY >= 0 && position.y >= rest) {
        position.y = rest;
        velocityY = 0.0;
        onWater = true;
      }
    }

    // Tilt with the swell while floating, and pitch nose-up while airborne.
    final slope = game.ocean.surfaceSlopeAt(position.x);
    final target = onWater
        ? math.atan(slope) + math.sin(_bob * 2.2) * 0.03
        : (velocityY / GameConfig.hopVelocity) * 0.35;
    // Ease toward the target so the rotation never snaps.
    angle += (target - angle) * math.min(1.0, dt * 10.0);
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
    // Invulnerability blink: skip alternate ~80ms slices.
    if (invulnerable > 0 && (invulnerable * 12).floor().isEven) {
      return;
    }

    if (beatGlow > 0) {
      final t = beatGlow / 0.30;
      canvas.drawCircle(
        Offset(size.x / 2, size.y / 2),
        size.x * (0.55 + (1 - t) * 0.55),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = accentA(t * 0.9),
      );
    }

    _paintBoat(canvas);
  }

  void _paintBoat(Canvas canvas) {
    final w = size.x;
    final h = size.y;

    // Mast.
    canvas.drawRect(
      Rect.fromLTWH(w * 0.47, h * 0.05, 3, h * 0.60),
      Paint()..color = GameConfig.hullDark,
    );

    // Sail: a triangle off the mast.
    final sail = Path()
      ..moveTo(w * 0.50, h * 0.06)
      ..lineTo(w * 0.50, h * 0.58)
      ..lineTo(w * 0.86, h * 0.52)
      ..close();
    canvas.drawPath(sail, Paint()..color = GameConfig.sail);
    canvas.drawPath(
      sail,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = blackA(0.18),
    );

    // Hull: a trapezoid with a flat deck.
    final hull = Path()
      ..moveTo(w * 0.02, h * 0.62)
      ..lineTo(w * 0.98, h * 0.62)
      ..lineTo(w * 0.80, h * 0.98)
      ..lineTo(w * 0.18, h * 0.98)
      ..close();
    canvas.drawPath(hull, Paint()..color = GameConfig.hull);

    // Waterline stripe.
    canvas.drawRect(
      Rect.fromLTWH(w * 0.06, h * 0.70, w * 0.88, 4),
      Paint()..color = GameConfig.hullDark,
    );
  }
}
