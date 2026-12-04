import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android's backup rules (chantier 9, lot 5, case 88): the phone's copy of
/// the trackers follows a Google backup and a transfer to another phone —
/// the secure storage never does: what decrypts it stays on the device, and
/// a restored one makes the storage plugin fail and erase everything.
void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  String rules(String name) => File('android/app/src/main/res/xml/$name.xml').readAsStringSync();
  Iterable<String> includes(String xml) => RegExp(r'<include\s+domain="(\w+)"\s+path="([^"]+)"').allMatches(xml).map((m) => '${m[1]}:${m[2]}');

  test('the app names its rules, for Android 11 and before and for Android 12 and after', () {
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(manifest, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
    expect(manifest, isNot(contains('android:allowBackup="false"')));
  });

  test('only the copy of the trackers and the app\'s preferences are backed up — never the secure storage', () {
    const kept = ['database:.', 'sharedpref:FlutterSharedPreferences.xml'];
    final old = rules('backup_rules');
    expect(includes(old), kept);
    expect(old, isNot(contains('FlutterSecureStorage')), reason: 'not included is excluded: nothing else leaves the phone');
    expect(old, isNot(contains('<exclude')), reason: 'an include list is the whole rule');
  });

  test('the same for a backup to Google and for a transfer from phone to phone', () {
    const kept = ['database:.', 'sharedpref:FlutterSharedPreferences.xml'];
    final now = rules('data_extraction_rules');
    final cloud = RegExp(r'<cloud-backup[^>]*>([\s\S]*?)</cloud-backup>').firstMatch(now)![1]!;
    final transfer = RegExp(r'<device-transfer[^>]*>([\s\S]*?)</device-transfer>').firstMatch(now)![1]!;
    expect([includes(cloud), includes(transfer)], [kept, kept]);
    expect(now, isNot(contains('FlutterSecureStorage')));
  });
}
