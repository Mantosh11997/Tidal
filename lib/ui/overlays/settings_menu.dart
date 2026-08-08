import 'package:flutter/material.dart';

import '../../game/tidal_game.dart';
import '../../systems/audio_manager.dart';
import '../../utils/palette.dart';
import '../widgets.dart';

/// Music, sound effects and haptics, persisted immediately.
///
/// Changes apply the moment they are made rather than on a "save" button:
/// there is nothing to confirm, and a volume slider that does not move the
/// volume while you drag it is useless for setting a volume.
///
/// Reachable only from the title screen. The same three controls are repeated
/// inline on the pause menu, which avoids a settings screen stacked on top of a
/// paused run - a nesting that would either advance the beat clock underneath a
/// frozen run or need a second, special-cased freeze.
class SettingsOverlay extends StatefulWidget {
  const SettingsOverlay({super.key, required this.game});

  final TidalGame game;

  @override
  State<SettingsOverlay> createState() => _SettingsOverlayState();
}

class _SettingsOverlayState extends State<SettingsOverlay> {
  @override
  Widget build(BuildContext context) {
    final settings = widget.game.settings;

    return TidalPanel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text('SETTINGS', textAlign: TextAlign.center, style: TidalType.title),
          const SizedBox(height: 28),
          TidalSlider(
            label: 'MUSIC',
            icon: Icons.music_note_rounded,
            value: settings.musicVolume,
            onChanged: (v) {
              setState(() => settings.setMusicVolume(v));
              AudioManager.applyMusicVolume();
            },
          ),
          const SizedBox(height: 10),
          TidalSlider(
            label: 'SOUND EFFECTS',
            icon: Icons.graphic_eq_rounded,
            value: settings.sfxVolume,
            onChanged: (v) => setState(() => settings.setSfxVolume(v)),
          ),
          const SizedBox(height: 10),
          TidalToggle(
            label: 'HAPTICS',
            icon: Icons.vibration_rounded,
            description: 'Vibrate on perfect timing and on impact',
            value: settings.haptics,
            onChanged: (v) => setState(() => settings.setHaptics(v)),
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: whiteA(0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: <Widget>[
                StatRow(label: 'BEST SCORE', value: '${settings.bestScore}'),
                StatRow(label: 'BEST COMBO', value: '${settings.bestCombo}'),
                StatRow(label: 'RUNS PLAYED', value: '${settings.gamesPlayed}'),
              ],
            ),
          ),
          const SizedBox(height: 26),
          TidalButton(
            label: 'BACK',
            icon: Icons.arrow_back_rounded,
            onPressed: widget.game.openMenu,
          ),
        ],
      ),
    );
  }
}
