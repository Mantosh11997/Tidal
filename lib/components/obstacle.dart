import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';

import '../config.dart';
import '../tidal_game.dart';

enum ObstacleKind { rock, whirlpool }

/// A hazard scrolling in from the right edge, drawn in code.
///
/// Rocks are triangles half-submerged in the swell; whirlpools are spiral
/// circles centred on the waterline. Both bob with the wave, which is what
/// makes them look like they belong to the same ocean as the boat.
///
/// SPRITE HOOK: load art once on the game (not per obstacle - that would hit
/// the cache on every spawn) and draw it in [render] instead of [_paintRock] /
/// [_paintWhirlpool]:
///   // in TidalGame.onLoad():
///   rockSprite = await Sprite.load('rock.png');
///   // here:
///   game.rockSprite.render(canvas, size: size);
class Obstacle extends PositionComponent
    with HasGameReference<TidalGame>, CollisionCallbacks {
  Obstacle({
    required this.kind,
    required this.speed,
    required double spawnX,
  }) : super(
          size: kind == ObstacleKind.rock ? Vector2(46, 56) : Vector2(60, 60),
          anchor: Anchor.center,
          priority: kind == ObstacleKind.rock ? 15 : 5,
        ) {
    position = Vector2(spawnX, 0);
  }

  final ObstacleKind kind;

  /// Leftward scroll speed in px/s, fixed at spawn time so obstacles already on
  /// screen keep a constant, readable pace when difficulty ramps up.
  final double speed;

  /// Set when this obstacle has cost the player a life - it then scrolls off
  /// harmlessly and awards no point.
  bool consumed = false;

  double _spin = 0.0;

  /// How far the obstacle's centre sits relative to the waterline.
  double get _yOffset =>
      kind == ObstacleKind.rock ? -size.y * 0.22 : size.y * 0.10;

  @override
  Future<void> onLoad() async {
    if (kind == ObstacleKind.rock) {
      // Inset box roughly matching the triangle's upper mass.
      add(RectangleHitbox(size: Vector2(26, 34), position: Vector2(10, 6)));
    } else {
      add(CircleHitbox(radius: size.x * 0.38, position: Vector2(size.x * 0.12, size.y * 0.12)));
    }
    position.y = game.ocean.surfaceYAt(position.x) + _yOffset;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _spin += dt * 2.4;
    position.x -= speed * dt;
    // Ride the swell.
    position.y = game.ocean.surfaceYAt(position.x) + _yOffset;

    // Anchor is centre, so the right edge is x + size.x / 2.
    if (position.x + size.x / 2 < 0) {
      if (!consumed) game.onObstacleCleared();
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    if (kind == ObstacleKind.rock) {
      _paintRock(canvas);
    } else {
      _paintWhirlpool(canvas);
    }
  }

  void _paintRock(Canvas canvas) {
    final w = size.x;
    final h = size.y;

    final body = Path()
      ..moveTo(w * 0.04, h)
      ..lineTo(w * 0.46, h * 0.04)
      ..lineTo(w * 0.66, h * 0.38)
      ..lineTo(w * 0.98, h)
      ..close();
    canvas.drawPath(body, Paint()..color = GameConfig.rock);

    // Lit facet.
    final facet = Path()
      ..moveTo(w * 0.46, h * 0.04)
      ..lineTo(w * 0.66, h * 0.38)
      ..lineTo(w * 0.40, h * 0.70)
      ..close();
    canvas.drawPath(facet, Paint()..color = GameConfig.rockLight);

    // Foam collar where the rock meets the water.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, h * 0.78),
        width: w * 1.05,
        height: h * 0.18,
      ),
      Paint()..color = foamA(0.35),
    );
  }

  void _paintWhirlpool(Canvas canvas) {
    final c = Offset(size.x / 2, size.y / 2);
    final r = size.x / 2;

    canvas.drawCircle(c, r, Paint()..color = whirlA(0.16));

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    // Three arcs at decreasing radius, rotating - reads as a spiral in motion.
    for (int i = 0; i < 3; i++) {
      final radius = r * (0.92 - i * 0.24);
      stroke.color = whirlA(0.85 - i * 0.18);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: radius),
        _spin + i * 1.7,
        math.pi * 1.35,
        false,
        stroke,
      );
    }

    canvas.drawCircle(c, r * 0.16, Paint()..color = GameConfig.waterNear);
  }
}
