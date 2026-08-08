import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../systems/audio_manager.dart';
import '../systems/haptics.dart';
import '../utils/palette.dart';

/// Shared type ramp. Defined once so every panel agrees, and sized in logical
/// pixels that Flutter already scales for text-size accessibility settings.
class TidalType {
  TidalType._();

  static const TextStyle display = TextStyle(
    fontSize: 64,
    fontWeight: FontWeight.w900,
    letterSpacing: 12,
    color: Palette.ink,
    height: 1.0,
  );
  static const TextStyle title = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w900,
    letterSpacing: 3,
    color: Palette.ink,
  );
  static const TextStyle heading = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w800,
    letterSpacing: 2,
    color: Palette.ink,
  );
  static const TextStyle body = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w500,
    color: Palette.inkDim,
    height: 1.45,
  );
  static const TextStyle label = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 2,
    color: Palette.inkDim,
  );
  static const TextStyle stat = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w800,
    color: Palette.ink,
  );
}

enum TidalButtonStyle { primary, secondary, quiet }

/// The one button in the interface.
///
/// Minimum height is 56 logical pixels - the platform accessibility floor for a
/// touch target - and it presses with a scale animation plus haptic and audio
/// confirmation, so a tap is acknowledged on three channels rather than one.
class TidalButton extends StatefulWidget {
  const TidalButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.style = TidalButtonStyle.secondary,
    this.icon,
    this.semanticHint,
  });

  final String label;
  final VoidCallback onPressed;
  final TidalButtonStyle style;
  final IconData? icon;
  final String? semanticHint;

  @override
  State<TidalButton> createState() => _TidalButtonState();
}

class _TidalButtonState extends State<TidalButton> {
  bool _down = false;

  void _fire() {
    Haptics.tap();
    AudioManager.uiTap();
    widget.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final isPrimary = widget.style == TidalButtonStyle.primary;
    final isQuiet = widget.style == TidalButtonStyle.quiet;

    final background = isPrimary
        ? Palette.accent
        : isQuiet
            ? Colors.transparent
            : whiteA(0.07);
    final foreground = isPrimary ? const Color(0xFF04231D) : Palette.ink;

    return Semantics(
      button: true,
      label: widget.label,
      hint: widget.semanticHint,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTap: () {
          setState(() => _down = false);
          _fire();
        },
        child: AnimatedScale(
          scale: _down ? 0.96 : 1.0,
          duration: const Duration(milliseconds: 90),
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(16),
              border: isPrimary
                  ? null
                  : Border.all(color: whiteA(isQuiet ? 0.12 : 0.18), width: 1.5),
              boxShadow: isPrimary
                  ? <BoxShadow>[
                      BoxShadow(
                        color: accentA(0.32),
                        blurRadius: 24,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (widget.icon != null) ...<Widget>[
                  Icon(widget.icon, size: 20, color: foreground),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    textAlign: TextAlign.center,
                    style: TidalType.heading.copyWith(color: foreground),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A full-screen panel over the live ocean.
///
/// The game keeps rendering behind it - the sea never freezes on a menu - so a
/// blur and a scrim keep the text readable without hiding the background
/// entirely. Content is scrollable and width-capped, so it survives both a
/// short 16:9 screen and a very tall one without any per-device special-casing.
class TidalPanel extends StatelessWidget {
  const TidalPanel({
    super.key,
    required this.child,
    this.scrim = 0.55,
    this.maxWidth = 460,
    this.blur = 6,
  });

  final Widget child;
  final double scrim;
  final double maxWidth;
  final double blur;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          color: blackA(scrim),
          child: SafeArea(
            minimum: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A labelled statistic on the results panel.
class StatRow extends StatelessWidget {
  const StatRow({
    super.key,
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: TidalType.label),
          Text(
            value,
            style: TidalType.stat.copyWith(
              color: highlight ? Palette.accent : Palette.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// A labelled slider with a value readout.
///
/// The readout matters for accessibility: the handle position alone conveys the
/// value only visually, so the percentage is always spelled out as well.
class TidalSlider extends StatelessWidget {
  const TidalSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 18, color: Palette.inkDim),
              const SizedBox(width: 8),
            ],
            Expanded(child: Text(label, style: TidalType.label)),
            Text('${(value * 100).round()}%', style: TidalType.label),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 6,
            activeTrackColor: Palette.accent,
            inactiveTrackColor: whiteA(0.14),
            thumbColor: Palette.ink,
            overlayColor: accentA(0.18),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11),
          ),
          child: Slider(
            value: value,
            onChanged: onChanged,
            semanticFormatterCallback: (v) =>
                '$label ${(v * 100).round()} percent',
          ),
        ),
      ],
    );
  }
}

/// A labelled on/off row with a large tap target across its whole width.
class TidalToggle extends StatelessWidget {
  const TidalToggle({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon,
    this.description,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final IconData? icon;
  final String? description;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          Haptics.tap();
          onChanged(!value);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: 18, color: Palette.inkDim),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(label, style: TidalType.label),
                    if (description != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          description!,
                          style: TidalType.body.copyWith(fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
              Switch(
                value: value,
                onChanged: (v) {
                  Haptics.tap();
                  onChanged(v);
                },
                activeThumbColor: Palette.ink,
                activeTrackColor: Palette.accent,
                inactiveTrackColor: whiteA(0.12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
