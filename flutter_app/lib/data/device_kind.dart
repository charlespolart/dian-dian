import 'package:flutter/foundation.dart';

import '../services/orientation_policy.dart';

/// What this phone says it is to the server (`X-Device`, chantier 9, lot 5):
/// « Mes appareils » lists the devices that opened the account by their
/// kind (case 79). An iPad is an iOS device at or above the app's tablet
/// threshold. Null when it cannot be told yet (an iOS screen whose size is
/// not known): nothing is said rather than « iPhone ».
String? deviceKind({required TargetPlatform platform, required bool web, required double shortestSide}) {
  if (web) return 'web';
  return switch (platform) {
    TargetPlatform.iOS => shortestSide <= 0 ? null : (shortestSide >= tabletMinShortestSideDp ? 'ipad' : 'iphone'),
    TargetPlatform.android => 'android',
    _ => 'other',
  };
}
