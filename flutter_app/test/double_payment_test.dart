import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/purchase_replies.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/services/purchase_service.dart';
import 'package:dian_dian/widgets/double_payment_watcher.dart';
import 'package:dian_dian/widgets/purchase_reply_dialog.dart';

import 'fake_rc_sdk.dart';

/// A lifetime held while a subscription still renews (case 26), said at
/// launch too — at most once a week (chantier 2, docs/PRICING.md point 5).
void main() {
  const twice = {'store': 'apple', 'product': 'dian_dian_premium_yearly', 'cancelUrl': 'https://apps.apple.com/account/subscriptions'};
  const said = 'Votre compte a maintenant deux achats Premium. Un seul suffit\u00A0: résiliez';
  String fr(String key) => LanguageProvider.translationFor(Language.fr, key) ?? key;

  group('when it is said again', () {
    final now = DateTime(2026, 12, 7, 10);
    test('never said: due', () async {
      SharedPreferences.setMockInitialValues({});
      expect(DoublePaymentReminder.due(await SharedPreferences.getInstance(), now), isTrue);
    });

    test('said three days ago: not yet; eight days ago: again', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await DoublePaymentReminder.shown(prefs, now.subtract(const Duration(days: 3)));
      expect(DoublePaymentReminder.due(prefs, now), isFalse);
      await DoublePaymentReminder.shown(prefs, now.subtract(const Duration(days: 8)));
      expect(DoublePaymentReminder.due(prefs, now), isTrue);
    });
  });

  group('after a purchase, when the server could not say it', () {
    test('the SDK\'s word is said instead', () {
      final reply = purchaseReply(const PurchaseAttempt(bought: true, outcome: PurchaseOutcome.bought, sdkDouble: twice), invisible: false, apple: true, t: fr);
      expect(reply!.double, twice);
    });

    test('the server\'s word prevails when it answered — a double or none', () {
      final none = purchaseReply(
        const PurchaseAttempt(bought: true, outcome: PurchaseOutcome.bought, sdkDouble: twice, answer: {'checked': true, 'premium': true, 'found': []}),
        invisible: false, apple: true, t: fr);
      expect(none!.double, isNull);
      const server = {'store': 'google', 'product': 'monthly', 'cancelUrl': 'https://play.google.com/store/account/subscriptions'};
      final its = purchaseReply(
        const PurchaseAttempt(bought: true, outcome: PurchaseOutcome.bought, sdkDouble: twice, answer: {'checked': true, 'premium': true, 'found': [], 'double': server}),
        invisible: false, apple: true, t: fr);
      expect(its!.double, server);
    });
  });

  group('at launch', () {
    late FakeSdk sdk;

    Future<PremiumProvider> pump(WidgetTester tester, {Map<String, Object> prefs = const {}}) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr', ...prefs});
      sdk = FakeSdk()..double = twice;
      final premium = PremiumProvider(purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true), retryEvery: null);
      final lang = LanguageProvider();
      await tester.runAsync(() => lang.setLang(Language.fr));
      await tester.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: lang), ChangeNotifierProvider.value(value: premium)],
        child: const MaterialApp(home: DoublePaymentWatcher(enabled: true, child: Scaffold(body: Text('trackers')))),
      ));
      await tester.runAsync(() => premium.onAccount('u1', serverKnows: true)); // the SDK says what it holds
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      return premium;
    }

    testWidgets('the subscription to cancel, and where', (tester) async {
      await pump(tester);
      expect(find.textContaining(said), findsOneWidget);
      expect(find.text('Gérer mes abonnements'), findsOneWidget);
    });

    testWidgets('not again within the week', (tester) async {
      await pump(tester, prefs: {'double_payment_shown_at': DateTime.now().subtract(const Duration(days: 2)).toIso8601String()});
      expect(find.textContaining(said), findsNothing);
    });

    testWidgets('never over another window: it waits for it to close', (tester) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr'});
      sdk = FakeSdk()..double = twice;
      final premium = PremiumProvider(purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true), retryEvery: null);
      final lang = LanguageProvider();
      await tester.runAsync(() => lang.setLang(Language.fr));
      await tester.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: lang), ChangeNotifierProvider.value(value: premium)],
        child: const MaterialApp(home: DoublePaymentWatcher(enabled: true, child: Scaffold(body: Text('trackers')))),
      ));
      showDialog<void>(context: tester.element(find.text('trackers')), builder: (_) => const AlertDialog(content: Text('Nouveautés')));
      await tester.pump();
      await tester.runAsync(() => premium.onAccount('u1', serverKnows: true));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.textContaining(said), findsNothing);
      Navigator.of(tester.element(find.text('Nouveautés'))).pop();
      await tester.pump(const Duration(milliseconds: 400)); // the window's closing
      // The wait began while the SDK spoke (real time, `runAsync`): it looks again in real time.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining(said), findsOneWidget);
    });
    testWidgets('never before the app has landed and said its own windows (review m14)', (tester) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr'});
      sdk = FakeSdk()..double = twice;
      final premium = PremiumProvider(purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true), retryEvery: null);
      final lang = LanguageProvider();
      await tester.runAsync(() => lang.setLang(Language.fr));
      Widget app(bool landed) => MultiProvider(
            providers: [ChangeNotifierProvider.value(value: lang), ChangeNotifierProvider.value(value: premium)],
            child: MaterialApp(home: DoublePaymentWatcher(enabled: landed, child: const Scaffold(body: Text('trackers')))),
          );
      await tester.pumpWidget(app(false));
      await tester.runAsync(() => premium.onAccount('u1', serverKnows: true));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.textContaining(said), findsNothing, reason: 'the splash, « Quoi de neuf », the invitation first');
      await tester.pumpWidget(app(true));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.textContaining(said), findsOneWidget);
    });

    testWidgets('said once: a purchase that says it while the reminder waits counts (review I-1)', (tester) async {
      SharedPreferences.setMockInitialValues({'app_language': 'fr'});
      sdk = FakeSdk()..double = twice;
      final premium = PremiumProvider(purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true), retryEvery: null);
      final lang = LanguageProvider();
      await tester.runAsync(() => lang.setLang(Language.fr));
      await tester.pumpWidget(MultiProvider(
        providers: [ChangeNotifierProvider.value(value: lang), ChangeNotifierProvider.value(value: premium)],
        child: const MaterialApp(home: DoublePaymentWatcher(enabled: true, child: Scaffold(body: Text('trackers')))),
      ));
      // The paywall is open; the purchase's reply says case 26 over it, then closes.
      showDialog<void>(context: tester.element(find.text('trackers')), builder: (_) => const AlertDialog(content: Text('Premium')));
      await tester.pump();
      await tester.runAsync(() => premium.onAccount('u1', serverKnows: true));
      await tester.pump();
      final saying = PurchaseReplies.sayDouble(tester.element(find.text('Premium')), twice);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); // its count is written
      expect(find.textContaining(said), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(milliseconds: 300));
      await saying;
      Navigator.of(tester.element(find.text('Premium'))).pop();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining(said), findsNothing, reason: 'not a second time');
    });
  });
}
