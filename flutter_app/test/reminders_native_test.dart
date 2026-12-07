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

  test('iOS: the app is the notification centre\'s delegate (a tap opens it, a reminder shows while it is open)', () {
    final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(delegate, contains('UNUserNotificationCenter.current().delegate'));
  });
}
