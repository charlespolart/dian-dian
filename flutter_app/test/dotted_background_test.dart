import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/dotted_background.dart';

void main() {
  // The native launch screens draw the same grid centred on the screen, with
  // a dot at the centre: Flutter's grid must have one there too, whatever the
  // screen size, or the dots jump by half a step when the first frame lands.
  PaintPattern dotAt(double x, double y) =>
      paints..something((method, args) => method == #drawCircle && args[0] == Offset(x, y) && args[1] == 1.7);

  for (final size in const [Size(393, 852), Size(430, 932), Size(375, 812), Size(1032, 1376)]) {
    testWidgets('a dot sits at the centre of a ${size.width.toInt()}×${size.height.toInt()} screen, and the grid grows from it', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const DottedBackground(child: SizedBox.expand()));
      final paint = tester.renderObject(find.byType(CustomPaint));
      final cx = size.width / 2, cy = size.height / 2;
      expect(paint, dotAt(cx, cy));
      expect(paint, dotAt(cx - 20, cy + 20));
      expect(paint, dotAt(cx + 20, cy - 20));
      expect(paint, isNot(dotAt(cx + 16, cy)));
    });
  }

  // Between the old paper and the mockups' (Charles, 2026-12-11: « fait un
  // entre 2 »): a dot every 20 pt, radius 1.7, a shade of the paper halfway
  // in contrast between the old dots (1.58) and the mockups' (1.26). The
  // default theme's is its paper darkened; every theme's dots stand out no
  // more than that, and still show.
  test('the default paper\'s dot: a shade of the paper, between the old and the mockups\'', () {
    expect(AppColors.colorsFor(AppThemeType.defaultTheme).bgDot, const Color(0xFFD0CBB0));
  });

  double ratio(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
  }

  for (final type in AppThemeType.values) {
    test('the ${type.name} paper: its dots between the old and the mockups\', and still there', () {
      final c = AppColors.colorsFor(type);
      expect(ratio(c.bg, c.bgDot), lessThanOrEqualTo(1.43));
      expect(ratio(c.bg, c.bgDot), greaterThan(1.1));
      if (!c.dark) expect(ratio(c.bg, c.bgDot), greaterThan(1.4), reason: 'halfway: more than the mockups\' 1.26');
    });
  }
}
