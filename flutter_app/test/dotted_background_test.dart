import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/dotted_background.dart';

void main() {
  // The native launch screens draw the same grid centred on the screen, with
  // a dot at the centre: Flutter's grid must have one there too, whatever the
  // screen size, or the dots jump by half a step when the first frame lands.
  PaintPattern dotAt(double x, double y) =>
      paints..something((method, args) => method == #drawCircle && args[0] == Offset(x, y) && args[1] == 1.4);

  for (final size in const [Size(393, 852), Size(430, 932), Size(375, 812), Size(1032, 1376)]) {
    testWidgets('a dot sits at the centre of a ${size.width.toInt()}×${size.height.toInt()} screen, and the grid grows from it', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const DottedBackground(child: SizedBox.expand()));
      final paint = tester.renderObject(find.byType(CustomPaint));
      final cx = size.width / 2, cy = size.height / 2;
      expect(paint, dotAt(cx, cy));
      expect(paint, dotAt(cx - 16, cy + 16));
      expect(paint, dotAt(cx + 16, cy - 16));
      expect(paint, isNot(dotAt(cx + 24, cy)));
    });
  }

  // The old dots' colours, on a lighter grid (Charles, 2026-12-11: text laid on
  // the paper read poorly; after the mockups' shade, a beige and a greige,
  // after trying 20, 18 and 22 pt: « fait comme maquette en fait, couleur
  // origine pas couleur maquette »): the mockups' grid, a dot every 16 pt,
  // radius 1.4, each theme's dot the colour it always had — the default
  // theme's lavender.
  test('the default paper\'s dot: the old lavender', () {
    expect(AppColors.colorsFor(AppThemeType.defaultTheme).bgDot, const Color(0xFFB8C0D8));
  });

  double ratio(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
  }

  for (final type in AppThemeType.values) {
    test('the ${type.name} paper: its dots show, and stay a background', () {
      final c = AppColors.colorsFor(type);
      expect(ratio(c.bg, c.bgDot), greaterThan(1.1));
      expect(ratio(c.bg, c.bgDot), lessThanOrEqualTo(2.01));
      if (!c.dark) expect(ratio(c.bg, c.bgDot), greaterThan(1.55), reason: 'its old colour, not a shade of the paper');
    });
  }
}
