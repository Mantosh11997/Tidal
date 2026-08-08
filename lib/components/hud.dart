import 'dart:math' as math;
import 'dart:ui'
    show
        Canvas,
        Color,
        Offset,
        Paint,
        PaintingStyle,
        Path,
        RRect,
        Radius,
        Rect,
        StrokeCap;

import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flutter/painting.dart' show FontWeight, TextStyle;

import '../config.dart';
import '../tidal_game.dart';

/// Score, high score, lives, the beat indicator, and the menu / game-over
/// screens - all drawn in code on a single top-most component.
///
/// Keeping the screens here (rather than in Flutter overlays) means resetting
/// the game is just a state change: there is no widget tree to tear down and no
/// chance of a stale overlay surviving a restart.
class Hud extends Component with HasGameReference<TidalGame> {
  Hud() : super(priority: 1000);

  static const Color _ink = Color(0xFFF2FAFF);

  final TextPaint _score = TextPaint(
    style: const TextStyle(
      color: _ink,
      fontSize: 34,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.5,
    ),
  );
  final TextPaint _small = TextPaint(
    style: TextStyle(
      color: whiteA(0.72),
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.2,
    ),
  );
  final TextPaint _title = TextPaint(
    style: const TextStyle(
      color: _ink,
      fontSize: 72,
      fontWeight: FontWeight.w900,
      letterSpacing: 10,
    ),
  );
  final TextPaint _prompt = TextPaint(
    style: const TextStyle(
      color: GameConfig.accent,
      fontSize: 20,
      fontWeight: FontWeight.w700,
      letterSpacing: 2,
    ),
  );
  final TextPaint _big = TextPaint(
    style: const TextStyle(
      color: GameConfig.danger,
      fontSize: 46,
      fontWeight: FontWeight.w900,
      letterSpacing: 4,
    ),
  );

  @override
  void render(Canvas canvas) {
    final w = game.size.x;
    final h = game.size.y;
    if (w <= 0 || h <= 0) return;

    if (game.state == GameState.playing || game.state == GameState.gameOver) {
      _renderPlayHud(canvas, w, h);
    }
    _renderBeatBar(canvas, w, h);

    switch (game.state) {
      case GameState.menu:
        _renderMenu(canvas, w, h);
        break;
      case GameState.gameOver:
        _renderGameOver(canvas, w, h);
        break;
      case GameState.playing:
        break;
    }

    _renderFlashes(canvas, w, h);
  }

  void _renderPlayHud(Canvas canvas, double w, double h) {
    _score.render(canvas, '${game.score}', Vector2(22, 22));
    _small.render(canvas, 'BEST ${game.highScore}', Vector2(24, 64));

    // Lives as little sails in the top-right.
    for (int i = 0; i < GameConfig.startingLives; i++) {
      final filled = i < game.lives;
      final x = w - 30.0 - i * 30.0;
      final sail = Path()
        ..moveTo(x, 22)
        ..lineTo(x, 48)
        ..lineTo(x - 17, 44)
        ..close();
      canvas.drawPath(
        sail,
        Paint()
          ..style = filled ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = filled ? GameConfig.accent : whiteA(0.30),
      );
    }
  }

  /// Visualises the beat grid: one dot per entry of [GameConfig.spawnPattern],
  /// with the current beat lit and swelling on the downbeat. It is also the
  /// quickest way to eyeball whether BPM sync is behaving.
  void _renderBeatBar(Canvas canvas, double w, double h) {
    const pattern = GameConfig.spawnPattern;
    final clock = game.beatClock;
    final current = clock.beat == 0 ? -1 : (clock.beat - 1) % pattern.length;
    // 1.0 right on the beat, decaying to 0 before the next one.
    final pulse = math.max(0.0, 1.0 - clock.phase * 2.6);

    const spacing = 22.0;
    final startX = w / 2 - (pattern.length - 1) * spacing / 2;
    final y = h - 34.0;

    for (int i = 0; i < pattern.length; i++) {
      final isSpawnBeat = pattern[i] == 1;
      final isCurrent = i == current;
      final r = 4.0 + (isSpawnBeat ? 1.5 : 0.0) + (isCurrent ? pulse * 4.0 : 0.0);
      canvas.drawCircle(
        Offset(startX + i * spacing, y),
        r,
        Paint()
          ..style = isSpawnBeat ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = isCurrent
              ? accentA(0.45 + pulse * 0.55)
              : whiteA(isSpawnBeat ? 0.32 : 0.22),
      );
    }

    _small.render(
      canvas,
      '${GameConfig.bpm.round()} BPM',
      Vector2(w / 2, h - 16),
      anchor: Anchor.topCenter,
    );
  }

  void _renderMenu(Canvas canvas, double w, double h) {
    _scrim(canvas, w, h, 0.35);

    // The title breathes on the beat - a free, honest BPM readout.
    final pulse = math.max(0.0, 1.0 - game.beatClock.phase * 2.2);
    final cy = h * 0.34;
    canvas.drawCircle(
      Offset(w / 2, cy + 18),
      110 + pulse * 14,
      Paint()..color = accentA(0.05 + pulse * 0.05),
    );

    _title.render(canvas, 'TIDAL', Vector2(w / 2, cy), anchor: Anchor.center);
    _small.render(
      canvas,
      'RHYTHM SURVIVAL',
      Vector2(w / 2, cy + 46),
      anchor: Anchor.center,
    );
    _prompt.render(
      canvas,
      'TAP TO START',
      Vector2(w / 2, h * 0.60),
      anchor: Anchor.center,
    );
    _small.render(
      canvas,
      'TAP OR SPACE TO HOP  -  LAND TAPS ON THE BEAT FOR BONUS POINTS',
      Vector2(w / 2, h * 0.60 + 34),
      anchor: Anchor.center,
    );
  }

  void _renderGameOver(Canvas canvas, double w, double h) {
    _scrim(canvas, w, h, 0.55);

    final cy = h * 0.34;
    _big.render(canvas, 'WRECKED', Vector2(w / 2, cy), anchor: Anchor.center);
    _score.render(
      canvas,
      'SCORE ${game.score}',
      Vector2(w / 2, cy + 56),
      anchor: Anchor.center,
    );
    _small.render(
      canvas,
      game.score >= game.highScore && game.score > 0
          ? 'NEW BEST!'
          : 'BEST ${game.highScore}',
      Vector2(w / 2, cy + 92),
      anchor: Anchor.center,
    );

    // Only invite a restart once the input lock has expired, so the prompt
    // never lies about being tappable.
    if (game.inputLock <= 0) {
      _prompt.render(
        canvas,
        'TAP TO RESTART',
        Vector2(w / 2, h * 0.62),
        anchor: Anchor.center,
      );
    }
  }

  void _renderFlashes(Canvas canvas, double w, double h) {
    final screen = Rect.fromLTWH(0, 0, w, h);
    if (game.hitFlash > 0) {
      canvas.drawRect(screen, Paint()..color = dangerA(game.hitFlash * 0.45));
    }
    if (game.beatFlash > 0) {
      // A thin accent frame rather than a full white wash - readable, but it
      // never obscures the obstacle you are about to hit.
      canvas.drawRRect(
        RRect.fromRectAndRadius(screen.deflate(4), const Radius.circular(10)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = accentA(game.beatFlash * 2.4),
      );
    }
  }

  void _scrim(Canvas canvas, double w, double h, double alpha) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()..color = blackA(alpha),
    );
  }
}
