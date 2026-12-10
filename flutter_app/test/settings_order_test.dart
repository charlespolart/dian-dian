import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/providers/theme_provider.dart';
import 'package:dian_dian/screens/settings_screen.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/purchase_service.dart';
import 'package:dian_dian/services/reminder_scheduler.dart';
import 'package:dian_dian/services/reminders.dart';

import 'auth_fakes.dart';
import 'fake_offers.dart';
import 'fake_rc_sdk.dart';
import 'helpers.dart';
import 'reminders_settings_test.dart' show SettingsRig;
import 'sync_fakes.dart';

// 2.0.1 (Charles, 2026-12-10: « check si l'ordre est logique »): Premium
// first with the purchase's rows under it, then how the app speaks and
// looks, the sounds and reminders, the tips, the links, the account, and
// the version as the page's last line.
void main() {
  setUpAll(tzdata.initializeTimeZones);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the settings\' order: Premium and « Restaurer les achats », Langue, Thème, Curseur, Sons, Vibrations, Rappels, Astuces, Liens, Compte, the version last', (tester) async {
    PackageInfo.setMockInitialValues(appName: 'Dian Dian', packageName: 'app.mydiandian', version: '2.0.1', buildNumber: '1', buildSignature: '');
    tester.view.physicalSize = const Size(1170, 12000); // tall: every row is built
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    ignoreOverflowUnderTestFont(tester);

    final rig = SettingsRig();
    final reminders = Reminders.instance;
    Reminders.instance = rig.reminders;
    addTearDown(() => Reminders.instance = reminders);
    await rig.reminders.start(channelName: 'Reminders');
    await rig.scheduler.load();
    await rig.language.setLang(Language.fr);

    // An account without e-mail (the invisible one): its two doors, « Mes données », « Supprimer mes données ».
    final storage = FakeStorage()
      ..values['user'] = 'u1'
      ..values['key:u1'] = 'k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k0k'
      ..values['created:u1'] = 'yes';
    final profile = jsonEncode({'accessToken': 'a1', 'refreshToken': 'r2', 'userId': 'u1', 'email': null, 'kind': 'invisible', 'methods': []});
    final auth = AuthProvider.custom(
      api: ApiService.custom(
        client: MockClient((req) async => switch (req.url.path) {
              '/api/auth/refresh' || '/api/auth/key' => http.Response(profile, 200),
              _ => http.Response('{}', 404),
            }),
        tokens: storage,
        keys: storage,
      ),
      ws: FakeWs(),
      storage: storage,
      copiesOnPhone: storage.copiesOnPhone,
    );
    final premium = PremiumProvider(purchases: PurchaseService.custom(sdk: FakeSdk(), apiKeyAvailable: true), offers: FakeOffers(), retryEvery: null);
    final audio = await recordingAudio();

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: rig.language),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: premium),
        ChangeNotifierProvider<AudioService>.value(value: audio.service),
        ChangeNotifierProvider.value(value: rig.pages),
        ChangeNotifierProvider<CellsProvider>.value(value: rig.cells),
        ChangeNotifierProvider<ReminderScheduler>.value(value: rig.scheduler),
      ],
      child: MaterialApp(home: SettingsScreen(onBack: () {}, onShowTip: (_) {})),
    ));
    await tester.pumpAndSettle();
    expect(auth.isInvisible, isTrue);

    double top(String text) => tester.getTopLeft(find.text(text).first).dy; // the section title before its row
    const order = [
      'Premium',
      'Gratuit',
      'Restaurer les achats',
      'Langue',
      'Thème',
      'Curseur',
      'Sons',
      'Vibrations',
      'Rappels',
      'Astuces',
      'Liens',
      'Mentions légales',
      'Compte',
      'Créer mon compte',
      'Mes données',
      'Supprimer mes données',
      'Version 2.0.1',
    ];
    for (var i = 1; i < order.length; i++) {
      expect(top(order[i]), greaterThan(top(order[i - 1])), reason: '« ${order[i]} » comes after « ${order[i - 1]} »');
    }
  });
}
