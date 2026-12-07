import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/services/ad_consent.dart';
import 'package:dian_dian/services/ad_service.dart';
import 'package:dian_dian/services/purchase_service.dart';
import 'package:dian_dian/widgets/ad_banner.dart';

import 'ad_consent_fakes.dart';
import 'fake_rc_sdk.dart';

void main() {
  late FakeConsentDevice device;
  late AdConsent google;

  setUp(() {
    google = AdConsent.instance;
    device = FakeConsentDevice()..canRequest = false; // no ad is loaded in a test
    AdConsent.instance = AdConsent.custom(device: device, startAds: () async {}, onTopEvery: const Duration(milliseconds: 10));
    AdService().enable();
  });
  tearDown(() => AdConsent.instance = google);

  /// The account's Premium state as the test sets it: [prefs] is what the phone kept.
  Future<PremiumProvider> premium(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
    SharedPreferences.setMockInitialValues(prefs);
    final p = PremiumProvider(purchases: PurchaseService.custom(sdk: FakeSdk(), apiKeyAvailable: true), retryEvery: null);
    await tester.runAsync(() => p.onAccount('u1', serverKnows: true));
    return p;
  }

  Widget host(PremiumProvider p) => MaterialApp(
        home: ChangeNotifierProvider<PremiumProvider>.value(
          value: p,
          child: const Scaffold(body: Align(alignment: Alignment.bottomCenter, child: AdBannerWidget())),
        ),
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  testWidgets('a free account asks Google before its first banner', (tester) async {
    final p = await premium(tester, prefs: {'is_premium': false, 'is_premium_account': 'u1'});
    await tester.pumpWidget(host(p));
    await settle(tester);
    expect(device.count('update'), 1);
  });

  testWidgets('a Premium state not known yet asks nothing', (tester) async {
    final p = await premium(tester); // a fresh phone: the server has not said
    await tester.pumpWidget(host(p));
    await settle(tester);
    expect(device.calls, isEmpty);
    await tester.runAsync(() => p.applyServerPremium(true));
    await settle(tester);
    expect(device.calls, isEmpty, reason: 'known Premium: nothing, ever');
    await tester.runAsync(() => p.applyServerPremium(false)); // the subscription ended
    await settle(tester);
    expect(device.count('update'), 1, reason: 'free again: asked at once, in the same launch');
  });

  testWidgets('a Premium account asks nothing', (tester) async {
    final p = await premium(tester, prefs: {'is_premium': true, 'is_premium_account': 'u1'});
    await tester.pumpWidget(host(p));
    await settle(tester);
    expect(device.calls, isEmpty);
  });

  testWidgets('the form never opens over a dialog', (tester) async {
    device.required = true;
    final p = await premium(tester);
    await tester.pumpWidget(host(p));
    showDialog<void>(context: tester.element(find.byType(AdBannerWidget)), builder: (_) => const AlertDialog(content: Text('Nouveautés')));
    await settle(tester);
    await tester.runAsync(() => p.applyServerPremium(false)); // known free while the dialog is open
    await settle(tester);
    expect([device.count('update'), device.count('showForm')], [1, 0], reason: 'asked, but the form waits');
    Navigator.of(tester.element(find.text('Nouveautés'))).pop();
    await settle(tester);
    expect(device.count('showForm'), 1);
  });

  testWidgets('a banner whose account turned Premium while the form waited gives up', (tester) async {
    device.required = true;
    final p = await premium(tester);
    await tester.pumpWidget(host(p));
    showDialog<void>(context: tester.element(find.byType(AdBannerWidget)), builder: (_) => const AlertDialog(content: Text('Premium')));
    await settle(tester);
    await tester.runAsync(() => p.applyServerPremium(false));
    await settle(tester);
    await tester.runAsync(() => p.applyServerPremium(true)); // bought, under the paywall
    await settle(tester);
    Navigator.of(tester.element(find.text('Premium'))).pop();
    await settle(tester);
    expect(device.count('showForm'), 0);
  });
}
