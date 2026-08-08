import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tidal/entities/obstacle.dart';
import 'package:tidal/game/tidal_game.dart';
import 'package:tidal/systems/settings_store.dart';

/// Boots a game the way the real app does - size it, load it, mount the tree -
/// without pulling in a test-only package that has to be kept version-locked to
/// Flame. This is the sequence `flame_test`'s `testWithGame` performs.
Future<TidalGame> bootGame({
  Vector2? size,
  math.Random? random,
}) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  await SettingsStore.instance.load();

  final game = TidalGame(random: random);
  // In the real app these builders come from the GameWidget. Headless, there
  // is no widget tree, so register stubs - Flame asserts on activating an
  // overlay it has no builder for, and the state machine drives all of them.
  for (final name in <String>[
    Overlays.input,
    Overlays.pauseButton,
    Overlays.menu,
    Overlays.howToPlay,
    Overlays.settings,
    Overlays.pause,
    Overlays.results,
  ]) {
    game.overlays.addEntry(name, (_, __) => const SizedBox.shrink());
  }
  game.onGameResize(size ?? Vector2(400, 800));
  // ignore: invalid_use_of_internal_member
  await game.load();
  // ignore: invalid_use_of_internal_member
  game.mount();
  game.update(0);
  return game;
}

/// Steps the game forward by [seconds] in fixed frames.
///
/// The `await game.ready()` inside the loop matters: Flame mounts components
/// asynchronously (a component's `onLoad` has to finish first), so a batch of
/// synchronous `update` calls would never let anything added mid-run join the
/// tree. The real loop yields between frames; this mirrors that.
Future<void> tick(
  TidalGame game,
  double seconds, {
  double dt = 1 / 60,
}) async {
  final frames = (seconds / dt).round();
  for (int i = 0; i < frames; i++) {
    game.update(dt);
    await game.ready();
  }
}

/// Steps forward until the beat clock reaches [targetBeat], in fine steps so
/// the overshoot past the target is small enough to assert against.
Future<void> tickToBeat(
  TidalGame game,
  double targetBeat, {
  double dt = 1 / 240,
}) async {
  var guard = 0;
  while (game.beatClock.position < targetBeat) {
    game.update(dt);
    await game.ready();
    if (++guard > 200000) {
      fail('clock never reached beat $targetBeat');
    }
  }
}

/// Steps forward until a hazard exists, or fails.
///
/// Which beat the first hazard lands on depends on the pattern the spawner
/// rolled for that bar, so tests must not assume a fixed beat.
Future<Obstacle> tickUntilHazard(TidalGame game, {double dt = 1 / 240}) async {
  var guard = 0;
  while (true) {
    final hazards = game.worldLayer.children.whereType<Obstacle>();
    if (hazards.isNotEmpty) return hazards.first;
    game.update(dt);
    await game.ready();
    if (++guard > 100000) fail('no hazard ever spawned');
  }
}

/// Steps forward while culling hazards, so a run survives indefinitely.
///
/// Used by tests about progression and cleanup rather than about play: driving
/// a run for thirty bars otherwise means writing a bot that plays the game
/// correctly, which would test the bot as much as the game.
Future<void> tickInvincible(
  TidalGame game,
  double toBeat, {
  double dt = 1 / 120,
}) async {
  var guard = 0;
  while (game.beatClock.position < toBeat) {
    game.update(dt);
    for (final hazard in game.worldLayer.children.whereType<Obstacle>().toList()) {
      hazard.removeFromParent();
    }
    await game.ready();
    if (++guard > 200000) fail('clock never reached beat $toBeat');
  }
}

/// Runs the whole render tree onto a throwaway canvas, so painting code is
/// actually executed rather than merely compiled.
void renderOnce(TidalGame game) {
  final recorder = PictureRecorder();
  game.render(Canvas(recorder));
  recorder.endRecording().dispose();
}

/// A test that boots a game, runs [body], and tears it down.
void gameTest(String name, Future<void> Function(TidalGame game) body) {
  test(name, () async {
    final game = await bootGame();
    try {
      await body(game);
    } finally {
      game.onRemove();
    }
  });
}
