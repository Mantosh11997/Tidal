import 'dart:math' as math;
import 'dart:ui'
    show
        Canvas,
        Color,
        Offset,
        Paint,
        PaintingStyle,
        RRect,
        Radius,
        Rect,
        StrokeCap;

import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flutter/painting.dart' show FontWeight, TextStyle;

import '../game/game_config.dart';
import '../game/game_state.dart';
import '../game/tidal_game.dart';
import '../utils/palette.dart';

/// The in-run interface: score, combo, tempo, countdown, and the screen-wide
/// feedback flashes.
///
/// Drawn on the canvas rather than as Flutter widgets, deliberately. These
/// values change on almost every frame, and a widget HUD would mean a widget
/// rebuild per frame sitting in front of the game loop. Menus, which change
/// rarely and need real touch targets, are Flutter overlays instead - each
/// layer using the tool that suits how often it changes.
///
/// Everything is positioned against [TidalGame.playfield], which already has
/// the device's safe-area insets removed, so nothing lands under a notch or a
/// gesture bar. Nothing here uses a hardcoded screen coordinate.
class Hud extends Component with HasGameReference<TidalGame> {
  Hud() : super(priority: 1000);

  late final TextPaint _scoreText = _paint(38, FontWeight.w800, Palette.ink, 1.0);
  late final TextPaint _labelText =
      _paint(13, FontWeight.w700, Palette.inkDim, 1.6);
  late final TextPaint _comboText =
      _paint(30, FontWeight.w900, Palette.accent, 0.5);
  late final TextPaint _bannerText =
      _paint(26, FontWeight.w900, Palette.ink, 5.0);
  late final TextPaint _countdownText =
      _paint(96, FontWeight.w900, Palette.ink, 4.0);

  TextPaint _paint(double size, FontWeight weight, Color color, double spacing) =>
      TextPaint(
        style: TextStyle(
          color: color,
          fontFamily: GameConfig.hudFontFamily,
          fontSize: size * game.uiScale,
          fontWeight: weight,
          letterSpacing: spacing,
        ),
      );

  @override
  void render(Canvas canvas) {
    final field = game.playfield;
    if (field.width <= 0 || field.height <= 0) return;

    if (game.state.showsHud) {
      _renderScore(canvas, field);
      _renderCombo(canvas, field);
      _renderBeatBar(canvas, field);
      _renderLevelBanner(canvas, field);
    }
    if (game.state == GameState.countdown) {
      _renderCountdown(canvas, field);
    }
    _renderFlashes(canvas);
  }

  void _renderScore(Canvas canvas, Rect field) {
    final s = game.uiScale;
    _scoreText.render(
      canvas,
      '${game.score.score}',
      Vector2(field.left + 20 * s, field.top + 14 * s),
    );
    _labelText.render(
      canvas,
      'BEST ${game.bestScoreForDisplay}',
      Vector2(field.left + 22 * s, field.top + 60 * s),
    );
  }

  void _renderCombo(Canvas canvas, Rect field) {
    final s = game.uiScale;
    final combo = game.combo.combo;
    if (combo <= 0) return;

    final right = field.right - 20 * s;
    final top = field.top + 14 * s;

    _comboText.render(
      canvas,
      'x${game.combo.multiplier}',
      Vector2(right, top),
      anchor: Anchor.topRight,
    );
    _labelText.render(
      canvas,
      '$combo COMBO',
      Vector2(right, top + 40 * s),
      anchor: Anchor.topRight,
    );

    // Meter toward the next multiplier step, so the reward is visible coming.
    final meterWidth = 96.0 * s;
    final meter = Rect.fromLTWH(right - meterWidth, top + 62 * s, meterWidth, 5 * s);
    canvas.drawRRect(
      RRect.fromRectAndRadius(meter, Radius.circular(3 * s)),
      Paint()..color = whiteA(0.16),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          meter.left,
          meter.top,
          meterWidth * game.combo.progressToNextMultiplier,
          meter.height,
        ),
        Radius.circular(3 * s),
      ),
      Paint()..color = Palette.accent,
    );
  }

  /// The tempo readout: one dot per beat of the bar, the current beat lit and
  /// swelling. It is also the fastest way to eyeball whether the clock and the
  /// visuals agree.
  void _renderBeatBar(Canvas canvas, Rect field) {
    final s = game.uiScale;
    final clock = game.beatClock;
    final pulse = clock.pulse();
    final spacing = 20.0 * s;
    final startX = field.center.dx - (GameConfig.beatsPerBar - 1) * spacing / 2;
    final y = field.bottom - 26 * s;

    for (int i = 0; i < GameConfig.beatsPerBar; i++) {
      final isCurrent = i == clock.beatInBar;
      final isDownbeat = i == 0;
      final radius = (isDownbeat ? 4.5 : 3.5) * s + (isCurrent ? pulse * 4.0 * s : 0);
      canvas.drawCircle(
        Offset(startX + i * spacing, y),
        radius,
        Paint()
          ..style = isCurrent ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = 1.5 * s
          ..color = isCurrent ? accentA(0.5 + pulse * 0.5) : whiteA(0.28),
      );
    }
  }

  void _renderLevelBanner(Canvas canvas, Rect field) {
    if (game.levelBanner <= 0) return;
    final t = (game.levelBanner / TidalGame.levelBannerSeconds).clamp(0.0, 1.0);
    // Fade in fast, hold, fade out.
    final alpha = math.min(1.0, t * 3.0) * math.min(1.0, (1 - t) * 4.0 + 0.3);
    _bannerText
        .copyWith((style) => style.copyWith(color: inkA(alpha)))
        .render(
          canvas,
          game.currentLevel.name,
          Vector2(field.center.dx, field.top + field.height * 0.22),
          anchor: Anchor.center,
        );
  }

  void _renderCountdown(Canvas canvas, Rect field) {
    final label = game.countdownLabel;
    if (label == null) return;
    // Punch on the beat: big on the beat, settling before the next.
    final pulse = game.beatClock.pulse(sharpness: 1.6);
    final scale = 0.82 + pulse * 0.4;
    final center = Vector2(field.center.dx, field.center.dy - field.height * 0.06);

    canvas.save();
    canvas.translate(center.x, center.y);
    canvas.scale(scale);
    canvas.translate(-center.x, -center.y);
    _countdownText.render(canvas, label, center, anchor: Anchor.center);
    canvas.restore();
  }

  void _renderFlashes(Canvas canvas) {
    final screen = Rect.fromLTWH(0, 0, game.size.x, game.size.y);

    if (game.hitFlash > 0) {
      canvas.drawRect(
        screen,
        Paint()..color = dangerA(game.hitFlash * 0.42),
      );
    }
    if (game.beatFlash > 0) {
      // A rim rather than a full wash: unmistakable, but it never hides the
      // hazard you are about to reach.
      canvas.drawRRect(
        RRect.fromRectAndRadius(screen.deflate(3), const Radius.circular(12)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6 * game.uiScale
          ..strokeCap = StrokeCap.round
          ..color = game.beatFlashTint.withAlpha(game.beatFlash * 2.2),
      );
    }
  }
}
