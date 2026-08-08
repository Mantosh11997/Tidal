import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'settings_store.dart';

/// Optional tactile feedback.
///
/// Every call is a no-op when the player has haptics off, and every call is
/// guarded: haptics are unsupported on desktop and on some Android devices, and
/// a missing vibrator must never be able to interrupt a run.
class Haptics {
  Haptics._();

  static bool get _enabled => SettingsStore.instance.haptics;

  /// A tap that landed in the perfect window: the smallest tick available, so
  /// it reads as confirmation rather than as an event.
  static void perfect() => _fire(HapticFeedback.selectionClick);

  /// A tap that landed in the good window.
  static void good() => _fire(HapticFeedback.lightImpact);

  /// Crossing a combo milestone.
  static void milestone() => _fire(HapticFeedback.mediumImpact);

  /// Collision. The only heavy one, so impact is unmistakable.
  static void crash() => _fire(HapticFeedback.heavyImpact);

  /// Interface button press.
  static void tap() => _fire(HapticFeedback.selectionClick);

  static void _fire(Future<void> Function() effect) {
    if (!_enabled) return;
    effect().catchError((Object error) {
      debugPrint('Tidal: haptics unavailable ($error)');
    });
  }
}
