import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Charles, 2026-12-10: no ads for anyone, from 2.0.0 on. They earned next to
/// nothing and only gave a reason to leave in the first days; the free
/// version keeps its limits, not a banner. Nothing of the ads SDK may come
/// back without this test failing: the package, its identifiers in the
/// platform files, the consent form, the settings row and the paywall line.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('no ads SDK in the app', () {
    expect(read('pubspec.yaml'), isNot(contains('google_mobile_ads')));
    final sources = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    for (final f in sources) {
      final s = f.readAsStringSync();
      expect(s, isNot(contains('google_mobile_ads')), reason: f.path);
      expect(s, isNot(contains('ca-app-pub-')), reason: f.path);
    }
  });

  test('no ad identifier in the iPhone and Android files', () {
    final plist = read('ios/Runner/Info.plist');
    expect(plist, isNot(contains('GADApplicationIdentifier')));
    expect(plist, isNot(contains('SKAdNetworkItems')));
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, isNot(contains('com.google.android.gms.ads')));
    // The advertising ID permission, removed whatever a library would merge in.
    expect(manifest, contains('<uses-permission android:name="com.google.android.gms.permission.AD_ID" tools:node="remove"/>'));
  });

  test('no ad privacy choices in the settings, no « No ads » on the paywall', () {
    final texts = read('lib/providers/language_provider.dart');
    expect(texts, isNot(contains("'settings.adChoices'")));
    expect(texts, isNot(contains("'premium.feature.noAds'")));
    expect(read('lib/widgets/paywall_dialog.dart'), isNot(contains('noAds')));
  });
}
