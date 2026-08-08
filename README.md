# Tidal

**One tap. One beat. One mistake and you're gone.**

A one-button rhythm-survival game in Flutter + [Flame](https://flame-engine.org).

A boat rides a night ocean. Hazards arrive **on the beat**, and each beat asks
one question: tap, or don't. Rocks and whirlpools sit on the water and must be
hopped. Barriers hang above it and must be ducked by staying down. Tap in time
and you build a combo; tap off it and you lose one. One hit ends the run.

It runs with **zero image and zero audio assets** — everything is drawn in code
and every audio call is optional and guarded — so `flutter run` works on a fresh
clone. Hooks for real art and music are marked throughout.

---

## Running it

```bash
# 1. Generate the non-Android platform runners (android/ is already committed)
flutter create . --platforms=ios,web,linux,macos,windows --project-name tidal
rm -f test/widget_test.dart      # flutter create leaves a boilerplate test

# 2. Dependencies
flutter pub get

# 3. Play
flutter run                # attached Android device
flutter run -d chrome      # web
```

`android/` **is** tracked, because it carries the app label, the portrait lock,
the application ID, the splash colour and the R8 keep rules — none of which survive
being regenerated. Don't run `flutter create . --platforms=android`.

Build commands:

```bash
flutter clean
flutter pub get
flutter analyze
flutter test
flutter build apk --release          # build/app/outputs/flutter-apk/app-release.apk
flutter build appbundle --release    # build/app/outputs/bundle/release/app-release.aab
```

CI does all of the above on every push — see [Building an APK](#building-an-apk).

**Controls:** tap anywhere. On desktop, `Space` / `↑` / `Enter` hop and `Esc`
pauses.

---

## The design problem, and the fix

The first version of Tidal spawned obstacles on the beat and then moved them
with `x -= speed * dt`. That makes the rhythm **decorative**: an obstacle
created on a beat arrives at the boat at whatever moment its velocity happens to
deliver it, so "tap on the beat" corresponds to no correct action. The timing
bonus was a sticker on a game that wasn't a rhythm game.

It also had exactly one hazard type — "hop over it" — which means the optimal
strategy is to tap on every beat forever. No decision, no game.

Three changes fix both, and everything else in this codebase follows from them.

### 1. Hazards are positioned by beat, not by `dt`

An `Obstacle` stores the beat it spawned on and the beat it must reach the boat
on, and each frame interpolates between them using the clock's continuous beat
position:

```dart
progress = (clock.position - spawnBeat) / (arrivalBeat - spawnBeat)
x        = lerp(spawnX, boatX, progress)
```

Three properties fall out of that:

- a hazard arrives at the boat on an exact musical instant, always;
- frame rate cannot desynchronise it, because nothing accumulates error —
  position is *recomputed* from the clock, not integrated;
- a tempo change mid-flight re-times it correctly and automatically, because its
  whole trajectory is expressed in beats.

`test/rhythm_sync_test.dart` asserts all three, including one test that shoves
the tempo up 40% while a hazard is in the air and one that alternates 8 ms and
90 ms frames.

### 2. A hop lasts exactly one beat

Gravity and launch impulse aren't constants. They're derived at the moment of
the hop from the current beat interval — solving for an arc whose airtime is one
beat and whose apex is `hopApex` gives `g = 8·apex/T²` and `v = 4·apex/T`. So:

- a hop launched on a beat lands exactly on the next beat, which lets you hop
  continuously in time with the music;
- its apex falls on the half-beat — which is exactly where hazards are timed to
  arrive (`arrivalOffsetBeats = 0.5`);
- raising the tempo makes the boat snappier automatically, with no second table
  of per-level physics to keep in sync.

Tapping on the beat is therefore both the *musical* action and the *correct*
action. That equivalence is the whole game.

The hop also surges forward through the arc, following `sin(pi * t)` — zero at
launch, peak at the apex, zero again on landing. The shape is deliberate: the
boat is on its resting line at exactly the two moments that matter, the launch
frame (when an incoming hazard is only a few pixels away and any forward motion
would clip it) and the landing frame (when it must be back on the line hazards
are aimed at). In between it is over a hundred pixels up, where a horizontal
offset cannot touch anything.

### The sea has to move too

The boat holds a fixed x and the world travels past it, which only reads as
*sailing* if the water actually moves. `OceanBackground` carries every wave
layer by a `_scroll` distance derived from `TidalGame.worldScrollSpeed` — the
same distance, lead beats and beat interval the spawner uses — so the sea
translates at exactly the speed hazards approach, and speeds up with the tempo
on its own. Layers scroll at 0.28 / 0.58 / 1.0 of that speed for parallax, and
the foam flecks, which are the only individually trackable features on the
surface, scroll fastest of all.

One thing to watch if you edit the wave maths: `sin(kx + wt)` travels *leftward*
and `sin(kx - wt)` travels *rightward*. Mixing the two cancels the sense of
travel, and the boat starts to look like it is bouncing on the spot.

### 3. Some beats want you to hold still

Overhead barriers hang in the airspace a hop passes through. On those beats,
**not** tapping is the correct move. That is what turns a tap-as-fast-as-you-can
toy into a game where every beat is a decision.

The vertical bands are chosen so both moves are always survivable, and
`test/rhythm_sync_test.dart` asserts the geometry directly: a resting boat clears
a barrier, a hop at apex is caught by one, a hop at apex clears a surface hazard,
and a resting boat is caught by one.

---

## Architecture

```
lib/
  main.dart                     app shell, input routing, lifecycle, safe areas
  game/
    tidal_game.dart             layers, state machine, run lifecycle
    game_state.dart             GameState + Timing enums
    game_config.dart            every tuning constant in the project
    difficulty_manager.dart     the level ladder and its rhythm patterns
  systems/
    beat_clock.dart             the authoritative clock — everything reads this
    obstacle_spawner.dart       rhythm patterns -> hazards
    score_system.dart           score and run statistics
    combo_system.dart           combo, multiplier, milestones
    audio_manager.dart          optional, guarded, non-authoritative audio
    settings_store.dart         persistence for settings and records
    haptics.dart                optional tactile feedback
  entities/
    boat.dart                   the player
    obstacle.dart               rock / whirlpool / barrier
    effects.dart                pooled particles and floating score labels
  environment/
    ocean_background.dart       sky, parallax water, beat-driven swell
  ui/
    hud.dart                    canvas HUD: score, combo, tempo, countdown
    widgets.dart                shared button / panel / slider kit
    overlays/                   menu, tutorial, settings, pause, results, input
  utils/
    palette.dart                colours and channel tints
```

### Layering

```
game root
├── gameLayer          everything that shakes
│   ├── ocean          always animating — the sea is alive behind every menu
│   └── worldLayer     boat, hazards, effects; frozen when the run is frozen
└── hud                never shakes
```

Camera shake is one assignment to `gameLayer.position`. The HUD sits outside it,
because shaking the score makes it unreadable at exactly the moment the player
wants to read it.

### Pausing

Pausing freezes `worldLayer` and stops `BeatClock` — it does **not** call
`pauseEngine()`. Since hazards are positioned from beat position, stopping the
clock holds every hazard at its exact musical position and the run resumes
seamlessly, while the ocean (outside the frozen layer) keeps moving behind the
panel. Losing app focus pauses automatically.

### State

One `GameState` enum, one transition method. `TidalGame._enter` is the only place
that touches overlays, the freeze and music, so a state can never be half
applied — no `isPlaying` / `isPaused` / `isGameOver` booleans to fall out of sync.

```
menu ─┬─> howToPlay ─┐
      ├─> settings ──┤
      └──────────────┴─> countdown ─> playing ⇄ paused
                                        │
                                        └─> dying ─> results ─┬─> countdown
                                                              └─> menu
```

### Canvas vs. widgets

The HUD is drawn on the canvas: its values change every frame, and a widget HUD
would mean a widget rebuild per frame in front of the game loop. Menus are
Flutter overlays: they change rarely and need real touch targets, safe areas and
accessibility semantics. Each layer uses the tool that suits how often it
changes.

One consequence worth knowing: the gameplay tap surface is an *overlay stacked
below the buttons*, not a `GestureDetector` wrapping the `GameWidget`. As an
ancestor its `onTapDown` would fire on pointer-down, before any button's `onTap`
on pointer-up — so tapping PAUSE would also hop the boat. As a sibling below,
the ordinary Stack hit test solves it with no flags or suppression hacks.

---

## Tuning

Everything lives in `lib/game/game_config.dart` and
`lib/game/difficulty_manager.dart`. Nothing else in the codebase contains a
gameplay magic number.

| Want to change | Touch |
|---|---|
| Starting tempo | `GameConfig.baseBpm`, and each level's `bpm` |
| How forgiving timing is | `perfectWindowBeats`, `goodWindowBeats` (in *beats*, so they're equally forgiving at every tempo) |
| Reaction time | each level's `leadBeats` — a far sharper dial than tempo |
| Hop height | `hopApex` (timing is derived, so this never desyncs anything) |
| Rhythm patterns | `DifficultyManager.levels[].patterns` — one `Slot` per beat |
| How fast it gets hard | `barsPerLevel` |
| Difficulty of dying | `startingLives` (ships at 1) |

A pattern is one bar, one entry per beat:

```dart
<Slot>[_s, _r, _o, _r]   // hop, rest, hold still, rest
```

Any sequence of patterns is playable, because each beat's requirement is
independent: a hop launched on beat *N* is over by beat *N+1*.

The ladder is six authored levels and then endless tempo scaling, capped at
180 BPM — past a point, faster stops being harder and starts being unreadable.

---

## Adding real assets

Grep for `SPRITE HOOK`, `ASSET HOOK`, `MUSIC HOOK`, `AUDIO HOOK`, `FONT HOOK`.

### Sprites

1. Put art in `assets/images/` and uncomment the `assets:` block in
   `pubspec.yaml`, then `flutter pub get`.
2. Load **once**, on the game (`TidalGame.onLoad`) — not per component, or you'll
   hit the cache on every spawn.
3. Render it instead of the code drawing (`Obstacle._paintRock`, `Boat._paintBoat`,
   `OceanBackground`).

For animation, drive `stepTime` off the beat so art dances with the track:

```dart
SpriteAnimationData.sequenced(
  amount: 4,
  stepTime: GameConfig.beatInterval / 4,   // one loop per beat
  textureSize: Vector2(64, 48),
)
```

`OceanBackground.surfaceYAt(x)` stays the contract for "where the water is", so
sprites keep riding the swell without touching physics or collision.

### Audio

1. Put files in `assets/audio/` (`tidal_theme.mp3`, `hop.wav`, `perfect.wav`,
   `crash.wav`, `milestone.wav`, `ui_tap.wav`) and uncomment the `assets:` block.
2. Set `AudioManager.enabled = true` in `main()` — the line is there, commented.
3. Set each difficulty level's `bpm` to its track's real tempo.

The important architectural point: **the game clock never waits on audio.**
`BeatClock` advances on its own and gameplay reads it, so a missing file, a
device that refuses an audio session, or a stuttering decoder can only ever cost
you sound — never timing. For tight sync on a long track:

```dart
beatClock.syncToAudio(playheadSeconds, offsetSeconds: leadingSilence);
```

Note the direction of authority: the clock is corrected *to* the audio, and
gameplay always reads the clock.

### Fonts

`GameConfig.hudFontFamily` is the one place the canvas HUD's typeface is chosen
(Flame's `TextPaint` has no theme to inherit from). It ships as `null`, meaning
the platform font — Roboto on Android — which is why there's no font asset.

---

## Building an APK

`.github/workflows/build-apk.yml` runs `analyze`, `test`, then builds a release
APK **and** an App Bundle on every push to `main`/`master`/`claude/**`, on pull
requests, and on demand from the **Actions** tab. Download them from the
**Artifacts** section of the finished run.

The run number is passed as `--build-number`, so successive builds get
increasing version codes.

### About signing

Release builds are signed with the **debug keystore**, so the APK installs by
sideloading or `adb install` with no setup — but it can't go to Google Play.

For a publishable build:

1. Add a `signingConfigs` block reading from `key.properties`, per
   [Flutter's signing guide](https://docs.flutter.dev/deployment/android#signing-the-app).
2. Store the keystore (base64) and its passwords as repository secrets, and
   decode them into place in the workflow before the build steps.
3. Point `buildTypes.release.signingConfig` at it in
   `android/app/build.gradle.kts`.

### Android configuration

- **Permissions: none.** No network, no analytics, no ads. The only stored data
  is a best score, in the app's own sandbox.
- Application ID `com.tidalgame.app`, label `Tidal`.
- Portrait-locked in the manifest *and* in `main()` — a rotation mid-run would
  move the waterline under a boat that is already in the air.
- Launch screen paints the game's sky colour, so the app doesn't flash white.
- R8 shrinking is **off**, deliberately. Flutter's Dart code is AOT-compiled and
  untouched by R8, so shrinking only reaches the small plugin surface — a few
  hundred KB — while a missing keep rule fails at *runtime* on a device, which a
  build-only CI job will never catch. `android/app/proguard-rules.pro` is
  written and ready; the three lines to enable it are commented in
  `android/app/build.gradle.kts`. Turn them on only if you will launch the
  resulting APK on a real device before shipping.
- For Dart-side obfuscation use
  `flutter build apk --release --obfuscate --split-debug-info=build/symbols`,
  and keep the symbol directory — you need it to read any crash report.

---

## Tests

```bash
flutter test
```

54 tests, no display and no assets required.

- **`beat_clock_test.dart`** — the clock: beats per interval, ten-minute drift,
  catch-up after a long frame, tempo changes preserving position, timing windows
  being equally forgiving at every tempo, and the hop-arc maths (both
  analytically and by numerical integration).
- **`rhythm_sync_test.dart`** — the guarantees above: hazards arriving on their
  beat, surviving a mid-flight tempo change and a stuttering frame rate,
  arriving on the half-beat; pattern sanity; and the hazard geometry that keeps
  both moves survivable.
- **`game_flow_test.dart`** — the whole loop: countdown, tap grading, combo and
  multiplier, collision → death → results, the results input lock, pause
  freezing both clock and world, restart hygiene over six consecutive runs,
  level progression, safe-area layout across four aspect ratios, and the bounded
  particle pool.

---

## Performance notes

- **Pooled effects.** Particles and score labels are allocated once at load and
  reused; the pools never grow. A forty-minute session costs the same memory as
  the first bar.
- **No per-frame allocation in `update`.** The particle field renders with one
  reused `Paint`; tints are stored as channels rather than derived `Color`s.
- **Text layout is cached.** Floating labels build their `Paragraph` once and
  rebuild only when their fade crosses one of eight alpha steps — roughly eight
  layouts per label instead of sixty a second.
- **Bounded hazard count.** Hazards remove themselves once off-screen; the
  spawner creates at most one per beat.
- **The menu title pulses without re-laying-out text** — only a `Transform`
  rebuilds per frame; the `Text` is const.
- **Wave paths step 7 px**, smooth enough to read as a curve and cheap enough
  for a mid-range phone.

---

## Known limitations

- No audio or art assets ship with the game, so it is silent and code-drawn
  until you add them. Every hook is in place and guarded.
- Landscape is not supported. The layout scales across aspect ratios from 16:9
  to tablet, but the game is portrait-locked by design.
- The endless ladder past level 6 only raises tempo. New *pattern* material past
  that point would be the highest-value thing to add next.
