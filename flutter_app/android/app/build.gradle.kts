import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // No Kotlin plugin here, as in Flutter 3.47.5's app template: with
    // android.builtInKotlin=false (gradle.properties) the Flutter Gradle Plugin
    // applies kotlin-android itself.
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing credentials live in android/key.properties, which is
// gitignored. When it's absent (fresh clone, CI without secrets) we fall back
// to the debug keys so `flutter run --release` still works locally.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}
val hasReleaseKeystore = keystorePropertiesFile.exists()

android {
    namespace = "app.mydiandian"
    // 37 by hand: Flutter 3.47.5 still sets 36, and flutter_local_notifications
    // 23 (the reminders) needs 37. Back to flutter.compileSdkVersion once
    // Flutter sets 37 or more. targetSdk stays Flutter's (36).
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications (the reminders, chantier 4) uses
        // java.time on every Android version.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Permanent Play Store identity — never change this.
        applicationId = "app.mydiandian"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (hasReleaseKeystore) {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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

dependencies {
    // The Android restore key (chantier 9, lot 6, case 89): Credential
    // Manager, at the versions google_sign_in_android already brings into
    // the app — nothing new in the APK. To raise with that plugin.
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    // RestoreKeyCodeTest (the JVM, no phone): ./gradlew :app:testDebugUnitTest
    testImplementation("junit:junit:4.13.2")
    // java.time for flutter_local_notifications (the reminders), the version
    // its README names for 23.x.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
