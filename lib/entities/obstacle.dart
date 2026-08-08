import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/collisions.dart';
import 'package:flame/components.dart';

import '../game/game_config.dart';
import '../game/difficulty_manager.dart';
import '../game/tidal_game.dart';
import '../utils/palette.dart';

/// The three hazards, chosen so each is unmistakable in silhouette alone.
enum ObstacleKind {
  /// Jagged spike on the waterline. Hop it.
  rock,

  /// Spinning circle on the waterline. Hop it.
  whirlpool,

  /// Bar hanging over the water. Stay down and pass under it.
  barrier,
}

extension ObstacleKindX on ObstacleKind {
  /// Whether this hazard occupies the airspace instead of the waterline.
  bool get isOverhead => this == ObstacleKind.barrier;

  /// The slot this hazard satisfies.
  Slot get slot => isOverhead ? Slot.overhead : Slot.surface;
}

/// A hazard travelling toward the boat, positioned by the beat clock.
///
/// THE CENTRAL IDEA
/// ----------------
/// This component does **not** move by `x -= speed * dt`. It stores the beat it
/// spawned on and the beat it must reach the boat on, and each frame it
/// interpolates between them using the clock's continuous beat position:
///
///   progress = (clock.position - spawnBeat) / (arrivalBeat - spawnBeat)
///   x        = lerp(spawnX, boatX, progress)
///
/// Three properties fall out of that, and together they are what make Tidal a
/// rhythm game rather than a runner with music playing:
///
///   1. A hazard arrives on the boat at an exact musical instant, always.
///   2. Frame rate cannot desynchronise it - there is no accumulated error to
///      drift, because position is recomputed from the clock, not integrated.
///   3. A tempo change mid-flight re-times it correctly and automatically,
///      because its whole trajectory is expressed in beats.
///
/// [GameConfig.arrivalOffsetBeats] places arrival half a beat after a beat,
/// which is exactly when a hop launched on that beat is at its apex.
class Obstacle extends PositionComponent
    with HasGameReference<TidalGame>, CollisionCallbacks {
  Obstacle({
    required this.kind,
    required this.spawnBeat,
    required this.arrivalBeat,
    required this.spawnX,
    required this.arrivalX,
    required double scale,
  })  : _scale = scale,
        super(
          size: kind.isOverhead
              ? Vector2(GameConfig.surfaceHazardWidth * 1.5 * scale,
                  GameConfig.overheadHeight * scale)
              : Vector2(GameConfig.surfaceHazardWidth * scale,
                  GameConfig.surfaceHazardHeight * scale),
          anchor: Anchor.center,
          priority: kind == ObstacleKind.whirlpool ? 5 : 15,
        );

  final ObstacleKind kind;

  /// Clock position (in beats) when this hazard was created.
  final double spawnBeat;

  /// Clock position (in beats) at which it reaches [arrivalX].
  final double arrivalBeat;

  final double spawnX;
  final double arrivalX;

  final double _scale;

  /// Set when this hazard has already cost the player - it then drifts past
  /// harmlessly and awards nothing.
  bool consumed = false;

  /// Set once it has been scored, so it cannot be scored twice.
  bool scored = false;

  double _spin = 0.0;

  /// How far past arrival the hazard has travelled, in beats. Used to keep it
  /// moving at the same rate after it passes the boat.
  double get _progress {
    final span = arrivalBeat - spawnBeat;
    if (span <= 0) return 1.0;
    return (game.beatClock.position - spawnBeat) / span;
  }

  @override
  Future<void> onLoad() async {
    // Hitboxes are inset from the drawn shape: a rhythm game punishes you for
    // timing, and it should never also punish you for a pixel.
    const inset = GameConfig.hitboxInset;
    add(
      RectangleHitbox(
        size: Vector2(size.x * (1 - inset * 2), size.y * (1 - inset * 2)),
        position: Vector2(size.x * inset, size.y * inset),
      ),
    );
    _applyTransform();
  }

  /// Vertical placement relative to the waterline at the hazard's x.
  double _yFor(double x) {
    final surface = game.ocean.surfaceYAt(x);
    if (kind.isOverhead) {
      // Hangs above the water, bottom edge clear of the resting boat.
      return surface -
          GameConfig.overheadClearance * _scale -
          size.y / 2;
    }
    // Sits on the waterline, partly submerged so it reads as floating.
    return surface - size.y * 0.24;
  }

  void _applyTransform() {
    final x = spawnX + (arrivalX - spawnX) * _progress;
    position
      ..x = x
      ..y = _yFor(x);
  }

  @override
  void update(double dt) {
    super.update(dt);
    _spin += dt * 2.6;
    _applyTransform();

    // Score the moment it is fully behind the boat rather than when it leaves
    // the screen, so the reward lands while the near miss is still on screen.
    if (!scored && !consumed && position.x + size.x / 2 < arrivalX) {
      scored = true;
      game.onObstacleCleared(this);
    }

    if (position.x + size.x < 0) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    switch (kind) {
      case ObstacleKind.rock:
        _paintRock(canvas);
      case ObstacleKind.whirlpool:
        _paintWhirlpool(canvas);
      case ObstacleKind.barrier:
        _paintBarrier(canvas);
    }
  }

  void _paintRock(Canvas canvas) {
    final w = size.x;
    final h = size.y;

    final body = Path()
      ..moveTo(w * 0.02, h)
      ..lineTo(w * 0.44, h * 0.02)
      ..lineTo(w * 0.64, h * 0.36)
      ..lineTo(w * 0.98, h)
      ..close();
    canvas.drawPath(body, Paint()..color = Palette.rock);

    final facet = Path()
      ..moveTo(w * 0.44, h * 0.02)
      ..lineTo(w * 0.64, h * 0.36)
      ..lineTo(w * 0.38, h * 0.72)
      ..close();
    canvas.drawPath(facet, Paint()..color = Palette.rockLit);

    // Rim light along the leading edge: reads instantly against a dark sea.
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.02, h)
        ..lineTo(w * 0.44, h * 0.02),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = foamA(0.5),
    );

    _paintFoamCollar(canvas, w, h * 0.8);
  }

  void _paintWhirlpool(Canvas canvas) {
    final c = Offset(size.x / 2, size.y / 2);
    final r = size.x / 2;

    canvas.drawCircle(c, r, Paint()..color = whirlA(0.18));

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (int i = 0; i < 3; i++) {
      stroke
        ..strokeWidth = 3.0 - i * 0.5
        ..color = whirlA(0.9 - i * 0.2);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * (0.92 - i * 0.24)),
        _spin + i * 1.7,
        math.pi * 1.35,
        false,
        stroke,
      );
    }
    canvas.drawCircle(c, r * 0.15, Paint()..color = Palette.waterNear);
    _paintFoamCollar(canvas, size.x, size.y * 0.86);
  }

  /// The overhead bar. Drawn with legs reaching down toward - but never into -
  /// the safe channel at water level, so the gap you must pass through is
  /// visible rather than something you have to infer.
  void _paintBarrier(Canvas canvas) {
    final w = size.x;
    final h = size.y;

    final bar = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h * 0.30),
      const Radius.circular(8),
    );
    canvas.drawRRect(bar, Paint()..color = Palette.barrier);
    canvas.drawRRect(
      bar,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Palette.barrierLit,
    );

    // Hanging chains, stopping well above the water.
    final chain = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = barrierA(0.75);
    for (final fx in <double>[0.24, 0.5, 0.76]) {
      canvas.drawLine(
        Offset(w * fx, h * 0.30),
        Offset(w * fx, h * 0.94),
        chain,
      );
    }

    // Warning stripes on the underside: the edge you must stay below.
    final stripe = Paint()..color = barrierA(0.9);
    for (int i = 0; i < 5; i++) {
      canvas.drawRect(
        Rect.fromLTWH(w * (0.06 + i * 0.18), h * 0.30, w * 0.09, 5),
        stripe,
      );
    }
  }

  void _paintFoamCollar(Canvas canvas, double w, double y) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.x / 2, y),
        width: w * 1.08,
        height: size.y * 0.16,
      ),
      Paint()..color = foamA(0.34),
    );
  }
}
