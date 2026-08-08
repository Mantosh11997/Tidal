import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../../game/tidal_game.dart';
import '../widgets.dart';

/// The title screen, over the live animated ocean.
///
/// The title breathes on the beat clock, which keeps running on the menu. That
/// is the cheapest possible way to promise the player what kind of game this is
/// before they have pressed anything.
class MainMenuOverlay extends StatefulWidget {
  const MainMenuOverlay({super.key, required this.game});

  final TidalGame game;

  @override
  State<MainMenuOverlay> createState() => _MainMenuOverlayState();
}

class _MainMenuOverlayState extends State<MainMenuOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  )..forward();

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final best = widget.game.settings.bestScore;
    final games = widget.game.settings.gamesPlayed;

    return TidalPanel(
      scrim: 0.32,
      blur: 2,
      child: FadeTransition(
        opacity: _entrance,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(
            CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _PulsingTitle(game: widget.game),
              const SizedBox(height: 10),
              Text(
                'RIDE THE RHYTHM. SURVIVE THE WAVE.',
                textAlign: TextAlign.center,
                style: TidalType.label.copyWith(letterSpacing: 2.4),
              ),
              const SizedBox(height: 38),
              TidalButton(
                label: 'PLAY',
                style: TidalButtonStyle.primary,
                icon: Icons.play_arrow_rounded,
                semanticHint: 'Start a run',
                onPressed: widget.game.startRun,
              ),
              const SizedBox(height: 12),
              TidalButton(
                label: 'HOW TO PLAY',
                icon: Icons.school_outlined,
                onPressed: widget.game.openHowToPlay,
              ),
              const SizedBox(height: 12),
              TidalButton(
                label: 'SETTINGS',
                icon: Icons.tune_rounded,
                onPressed: widget.game.openSettings,
              ),
              const SizedBox(height: 28),
              if (best > 0)
                Text(
                  'BEST $best   ·   $games ${games == 1 ? 'RUN' : 'RUNS'}',
                  style: TidalType.label,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "TIDAL", scaled by the beat clock's pulse.
///
/// Driven by a ticker reading [BeatClock.pulse] rather than by its own
/// animation: a second timer would drift against the music within a minute,
/// and the whole point is that everything on screen shares one clock.
class _PulsingTitle extends StatefulWidget {
  const _PulsingTitle({required this.game});

  final TidalGame game;

  @override
  State<_PulsingTitle> createState() => _PulsingTitleState();
}

class _PulsingTitleState extends State<_PulsingTitle>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => setState(() {}))..start();

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pulse = widget.game.beatClock.pulse(sharpness: 2.2);
    // Only the transform is rebuilt per frame. The Text is const, so its
    // (expensive) layout happens once instead of sixty times a second.
    return Transform.scale(
      scale: 1.0 + pulse * 0.04,
      child: const _TitleText(),
    );
  }
}

class _TitleText extends StatelessWidget {
  const _TitleText();

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        'TIDAL',
        style: TidalType.display.copyWith(
          shadows: const <Shadow>[
            Shadow(color: Color(0x8C4EE1C1), blurRadius: 26),
          ],
        ),
      ),
    );
  }
}
