import 'package:flutter/material.dart';

import '../../game/difficulty_manager.dart';
import '../../game/tidal_game.dart';
import '../../utils/palette.dart';
import '../widgets.dart';

/// The tutorial: four cards and a live diagram.
///
/// It has to land in seconds, so it teaches exactly one rule per card and shows
/// the two hazard silhouettes side by side with the action each one wants. The
/// distinction between "hop it" and "duck it" is the only thing a new player
/// genuinely has to learn, so it gets the diagram rather than a paragraph.
class HowToPlayOverlay extends StatelessWidget {
  const HowToPlayOverlay({super.key, required this.game});

  final TidalGame game;

  @override
  Widget build(BuildContext context) {
    return TidalPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('HOW TO PLAY', textAlign: TextAlign.center, style: TidalType.title),
          const SizedBox(height: 24),
          const _Step(
            index: '1',
            title: 'TAP TO HOP',
            body: 'One button. Tap anywhere to lift the boat off the water for '
                'exactly one beat.',
          ),
          const _Step(
            index: '2',
            title: 'TAP ON THE BEAT',
            body: 'Hazards always arrive on the beat. Tap in time and you clear '
                'them - and score far more. Tap off the beat and you break your '
                'combo.',
          ),
          const SizedBox(height: 6),
          const _HazardDiagram(),
          const SizedBox(height: 6),
          const _Step(
            index: '3',
            title: 'READ THE WATER',
            body: 'Rocks and whirlpools sit on the surface: hop them. The pink '
                'barrier hangs above it: stay down and pass underneath.',
          ),
          const _Step(
            index: '4',
            title: 'ONE MISTAKE',
            body: 'One hit ends the run. The sea speeds up every eight bars, so '
                'survive as long as your timing holds.',
          ),
          const SizedBox(height: 24),
          TidalButton(
            label: 'PLAY',
            style: TidalButtonStyle.primary,
            icon: Icons.play_arrow_rounded,
            onPressed: () {
              game.settings.markTutorialSeen();
              game.startRun();
            },
          ),
          const SizedBox(height: 12),
          TidalButton(
            label: 'BACK',
            style: TidalButtonStyle.quiet,
            onPressed: game.openMenu,
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.index, required this.title, required this.body});

  final String index;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accentA(0.16),
              shape: BoxShape.circle,
              border: Border.all(color: accentA(0.55)),
            ),
            child: Text(
              index,
              style: TidalType.label.copyWith(color: Palette.accent),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: TidalType.heading),
                const SizedBox(height: 4),
                Text(body, style: TidalType.body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The two hazard classes, drawn with the same shapes the game uses so the
/// silhouette the player learns here is the silhouette they will see.
class _HazardDiagram extends StatelessWidget {
  const _HazardDiagram();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: <Widget>[
        Expanded(
          child: _HazardCard(
            slot: Slot.surface,
            caption: 'ON THE WATER',
            action: 'TAP',
          ),
        ),
        SizedBox(width: 12),
        Expanded(
          child: _HazardCard(
            slot: Slot.overhead,
            caption: 'ABOVE THE WATER',
            action: "DON'T TAP",
          ),
        ),
      ],
    );
  }
}

class _HazardCard extends StatelessWidget {
  const _HazardCard({
    required this.slot,
    required this.caption,
    required this.action,
  });

  final Slot slot;
  final String caption;
  final String action;

  @override
  Widget build(BuildContext context) {
    final isSurface = slot == Slot.surface;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: whiteA(0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: whiteA(0.12)),
      ),
      child: Column(
        children: <Widget>[
          SizedBox(
            height: 74,
            width: double.infinity,
            child: CustomPaint(painter: _HazardPainter(isSurface: isSurface)),
          ),
          const SizedBox(height: 10),
          Text(caption, textAlign: TextAlign.center, style: TidalType.label),
          const SizedBox(height: 6),
          Text(
            action,
            textAlign: TextAlign.center,
            style: TidalType.heading.copyWith(
              color: isSurface ? Palette.accent : Palette.barrierLit,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}

class _HazardPainter extends CustomPainter {
  const _HazardPainter({required this.isSurface});

  final bool isSurface;

  @override
  void paint(Canvas canvas, Size size) {
    final waterY = size.height * 0.78;
    final cx = size.width / 2;

    // Waterline.
    canvas.drawLine(
      Offset(0, waterY),
      Offset(size.width, waterY),
      Paint()
        ..color = foamA(0.5)
        ..strokeWidth = 2,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, waterY, size.width, size.height - waterY),
      Paint()..color = Palette.waterNear,
    );

    if (isSurface) {
      // Rock on the water, and the arc of a hop clearing it.
      final rock = Path()
        ..moveTo(cx - 16, waterY)
        ..lineTo(cx, waterY - 26)
        ..lineTo(cx + 16, waterY)
        ..close();
      canvas.drawPath(rock, Paint()..color = Palette.rockLit);
      _drawArc(canvas, cx, waterY, peak: waterY - 52, color: Palette.accent);
    } else {
      // Barrier overhead, and a flat path along the water beneath it.
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - 30, waterY - 54, 60, 13),
          const Radius.circular(5),
        ),
        Paint()..color = Palette.barrier,
      );
      for (final dx in <double>[-16, 0, 16]) {
        canvas.drawLine(
          Offset(cx + dx, waterY - 41),
          Offset(cx + dx, waterY - 26),
          Paint()
            ..color = barrierA(0.7)
            ..strokeWidth = 2,
        );
      }
      canvas.drawLine(
        Offset(cx - 34, waterY - 6),
        Offset(cx + 34, waterY - 6),
        Paint()
          ..color = Palette.accent
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }

    // The boat, always at the left, as it is in the game.
    final boat = Path()
      ..moveTo(cx - 44, waterY - 9)
      ..lineTo(cx - 24, waterY - 9)
      ..lineTo(cx - 28, waterY)
      ..lineTo(cx - 40, waterY)
      ..close();
    canvas.drawPath(boat, Paint()..color = Palette.hull);
  }

  void _drawArc(
    Canvas canvas,
    double cx,
    double waterY, {
    required double peak,
    required Color color,
  }) {
    final path = Path()
      ..moveTo(cx - 40, waterY - 6)
      ..quadraticBezierTo(cx, peak - 14, cx + 40, waterY - 6);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_HazardPainter oldDelegate) =>
      oldDelegate.isSurface != isSurface;
}
