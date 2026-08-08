import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'audio.dart';
import 'tidal_game.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // AUDIO HOOK: flip this to true once you have added files to assets/audio/
  // and uncommented the assets block in pubspec.yaml. Every audio call is
  // guarded, so leaving it false (the default) just means silence.
  // AudioKit.enabled = true;

  runApp(const TidalApp());
}

class TidalApp extends StatelessWidget {
  const TidalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'Tidal',
      debugShowCheckedModeBanner: false,
      home: TidalScreen(),
    );
  }
}

/// Hosts the game and owns input.
///
/// Input is handled at the Flutter layer rather than with Flame's gesture
/// mixins: the game has exactly one verb ([TidalGame.handleTap]), and routing
/// tap, click and space bar into it from one place keeps the mapping obvious -
/// and keeps the game class free of input plumbing.
class TidalScreen extends StatefulWidget {
  const TidalScreen({super.key});

  @override
  State<TidalScreen> createState() => _TidalScreenState();
}

class _TidalScreenState extends State<TidalScreen> {
  // Created once and held, so a widget rebuild never restarts the game.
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
  void dispose() {
    _focusNode.dispose();
    AudioKit.stopBgm();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // KeyDownEvent only: KeyRepeatEvent would let a held key machine-gun hops.
    if (event is KeyDownEvent && _hopKeys.contains(event.logicalKey)) {
      _game.handleTap();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKey,
      child: GestureDetector(
        // opaque: the whole screen is the button, including empty sky.
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _game.handleTap(),
        child: GameWidget<TidalGame>(game: _game),
      ),
    );
  }
}
