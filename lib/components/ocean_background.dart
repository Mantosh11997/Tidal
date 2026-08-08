import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show LinearGradient, Alignment;

import '../config.dart';
import '../tidal_game.dart';

/// Sky gradient + two animated sine-wave water layers, all drawn in code.
///
/// [surfaceYAt] is the contract other components use to "sit on the water":
/// the boat rests on it, obstacles bob along it. Because it is a pure function
/// of x and the component's internal time, everyone agrees on where the water
/// is on any given frame.
///
/// SPRITE HOOK: to replace this with real art, load a tiling water texture in
/// [onLoad] and draw it clipped to the wave [Path] built in [_wavePath] - the
/// wave maths stays exactly the same.
///   late final Sprite waterTexture;
///   @override Future<void> onLoad() async {
///     waterTexture = await Sprite.load('water_tile.png');
///   }
class OceanBackground extends Component with HasGameReference<TidalGame> {
  OceanBackground() : super(priority: -100);

  double _time = 0.0;

  /// Resting waterline as a fraction of screen height.
  static const double baselineFactor = 0.62;

  @override
  void update(double dt) {
    _time += dt;
  }

  /// Y coordinate of the water surface at horizontal position [x].
  ///
  /// Two summed sines at different wavelengths and drift speeds, which reads as
  /// a swell rather than a single mechanical ripple. Pass [t] to sample the
  /// surface at another moment in time; defaults to now.
  double surfaceYAt(double x, [double? t]) {
    final time = t ?? _time;
    final base = game.size.y * baselineFactor;
    return base +
        10.0 * math.sin(x * 0.011 + time * 1.6) +
        5.0 * math.sin(x * 0.023 - time * 2.3);
  }

  /// Slope of the surface at [x], used to tilt the boat with the swell.
  double surfaceSlopeAt(double x) =>
      (surfaceYAt(x + 4.0) - surfaceYAt(x - 4.0)) / 8.0;

  /// The distant, slower parallax layer.
  double _farSurfaceYAt(double x) {
    final base = game.size.y * baselineFactor - 34.0;
    return base +
        14.0 * math.sin(x * 0.007 + _time * 0.9) +
        6.0 * math.sin(x * 0.017 + _time * 1.3);
  }

  Path _wavePath(double Function(double) yAt, double w, double h) {
    final path = Path()..moveTo(0, yAt(0));
    // 6px steps: smooth enough to read as a curve, cheap enough for mobile.
    for (double x = 6.0; x < w; x += 6.0) {
      path.lineTo(x, yAt(x));
    }
    path
      ..lineTo(w, yAt(w))
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    return path;
  }

  @override
  void render(Canvas canvas) {
    final w = game.size.x;
    final h = game.size.y;
    if (w <= 0 || h <= 0) return;
    final screen = Rect.fromLTWH(0, 0, w, h);

    // Sky.
    canvas.drawRect(
      screen,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            GameConfig.skyTop,
            GameConfig.skyMid,
            GameConfig.skyBottom,
          ],
          stops: <double>[0.0, 0.55, 1.0],
        ).createShader(screen),
    );

    // Moon + its reflection column, a cheap sense of place.
    final moonX = w * 0.78;
    final moonY = h * 0.16;
    canvas.drawCircle(Offset(moonX, moonY), 26, Paint()..color = whiteA(0.92));
    canvas.drawCircle(Offset(moonX, moonY), 44, Paint()..color = whiteA(0.06));
    canvas.drawRect(
      Rect.fromLTWH(moonX - 16, h * baselineFactor, 32, h),
      Paint()..color = whiteA(0.05),
    );

    // Far water layer (parallax).
    final farPath = _wavePath(_farSurfaceYAt, w, h);
    canvas.drawPath(farPath, Paint()..color = GameConfig.waterFar);

    // Near water layer - this is the surface everything else rides on.
    final nearPath = _wavePath(surfaceYAt, w, h);
    canvas.drawPath(
      nearPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[GameConfig.waterFar, GameConfig.waterNear],
        ).createShader(Rect.fromLTWH(0, h * baselineFactor - 20, w, h * 0.5)),
    );

    // Foam highlight along the near surface.
    final foamPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = foamA(0.55);
    final foamLine = Path()..moveTo(0, surfaceYAt(0));
    for (double x = 6.0; x <= w; x += 6.0) {
      foamLine.lineTo(x, surfaceYAt(x));
    }
    canvas.drawPath(foamLine, foamPaint);

    // Sparkles drifting on the swell.
    final sparkle = Paint()..color = foamA(0.28);
    for (int i = 0; i < 14; i++) {
      final x = ((i * 137.0) + _time * 22.0) % (w + 60.0) - 30.0;
      if (x < 0 || x > w) continue;
      final y = surfaceYAt(x) + 14.0 + (i % 5) * 13.0;
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 12, height: 2.5), sparkle);
    }
  }
}
