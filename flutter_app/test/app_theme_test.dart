import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/theme/app_theme.dart';

// Chantier 7, task 2: the zoom's two colours, drawn from each theme toward
// the grid's backdrop — never toward white or black.

void main() {
  bool between(double v, double a, double b) => v >= (a < b ? a : b) - 1e-9 && v <= (a < b ? b : a) + 1e-9;
  bool mixOf(Color c, Color from, Color to) => between(c.r, from.r, to.r) && between(c.g, from.g, to.g) && between(c.b, from.b, to.b);

  test('accentSoft and weekend sit between the grid\'s backdrop and the accent or warm text, in every theme', () {
    for (final type in AppThemeType.values) {
      final c = AppColors.colorsFor(type);
      expect(c.backdrop, Color.alphaBlend(c.screen, c.shell), reason: '$type');
      expect(mixOf(c.accentSoft, c.backdrop, c.accent), isTrue, reason: '$type accentSoft ${c.accentSoft}');
      expect(mixOf(c.weekend, c.backdrop, c.textWarm), isTrue, reason: '$type weekend ${c.weekend}');
      expect(c.accentSoft, isNot(c.backdrop), reason: '$type');
      expect(c.weekend, isNot(c.backdrop), reason: '$type');
      if (c.backdrop.computeLuminance() < 0.5) {
        expect(c.accentSoft.computeLuminance(), lessThan(0.5), reason: '$type: a dark theme stays dark');
        expect(c.weekend.computeLuminance(), lessThan(0.5), reason: '$type');
      }
    }
  });

  test('Default\'s weekend is the trial page\'s, within a few steps', () {
    final w = AppColors.colorsFor(AppThemeType.defaultTheme).weekend;
    const trial = Color(0xFFF8F4E8);
    for (final (a, b) in [(w.r, trial.r), (w.g, trial.g), (w.b, trial.b)]) {
      expect((a - b).abs() * 255, lessThanOrEqualTo(6));
    }
  });

  test('AppColors gives the current theme\'s', () {
    AppColors.setTheme(AppThemeType.midnight);
    addTearDown(() => AppColors.setTheme(AppThemeType.defaultTheme));
    final c = AppColors.colorsFor(AppThemeType.midnight);
    expect([AppColors.backdrop, AppColors.accentSoft, AppColors.weekend], [c.backdrop, c.accentSoft, c.weekend]);
  });

  // Seen on the simulator (device check-list, 2026-12-09): Midnight kept the
  // status bar's dark time and battery on its dark background.
  test('the status bar reads on every theme: light icons on Midnight and Noir, dark ones elsewhere', () {
    for (final t in AppThemeType.values) {
      final s = AppColors.colorsFor(t).overlayStyle;
      final dark = t == AppThemeType.midnight || t == AppThemeType.noir;
      expect(s.statusBarIconBrightness, dark ? Brightness.light : Brightness.dark, reason: '$t (Android)');
      expect(s.statusBarBrightness, dark ? Brightness.dark : Brightness.light, reason: '$t (iOS)');
      expect(s.statusBarColor, AppColors.colorsFor(t).bg, reason: '$t');
    }
  });

  // The mockups of 2026-11-24 draw a switch as a pill: the accent on, the
  // input border off, a light round thumb the same size either way, no
  // outline (Material's default had a dark ring and a dark thumb off).
  test('a switch as the mockups draw it, in every theme', () {
    for (final t in AppThemeType.values) {
      final c = AppColors.colorsFor(t);
      final s = AppTheme.themeDataFor(t).switchTheme;
      const on = {WidgetState.selected};
      const off = <WidgetState>{};
      expect([s.trackColor?.resolve(on), s.trackColor?.resolve(off)], [c.accent, c.inputBorder], reason: '$t');
      expect([s.trackOutlineColor?.resolve(on), s.trackOutlineColor?.resolve(off)], [const Color(0x00000000), const Color(0x00000000)], reason: '$t');
      expect(s.thumbColor?.resolve(off), s.thumbColor?.resolve(on), reason: '$t: the same thumb either way');
      expect(s.thumbIcon?.resolve(off), isNotNull, reason: '$t: a thumb as big off as on');
    }
  });
}
