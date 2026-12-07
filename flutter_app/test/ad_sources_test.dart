import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nothing but the consent sequence starts the ads SDK or loads an ad', () {
    final files = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
    List<String> where(RegExp pattern) => [for (final f in files) if (pattern.hasMatch(f.readAsStringSync())) f.path.replaceAll(r'\', '/')];
    expect(where(RegExp(r'MobileAds\.instance')), ['lib/services/ad_service.dart']);
    expect(where(RegExp(r'(AdService\(\)|\badService)\s*\.init\(')), ['lib/services/ad_consent.dart']);
    expect(where(RegExp(r'BannerAd\(')), ['lib/widgets/ad_banner.dart']);
  });
}
