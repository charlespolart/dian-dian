import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a language chosen before the saved one was read is kept: the launch never overwrites a choice', () async {
    SharedPreferences.setMockInitialValues({'app_language': 'en'});
    unawaited(SharedPreferences.getInstance()); // something else at launch reads the preferences first
    final lang = LanguageProvider();
    await lang.setLang(Language.fr); // while the saved language is still being read
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(lang.t('welcome.noAccount'), 'Continuer sans compte');
  });

  test('…nor the language the server just sent', () async {
    SharedPreferences.setMockInitialValues({'app_language': 'en'});
    unawaited(SharedPreferences.getInstance());
    final lang = LanguageProvider();
    lang.applyServerSettings('fr');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(lang.t('welcome.noAccount'), 'Continuer sans compte');
  });

  test('without a choice, the saved language is the one shown', () async {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    final lang = LanguageProvider();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(lang.t('welcome.noAccount'), 'Continuer sans compte');
  });
}
