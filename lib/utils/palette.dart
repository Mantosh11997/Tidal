import 'dart:ui';

/// Tidal's visual identity: a deep night ocean lit by cold moonlight, with a
/// single warm hull and one electric accent reserved for rhythm feedback.
///
/// The accent is used *only* for on-beat/positive feedback and the danger red
/// *only* for hazards and failure, so colour carries a consistent meaning. No
/// gameplay information is conveyed by colour alone - hazards also differ in
/// silhouette (spike vs. spiral vs. overhead bar) and in vertical position.
class Palette {
  Palette._();

  // Sky, from zenith to horizon.
  static const Color skyTop = Color(0xFF060F22);
  static const Color skyMid = Color(0xFF12284F);
  static const Color skyBottom = Color(0xFF24567F);

  // Water, far layer to near layer.
  static const Color waterFar = Color(0xFF0E3E60);
  static const Color waterMid = Color(0xFF0B3050);
  static const Color waterNear = Color(0xFF061E36);

  static const Color foam = Color(0xFFBFE9FF);
  static const Color moon = Color(0xFFF3F8FF);

  // The boat: the only warm thing on screen, so it always reads as "you".
  static const Color hull = Color(0xFFF0C98D);
  static const Color hullDark = Color(0xFF9A6F3A);
  static const Color sail = Color(0xFFFBFDFF);

  // Hazards.
  static const Color rock = Color(0xFF2E3A46);
  static const Color rockLit = Color(0xFF566879);
  static const Color whirl = Color(0xFF6FD3E8);
  static const Color barrier = Color(0xFFB2506E);
  static const Color barrierLit = Color(0xFFE87B9C);

  // Feedback.
  static const Color accent = Color(0xFF4EE1C1);
  static const Color perfect = Color(0xFFFFD166);
  static const Color good = Color(0xFF7FE3FF);
  static const Color danger = Color(0xFFFF5A6E);

  // Interface.
  static const Color ink = Color(0xFFF2FAFF);
  static const Color inkDim = Color(0xFF93AEC4);
  static const Color panel = Color(0xFF0B1A2E);
}

/// Colour with a runtime alpha.
///
/// Deliberately not `Color.withOpacity` (deprecated on newer Flutter) nor
/// `Color.withValues` / `Color.r` (absent on older Flutter) - `fromRGBO` is
/// stable across every 3.x, which keeps this project buildable on whatever
/// stable channel you happen to be on.
Color rgba(int r, int g, int b, double a) =>
    Color.fromRGBO(r, g, b, a.clamp(0.0, 1.0));

Color whiteA(double a) => rgba(255, 255, 255, a);
Color blackA(double a) => rgba(0, 0, 0, a);
Color foamA(double a) => rgba(191, 233, 255, a);
Color accentA(double a) => rgba(78, 225, 193, a);
Color perfectA(double a) => rgba(255, 209, 102, a);
Color goodA(double a) => rgba(127, 227, 255, a);
Color dangerA(double a) => rgba(255, 90, 110, a);
Color whirlA(double a) => rgba(111, 211, 232, a);
Color barrierA(double a) => rgba(232, 123, 156, a);
Color inkA(double a) => rgba(242, 250, 255, a);

/// Linear interpolation that never returns null, unlike [Color.lerp].
Color mixColor(Color a, Color b, double t) => Color.lerp(a, b, t.clamp(0.0, 1.0))!;

/// An opaque colour stored as channels.
///
/// Effects fade thousands of times a second, and deriving a faded [Color] from
/// an existing one means either `withOpacity` (deprecated on current Flutter)
/// or `.r/.g/.b` (absent on older Flutter). Keeping the channels lets tints
/// fade with `Color.fromRGBO`, which is stable on every 3.x.
class Rgb {
  const Rgb(this.r, this.g, this.b);

  final int r;
  final int g;
  final int b;

  Color withAlpha(double a) => Color.fromRGBO(r, g, b, a.clamp(0.0, 1.0));
  Color get solid => Color.fromRGBO(r, g, b, 1.0);
}

/// Channel forms of the palette entries that effects fade.
class Tints {
  Tints._();

  static const Rgb foam = Rgb(191, 233, 255);
  static const Rgb hull = Rgb(240, 201, 141);
  static const Rgb accent = Rgb(78, 225, 193);
  static const Rgb perfect = Rgb(255, 209, 102);
  static const Rgb good = Rgb(127, 227, 255);
  static const Rgb danger = Rgb(255, 90, 110);
  static const Rgb whirl = Rgb(111, 211, 232);
  static const Rgb ink = Rgb(242, 250, 255);
}
