import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/device_kind.dart';

void main() {
  test('what the phone says it is, for « Mes appareils » (case 79)', () {
    expect(deviceKind(platform: TargetPlatform.iOS, web: false, shortestSide: 393), 'iphone');
    expect(deviceKind(platform: TargetPlatform.iOS, web: false, shortestSide: 744), 'ipad');
    expect(deviceKind(platform: TargetPlatform.iOS, web: false, shortestSide: 600), 'ipad', reason: "the app's tablet threshold");
    expect(deviceKind(platform: TargetPlatform.android, web: false, shortestSide: 800), 'android', reason: 'a tablet is an Android all the same');
    expect(deviceKind(platform: TargetPlatform.iOS, web: true, shortestSide: 393), 'web');
    expect(deviceKind(platform: TargetPlatform.macOS, web: false, shortestSide: 900), 'other');
  });

  test('a screen whose size is not known yet says nothing rather than « iPhone »', () {
    expect(deviceKind(platform: TargetPlatform.iOS, web: false, shortestSide: 0), isNull);
    expect(deviceKind(platform: TargetPlatform.android, web: false, shortestSide: 0), 'android');
  });
}
