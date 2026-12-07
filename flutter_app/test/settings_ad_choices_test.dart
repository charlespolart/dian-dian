import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/services/ad_consent.dart';
import 'package:dian_dian/services/purchase_service.dart';
import 'package:dian_dian/widgets/ad_choices_row.dart';

import 'ad_consent_fakes.dart';
import 'fake_rc_sdk.dart';

void main() {
  late FakeConsentDevice device;
  late AdConsent google;

  setUp(() {
    google = AdConsent.instance;
    device = FakeConsentDevice();
    AdConsent.instance = AdConsent.custom(device: device, startAds: () async {}, onTopEvery: const Duration(milliseconds: 10));
  });
  tearDown(() => AdConsent.instance = google);

  /// The row in a column, as the settings place it: [prefs] says what the phone kept of the Premium state.
  Future<PremiumProvider> pump(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
    SharedPreferences.setMockInitialValues({'app_language': 'fr', ...prefs});
    final premium = PremiumProvider(purchases: PurchaseService.custom(sdk: FakeSdk(), apiKeyAvailable: true), retryEvery: null);
    await tester.runAsync(() => premium.onAccount('u1', serverKnows: true));
    final lang = LanguageProvider();
    await tester.runAsync(() => lang.setLang(Language.fr));
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: lang), ChangeNotifierProvider.value(value: premium)],
      child: MaterialApp(
        home: Scaffold(
          body: Column(children: [
            AdChoicesRow(tile: (label, onTap) => TextButton(onPressed: onTap, child: Text(label))),
          ]),
        ),
      ),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    return premium;
  }

  const free = {'is_premium': false, 'is_premium_account': 'u1'};

  testWidgets('the row shows only where Google requires it, for a free account', (tester) async {
    device.choices = true;
    await pump(tester, prefs: free);
    expect(find.text('Choix publicitaires'), findsOneWidget);
  });

  testWidgets('not where Google does not require it', (tester) async {
    device.choices = false;
    await pump(tester, prefs: free);
    expect(find.text('Choix publicitaires'), findsNothing);
  });

  testWidgets('never for a Premium account, which asks Google nothing', (tester) async {
    device.choices = true;
    await pump(tester, prefs: {'is_premium': true, 'is_premium_account': 'u1'});
    expect(find.text('Choix publicitaires'), findsNothing);
    expect(device.calls, isEmpty);
  });

  testWidgets('the settings ask Google themselves, before any banner, once', (tester) async {
    device.choices = true;
    await pump(tester, prefs: free);
    expect(device.count('update'), 1);
    expect(device.count('showForm'), 0, reason: 'no form from the settings');
  });

  testWidgets('a Premium state not known yet asks nothing', (tester) async {
    device.choices = true;
    await pump(tester);
    expect([device.calls, find.text('Choix publicitaires').evaluate().length], [isEmpty, 0]);
  });

  testWidgets('the row opens Google\'s choices; offline it says so', (tester) async {
    device.choices = true;
    await pump(tester, prefs: free);
    await tester.tap(find.text('Choix publicitaires'));
    await tester.pumpAndSettle();
    expect(device.count('showChoices'), 1);
    expect(find.text('Connexion impossible, réessayez'), findsNothing);

    device.choicesFail = true;
    await tester.tap(find.text('Choix publicitaires'));
    await tester.pumpAndSettle();
    expect(find.text('Connexion impossible, réessayez'), findsOneWidget);
  });

  testWidgets('a double tap opens Google\'s choices once (review m5)', (tester) async {
    device.choices = true;
    await pump(tester, prefs: free);
    device.choicesGate = Completer<void>(); // Google's form is open
    await tester.tap(find.text('Choix publicitaires'));
    await tester.pump();
    await tester.tap(find.text('Choix publicitaires'));
    await tester.pump();
    device.choicesGate!.complete();
    await tester.pumpAndSettle();
    expect(device.count('showChoices'), 1);
    expect(find.text('Connexion impossible, réessayez'), findsNothing);
  });

  test('the four languages say it as the spec does', () {
    final said = [for (final l in [Language.fr, Language.en, Language.zhCN, Language.zhTW]) LanguageProvider.translationFor(l, 'settings.adChoices')];
    expect(said, ['Choix publicitaires', 'Ad privacy choices', '广告隐私选择', '廣告隱私選擇']);
  });

  test('the settings place it right after « Politique de confidentialité »', () {
    final source = File('lib/screens/settings_screen.dart').readAsStringSync();
    final privacy = source.indexOf("lang.t('settings.privacy')");
    final row = source.indexOf('AdChoicesRow(');
    final terms = source.indexOf("lang.t('settings.terms')");
    expect(privacy > 0 && row > privacy && row < terms, isTrue);
  });
}
