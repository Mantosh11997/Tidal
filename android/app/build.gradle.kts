plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.tidalgame.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.tidalgame.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Signed with the debug keystore, which makes `flutter build apk
            // --release` produce something installable with no local setup.
            // Sideloading and CI artifacts work; Play Store upload does not.
            // See README "About signing" for wiring in a real keystore.
            signingConfig = signingConfigs.getByName("debug")

            // R8 is deliberately OFF, and this is a considered choice rather
            // than an oversight.
            //
            // Flutter's Dart code is AOT-compiled and untouched by R8, so the
            // only thing shrinking can reach is the small Java/Kotlin plugin
            // surface - worth a few hundred KB at most. The cost is that a
            // missing keep rule fails at *runtime*, on a device, not at build
            // time, which is precisely the kind of breakage a CI job that only
            // builds will never catch.
            //
            // proguard-rules.pro is written and ready. If you want the shrink,
            // turn the three lines below on and then actually launch the
            // resulting APK on a device before shipping it.
            //
            // isMinifyEnabled = true
            // isShrinkResources = true
            // proguardFiles(
            //     getDefaultProguardFile("proguard-android-optimize.txt"),
            //     "proguard-rules.pro",
            // )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
