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

    // The widgets' tests (chantier 12) read the app's resources under Robolectric.
    testOptions {
        unitTests.isIncludeAndroidResources = true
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
    // The widgets' summary and painter (chantier 12): org.json and the
    // Canvas need Android's classes, drawn natively (PNGs to look at).
    testImplementation("org.robolectric:robolectric:4.18.1")
    testImplementation("androidx.test:core:1.7.0")
    // java.time for flutter_local_notifications (the reminders), the version
    // its README names for 23.x.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

// The widgets' renders (chantier 12): ./gradlew :app:testDebugUnitTest
// -PwidgetRenderDir=<dir> writes each painted widget there as a PNG.
tasks.withType<Test>().configureEach {
    systemProperty("widgetRenderDir", (project.findProperty("widgetRenderDir") ?: "").toString())
    // -PwidgetPreviewDir=<dir>: the widget picker's previews (English sample),
    // to copy into res/drawable-nodpi.
    systemProperty("widgetPreviewDir", (project.findProperty("widgetPreviewDir") ?: "").toString())
    // Robolectric loads the merged manifest's receivers; the Amazon IAP SDK's
    // (from purchases_flutter) is old bytecode the JVM's verifier refuses.
    jvmArgs("-XX:+UnlockDiagnosticVMOptions", "-XX:-BytecodeVerificationRemote")
    // The widgets' summary written by the Dart tests, read by SummaryTest: a new one runs it again.
    inputs.file(rootProject.file("../test/fixtures/widget_summary_golden.json"))
}
// The unit tests package the merged assets, Flutter's included: they wait
// for Flutter's copy of them (Gradle refuses an undeclared order).
tasks.configureEach {
    val variant = Regex("package(\\w+)UnitTestForUnitTest").matchEntire(name)?.groupValues?.get(1) ?: return@configureEach
    dependsOn("copyFlutterAssets$variant")
}
