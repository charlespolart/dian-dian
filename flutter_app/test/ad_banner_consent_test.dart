import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// What the app asks of the ads SDK itself (its channel), by method name: a
/// banner's load is `loadBannerAd`.
const adsChannel = 'plugins.flutter.io/google_mobile_ads';

void main() {
  late FakeConsentDevice device;
  late AdConsent google;
  late List<String> sdkCalls;

  setUp(() {
    google = AdConsent.instance;
    device = FakeConsentDevice()..canRequest = false; // by default, no ad is allowed
    AdConsent.instance = AdConsent.custom(device: device, startAds: () async {}, onTopEvery: const Duration(milliseconds: 10));
    AdService().enable();
    sdkCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(adsChannel, (message) async {
      // The method's name comes first; its arguments use the plugin's own codec.
      sdkCalls.add(const StandardMessageCodec().readValue(ReadBuffer(message!)) as String);
      return const StandardMethodCodec().encodeSuccessEnvelope(null);
    });
  });
  tearDown(() {
    AdConsent.instance = google;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(adsChannel, null);
  });
  List<String> loads() => [for (final c in sdkCalls) if (c == 'loadBannerAd') c];

  /// The account's Premium state as the test sets it: [prefs] is what the phone kept.
  Future<PremiumProvider> premium(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
    SharedPreferences.setMockInitialValues(prefs);
    final p = PremiumProvider(purchases: PurchaseService.custom(sdk: FakeSdk(), apiKeyAvailable: true), retryEvery: null);
    await tester.runAsync(() => p.onAccount('u1', serverKnows: true));
    return p;
  }

  Widget host(PremiumProvider p, {double? width}) => MaterialApp(
        home: ChangeNotifierProvider<PremiumProvider>.value(
          value: p,
          child: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: AdBannerWidget(width: width))),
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

  testWidgets('the form waits while the app is not in the foreground (review m7)', (tester) async {
    device.required = true;
    final p = await premium(tester);
    await tester.pumpWidget(host(p));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.runAsync(() => p.applyServerPremium(false));
    await settle(tester);
    expect([device.count('update'), device.count('showForm')], [1, 0]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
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

  group('the ads SDK itself (review I2)', () {
    testWidgets('a banner allowed by Google loads one ad', (tester) async {
      device.canRequest = true;
      final p = await premium(tester, prefs: {'is_premium': false, 'is_premium_account': 'u1'});
      await tester.pumpWidget(host(p));
      await settle(tester);
      expect(loads(), hasLength(1));
    });

    testWidgets('no consent, no ad: nothing is asked of the SDK', (tester) async {
      final p = await premium(tester, prefs: {'is_premium': false, 'is_premium_account': 'u1'});
      await tester.pumpWidget(host(p));
      await settle(tester);
      expect(sdkCalls, isEmpty);
    });

    testWidgets('a Premium account asks the SDK nothing, a rotation included', (tester) async {
      device.canRequest = true;
      final p = await premium(tester, prefs: {'is_premium': true, 'is_premium_account': 'u1'});
      await tester.pumpWidget(host(p, width: 400));
      await settle(tester);
      await tester.pumpWidget(host(p, width: 700)); // a rotation
      await settle(tester);
      expect(sdkCalls, isEmpty);
    });

    testWidgets('a state not known yet asks the SDK nothing, a rotation included', (tester) async {
      device.canRequest = true;
      final p = await premium(tester);
      await tester.pumpWidget(host(p, width: 400));
      await settle(tester);
      await tester.pumpWidget(host(p, width: 700));
      await settle(tester);
      expect(sdkCalls, isEmpty);
    });

    testWidgets('an account that turned Premium at the very last step loads nothing', (tester) async {
      device
        ..canRequest = true
        ..requestGate = Completer<void>();
      final p = await premium(tester, prefs: {'is_premium': false, 'is_premium_account': 'u1'});
      await tester.pumpWidget(host(p));
      await settle(tester);
      await tester.runAsync(() => p.applyServerPremium(true)); // bought while Google said whether ads may be asked
      device.requestGate!.complete();
      await settle(tester);
      expect(sdkCalls, isEmpty);
    });

    testWidgets('an account that turned Premium while Google was asked loads nothing', (tester) async {
      device
        ..canRequest = true
        ..updateGate = Completer<void>();
      final p = await premium(tester, prefs: {'is_premium': false, 'is_premium_account': 'u1'});
      await tester.pumpWidget(host(p));
      await settle(tester);
      await tester.runAsync(() => p.applyServerPremium(true)); // bought meanwhile
      device.updateGate!.complete();
      await settle(tester);
      expect(sdkCalls, isEmpty);
    });
  });

  testWidgets('a form waiting under a window gives up when the account changes to one not known yet (review I1)', (tester) async {
    device
      ..required = true
      ..canRequest = true;
    final p = await premium(tester);
    await tester.pumpWidget(host(p));
    showDialog<void>(context: tester.element(find.byType(AdBannerWidget)), builder: (_) => const AlertDialog(content: Text('Ce compte existe déjà')));
    await settle(tester);
    await tester.runAsync(() => p.applyServerPremium(false)); // known free while the window is open
    await settle(tester);
    expect([device.count('update'), device.count('showForm')], [1, 0], reason: 'asked; the form waits under the window');
    await tester.runAsync(() => p.onAccount('u2', serverKnows: true)); // « Continuer »: into another account, its state not known yet
    Navigator.of(tester.element(find.text('Ce compte existe déjà'))).pop();
    await settle(tester);
    expect([device.count('showForm'), loads()], [0, isEmpty], reason: 'the other account may be Premium');
  });
}
