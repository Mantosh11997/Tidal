# Tidal

A 2D rhythm-survival game in Flutter + [Flame](https://flame-engine.org).

A boat rides an animated sine-wave ocean on the left third of the screen.
Obstacles spawn **on the beat** and scroll in from the right. One tap (or the
space bar) hops the boat. Land your taps on the beat for bonus points.

**It runs with zero art and zero audio assets.** Everything on screen is drawn
in code with `Canvas`, and every audio call is optional and guarded, so
`flutter run` works on a fresh clone. Hooks for real sprites and music are
marked throughout — see [Adding real assets](#adding-real-assets).

---

## Running it

```bash
# 1. Generate the platform runners (this repo ships lib/ + pubspec.yaml only)
flutter create . --platforms=android,ios,web,linux,macos,windows

# 2. Dependencies
flutter pub get

# 3. Play
flutter run            # attached device
flutter run -d chrome  # web
flutter run -d macos   # or linux / windows
```

`flutter create .` is only needed once, and it does not touch `lib/` or
overwrite `pubspec.yaml`. It does drop a boilerplate `test/widget_test.dart`
(the counter-app test) that has nothing to do with this project — delete it.
The generated platform folders are gitignored by default; drop those lines from
`.gitignore` if you'd rather commit them.

Verified against Flutter 3.44.9 / Dart 3.12.2, resolving Flame 1.38.0 and
flame_audio 2.12.2: `flutter analyze` clean, all tests green, `flutter build web`
succeeds, and the game plays in a browser with tap and keyboard input.

Tests:

```bash
flutter test
```

`test/beat_clock_test.dart` covers the timing core — beats per interval,
long-run drift, catch-up after a long frame, and tap-window measurement.
`test/game_smoke_test.dart` boots a real game and steps a real loop through
spawning, scoring, collisions, game over, the input lock and a clean restart,
rendering each screen onto a throwaway canvas along the way. Neither needs a
display or any assets.

---

## Building an APK

`.github/workflows/build-apk.yml` builds an installable Android APK on every
push to `main`/`master`/`claude/**`, on pull requests, and on demand from the
**Actions** tab (*Build APK* → *Run workflow*). Download it from the
**Artifacts** section of the finished run — the job summary shows its size and
the commit it came from.

The workflow runs `flutter create . --platforms=android` before building,
because this repo tracks `lib/` and `pubspec.yaml` only. That means CI builds
from the same starting point a fresh clone gets, but it also means anything you
customise under `android/` locally would be overwritten on the next run. It
gates the build on `flutter analyze` and `flutter test`, and passes the run
number as `--build-number` so successive APKs have increasing version codes.

Locally, once you have the Android SDK and `flutter create . --platforms=android`:

```bash
flutter build apk --release                 # one universal APK
flutter build apk --release --split-per-abi  # smaller, one per architecture
# -> build/app/outputs/flutter-apk/app-release.apk
```

### About signing

The Flutter Android template signs release builds with the **debug keystore**
(`signingConfig = signingConfigs.getByName("debug")`). The APK installs fine by
sideloading or `adb install`, which is all you need for testing — but it cannot
be published to Google Play, and the application ID is the template default
`com.example.tidal`.

For a publishable build you need `android/` under version control so the app ID,
icon, label and signing config are yours rather than regenerated each run:

1. Remove `android/` from `.gitignore`, run `flutter create . --platforms=android
   --org com.yourdomain`, and commit the result.
2. Add a `signingConfigs` block reading from `key.properties`, per
   [Flutter's signing guide](https://docs.flutter.dev/deployment/android#signing-the-app).
3. Store the keystore (base64) and its passwords as repository secrets, and
   decode them into place in the workflow before `flutter build apk`.
4. Drop the *Generate the Android runner* step from the workflow, since
   `android/` is now committed.

**Controls:** tap / click anywhere, or `Space` / `↑` / `Enter` on desktop.
One verb, in every state: start, hop, restart.

---

## How the BPM sync works

This is the part worth reading. There is exactly **one clock** in the game —
`lib/beat_clock.dart` — and everything rhythmic is a function of it. Nothing
else measures time for itself, which is why the spawner, the HUD pulse and the
tap bonus can never drift apart from each other.

`BeatClock.update(dt)` adds `dt` to an accumulator and, each time it passes one
beat interval (`60 / bpm` seconds), **subtracts exactly one interval** and fires
`onBeat(beatIndex)`:

```dart
_accumulator += dt;
while (_accumulator >= interval) {
  _accumulator -= interval;
  _beat++;
  onBeat(_beat);
}
```

Two details do the real work:

- **Subtract, don't zero.** Zeroing the accumulator throws away the remainder
  every beat, so the beat grid slides late by up to a frame each time and drifts
  audibly within a minute. Subtracting keeps beat *N* at *N × interval* forever.
- **`while`, not `if`.** If a frame is longer than a beat — a hitch, or the app
  returning from the background — the clock catches up in that frame instead of
  silently dropping beats and shifting the whole grid.

Everything downstream reads off it:

| Consumer | Reads | Effect |
|---|---|---|
| `ObstacleSpawner` | `onBeat(beat)` | `spawnPattern[(beat - 1) % length]` decides spawn vs. rest |
| `TidalGame._hop()` | `offsetFromNearestBeat` | tap within `beatWindow` → bonus points + flash |
| `Hud` | `beat`, `phase` | beat-grid dots and the title's pulse |

The spawner **never** measures time itself — it only acts inside `onBeat`. The
level is a function of the beat index, not of wall time, so when you add music
the level is already locked to it.

---

## Changing the BPM

One constant, in `lib/config.dart`:

```dart
static const double bpm = 120.0;
```

The beat interval, spawn cadence, HUD pulse and bonus window all derive from it.
The looping spawn pattern lives right below — one entry per beat, `1` spawns,
`0` rests:

```dart
static const List<int> spawnPattern = <int>[1, 0, 1, 1, 0];
```

Any length works; it loops. Higher BPM means beats arrive faster, so if you push
past ~160 you'll likely want more `0`s in the pattern, or a lower
`baseScrollSpeed`, to keep gaps hoppable. Hop airtime is
`2 × hopVelocity / gravity` ≈ 0.75s at the defaults, which is your budget for
how tightly obstacles can be packed.

Difficulty ramps over `difficultyRampSeconds` (45s): scroll speed climbs from
240 to 440 px/s, and rest beats gain up to a 40% chance of spawning too — dense,
but still on the grid. `minSpawnGap` is the floor that stops two obstacles from
stacking.

---

## Adding real assets

Everything currently drawn with `Canvas` has a marked hook. Grep for
`SPRITE HOOK`, `ASSET HOOK`, `MUSIC HOOK`, and `AUDIO HOOK`.

### Sprites

1. Put art in `assets/images/` and uncomment the `assets:` block in
   `pubspec.yaml`, then `flutter pub get`.
2. Load **once**, on the game (`TidalGame.onLoad`) — not per component, or
   you'll hit the cache on every obstacle spawn:

   ```dart
   // in TidalGame
   late final Sprite rockSprite;

   @override
   Future<void> onLoad() async {
     rockSprite = await Sprite.load('rock.png');
     // ...
   }
   ```

3. Render it instead of the code drawing — e.g. in `Obstacle.render`, replace
   `_paintRock(canvas)` with `game.rockSprite.render(canvas, size: size);`.

For animation, drive `stepTime` off the beat so the art dances with the track
instead of running on its own timer:

```dart
boatAnimation = SpriteAnimation.fromFrameData(
  await images.load('boat_sheet.png'),
  SpriteAnimationData.sequenced(
    amount: 4,
    stepTime: GameConfig.beatInterval / 4, // one full loop per beat
    textureSize: Vector2(64, 48),
  ),
);
```

The wave maths is independent of the art: `OceanBackground.surfaceYAt(x)` stays
the contract for "where the water is", so sprites can keep riding the swell
without touching physics or collisions.

### Audio

1. Put files in `assets/audio/` (`tidal_120bpm.mp3`, `hop.wav`, `hit.wav`,
   `beat.wav`) and uncomment the `assets:` block.
2. Set `AudioKit.enabled = true` in `main()` — the line is already there,
   commented.
3. Set `GameConfig.bpm` to the track's real BPM.

`lib/audio.dart` wraps `FlameAudio.play` / `FlameAudio.bgm.play` in try/catch and
short-circuits when disabled, so a missing or unplayable file is silence, never
a crash. Nothing awaits those futures on the game loop.

For tight sync on a long track, re-align the clock to the audio playhead after
starting the music:

```dart
beatClock.syncToAudio(playheadSeconds, offsetSeconds: leadingSilence);
```

`offsetSeconds` compensates for silence at the head of the file — set it so beat
1 lands on the track's first downbeat.

---

## Layout

```
lib/
  main.dart                       app shell; owns tap + keyboard input
  tidal_game.dart                 FlameGame, state machine, run lifecycle
  beat_clock.dart                 the metronome everything reads from
  config.dart                     all tuning constants + palette
  audio.dart                      optional, guarded audio
  components/
    ocean_background.dart         gradient sky + two sine-wave water layers
    boat.dart                     player; hop physics, rides surfaceYAt
    obstacle.dart                 rock (triangle) / whirlpool (circle)
    obstacle_spawner.dart         beat -> obstacles
    hud.dart                      score, lives, beat grid, menu, game over
test/
  beat_clock_test.dart          timing guarantees of the metronome
  game_smoke_test.dart          drives a real game loop end to end
```

### Design notes

- **Flat tree, screen space.** No camera movement, so wave maths, hitboxes and
  HUD share one coordinate system.
- **Clean resets.** Ocean, clock, spawner and HUD are added once in `onLoad` and
  never removed. Only the boat and obstacles are per-run, so `startGame()`
  removes exactly those and zeroes the run counters — a restart can't inherit
  obstacles, score or beat phase from the previous attempt.
- **Menus are drawn, not overlaid.** The menu and game-over screens are painted
  by `Hud` based on game state, so there is no widget tree to tear down and no
  way to leave a stale overlay behind.
- **One hit per obstacle.** A collision marks the obstacle `consumed` *and*
  starts a 1.2s invulnerability window on the boat, so overlapping hitboxes in a
  single frame cost one life, not three.
- **Forgiving hitboxes.** Both boat and obstacle hitboxes are inset from the
  drawn shapes. Generous collisions feel fair; pixel-exact ones feel cheap.
- **Input at the Flutter layer.** The game exposes one verb,
  `TidalGame.handleTap()`; `main.dart` routes tap, click and key presses into
  it. Key handling is `KeyDownEvent`-only so a held key can't machine-gun hops.
