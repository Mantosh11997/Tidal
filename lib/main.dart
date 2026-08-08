import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game/tidal_game.dart';
import 'systems/audio_manager.dart';
import 'systems/settings_store.dart';
import 'ui/overlays/game_input.dart';
import 'ui/overlays/game_over.dart';
import 'ui/overlays/how_to_play.dart';
import 'ui/overlays/main_menu.dart';
import 'ui/overlays/pause_menu.dart';
import 'ui/overlays/settings_menu.dart';
import 'utils/palette.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Portrait only. Enforced here as well as in the Android manifest so the
  // lock holds on any platform, and because a rotation mid-run would move the
  // waterline under a boat that is already in the air.
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Edge-to-edge, with the status and navigation bars hidden but swipe-able.
  // The playfield already excludes the safe-area insets, so nothing important
  // ends up under a notch or a gesture bar.
  await SystemChrome.setEnabledSystemUIMode(
    SystemUiMode.immersiveSticky,
    overlays: <SystemUiOverlay>[],
  );

  // Preferences must be in memory before the first frame, so the title screen
  // can show a best score and the first sound honours the volume setting.
  await SettingsStore.instance.load();

  // AUDIO HOOK: flip this on once files are in assets/audio/ and the assets
  // block in pubspec.yaml is uncommented. Every audio call is guarded, so
  // leaving it false simply means silence.
  // AudioManager.enabled = true;

  runApp(const TidalApp());
}

class TidalApp extends StatelessWidget {
  const TidalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tidal',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Palette.skyTop,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Palette.accent,
          brightness: Brightness.dark,
        ),
      ),
      home: const TidalScreen(),
    );
  }
}

/// Hosts the game, forwards the device's safe-area insets into it, and keeps
/// the app lifecycle honest.
class TidalScreen extends StatefulWidget {
  const TidalScreen({super.key});

  @override
  State<TidalScreen> createState() => _TidalScreenState();
}

class _TidalScreenState extends State<TidalScreen> with WidgetsBindingObserver {
  // Built once and held: a widget rebuild must never restart the game.
  final TidalGame _game = TidalGame();
  final FocusNode _focusNode = FocusNode();

  // Not const: LogicalKeyboardKey overrides ==, which const sets disallow.
  static final Set<LogicalKeyboardKey> _hopKeys = <LogicalKeyboardKey>{
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.dispose();
    AudioManager.dispose();
    super.dispose();
  }

  /// Auto-pause when the app leaves the foreground.
  ///
  /// Without this, a phone call would return the player to a run that had kept
  /// running in their absence - or, worse, one whose clock had not, leaving the
  /// hazards on screen out of step with the music.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
        _game.handleAppPaused();
      case AppLifecycleState.resumed:
        _game.handleAppResumed();
      case AppLifecycleState.detached:
        AudioManager.dispose();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // KeyDownEvent only: KeyRepeatEvent would let a held key machine-gun hops.
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_hopKeys.contains(event.logicalKey)) {
      _game.handleTap();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _game.pause();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    // Hand the device's insets to the game so its playfield and HUD lay
    // themselves out inside the usable area on any aspect ratio.
    _game.safeArea = MediaQuery.paddingOf(context);

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKey,
      child: GameWidget<TidalGame>(
        game: _game,
        // Order matters: `input` is registered and activated before
        // `pauseButton`, so button taps never fall through to the play area.
        overlayBuilderMap: <String, Widget Function(BuildContext, TidalGame)>{
          Overlays.input: (_, game) => GameInputOverlay(game: game),
          Overlays.pauseButton: (_, game) => PauseButtonOverlay(game: game),
          Overlays.menu: (_, game) => MainMenuOverlay(game: game),
          Overlays.howToPlay: (_, game) => HowToPlayOverlay(game: game),
          Overlays.settings: (_, game) => SettingsOverlay(game: game),
          Overlays.pause: (_, game) => PauseOverlay(game: game),
          Overlays.results: (_, game) => ResultsOverlay(game: game),
        },
      ),
    );
  }
}
