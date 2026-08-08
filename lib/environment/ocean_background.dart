import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show Alignment, LinearGradient;

import '../game/game_config.dart';
import '../game/tidal_game.dart';
import '../utils/palette.dart';

/// The sea, the sky, and the sense of speed.
///
/// [surfaceYAt] is the contract the rest of the game rides on: the boat rests
/// on it, hazards bob along it, splashes are emitted at it. Because it is a
/// pure function of x and time, every component agrees on where the water is
/// on any given frame without anyone having to coordinate.
///
/// The swell breathes on the beat. Wave amplitude is modulated by the clock's
/// pulse, so the ocean itself is playing along with the music - which is the
/// cheapest and most effective way to make the whole screen feel rhythmic.
///
/// SPRITE HOOK: to use real art, load a tiling water texture in [onLoad] and
/// draw it clipped to the path built by [_wavePath]. The wave mathematics, and
/// therefore all physics and collision, stay exactly as they are.
class OceanBackground extends Component with HasGameReference<TidalGame> {
  OceanBackground() : super(priority: -100);

  double _time = 0.0;

  /// Distance the world has travelled past the boat, in pixels.
  ///
  /// Every wave layer is a function of `x + _scroll * parallax`, which is what
  /// makes the sea translate *leftward* at exactly the speed hazards approach.
  /// Deriving it from the world speed rather than from a constant means the
  /// water speeds up with the tempo automatically.
  double _scroll = 0.0;

  /// Extra swell amplitude from the beat, 0..1. Eased rather than snapped so
  /// the water swells and settles instead of twitching.
  double _beatSwell = 0.0;

  /// Cosmetic intensity, 0..1, raised by the difficulty level. Drives wave
  /// height and the storm tint - never anything the player collides with.
  double intensity = 0.0;

  double get _waterlineY =>
      game.playfield.top + game.playfield.height * GameConfig.waterlineFactor;

  @override
  void update(double dt) {
    _time += dt;
    _scroll += game.worldScrollSpeed * dt;
    final target = game.beatClock.pulse(sharpness: 3.2);
    // Attack fast, release slow: the swell lifts on the beat and eases back.
    final rate = target > _beatSwell ? 18.0 : 4.5;
    _beatSwell += (target - _beatSwell) * math.min(1.0, dt * rate);
  }

  /// Y of the water surface at horizontal position [x].
  ///
  /// Two summed sines of different wavelength, both carried leftward by
  /// [_scroll], plus a beat-driven amplitude term. Both components must drift
  /// the *same* way: a `sin(kx - wt)` term travels rightward, and mixing one in
  /// cancels the sense of travel until the boat looks like it is bobbing on the
  /// spot rather than sailing.
  double surfaceYAt(double x) {
    final s = game.uiScale;
    final amp = 1.0 + _beatSwell * 0.35 + intensity * 0.5;
    final sx = x + _scroll;
    return _waterlineY +
        10.0 * s * amp * math.sin(sx * 0.011) +
        5.0 * s * amp * math.sin(sx * 0.023 + _time * 1.1);
  }

  /// Slope of the surface, used to tilt the boat with the swell.
  double surfaceSlopeAt(double x) =>
      (surfaceYAt(x + 4.0) - surfaceYAt(x - 4.0)) / 8.0;

  /// Parallax factors: the far horizon barely moves, the near water rushes.
  /// This depth difference is most of what sells forward travel.
  static const double _farParallax = 0.28;
  static const double _midParallax = 0.58;

  double _farSurfaceYAt(double x) {
    final s = game.uiScale;
    final sx = x + _scroll * _farParallax;
    return _waterlineY -
        36.0 * s +
        14.0 * s * math.sin(sx * 0.007) +
        6.0 * s * math.sin(sx * 0.017 + _time * 0.5);
  }

  double _midSurfaceYAt(double x) {
    final s = game.uiScale;
    final sx = x + _scroll * _midParallax;
    return _waterlineY -
        16.0 * s +
        11.0 * s * math.sin(sx * 0.009) +
        4.0 * s * math.sin(sx * 0.019 + _time * 0.8);
  }

  Path _wavePath(double Function(double) yAt, double w, double h) {
    final path = Path()..moveTo(0, yAt(0));
    // 7px steps: smooth enough to read as a curve, cheap enough for mobile.
    for (double x = 7.0; x < w; x += 7.0) {
      path.lineTo(x, yAt(x));
    }
    return path
      ..lineTo(w, yAt(w))
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
  }

  @override
  void render(Canvas canvas) {
    final w = game.size.x;
    final h = game.size.y;
    if (w <= 0 || h <= 0) return;
    final screen = Rect.fromLTWH(0, 0, w, h);

    _paintSky(canvas, screen, w, h);
    _paintMoon(canvas, w, h);
    _paintStars(canvas, w, h);

    // Three water layers. The far one barely moves and the near one carries the
    // gameplay surface, which is what produces the sense of depth and speed.
    canvas.drawPath(
      _wavePath(_farSurfaceYAt, w, h),
      Paint()..color = Palette.waterFar,
    );
    canvas.drawPath(
      _wavePath(_midSurfaceYAt, w, h),
      Paint()..color = Palette.waterMid,
    );
    _paintNearWater(canvas, w, h);
    _paintFoamLine(canvas, w);
    _paintSparkle(canvas, w);
  }

  void _paintSky(Canvas canvas, Rect screen, double w, double h) {
    // The sky reddens as the difficulty climbs: a slow, readable signal that
    // the sea is turning, carried by more than colour alone (the swell grows
    // and the spray thickens at the same time).
    final storm = intensity;
    canvas.drawRect(
      screen,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            Palette.skyTop,
            mixColor(Palette.skyMid, const Color(0xFF3A1F42), storm * 0.55),
            mixColor(Palette.skyBottom, const Color(0xFF7A3B52), storm * 0.5),
          ],
          stops: const <double>[0.0, 0.55, 1.0],
        ).createShader(screen),
    );
  }

  void _paintMoon(Canvas canvas, double w, double h) {
    final s = game.uiScale;
    final cx = w * 0.79;
    final cy = h * 0.15;
    final swell = 1.0 + _beatSwell * 0.06;
    canvas.drawCircle(
      Offset(cx, cy),
      46 * s * swell,
      Paint()..color = whiteA(0.05),
    );
    canvas.drawCircle(
      Offset(cx, cy),
      26 * s * swell,
      Paint()..color = whiteA(0.93),
    );
    // Reflection column on the water.
    canvas.drawRect(
      Rect.fromLTWH(cx - 17 * s, _waterlineY - 20 * s, 34 * s, h),
      Paint()..color = whiteA(0.045),
    );
  }

  void _paintStars(Canvas canvas, double w, double h) {
    final paint = Paint();
    for (int i = 0; i < 26; i++) {
      // Deterministic pseudo-scatter: no RNG, no allocation, stable frame to
      // frame so the sky does not shimmer.
      final x = ((i * 977) % 1000) / 1000.0 * w;
      final y = ((i * 613) % 1000) / 1000.0 * h * 0.45;
      final twinkle = 0.35 + 0.3 * math.sin(_time * 1.4 + i);
      paint.color = whiteA(twinkle * (1.0 - intensity * 0.6));
      canvas.drawCircle(Offset(x, y), 1.0 + (i % 3) * 0.4, paint);
    }
  }

  void _paintNearWater(Canvas canvas, double w, double h) {
    final top = _waterlineY - 24 * game.uiScale;
    canvas.drawPath(
      _wavePath(surfaceYAt, w, h),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            mixColor(Palette.waterFar, Palette.danger, intensity * 0.12),
            Palette.waterNear,
          ],
        ).createShader(Rect.fromLTWH(0, top, w, h - top)),
    );
  }

  void _paintFoamLine(Canvas canvas, double w) {
    // The foam brightens on the beat - the clearest rhythmic cue on screen
    // outside the HUD, and it sits right where the player is already looking.
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (2.2 + _beatSwell * 1.8) * game.uiScale
      ..color = foamA(0.42 + _beatSwell * 0.35);
    final path = Path()..moveTo(0, surfaceYAt(0));
    for (double x = 7.0; x <= w; x += 7.0) {
      path.lineTo(x, surfaceYAt(x));
    }
    canvas.drawPath(path, paint);
  }

  /// Foam flecks on the near water.
  ///
  /// These are the only individually trackable features on the surface, so they
  /// carry most of the sense of speed - which is exactly why they must travel
  /// *leftward* (subtracting the scroll) at the world's own speed. Rows nearer
  /// the bottom of the screen are nearer the viewer and scroll faster.
  void _paintSparkle(Canvas canvas, double w) {
    final paint = Paint()..color = foamA(0.24);
    final s = game.uiScale;
    for (int i = 0; i < 22; i++) {
      final row = i % 5;
      final parallax = 0.75 + row * 0.16;
      final span = w + 80.0;
      final x = ((i * 113.0) - _scroll * parallax) % span - 40.0;
      if (x < -20 || x > w + 20) continue;
      final y = surfaceYAt(x) + (12.0 + row * 14.0) * s;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, y),
          width: (9.0 + row * 2.5) * s,
          height: 2.4 * s,
        ),
        paint,
      );
    }
  }
}
