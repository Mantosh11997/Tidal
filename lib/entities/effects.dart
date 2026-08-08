import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../game/game_config.dart';
import '../utils/palette.dart';

enum _ParticleShape { dot, streak, ring }

/// A single particle. Mutable and reused - never allocated during a run.
class _Particle {
  double x = 0, y = 0, vx = 0, vy = 0;
  double life = 0, maxLife = 1;
  double size = 2;
  double gravity = 0;
  double drag = 0;
  Rgb tint = Tints.foam;
  _ParticleShape shape = _ParticleShape.dot;

  bool get alive => life > 0;
}

/// A bounded, pooled particle system.
///
/// The pool is allocated once at [onLoad] and never grows, so a forty-minute
/// session costs exactly the same memory as the first bar and cannot trigger a
/// garbage-collection pause mid-hop. When the pool is full the oldest slot is
/// recycled rather than the emission being dropped, so the newest and most
/// relevant feedback always survives.
class ParticleField extends Component {
  ParticleField() : super(priority: 8);

  final List<_Particle> _pool = <_Particle>[];
  final math.Random _random = math.Random();
  int _cursor = 0;

  /// Live particle count, exposed for the performance overlay and for tests.
  int get liveCount => _pool.where((p) => p.alive).length;

  @override
  Future<void> onLoad() async {
    for (int i = 0; i < GameConfig.maxParticles; i++) {
      _pool.add(_Particle());
    }
  }

  _Particle _next() {
    // Prefer a dead slot; fall back to recycling the one the cursor lands on.
    for (int i = 0; i < _pool.length; i++) {
      final candidate = _pool[(_cursor + i) % _pool.length];
      if (!candidate.alive) {
        _cursor = (_cursor + i + 1) % _pool.length;
        return candidate;
      }
    }
    final recycled = _pool[_cursor];
    _cursor = (_cursor + 1) % _pool.length;
    return recycled;
  }

  double _spread(double amount) => (_random.nextDouble() * 2 - 1) * amount;

  /// Foam trailing off the hull.
  void emitWake(Offset at, {double strength = 1.0}) {
    final count = (2 * strength).round().clamp(1, 6);
    for (int i = 0; i < count; i++) {
      final p = _next();
      p
        ..x = at.dx + _spread(6)
        ..y = at.dy + _spread(3)
        ..vx = -40 - _random.nextDouble() * 60 * strength
        ..vy = -10 * strength + _spread(12)
        ..maxLife = 0.5 + _random.nextDouble() * 0.35
        ..life = p.maxLife
        ..size = 1.6 + _random.nextDouble() * 2.2 * strength
        ..gravity = 90
        ..drag = 1.6
        ..tint = Tints.foam
        ..shape = _ParticleShape.dot;
    }
  }

  /// Water thrown up on landing or impact.
  void emitSplash(Offset at, {int count = 10, Rgb tint = Tints.foam, double power = 1.0}) {
    for (int i = 0; i < count; i++) {
      final p = _next();
      final angle = -math.pi / 2 + _spread(1.1);
      final speed = (90 + _random.nextDouble() * 150) * power;
      p
        ..x = at.dx + _spread(8)
        ..y = at.dy + _spread(4)
        ..vx = math.cos(angle) * speed
        ..vy = math.sin(angle) * speed
        ..maxLife = 0.45 + _random.nextDouble() * 0.4
        ..life = p.maxLife
        ..size = 1.8 + _random.nextDouble() * 2.6
        ..gravity = 620
        ..drag = 0.6
        ..tint = tint
        ..shape = _ParticleShape.dot;
    }
  }

  /// A tight burst for a well-timed tap.
  void emitBurst(Offset at, Rgb tint, {int count = 12, double power = 1.0}) {
    for (int i = 0; i < count; i++) {
      final p = _next();
      final angle = _random.nextDouble() * math.pi * 2;
      final speed = (70 + _random.nextDouble() * 130) * power;
      p
        ..x = at.dx
        ..y = at.dy
        ..vx = math.cos(angle) * speed
        ..vy = math.sin(angle) * speed
        ..maxLife = 0.3 + _random.nextDouble() * 0.3
        ..life = p.maxLife
        ..size = 1.6 + _random.nextDouble() * 2.0
        ..gravity = 0
        ..drag = 2.4
        ..tint = tint
        ..shape = _ParticleShape.streak;
    }
  }

  /// An expanding ring - used sparingly, for combo milestones.
  void emitRing(Offset at, Rgb tint) {
    final p = _next();
    p
      ..x = at.dx
      ..y = at.dy
      ..vx = 0
      ..vy = 0
      ..maxLife = 0.5
      ..life = 0.5
      ..size = 10
      ..gravity = 0
      ..drag = 0
      ..tint = tint
      ..shape = _ParticleShape.ring;
  }

  /// Debris from a crash.
  void emitDebris(Offset at) {
    for (int i = 0; i < 22; i++) {
      final p = _next();
      final angle = _random.nextDouble() * math.pi * 2;
      final speed = 120 + _random.nextDouble() * 260;
      p
        ..x = at.dx + _spread(10)
        ..y = at.dy + _spread(10)
        ..vx = math.cos(angle) * speed
        ..vy = math.sin(angle) * speed - 90
        ..maxLife = 0.7 + _random.nextDouble() * 0.6
        ..life = p.maxLife
        ..size = 2.0 + _random.nextDouble() * 3.4
        ..gravity = 700
        ..drag = 0.5
        ..tint = i.isEven ? Tints.hull : Tints.danger
        ..shape = _ParticleShape.dot;
    }
  }

  void clear() {
    for (final p in _pool) {
      p.life = 0;
    }
  }

  @override
  void update(double dt) {
    for (final p in _pool) {
      if (!p.alive) continue;
      p.life -= dt;
      if (!p.alive) continue;
      p.vy += p.gravity * dt;
      if (p.drag > 0) {
        final damping = math.max(0.0, 1.0 - p.drag * dt);
        p.vx *= damping;
        p.vy *= damping;
      }
      p.x += p.vx * dt;
      p.y += p.vy * dt;
    }
  }

  @override
  void render(Canvas canvas) {
    // One reused Paint for the whole field: no per-particle allocation.
    final paint = Paint();
    for (final p in _pool) {
      if (!p.alive) continue;
      final t = (p.life / p.maxLife).clamp(0.0, 1.0);
      paint.color = p.tint.withAlpha(t * 0.9);
      switch (p.shape) {
        case _ParticleShape.dot:
          canvas.drawCircle(Offset(p.x, p.y), p.size * t, paint);
        case _ParticleShape.streak:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = p.size * t
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(
            Offset(p.x, p.y),
            Offset(p.x - p.vx * 0.02, p.y - p.vy * 0.02),
            paint,
          );
          paint.style = PaintingStyle.fill;
        case _ParticleShape.ring:
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 * t;
          canvas.drawCircle(Offset(p.x, p.y), p.size + (1 - t) * 70, paint);
          paint.style = PaintingStyle.fill;
      }
    }
  }
}

/// One floating score/grade label.
class _Popup {
  double x = 0, y = 0;
  double life = 0, maxLife = 1;
  double scale = 1;
  String text = '';
  Rgb tint = Tints.ink;
  Paragraph? paragraph;

  /// Alpha the cached [paragraph] was built at, quantised so the paragraph is
  /// rebuilt a handful of times per popup instead of every frame.
  int builtAlphaStep = -1;

  bool get alive => life > 0;
}

/// Floating "+250" / "PERFECT" labels above the boat.
///
/// Text layout is genuinely expensive, so each label's [Paragraph] is built
/// once and reused, and only rebuilt when its fade crosses one of eight alpha
/// steps. That turns a per-frame layout into roughly eight layouts per label.
class PopupField extends Component {
  PopupField() : super(priority: 60);

  final List<_Popup> _pool = <_Popup>[];
  int _cursor = 0;

  @override
  Future<void> onLoad() async {
    for (int i = 0; i < GameConfig.maxPopups; i++) {
      _pool.add(_Popup());
    }
  }

  void show(
    String text,
    Offset at, {
    Rgb tint = Tints.ink,
    double scale = 1.0,
    double life = 0.85,
  }) {
    _Popup? slot;
    for (int i = 0; i < _pool.length; i++) {
      final candidate = _pool[(_cursor + i) % _pool.length];
      if (!candidate.alive) {
        slot = candidate;
        _cursor = (_cursor + i + 1) % _pool.length;
        break;
      }
    }
    slot ??= _pool[_cursor = (_cursor + 1) % _pool.length];

    slot
      ..x = at.dx
      ..y = at.dy
      ..maxLife = life
      ..life = life
      ..scale = scale
      ..text = text
      ..tint = tint
      ..paragraph = null
      ..builtAlphaStep = -1;
  }

  void clear() {
    for (final p in _pool) {
      p
        ..life = 0
        ..paragraph = null;
    }
  }

  @override
  void update(double dt) {
    for (final p in _pool) {
      if (!p.alive) continue;
      p.life -= dt;
      p.y -= 46 * dt;
    }
  }

  @override
  void render(Canvas canvas) {
    for (final p in _pool) {
      if (!p.alive) continue;
      final t = (p.life / p.maxLife).clamp(0.0, 1.0);
      // Ease out: labels pop to full size quickly, then drift.
      final grow = 1.0 + (1.0 - t) * 0.15;
      final alphaStep = (t * 8).ceil().clamp(1, 8);
      if (p.paragraph == null || p.builtAlphaStep != alphaStep) {
        p.paragraph = _build(p, alphaStep / 8);
        p.builtAlphaStep = alphaStep;
      }
      final paragraph = p.paragraph!;
      canvas.save();
      canvas.translate(p.x, p.y);
      canvas.scale(p.scale * grow);
      canvas.drawParagraph(paragraph, Offset(-paragraph.width / 2, 0));
      canvas.restore();
    }
  }

  Paragraph _build(_Popup p, double alpha) {
    final builder = ParagraphBuilder(
      ParagraphStyle(
        textAlign: TextAlign.center,
        fontSize: 22,
        fontWeight: FontWeight.w800,
      ),
    )
      ..pushStyle(TextStyle(
        color: p.tint.withAlpha(alpha),
        shadows: <Shadow>[
          Shadow(color: blackA(0.5 * alpha), blurRadius: 6),
        ],
      ))
      ..addText(p.text);
    return builder.build()..layout(const ParagraphConstraints(width: 240));
  }
}
