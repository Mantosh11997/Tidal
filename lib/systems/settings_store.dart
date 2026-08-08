import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Player preferences and records, persisted locally.
///
/// Deliberately a plain [ChangeNotifier] over `shared_preferences` rather than
/// a state-management package: there are seven values and no backend, and the
/// dependency budget for a one-button game should stay near zero.
///
/// Every read is served from memory, so the game loop never awaits storage. If
/// persistence is unavailable the game still runs perfectly - it just forgets
/// between launches, which is the right failure mode for a score.
class SettingsStore extends ChangeNotifier {
  SettingsStore._();

  static final SettingsStore instance = SettingsStore._();

  static const String _kMusic = 'tidal.musicVolume';
  static const String _kSfx = 'tidal.sfxVolume';
  static const String _kHaptics = 'tidal.haptics';
  static const String _kBestScore = 'tidal.bestScore';
  static const String _kBestCombo = 'tidal.bestCombo';
  static const String _kGames = 'tidal.gamesPlayed';
  static const String _kSeenTutorial = 'tidal.seenTutorial';

  SharedPreferences? _prefs;
  bool _loaded = false;

  double _musicVolume = 0.6;
  double _sfxVolume = 0.8;
  bool _haptics = true;
  int _bestScore = 0;
  int _bestCombo = 0;
  int _gamesPlayed = 0;
  bool _seenTutorial = false;

  bool get isLoaded => _loaded;
  double get musicVolume => _musicVolume;
  double get sfxVolume => _sfxVolume;
  bool get haptics => _haptics;
  int get bestScore => _bestScore;
  int get bestCombo => _bestCombo;
  int get gamesPlayed => _gamesPlayed;
  bool get seenTutorial => _seenTutorial;

  bool get musicOn => _musicVolume > 0.0;
  bool get sfxOn => _sfxVolume > 0.0;

  /// Load once at startup. Never throws: a device that refuses us storage gets
  /// in-memory defaults rather than a crash on the very first screen.
  Future<void> load() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _prefs = prefs;
      _musicVolume = prefs.getDouble(_kMusic) ?? _musicVolume;
      _sfxVolume = prefs.getDouble(_kSfx) ?? _sfxVolume;
      _haptics = prefs.getBool(_kHaptics) ?? _haptics;
      _bestScore = prefs.getInt(_kBestScore) ?? 0;
      _bestCombo = prefs.getInt(_kBestCombo) ?? 0;
      _gamesPlayed = prefs.getInt(_kGames) ?? 0;
      _seenTutorial = prefs.getBool(_kSeenTutorial) ?? false;
    } catch (error, stack) {
      debugPrint('Tidal: settings unavailable, using defaults ($error)');
      debugPrintStack(stackTrace: stack, maxFrames: 4);
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  void setMusicVolume(double value) {
    _musicVolume = value.clamp(0.0, 1.0);
    _write(() => _prefs?.setDouble(_kMusic, _musicVolume));
  }

  void setSfxVolume(double value) {
    _sfxVolume = value.clamp(0.0, 1.0);
    _write(() => _prefs?.setDouble(_kSfx, _sfxVolume));
  }

  void setHaptics(bool value) {
    _haptics = value;
    _write(() => _prefs?.setBool(_kHaptics, value));
  }

  void markTutorialSeen() {
    if (_seenTutorial) return;
    _seenTutorial = true;
    _write(() => _prefs?.setBool(_kSeenTutorial, true));
  }

  /// Record a finished run. Returns true when it beat the stored best score,
  /// which is what earns the "NEW BEST!" treatment on the results screen.
  bool recordRun({required int score, required int combo}) {
    final isRecord = score > _bestScore;
    if (isRecord) _bestScore = score;
    if (combo > _bestCombo) _bestCombo = combo;
    _gamesPlayed++;
    _write(() {
      _prefs?.setInt(_kBestScore, _bestScore);
      _prefs?.setInt(_kBestCombo, _bestCombo);
      _prefs?.setInt(_kGames, _gamesPlayed);
    });
    return isRecord;
  }

  /// Apply a change in memory immediately, notify, and let the disk write
  /// happen whenever it happens. A failed write must never surface as an error
  /// in the middle of a run.
  void _write(void Function() persist) {
    notifyListeners();
    try {
      persist();
    } catch (error) {
      debugPrint('Tidal: could not persist setting ($error)');
    }
  }
}
