import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/network_gate.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/services/purchase_service.dart';
import 'package:dian_dian/widgets/paywall_dialog.dart';
import 'package:dian_dian/widgets/press_scale.dart';

import 'fake_rc_sdk.dart';
import 'tracker_zoom_small_phone_test.dart' show loadAppFonts;

// 2.0.0, device test: on an iPhone 16 the stats wall cut its lifetime card
// under the yearly one. Its room is measured with the app's own fonts — the
// test font's square glyphs wrap where the real ones do not. In a file of its
// own: the fonts loaded here stay loaded for every test after them.
void main() {
  const context = PresentedOfferingContext('default', null, null);
  const freeWeek = IntroductoryPrice(0, '\$0.00', 'P1W', 1, PeriodUnit.week, 1); // the free introductory price (iOS)
  final monthly = Package('\$rc_monthly', PackageType.monthly, const StoreProduct('monthly', 'Monthly', 'Premium Monthly', 2.99, '\$2.99', 'USD'), context);
  final yearly = Package('\$rc_annual', PackageType.annual,
      const StoreProduct('yearly', 'Yearly', 'Premium Yearly', 14.99, '\$14.99', 'USD', introductoryPrice: freeWeek, pricePerMonthString: '\$1.24'), context);
  final lifetime = Package('\$rc_lifetime', PackageType.lifetime, const StoreProduct('lifetime', 'Lifetime', 'Premium Lifetime', 29.99, '\$29.99', 'USD'), context);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NetworkGate.deviceOffline = () async => false;
    PaywallDialog.track = (name) async {};
  });
  tearDown(() => PaywallDialog.track = PaywallDialog.defaultTrack);

  for (final wall in [Wall.stats, Wall.trackerLimit]) {
    for (final lang in [Language.fr, Language.en]) {
      testWidgets('an iPhone 16 (${lang.name}), the ${wall.name} wall with a trial: the lifetime card and the monthly link in view without scrolling', variant: TargetPlatformVariant.only(TargetPlatform.iOS), (tester) async {
        await tester.runAsync(loadAppFonts);
        tester.view.physicalSize = const Size(393, 852) * 3;
        tester.view.devicePixelRatio = 3;
        tester.view.padding = FakeViewPadding(top: 59 * 3, bottom: 34 * 3); // the island, the home bar
        addTearDown(tester.view.reset);
        final offering = Offering('default', '', const {}, [monthly, yearly, lifetime]);
        final sdk = FakeSdk()
          ..offerings$ = Offerings({'default': offering}, current: offering)
          ..eligible = {'yearly'};
        final premium = PremiumProvider(
          purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true),
          verify: (path) async => {'checked': true, 'premium': false, 'found': const []},
          retryEvery: null,
        );
        await tester.runAsync(() => premium.onAccount('u1', serverKnows: true));
        final words = LanguageProvider();
        await tester.runAsync(() => words.setLang(lang));
        await tester.pumpWidget(MultiProvider(
          providers: [ChangeNotifierProvider.value(value: words), ChangeNotifierProvider.value(value: premium)],
          child: MaterialApp(
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => PaywallDialog.show(context, wall: wall, examples: wall == Wall.stats ? [for (var i = 0; i < 3; i++) const SizedBox(height: 110)] : null),
                child: const Text('wall'),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('wall'));
        await tester.pumpAndSettle();
        final viewport = tester.getRect(find.byType(SingleChildScrollView).last);
        final lifetimeCard = tester.getRect(find.ancestor(of: find.text(words.t('premium.lifetimeLine')), matching: find.byType(PressScale)).first);
        expect(lifetimeCard.bottom, lessThanOrEqualTo(viewport.bottom), reason: 'the lifetime card whole, above the button');
        final link = words.t('premium.orMonthly').replaceAll('{price}', '\$2.99');
        expect(tester.getRect(find.text(link)).bottom, lessThanOrEqualTo(viewport.bottom), reason: 'the monthly link too');
      });
    }
  }
}
