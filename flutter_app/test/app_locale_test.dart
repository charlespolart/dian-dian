import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/main.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/theme/app_theme.dart';

// Seen on the simulator (device check-list, 2026-12-10): in Chinese, the
// reminders' time picker said « Select time », « Cancel » — Material's own
// words were English in every language of the app.

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openTimePicker(WidgetTester tester, Language language) async {
    await tester.pumpWidget(dianMaterialApp(
      theme: AppThemeType.defaultTheme,
      language: language,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showTimePicker(context: context, initialTime: const TimeOfDay(hour: 20, minute: 30)),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final (language, cancel) in [(Language.en, 'Cancel'), (Language.fr, 'Annuler'), (Language.zhCN, '取消'), (Language.zhTW, '取消')]) {
    testWidgets('the time picker speaks the app\'s language (${language.name}): « $cancel »', (tester) async {
      await openTimePicker(tester, language);
      expect(find.text(cancel), findsOneWidget);
      if (language != Language.en) expect(find.text('Cancel'), findsNothing);
    });
  }

  test('each language its locale: simplified and traditional Chinese told apart', () {
    expect(LanguageProvider.localeOf(Language.en), const Locale('en'));
    expect(LanguageProvider.localeOf(Language.fr), const Locale('fr'));
    expect(LanguageProvider.localeOf(Language.zhCN), const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans', countryCode: 'CN'));
    expect(LanguageProvider.localeOf(Language.zhTW), const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW'));
  });
}
