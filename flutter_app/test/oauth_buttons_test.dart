import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/oauth_buttons.dart';

// Seen on the simulator (device check-list, 2026-12-09): on Midnight the
// invitation's Apple, Google and e-mail buttons came out grey, as if
// disabled — the veil that blends them into the cream themes was drawn in
// the navy background too.

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => AppColors.setTheme(AppThemeType.defaultTheme));

  /// The veil over the e-mail button, null when there is none.
  Future<Color?> veil(WidgetTester tester, AppThemeType theme) async {
    AppColors.setTheme(theme);
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => LanguageProvider(),
      child: MaterialApp(
        home: Scaffold(
          body: OAuthButtons(trailing: [
            AuthChoice(key: const ValueKey('email'), icon: const Icon(Icons.mail_outline), label: 'E-mail', onPressed: () {}),
          ]),
        ),
      ),
    ));
    final box = tester.widgetList<Container>(find.ancestor(of: find.byKey(const ValueKey('email')), matching: find.byType(Container)))
        .map((c) => c.foregroundDecoration)
        .whereType<BoxDecoration>()
        .firstOrNull;
    return box?.color;
  }

  testWidgets('the light themes veil the buttons with their background, toward cream and never toward white or black', (tester) async {
    for (final t in [AppThemeType.defaultTheme, AppThemeType.ocean, AppThemeType.sakura, AppThemeType.forest, AppThemeType.sunset]) {
      expect(await veil(tester, t), AppColors.colorsFor(t).bg.withValues(alpha: 0.35), reason: '$t');
    }
  });

  testWidgets('Midnight and Noir leave the buttons white, Apple\'s style on a dark background: no grey, no disabled look', (tester) async {
    for (final t in [AppThemeType.midnight, AppThemeType.noir]) {
      expect(await veil(tester, t), isNull, reason: '$t');
    }
  });
}
