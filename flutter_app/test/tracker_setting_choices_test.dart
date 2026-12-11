import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/tracker_setting_choices.dart';

// The shared look of the tracker's choices (the parity pass with the
// mockups of 2026-11-24, then its review): readable in every theme.

double contrast(Color a, Color b) {
  final (la, lb) = (a.computeLuminance(), b.computeLuminance());
  return ((la > lb ? la : lb) + 0.05) / ((la > lb ? lb : la) + 0.05);
}

void main() {
  tearDown(() => AppColors.setTheme(AppThemeType.defaultTheme));

  test('the quiet frame: mixed toward the shell on a light theme; on a dark one, at least as visible as the input\'s border', () {
    for (final t in AppThemeType.values) {
      AppColors.setTheme(t);
      final c = AppColors.colorsFor(t);
      if (c.dark) {
        expect(contrast(softBorder, c.inputBg), greaterThanOrEqualTo(contrast(c.inputBorder, c.inputBg)), reason: '$t');
      } else {
        expect(softBorder, Color.lerp(c.inputBorder, c.shell, 0.5), reason: '$t: the mockups\' lighter line');
      }
    }
  });

  testWidgets('an answer not chosen reads as well as a chosen one, in every theme', (tester) async {
    for (final t in AppThemeType.values) {
      AppColors.setTheme(t);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ChoiceSegments<int>(options: const [(0, 'No'), (1, 'Morning')], value: 1, onChanged: (_) {}),
        ),
      ));
      final colour = tester.widget<Text>(find.text('No')).style!.color!;
      expect(contrast(colour, AppColors.inputBg), greaterThanOrEqualTo(4.5), reason: '$t');
      expect(colour, tester.widget<Text>(find.text('Morning')).style!.color, reason: '$t: the frame says which is chosen, not the words');
    }
  });
}
