import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

import 'settings_store.dart';

/// Sound categories, so one volume slider can move a whole class of sounds.
enum SoundBus { music, gameplay, ui }

/// Centralised audio, deliberately non-authoritative.
///
/// The important architectural point: **the game clock never waits on audio.**
/// [BeatClock] advances on its own and gameplay reads it, so a missing file, a
/// device that refuses to open an audio session, or a stuttering decoder can
/// only ever cost you sound - never timing. That is why every method here is
/// fire-and-forget and swallows its errors.
///
/// The project ships with no audio assets, so [enabled] defaults to false and
/// every call is a no-op. To turn sound on:
///   1. put files in `assets/audio/` (names below),
///   2. uncomment the `assets:` block in pubspec.yaml and run `flutter pub get`,
///   3. set `AudioManager.enabled = true` in `main()`,
///   4. set each difficulty level's BPM to its track's real tempo.
class AudioManager {
  AudioManager._();

  /// Master switch. False by default because the repo has no audio assets.
  static bool enabled = false;

  static const String musicFile = 'tidal_theme.mp3';
  static const String hopFile = 'hop.wav';
  static const String perfectFile = 'perfect.wav';
  static const String crashFile = 'crash.wav';
  static const String milestoneFile = 'milestone.wav';
  static const String uiFile = 'ui_tap.wav';

  static bool _musicPlaying = false;
  static bool _musicPaused = false;

  static SettingsStore get _settings => SettingsStore.instance;

  static double _volumeFor(SoundBus bus) => switch (bus) {
        SoundBus.music => _settings.musicVolume,
        SoundBus.gameplay => _settings.sfxVolume,
        SoundBus.ui => _settings.sfxVolume,
      };

  /// Pre-decode the short sounds so the first hop of a run does not hitch.
  static Future<void> warmUp() async {
    if (!enabled) return;
    try {
      await FlameAudio.audioCache.loadAll(<String>[
        hopFile,
        perfectFile,
        crashFile,
        milestoneFile,
        uiFile,
      ]);
    } catch (error) {
      debugPrint('Tidal: audio warm-up skipped ($error)');
    }
  }

  static void hop() => _play(hopFile, SoundBus.gameplay, 0.55);
  static void perfect() => _play(perfectFile, SoundBus.gameplay, 0.8);
  static void crash() => _play(crashFile, SoundBus.gameplay, 1.0);
  static void milestone() => _play(milestoneFile, SoundBus.gameplay, 0.9);
  static void uiTap() => _play(uiFile, SoundBus.ui, 0.6);

  static void _play(String file, SoundBus bus, double gain) {
    if (!enabled) return;
    final volume = _volumeFor(bus) * gain;
    if (volume <= 0.0) return;
    // Intentionally not awaited - the caller is on the game loop. _safePlay
    // never completes with an error, so there is nothing to leave unhandled.
    _safePlay(file, volume);
  }

  static Future<void> _safePlay(String file, double volume) async {
    try {
      await FlameAudio.play(file, volume: volume);
    } catch (error) {
      debugPrint('Tidal: could not play $file ($error)');
    }
  }

  /// Start the backing track. Safe to call on every run - it will not restart
  /// music that is already playing.
  static Future<void> startMusic() async {
    if (!enabled || _musicPlaying) return;
    final volume = _volumeFor(SoundBus.music);
    if (volume <= 0.0) return;
    try {
      await FlameAudio.bgm.play(musicFile, volume: volume);
      _musicPlaying = true;
      _musicPaused = false;
    } catch (error) {
      debugPrint('Tidal: music unavailable ($error)');
    }
  }

  static Future<void> pauseMusic() async {
    if (!_musicPlaying || _musicPaused) return;
    try {
      await FlameAudio.bgm.pause();
      _musicPaused = true;
    } catch (error) {
      debugPrint('Tidal: could not pause music ($error)');
    }
  }

  static Future<void> resumeMusic() async {
    if (!_musicPlaying || !_musicPaused) return;
    try {
      await FlameAudio.bgm.resume();
      _musicPaused = false;
    } catch (error) {
      debugPrint('Tidal: could not resume music ($error)');
    }
  }

  static Future<void> stopMusic() async {
    if (!_musicPlaying) return;
    try {
      await FlameAudio.bgm.stop();
    } catch (error) {
      debugPrint('Tidal: could not stop music ($error)');
    }
    _musicPlaying = false;
    _musicPaused = false;
  }

  /// Re-apply the music volume after the player moves the slider.
  static Future<void> applyMusicVolume() async {
    if (!enabled) return;
    final volume = _volumeFor(SoundBus.music);
    try {
      if (volume <= 0.0) {
        await stopMusic();
      } else if (!_musicPlaying) {
        await startMusic();
      } else {
        await FlameAudio.bgm.audioPlayer.setVolume(volume);
      }
    } catch (error) {
      debugPrint('Tidal: could not set music volume ($error)');
    }
  }

  /// Release everything - called when the app is detached.
  static Future<void> dispose() async {
    await stopMusic();
    try {
      FlameAudio.bgm.dispose();
    } catch (error) {
      debugPrint('Tidal: audio dispose failed ($error)');
    }
  }
}
