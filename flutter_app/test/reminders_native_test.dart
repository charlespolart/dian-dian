import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Chantier 4, task 3: what the phone needs to show the scheduled reminders
// (flutter_local_notifications 23 README; spec « Contraintes »).
void main() {
  test('Android: the reminders survive a reboot, never as exact alarms', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
    expect(manifest, contains('com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver'));
    expect(manifest, contains('com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver'));
    expect(manifest, contains('android.intent.action.BOOT_COMPLETED'));
    expect(manifest, contains('android.intent.action.MY_PACKAGE_REPLACED'));
    expect(RegExp(r'uses-permission[^>]*(SCHEDULE_EXACT_ALARM|USE_EXACT_ALARM)').hasMatch(manifest), isFalse, reason: 'inexact alarms only');
  });

  test('Android: core library desugaring, as the plugin needs it', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('isCoreLibraryDesugaringEnabled = true'));
    expect(gradle, contains('coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")'));
  });

  test('iOS: the app is the notification centre\'s delegate (a tap opens it; while open, the app says what shows — nothing)', () {
    final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(delegate, contains('UNUserNotificationCenter.current().delegate'));
  });

  test('Android: a monochrome icon of its own, kept when the release shrinks the resources (its name lives only in Dart)', () {
    final icon = File('android/app/src/main/res/drawable/ic_notification.xml').readAsStringSync();
    expect(icon, contains('<vector'));
    expect(RegExp(r'fillColor="#FF[0-9A-F]{6}"').allMatches(icon).every((m) => m.group(0) == 'fillColor="#FFFFFFFF"'), isTrue, reason: 'white only');
    expect(File('android/app/src/main/res/raw/keep.xml').readAsStringSync(), contains('@drawable/ic_notification'));
  });

  test('Android: the app answers whether a second request must be explained first', () {
    final activity = File('android/app/src/main/kotlin/app/mydiandian/MainActivity.kt').readAsStringSync();
    expect(activity, contains('app.mydiandian/notifications'));
    expect(activity, contains('shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)'));
  });
}

