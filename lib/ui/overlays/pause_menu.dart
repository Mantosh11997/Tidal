import 'package:flutter/material.dart';

import '../../game/tidal_game.dart';
import '../../systems/audio_manager.dart';
import '../../utils/palette.dart';
import '../widgets.dart';

/// The pause panel.
///
/// While it is up the world layer is frozen and the beat clock is stopped, so
/// hazards in flight keep their exact musical positions and the run resumes
/// where it left off rather than jumping forward.
///
/// It carries the audio and haptics controls inline. Sending the player to a
/// separate settings screen from here would mean a panel stacked on a paused
/// run, and a second freeze rule to keep the clock still underneath it.
class PauseOverlay extends StatefulWidget {
  const PauseOverlay({super.key, required this.game});

  final TidalGame game;

  @override
  State<PauseOverlay> createState() => _PauseOverlayState();
}

class _PauseOverlayState extends State<PauseOverlay> {
  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final settings = game.settings;

    return TidalPanel(
      scrim: 0.62,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('PAUSED', textAlign: TextAlign.center, style: TidalType.title),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: whiteA(0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: <Widget>[
                StatRow(label: 'SCORE', value: '${game.score.score}'),
                StatRow(label: 'COMBO', value: 'x${game.combo.multiplier}'),
                StatRow(label: 'LEVEL', value: game.currentLevel.name),
              ],
            ),
          ),
          const SizedBox(height: 22),
          TidalButton(
            label: 'RESUME',
            style: TidalButtonStyle.primary,
            icon: Icons.play_arrow_rounded,
            onPressed: game.resume,
          ),
          const SizedBox(height: 10),
          TidalButton(
            label: 'RESTART',
            icon: Icons.refresh_rounded,
            onPressed: game.startRun,
          ),
          const SizedBox(height: 10),
          TidalButton(
            label: 'HOME',
            style: TidalButtonStyle.quiet,
            icon: Icons.home_outlined,
            onPressed: game.openMenu,
          ),
          const SizedBox(height: 22),
          const Divider(color: Color(0x22FFFFFF), height: 1),
          const SizedBox(height: 14),
          TidalSlider(
            label: 'MUSIC',
            icon: Icons.music_note_rounded,
            value: settings.musicVolume,
            onChanged: (v) {
              setState(() => settings.setMusicVolume(v));
              AudioManager.applyMusicVolume();
            },
          ),
          TidalSlider(
            label: 'SOUND EFFECTS',
            icon: Icons.graphic_eq_rounded,
            value: settings.sfxVolume,
            onChanged: (v) => setState(() => settings.setSfxVolume(v)),
          ),
          TidalToggle(
            label: 'HAPTICS',
            icon: Icons.vibration_rounded,
            value: settings.haptics,
            onChanged: (v) => setState(() => settings.setHaptics(v)),
          ),
        ],
      ),
    );
  }
}
