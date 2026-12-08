import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/services/ad_service.dart';
import 'package:dian_dian/widgets/zoom_stage.dart';

import 'tracker_screen_test.dart' show TrackerHarness;

// Chantier 7, task 9 (amendment 15e): the smallest phone, the text at 1.3,
// with the app's own fonts — the test font's square glyphs would overflow
// where the real ones do not. In a file of its own: the fonts loaded here
// stay loaded for every test after them.

Future<void> loadAppFonts() async {
  for (final (family, files) in [
    ('Silkscreen', ['Silkscreen-Regular.ttf', 'Silkscreen-Bold.ttf']),
    ('DotGothic16', ['DotGothic16-Regular.ttf']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AdService().disable();
    ZoomController.debugForget();
  });

  testWidgets('the smallest phone at text 1.3: every level, the bar unfolded and folded, nothing overflows', (tester) async {
    await tester.runAsync(loadAppFonts);
    tester.view.physicalSize = const Size(640, 1136);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await tester.pumpWidget(TrackerHarness(now: () => DateTime(2026, 11, 24, 12)).widget);
    for (final folded in [false, true]) {
      for (final level in ['month', 'week', 'year']) {
        await tester.tap(find.byKey(Key('zoom.level.$level')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$level, the bar ${folded ? 'folded' : 'unfolded'}');
      }
      await tester.tap(find.byIcon(folded ? Icons.chevron_right : Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
