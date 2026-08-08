# Tidal keeps no reflective Java/Kotlin surface of its own, so R8 needs no
# custom keep rules for app code. The rules below only protect the plugin and
# engine entry points that R8 cannot see are reachable.

# Flutter engine and embedding.
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.embedding.**

# audioplayers (used by flame_audio) resolves its platform classes by name.
-keep class xyz.luan.audioplayers.** { *; }

# Keep annotations R8 uses to reason about nullability in plugin interfaces.
-keepattributes *Annotation*
