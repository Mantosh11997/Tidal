import 'package:flutter/material.dart';

import '../../game/tidal_game.dart';
import '../../systems/score_system.dart';
import '../../utils/palette.dart';
import '../widgets.dart';

/// The results panel.
///
/// Sequenced rather than dumped on screen at once: the headline lands, then the
/// statistics stagger in, then the buttons become available. It costs about a
/// second and it is the difference between "you died" and a result worth
/// reading - which is what makes a player press RETRY.
class ResultsOverlay extends StatefulWidget {
  const ResultsOverlay({super.key, required this.game});

  final TidalGame game;

  @override
  State<ResultsOverlay> createState() => _ResultsOverlayState();
}

class _ResultsOverlayState extends State<ResultsOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  )..forward();

  late final AnimationController _record = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.game.lastRunWasRecord) {
      _record.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    _record.dispose();
    super.dispose();
  }

  /// A staggered fade+rise for one row of the panel.
  Widget _staggered(int index, Widget child) {
    final start = (index * 0.09).clamp(0.0, 0.7);
    final animation = CurvedAnimation(
      parent: _entrance,
      curve: Interval(start, (start + 0.4).clamp(0.0, 1.0), curve: Curves.easeOut),
    );
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 0.22), end: Offset.zero)
            .animate(animation),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final run = game.lastRun;
    if (run == null) return const SizedBox.shrink();

    return TidalPanel(
      scrim: 0.66,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _staggered(0, _Headline(isRecord: game.lastRunWasRecord, pulse: _record)),
          const SizedBox(height: 18),
          _staggered(
            1,
            Center(
              child: Text(
                '${run.score}',
                style: TidalType.display.copyWith(fontSize: 58, letterSpacing: 2),
              ),
            ),
          ),
          const SizedBox(height: 4),
          _staggered(
            2,
            Center(
              child: Text(
                game.lastRunWasRecord
                    ? 'NEW PERSONAL BEST'
                    : 'BEST ${game.settings.bestScore}',
                style: TidalType.label.copyWith(
                  color: game.lastRunWasRecord ? Palette.perfect : Palette.inkDim,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          _staggered(3, _StatsCard(run: run)),
          const SizedBox(height: 24),
          _staggered(
            4,
            TidalButton(
              label: 'RETRY',
              style: TidalButtonStyle.primary,
              icon: Icons.refresh_rounded,
              onPressed: game.retry,
            ),
          ),
          const SizedBox(height: 10),
          _staggered(
            5,
            TidalButton(
              label: 'HOME',
              style: TidalButtonStyle.quiet,
              icon: Icons.home_outlined,
              onPressed: game.openMenu,
            ),
          ),
        ],
      ),
    );
  }
}

class _Headline extends StatelessWidget {
  const _Headline({required this.isRecord, required this.pulse});

  final bool isRecord;
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    if (!isRecord) {
      return const Center(
        child: Text(
          'WRECKED',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 34,
            fontWeight: FontWeight.w900,
            letterSpacing: 6,
            color: Palette.danger,
          ),
        ),
      );
    }
    return Center(
      child: AnimatedBuilder(
        animation: pulse,
        builder: (context, child) => Transform.scale(
          scale: 1.0 + pulse.value * 0.06,
          child: child,
        ),
        child: const Text(
          'NEW BEST!',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            letterSpacing: 5,
            color: Palette.perfect,
            shadows: <Shadow>[
              Shadow(color: Color(0x99FFD166), blurRadius: 28),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.run});

  final RunStats run;

  static String _duration(double seconds) {
    final total = seconds.round();
    final minutes = total ~/ 60;
    final rest = total % 60;
    return minutes > 0
        ? '${minutes}m ${rest.toString().padLeft(2, '0')}s'
        : '${rest}s';
  }

  @override
  Widget build(BuildContext context) {
    final accuracy = run.accuracy;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: whiteA(0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: whiteA(0.1)),
      ),
      child: Column(
        children: <Widget>[
          StatRow(
            label: 'BEST COMBO',
            value: '${run.bestCombo}',
            highlight: run.bestCombo >= 10,
          ),
          StatRow(label: 'SURVIVED', value: _duration(run.survivedSeconds)),
          StatRow(label: 'REACHED', value: 'LEVEL ${run.level}'),
          StatRow(
            label: 'PERFECT',
            value: '${run.perfects}',
            highlight: run.perfects > 0,
          ),
          StatRow(label: 'GOOD', value: '${run.goods}'),
          StatRow(label: 'MISSED', value: '${run.misses}'),
          if (accuracy != null)
            StatRow(
              label: 'ACCURACY',
              value: '${(accuracy * 100).round()}%',
              highlight: accuracy >= 0.8,
            ),
        ],
      ),
    );
  }
}
