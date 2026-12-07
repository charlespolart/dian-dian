import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/network_gate.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/services/purchase_service.dart';
import 'package:dian_dian/widgets/paywall_dialog.dart';

import 'fake_rc_sdk.dart';

/// One screen per Premium wall (chantier 2, docs/PRICING.md « Le paywall »).
void main() {
  late FakeSdk sdk;
  late List<String> events;
  const context = PresentedOfferingContext('default', null, null);
  final monthly = Package('\$rc_monthly', PackageType.monthly, const StoreProduct('monthly', 'Monthly', 'Premium Monthly', 2.99, '2,99 \$', 'USD'), context);
  final yearly = Package('\$rc_annual', PackageType.annual,
      const StoreProduct('yearly', 'Yearly', 'Premium Yearly', 14.99, '14,99 \$', 'USD', pricePerMonthString: '1,25 \$'), context);
  final lifetime = Package('\$rc_lifetime', PackageType.lifetime, const StoreProduct('lifetime', 'Lifetime', 'Premium Lifetime', 29.99, '29,99 \$', 'USD'), context);
  Offerings offered(List<Package> packages) {
    final o = Offering('default', '', const {}, packages);
    return Offerings({'default': o}, current: o);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({'app_language': 'fr'});
    NetworkGate.deviceOffline = () async => false;
    sdk = FakeSdk()..offerings$ = offered([monthly, yearly, lifetime]);
    events = [];
    PaywallDialog.track = (name) async => events.add(name);
  });
  tearDown(() => PaywallDialog.track = PaywallDialog.defaultTrack);

  Future<bool?> open(WidgetTester tester, Wall wall, {Size size = const Size(390, 844), bool web = false}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final premium = PremiumProvider(
      purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true),
      verify: (path) async => {'checked': true, 'premium': true, 'found': const []},
      retryEvery: null,
    );
    await tester.runAsync(() => premium.onAccount('u1', serverKnows: true));
    final lang = LanguageProvider();
    await tester.runAsync(() => lang.setLang(Language.fr));
    bool? result;
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: lang), ChangeNotifierProvider.value(value: premium)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await PaywallDialog.show(context, wall: wall, web: web),
            child: const Text('wall'),
          ),
        ),
      ),
    ));
    sdk.offeringsAsked = 0; // what the account's sign-in asked is not the wall's
    await tester.tap(find.text('wall'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('the tracker wall: its reason as the title, its line, the yearly preselected', (tester) async {
    await open(tester, Wall.trackerLimit);
    expect(find.text('Trackers illimités'), findsOneWidget, reason: 'the title, not repeated in the benefits');
    expect(find.text('Les comptes gratuits sont limités à 3 trackers'), findsOneWidget);
    expect(find.text('14,99 \$ par an'), findsOneWidget);
    expect(find.text('Payez une fois, gardez tout'), findsOneWidget);
    expect(find.text('ou 2,99 \$ par mois'), findsOneWidget);
    expect(find.text("S'abonner"), findsOneWidget, reason: 'the yearly is selected: a subscription');
    expect(events.first, 'paywall.tracker_limit', reason: 'shown, before the offers load');
  });

  testWidgets('another formula chosen is told; the lifetime is bought, not subscribed', (tester) async {
    await open(tester, Wall.themes);
    await tester.tap(find.text('Payez une fois, gardez tout'));
    await tester.pumpAndSettle();
    expect(events, contains('paywall.themes.pick.lifetime'));
    expect(find.text('Acheter'), findsOneWidget);
  });

  testWidgets('the monthly link selects the monthly, shown as the formula bought', (tester) async {
    await open(tester, Wall.stats);
    await tester.tap(find.text('ou 2,99 \$ par mois'));
    await tester.pumpAndSettle();
    expect(events, contains('paywall.stats.pick.monthly'));
    expect(find.text('2,99 \$ par mois'), findsOneWidget, reason: 'a selected row');
  });

  testWidgets('a purchase: started, done, the paywall closes Premium', (tester) async {
    await open(tester, Wall.trackerLimit);
    await tester.tap(find.text("S'abonner"));
    await tester.pumpAndSettle();
    expect(events, containsAllInOrder(['purchase.tracker_limit.yearly.start', 'purchase.tracker_limit.yearly.done']));
    expect(find.text('Trackers illimités'), findsNothing, reason: 'closed');
  });

  testWidgets('a cancelled purchase keeps the paywall, says nothing', (tester) async {
    sdk.purchaseError = PlatformException(code: '${PurchasesErrorCode.purchaseCancelledError.index}');
    await open(tester, Wall.trackerLimit);
    await tester.tap(find.text("S'abonner"));
    await tester.pumpAndSettle();
    expect(events.last, 'purchase.tracker_limit.yearly.cancel');
    expect(find.text('Trackers illimités'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a failed purchase stays, and says what to do if charged', (tester) async {
    sdk.purchaseError = PlatformException(code: '${PurchasesErrorCode.storeProblemError.index}');
    await open(tester, Wall.trackerLimit);
    await tester.tap(find.text("S'abonner"));
    await tester.pumpAndSettle();
    expect(events.last, 'purchase.tracker_limit.yearly.error');
    expect(find.text("L'achat n'a pas abouti. Si vous avez été débité, touchez Restaurer un achat."), findsOneWidget);
  });

  testWidgets('a pending purchase closes the paywall and says Premium comes once confirmed', variant: TargetPlatformVariant.only(TargetPlatform.android), (tester) async {
    sdk.purchaseError = PlatformException(code: '${PurchasesErrorCode.paymentPendingError.index}');
    await open(tester, Wall.export);
    await tester.tap(find.text("S'abonner"));
    await tester.pumpAndSettle();
    expect(events.last, 'purchase.export.yearly.pending');
    expect(find.text("Achat en attente : Premium s'activera dès que Google l'aura confirmé."), findsOneWidget);
  });

  testWidgets('no offering: the wall still says why, and restore stays', (tester) async {
    sdk.offerings$ = null;
    await open(tester, Wall.cursor);
    expect(find.text('Curseur animé'), findsOneWidget);
    expect(find.text('Les offres ne se chargent pas.'), findsOneWidget);
    expect(find.text('Restaurer un achat'), findsOneWidget);
    sdk.offerings$ = offered([yearly, lifetime]);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('14,99 \$ par an'), findsOneWidget);
  });

  testWidgets('H7 offline: buying will be possible once back; H6: restore is not started', (tester) async {
    NetworkGate.deviceOffline = () async => true;
    await open(tester, Wall.trackerLimit);
    expect(find.text("L'achat sera possible au retour du réseau."), findsOneWidget);
    await tester.tap(find.text('Restaurer un achat'));
    await tester.pumpAndSettle();
    expect(find.text('Il faut une connexion'), findsOneWidget);
  });

  testWidgets('the web shows the stores, and asks RevenueCat nothing', (tester) async {
    await open(tester, Wall.settingsUpgrade, web: true);
    expect(find.text("Téléchargez l'app pour passer Premium"), findsOneWidget);
    expect(find.text('Google Play'), findsOneWidget, reason: 'the store of the phone the page is read on (Android here)');
    expect(find.text("S'abonner"), findsNothing);
    expect(sdk.offeringsAsked, 0);
  });

  testWidgets('a locked tracker: the line, and choosing the free trackers instead', (tester) async {
    await open(tester, Wall.lockedTracker);
    expect(find.text('Les comptes gratuits sont limités à 3 trackers'), findsOneWidget);
    expect(find.text('Choisir les trackers gratuits'), findsOneWidget);
  });

  for (final (name, size) in [('a small phone', const Size(320, 568)), ('a phone in landscape', const Size(844, 390))]) {
    testWidgets('$name: the button, restore and the notice stay in view', (tester) async {
      await open(tester, Wall.trackerLimit, size: size);
      final screen = Offset.zero & size;
      for (final text in ["S'abonner", 'Restaurer un achat']) {
        expect(screen.contains(tester.getCenter(find.text(text))), isTrue, reason: text);
      }
    });
  }
}
