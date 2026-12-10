import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/network_gate.dart';
import 'package:dian_dian/data/upsell.dart';
import 'package:dian_dian/data/upsell_proposer.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/services/purchase_service.dart';
import 'package:dian_dian/widgets/message_dialog.dart';
import 'package:dian_dian/widgets/paywall_dialog.dart';
import 'package:dian_dian/widgets/upsell_dialog.dart';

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

  bool? result;
  Future<bool?> open(WidgetTester tester, Wall wall, {Size size = const Size(390, 844), bool web = false, Widget? header, List<Widget>? examples}) async {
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
    result = null;
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: lang), ChangeNotifierProvider.value(value: premium)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await PaywallDialog.show(context, wall: wall, web: web, header: header, examples: examples),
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

  test('the trial the pop-up\'s button says: the preselected formula\'s days when the store offers it to this person, null otherwise', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS; // the free introductory price
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const freeWeek = IntroductoryPrice(0, '0,00 \$', 'P1W', 1, PeriodUnit.week, 1);
    final trialYearly = Package('\$rc_annual', PackageType.annual,
        const StoreProduct('yearly', 'Yearly', 'Premium Yearly', 14.99, '14,99 \$', 'USD', introductoryPrice: freeWeek, pricePerMonthString: '1,25 \$'), context);
    // A provider of its own per case: the offers are kept once loaded.
    Future<int?> trial(List<Package> packages, Set<String> eligible) async {
      final fresh = FakeSdk()
        ..offerings$ = offered(packages)
        ..eligible = eligible;
      final premium = PremiumProvider(
        purchases: PurchaseService.custom(sdk: fresh, apiKeyAvailable: true),
        verify: (path) async => {'checked': true, 'premium': false, 'found': const []},
        retryEvery: null,
      );
      await premium.onAccount('u1', serverKnows: true);
      return PaywallDialog.trialOffered(premium);
    }

    expect(await trial([monthly, trialYearly, lifetime], {'yearly'}), 7);
    expect(await trial([monthly, trialYearly, lifetime], {}), isNull, reason: 'not eligible (a trial taken before)');
    expect(await trial([monthly, yearly, lifetime], {'yearly'}), isNull, reason: 'no trial on the yearly');
  });

  testWidgets('the pop-up\'s button opens its own wall, the pop-up\'s line above the benefits (chantier 6)', (tester) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final premium = PremiumProvider(
      purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true),
      verify: (path) async => {'checked': true, 'premium': false, 'found': const []},
      retryEvery: null,
    );
    await tester.runAsync(() => premium.onAccount('u1', serverKnows: true));
    final lang = LanguageProvider();
    await tester.runAsync(() => lang.setLang(Language.fr));
    bool? answer;
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider.value(value: lang), ChangeNotifierProvider.value(value: premium)],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await UpsellDialog.showThenWall(context, const UpsellYearEnd(year: 2027, days: 33)),
            child: const Text('pop'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('pop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Découvrir'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
    expect(events.first, 'paywall.upsell_year_end');
    expect(find.text('Exporter en image'), findsOneWidget, reason: 'the export wall\'s title');
    expect(find.text('33 jours notés en 2027. Gardez vos grilles en image avec Premium.'), findsOneWidget, reason: 'the pop-up\'s line, as its header');
  });

  testWidgets('a wall met notes its day: no Premium pop-up that day (chantier 6)', (tester) async {
    await open(tester, Wall.stats);
    expect(await tester.runAsync(() => PaywallSeen.on(DateTime.now())), isTrue);
  });

  testWidgets('a wall opened from the pop-up does not note it, and the tracker one says the limit too', (tester) async {
    await open(tester, Wall.upsellTrackers);
    expect(await tester.runAsync(() => PaywallSeen.on(DateTime.now())), isFalse);
    expect(find.text('Trackers illimités'), findsOneWidget);
    expect(find.text('Les comptes gratuits sont limités à 3 trackers'), findsOneWidget);
    expect(events.first, 'paywall.upsell_trackers');
  });

  testWidgets('the tracker wall: its reason as the title, its line, the yearly preselected', (tester) async {
    await open(tester, Wall.trackerLimit);
    expect(find.text('Trackers illimités'), findsOneWidget, reason: 'the title, not repeated in the benefits');
    expect(find.text('Les comptes gratuits sont limités à 3 trackers'), findsOneWidget);
    expect(find.text('14,99 \$ par an'), findsWidgets, reason: 'in its card, and by the button');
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
    await tester.ensureVisible(find.text('ou 2,99 \$ par mois')); // under the cards: scrolled to
    await tester.pumpAndSettle();
    await tester.tap(find.text('ou 2,99 \$ par mois'));
    await tester.pumpAndSettle();
    expect(events, contains('paywall.stats.pick.monthly'));
    expect(find.text('2,99 \$ par mois'), findsWidgets, reason: 'a selected row, and its price by the button');
  });

  testWidgets('a purchase: started, done, the paywall closes Premium', (tester) async {
    await open(tester, Wall.trackerLimit);
    await tester.tap(find.text("S'abonner"));
    await tester.pumpAndSettle();
    expect(events, containsAllInOrder(['purchase.tracker_limit.yearly.start', 'purchase.tracker_limit.yearly.done']));
    expect(find.text('Trackers illimités'), findsNothing, reason: 'closed');
    expect(result, isTrue, reason: 'Premium as it closes');
  });

  testWidgets('a cancelled purchase keeps the paywall, says nothing', (tester) async {
    sdk.purchaseError = PlatformException(code: '${PurchasesErrorCode.purchaseCancelledError.index}');
    await open(tester, Wall.trackerLimit);
    await tester.tap(find.text("S'abonner"));
    await tester.pumpAndSettle();
    expect(events.last, 'purchase.tracker_limit.yearly.cancel');
    expect(find.text('Trackers illimités'), findsOneWidget);
    expect(find.byType(MessageDialog), findsNothing, reason: 'nothing said');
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
    expect(find.text("Achat en attente\u00A0: Premium s'activera dès que Google l'aura confirmé."), findsOneWidget);
    expect(find.text('Exporter en image'), findsNothing, reason: 'the paywall closed under the message');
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
    expect(find.text('14,99 \$ par an'), findsWidgets);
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

  // Phones are held in portrait (the app locks it): the small ones are the risk.
  testWidgets('larger system text on a small phone: the price billed stays in view, by the button (review I-4)', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, Wall.trackerLimit, size: const Size(375, 667));
    final screen = Offset.zero & const Size(375, 667);
    final inView = find.text('14,99 \$ par an').evaluate().where((e) => screen.contains(tester.getCenter(find.byWidget(e.widget))));
    expect(inView, isNotEmpty);
    expect(find.text('14,99 \$ par an'), findsNWidgets(2), reason: 'in its card, and pinned by the button');
  });

  for (final (name, size) in [('an iPhone SE (1st)', const Size(320, 568)), ('an iPhone SE (2nd)', const Size(375, 667)), ('a small Android', const Size(360, 640))]) {
    testWidgets('$name: the price billed, the button, restore and the notice stay in view (review I-4)', (tester) async {
      await open(tester, Wall.trackerLimit, size: size);
      final screen = Offset.zero & size;
      for (final f in [find.text('14,99 \$ par an').last, find.text("S'abonner"), find.text('Restaurer un achat'), find.textContaining('Le paiement sera prélevé')]) {
        expect(screen.contains(tester.getCenter(f)), isTrue, reason: f.describeMatch(Plurality.one));
      }
    });
  }

  List<Widget> examples() => [for (var i = 0; i < 3; i++) Container(key: Key('ex$i'), height: 80, color: Colors.grey)];

  for (final (name, size) in [('a small Android', const Size(360, 640)), ('a tall phone', const Size(390, 844))]) {
    testWidgets('$name, the stats wall with example cards (chantier 5, lot 2): in the benefits\' place, the yearly card in view without scrolling', (tester) async {
      await open(tester, Wall.stats, size: size, examples: examples());
      final strip = find.byKey(const Key('paywall.examples'));
      expect(strip, findsOneWidget);
      final prices = find.text('14,99 \$ par an');
      expect(prices, findsNWidgets(2));
      final viewport = tester.getRect(find.ancestor(of: prices.first, matching: find.byType(SingleChildScrollView)).first);
      expect(viewport.contains(tester.getCenter(find.byKey(const Key('ex0')))), isTrue);
      expect(viewport.contains(tester.getCenter(prices.first)), isTrue, reason: 'the yearly card, above the button');
      expect(find.text('Tous les thèmes'), findsNothing, reason: 'the examples say what Premium adds here');
      // Final review: the rest of Premium in one compact line, where the screen is tall enough.
      final also = find.byKey(const Key('paywall.also'));
      if (size.height < 700) {
        expect(also, findsNothing);
      } else {
        expect(tester.widget<Text>(also).data, 'Aussi\u00A0: Trackers illimités · Tous les thèmes · Curseur animé · Exporter en image · Sans publicité');
        expect(viewport.contains(tester.getBottomLeft(also)), isTrue);
      }
    });
  }

  for (final (name, size) in [('an iPhone SE (1st)', const Size(320, 568)), ('a tall phone', const Size(390, 844))]) {
    testWidgets('$name: an example card taller than the strip is shown whole, made smaller — never cut', (tester) async {
      await open(tester, Wall.stats, size: size, examples: [Container(key: const Key('tall'), height: 220, color: Colors.grey)]);
      final strip = tester.getRect(find.byKey(const Key('paywall.examples')));
      final card = tester.getRect(find.byKey(const Key('tall')));
      expect(card.top, greaterThanOrEqualTo(strip.top - 0.01));
      expect(card.bottom, lessThanOrEqualTo(strip.bottom + 0.01));
    });
  }

  // 2.0.1, device test: the stats wall made room for its lifetime card (its room, with the app's fonts: paywall_room_test.dart).
  testWidgets('the stats wall with a trial: the trial line by the button, restore on the close button\'s row, no icon over the title', variant: TargetPlatformVariant.only(TargetPlatform.iOS), (tester) async {
    const freeWeek = IntroductoryPrice(0, '0,00 \$', 'P1W', 1, PeriodUnit.week, 1);
    final trialYearly = Package('\$rc_annual', PackageType.annual,
        const StoreProduct('yearly', 'Yearly', 'Premium Yearly', 14.99, '14,99 \$', 'USD', introductoryPrice: freeWeek, pricePerMonthString: '1,24 \$'), context);
    sdk
      ..offerings$ = offered([monthly, trialYearly, lifetime])
      ..eligible = {'yearly'};
    await open(tester, Wall.stats, examples: examples());
    // With a trial, its line says the price billed: one line by the button, not the price and then the same price again.
    expect(find.text('7 jours gratuits, puis 14,99 \$ par an'), findsNWidgets(2), reason: 'in its card, and pinned by the button');
    expect(find.text('14,99 \$ par an'), findsOneWidget, reason: 'in its card only');
    final restore = tester.getRect(find.text('Restaurer un achat'));
    expect(restore.center.dy, moreOrLessEquals(tester.getCenter(find.byIcon(Icons.close)).dy, epsilon: 2));
    expect(restore.bottom, lessThanOrEqualTo(tester.getRect(find.text('Statistiques détaillées')).top));
    expect(find.byIcon(Icons.workspace_premium), findsNothing, reason: 'the example cards are the picture');
  });

  testWidgets('a wall without example cards keeps its icon over the title, restore on the close button\'s row', (tester) async {
    await open(tester, Wall.trackerLimit);
    expect(find.byIcon(Icons.workspace_premium), findsOneWidget);
    expect(tester.getCenter(find.text('Restaurer un achat')).dy, moreOrLessEquals(tester.getCenter(find.byIcon(Icons.close)).dy, epsilon: 2));
  });

  testWidgets('an iPhone SE (1st), the stats wall with example cards: the price billed pinned by the button, the examples a scroll away', (tester) async {
    const size = Size(320, 568);
    await open(tester, Wall.stats, size: size, examples: examples());
    expect((Offset.zero & size).contains(tester.getCenter(find.text('14,99 \$ par an').last)), isTrue, reason: 'pinned by the button');
    await tester.ensureVisible(find.byKey(const Key('ex0')));
    await tester.pumpAndSettle();
    expect((Offset.zero & size).contains(tester.getCenter(find.byKey(const Key('ex0')))), isTrue, reason: 'its scroll area is under 100 px: the examples are reached by scrolling');
  });

  testWidgets('a double tap starts one purchase (review I-2)', (tester) async {
    sdk.purchaseGate = Completer<void>();
    await open(tester, Wall.trackerLimit);
    final online = Completer<bool>(); // the network check before the store is slow
    NetworkGate.deviceOffline = () => online.future.then((up) => !up);
    await tester.tap(find.text("S'abonner"));
    await tester.pump();
    await tester.tap(find.text("S'abonner"));
    await tester.pump();
    online.complete(true);
    await tester.pump();
    sdk.purchaseGate!.complete();
    await tester.pumpAndSettle();
    expect(sdk.calls.where((c) => c.startsWith('purchase ')).length, 1);
    expect(events.where((e) => e.endsWith('.start')).length, 1);
  });

  testWidgets('not closed while a purchase is made and checked; its answer is then said (review I-3)', (tester) async {
    sdk.purchaseGate = Completer<void>();
    await open(tester, Wall.trackerLimit);
    await tester.tap(find.text("S'abonner"));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close)); // the cross
    await tester.pump();
    await tester.binding.handlePopRoute(); // Android's back
    await tester.pump();
    expect(find.text('Trackers illimités'), findsOneWidget, reason: 'still open');
    sdk.purchaseGate!.complete();
    await tester.pumpAndSettle();
    expect(events.last, 'purchase.tracker_limit.yearly.done');
    expect(result, isTrue);
  });

  testWidgets('bought already: then as a restore (case 31)', (tester) async {
    sdk.purchaseError = PlatformException(code: '${PurchasesErrorCode.productAlreadyPurchasedError.index}');
    sdk.premium = true;
    await open(tester, Wall.trackerLimit);
    await tester.tap(find.text("S'abonner"));
    await tester.pumpAndSettle();
    expect(events, contains('purchase.tracker_limit.yearly.owned'));
    expect(sdk.calls, contains('restore'));
  });

  testWidgets('a restore closes the paywall only when the store found something', (tester) async {
    await open(tester, Wall.themes);
    await tester.tap(find.text('Restaurer un achat'));
    await tester.pumpAndSettle();
    expect(find.text('Tous les thèmes'), findsOneWidget, reason: 'nothing found: it stays, with its answer');
    expect(find.byType(MessageDialog), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    sdk.premium = true;
    await tester.tap(find.text('Restaurer un achat'));
    await tester.pumpAndSettle();
    expect(find.text('Tous les thèmes'), findsNothing, reason: 'found: closed');
  });

  testWidgets('offline at opening: « Réessayer » there, once back online (review m8)', (tester) async {
    NetworkGate.deviceOffline = () async => true;
    await open(tester, Wall.trackerLimit);
    NetworkGate.deviceOffline = () async => false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('14,99 \$ par an'), findsWidgets);
  });

  testWidgets('room above the benefits for what a pop-up adds (review m10)', (tester) async {
    await open(tester, Wall.stats, header: const Text('Votre série de 14 jours'));
    expect(find.text('Votre série de 14 jours'), findsOneWidget);
  });

  testWidgets('a screen reader hears each formula, and which is chosen (review m6)', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, Wall.trackerLimit);
    final yearly = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^Annuel, 14,99')));
    expect(yearly.flagsCollection.isSelected, Tristate.isTrue);
    final lifetime = tester.getSemantics(find.bySemanticsLabel(RegExp(r'^À vie, 29,99')));
    expect(lifetime.flagsCollection.isSelected, Tristate.isFalse);
    semantics.dispose();
  });
}

