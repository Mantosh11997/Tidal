import 'package:flame_audio/flame_audio.dart';

/// Optional audio layer.
///
/// The game ships with no audio assets, so [enabled] is `false` and every call
/// here is a no-op. Nothing in the game awaits these futures and every call is
/// wrapped in try/catch, so a missing or malformed file can never crash a run -
/// worst case you get silence.
///
/// TO TURN AUDIO ON
/// ----------------
///  1. Drop files into `assets/audio/` (see the layout in pubspec.yaml).
///  2. Uncomment the `assets:` block in pubspec.yaml, run `flutter pub get`.
///  3. Set `AudioKit.enabled = true` (e.g. at the top of `main()`).
///  4. Set [GameConfig.bpm] to your track's real BPM so spawns land on the beat.
class AudioKit {
  AudioKit._();

  /// Master switch. Off by default because the repo has no audio assets.
  static bool enabled = false;

  /// Set once music is playing so we do not restart it on every game start.
  static bool _bgmPlaying = false;

  static const String bgmFile = 'tidal_120bpm.mp3';
  static const String hopFile = 'hop.wav';
  static const String hitFile = 'hit.wav';
  static const String beatFile = 'beat.wav';

  /// Pre-decode short sounds so the first play does not hitch.
  static Future<void> warmUp() async {
    if (!enabled) return;
    try {
      await FlameAudio.audioCache.loadAll(<String>[hopFile, hitFile, beatFile]);
    } catch (_) {
      // Missing files are fine - we just stay silent.
    }
  }

  static Future<void> _sfx(String file, {double volume = 0.6}) async {
    if (!enabled) return;
    try {
      await FlameAudio.play(file, volume: volume);
    } catch (_) {}
  }

  static void hop() => _sfx(hopFile, volume: 0.5);

  static void hit() => _sfx(hitFile, volume: 0.8);

  /// Played when a tap lands inside the on-beat window.
  static void perfect() => _sfx(beatFile, volume: 0.7);

  /// Starts the backing track. Call from `TidalGame.startGame()`.
  ///
  /// If you want frame-accurate sync, follow this with
  /// `beatClock.syncToAudio(<playhead seconds>)` - see [BeatClock.syncToAudio].
  static Future<void> startBgm() async {
    if (!enabled || _bgmPlaying) return;
    try {
      await FlameAudio.bgm.play(bgmFile, volume: 0.45);
      _bgmPlaying = true;
    } catch (_) {}
  }

  static Future<void> stopBgm() async {
    if (!_bgmPlaying) return;
    try {
      await FlameAudio.bgm.stop();
    } catch (_) {}
    _bgmPlaying = false;
  }
}
