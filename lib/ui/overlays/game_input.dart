import 'package:flutter/material.dart';

import '../../game/tidal_game.dart';
import '../../utils/palette.dart';

/// The gameplay tap surface.
///
/// WHY THIS IS AN OVERLAY AND NOT A WRAPPER
/// ----------------------------------------
/// The obvious approach - wrapping the whole `GameWidget` in a `GestureDetector`
/// - makes the gameplay handler an *ancestor* of every interface button. Its
/// `onTapDown` then fires on pointer-down, before any button's `onTap` fires on
/// pointer-up, so tapping PAUSE would also hop the boat.
///
/// As a sibling overlay stacked *below* the buttons, the ordinary Stack hit
/// test solves it: hit testing walks children top-down and stops at the first
/// that accepts, so a tap that lands on a button never reaches this layer at
/// all. No flags, no suppression, no ordering hacks.
///
/// It uses `onTapDown` rather than `onTap`, which fires on touch-down instead
/// of on release. In a rhythm game that difference is the whole feel: waiting
/// for release would add the player's own press duration to every input.
class GameInputOverlay extends StatelessWidget {
  const GameInputOverlay({super.key, required this.game});

  final TidalGame game;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Play area. Tap to hop.',
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => game.handleTap(),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// The pause control, floating over the play area.
///
/// Deliberately the only interface element on screen during a run, and placed
/// in the top-right where a thumb is unlikely to be resting mid-hop.
class PauseButtonOverlay extends StatelessWidget {
  const PauseButtonOverlay({super.key, required this.game});

  final TidalGame game;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      // Align hit-tests only its child, so every tap outside the button falls
      // through to the input layer beneath.
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: const EdgeInsets.only(top: 76, right: 12),
          child: Semantics(
            button: true,
            label: 'Pause',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: game.pause,
              child: Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: blackA(0.28),
                  shape: BoxShape.circle,
                  border: Border.all(color: whiteA(0.18)),
                ),
                child: const Icon(
                  Icons.pause_rounded,
                  color: Palette.ink,
                  size: 26,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
