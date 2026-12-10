import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/change_sink.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/services/purchase_service.dart';

import 'fake_rc_sdk.dart';
import 'helpers.dart';

/// The server's `verify`, scripted: each call takes the next answer (an
/// exception: the server could not be reached).
class FakeVerify {
  final asked = <String>[];
  final answers = <Object>[];
  Future<Map<String, dynamic>> call(String path) async {
    asked.add(path);
    final next = answers.isEmpty ? {'checked': false} : answers.removeAt(0);
    if (next is Exception) throw next;
    return next as Map<String, dynamic>;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSdk sdk;
  late FakeVerify verify;

  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<PremiumProvider> provider({Map<String, Object> prefs = const {}}) async {
    SharedPreferences.setMockInitialValues(prefs);
    final p = PremiumProvider(purchases: PurchaseService.custom(sdk: sdk, apiKeyAvailable: true), verify: verify.call, retryEvery: null);
    await settle();
    return p;
  }

  setUp(() {
    sdk = FakeSdk();
    verify = FakeVerify();
  });
  tearDown(() => SettingsSink.sink = null);

  group('the purchase journey and a lifetime paid twice (chantier 2)', () {
    final yearly = Package('\$rc_annual', PackageType.annual,
        const StoreProduct('yearly', 'Yearly', 'Premium Yearly', 14.99, '\$14.99', 'USD'), const PresentedOfferingContext('default', null, null));

    test('a purchase says what the store sheet came to', () async {
      final p = await provider();
      await p.onAccount('u1', serverKnows: true);
      sdk.purchaseError = PlatformException(code: '${PurchasesErrorCode.purchaseCancelledError.index}');
      expect((await p.purchasePackage(yearly)).outcome, PurchaseOutcome.cancelled);
      sdk.purchaseError = null;
      final bought = await p.purchasePackage(yearly);
      expect([bought.outcome, bought.bought], [PurchaseOutcome.bought, true]);
    });

    test('the SDK\'s double payment comes with a purchase, and is kept for the account', () async {
      final p = await provider();
      await p.onAccount('u1', serverKnows: true);
      const twice = {'store': 'apple', 'product': 'dian_dian_premium_yearly', 'cancelUrl': 'https://apps.apple.com/account/subscriptions'};
      sdk.double = twice;
      expect((await p.purchasePackage(yearly)).sdkDouble, twice);
      sdk.tell();
      await settle();
      expect(p.double, twice);
      sdk.failLogIn = true; // RevenueCat not reached for u2: nothing new is heard
      await p.onAccount('u2', serverKnows: true);
      expect(p.double, isNull, reason: 'another account: not its subscription');
    });
  });

  test('an account forgotten forgets its double payment too (review m2)', () async {
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    sdk.double = const {'store': 'apple', 'product': 'monthly', 'cancelUrl': 'https://apps.apple.com/account/subscriptions'};
    sdk.tell();
    await settle();
    expect(p.double, isNotNull);
    await p.forgetAccount();
    expect(p.double, isNull);
  });

  test('an account forgotten while the app goes away: the forgetting ends without a word to a provider that is gone (integration pass)', () async {
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    sdk.logOutGate = Completer<void>(); // RevenueCat slow to answer
    final forgotten = p.forgetAccount(); // the account deleted: unawaited by the app
    await settle();
    p.dispose(); // the tree goes meanwhile (a test's end)
    sdk.logOutGate!.complete();
    await expectLater(forgotten, completes);
    expect(sdk.calls.last, 'logOut');
    expect((await SharedPreferences.getInstance()).getString('rc_identified'), isNull, reason: 'the forgetting itself still ends');
  });

  group('whether the Premium state is known (chantier 11: no ad consent asked before)', () {
    test('a fresh phone does not know it until the server says it', () async {
      final p = await provider();
      await p.onAccount('u1', serverKnows: true);
      expect(p.premiumKnown, isFalse);
      await p.applyServerPremium(false); // a free account: no change of value, known all the same
      expect(p.premiumKnown, isTrue);
    });

    test('the state kept for this account is known at once', () async {
      final p = await provider(prefs: {'is_premium': false, 'is_premium_account': 'u1'});
      await p.onAccount('u1', serverKnows: true);
      expect(p.premiumKnown, isTrue);
    });

    test('a state kept by app 1.4.0 (no account with it) is this account\'s', () async {
      final p = await provider(prefs: {'is_premium': true});
      await p.onAccount('u1', serverKnows: true);
      expect([p.premiumKnown, p.isPremium], [true, true]);
    });

    test('the state kept for another account is not, until the server says it', () async {
      final p = await provider(prefs: {'is_premium': true, 'is_premium_account': 'u2'});
      await p.onAccount('u1', serverKnows: true);
      expect(p.premiumKnown, isFalse);
      await p.applyServerPremium(true);
      expect(p.premiumKnown, isTrue);
    });

    test('a server answer for the account before does not make the next one known', () async {
      final p = await provider();
      await p.onAccount('u1', serverKnows: true);
      await p.applyServerPremium(false);
      await p.onAccount('u2', serverKnows: true);
      expect(p.premiumKnown, isFalse);
    });

    test('an account forgotten leaves nothing the next one could take for its own (review m2)', () async {
      final p = await provider(prefs: {'is_premium': true}); // a phone upgraded from 1.4.0: no account with it
      await p.forgetAccount(); // deleted elsewhere, or erased by the server
      await p.onAccount('u2', serverKnows: true);
      expect(p.premiumKnown, isFalse, reason: 'u2 may be Premium: the server says it first');
      expect(p.isPremium, isFalse);
    });

    test('turning known tells the listeners', () async {
      final p = await provider();
      await p.onAccount('u1', serverKnows: true);
      var told = 0;
      p.addListener(() => told++);
      await p.applyServerPremium(false);
      expect(told, greaterThan(0));
    });
  });

  test('the server saying "not premium" revokes a cached premium (lapsed subscription)', () async {
    final p = await provider(prefs: {'is_premium': true, 'is_premium_account': 'u1'});
    await p.onAccount('u1', serverKnows: true);
    expect(p.isPremium, isTrue, reason: 'cached for instant UI');
    await p.applyServerPremium(false);
    expect(p.isPremium, isFalse);
    expect((await SharedPreferences.getInstance()).getBool('is_premium'), isFalse);
  });

  test('the server saying "premium" grants it', () async {
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await p.applyServerPremium(true);
    expect(p.isPremium, isTrue);
    expect((await SharedPreferences.getInstance()).getBool('is_premium'), isTrue);
  });

  test('the cached premium of another account is not this one\'s', () async {
    final p = await provider(prefs: {'is_premium': true, 'is_premium_account': 'u1'});
    await p.onAccount('u2', serverKnows: true);
    expect(p.isPremium, isFalse);
  });

  test('never anonymous: RevenueCat is not configured before the server has the account (lot 1 note)', () async {
    final p = await provider();
    await p.onAccount('u1', serverKnows: false);
    expect(sdk.calls, isEmpty);
    await p.onAccount('u1', serverKnows: true);
    expect(sdk.calls, ['configure u1']);
  });

  test('an account RevenueCat was identified as before is identified at once, even offline', () async {
    final p = await provider(prefs: {'rc_identified': 'u1'});
    await p.onAccount('u1', serverKnows: false);
    expect(sdk.calls, ['configure u1']);
  });

  test('the SDK\'s yes lights Premium provisionally (case 29) until verify answers; the server decides', () async {
    sdk.premium = true;
    verify.answers.add({'checked': true, 'premium': true, 'found': []});
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await settle();
    expect(verify.asked, ['arrival'], reason: 'the SDK has it, the server does not yet: case 31');
    expect([p.isPremium, p.isProvisional], [true, false], reason: 'the server said yes');
  });

  test('a server\'s no turns it off; the same SDK state never lights it again; a new one does', () async {
    sdk.premium = true;
    verify.answers.add({'checked': true, 'premium': false, 'found': []});
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await settle();
    expect(p.isPremium, isFalse);
    sdk.tell(premium: true);
    await settle();
    expect([p.isPremium, verify.asked], [false, ['arrival']], reason: 'the same state: not again');
    verify.answers.add({'checked': true, 'premium': true, 'found': []});
    sdk.tell(state: 's2');
    await settle();
    expect([p.isPremium, verify.asked], [true, ['arrival', 'arrival']]);
  });

  test('while the server has not answered, Premium is provisional: a gesture it refuses says so', () async {
    sdk.premium = true;
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await settle();
    expect([p.isPremium, p.isProvisional], [true, true], reason: 'checked: false — RevenueCat silent for the server');
  });

  test('an arrival is asked once per state of the SDK, however often the SDK says it', () async {
    sdk.premium = true;
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await settle();
    sdk.tell(premium: true);
    sdk.tell(premium: true);
    await settle();
    expect(verify.asked, ['arrival']);
    expect(p.hasPendingVerify, isTrue, reason: 'the unanswered one is kept, to be asked again');
  });

  test('the SDK\'s no never turns Premium off; a sync read never ends the provisional yes', () async {
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await p.applyServerPremium(true);
    sdk.tell(premium: false);
    await settle();
    expect(p.isPremium, isTrue);
    final q = await provider();
    sdk.premium = true;
    await q.onAccount('u3', serverKnows: true);
    await settle();
    await q.applyServerPremium(false); // a read before the webhook came
    expect([q.isPremium, q.isProvisional], [true, true]);
  });

  test('the provisional yes is per account, and kept on the phone', () async {
    sdk.premium = true;
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await settle();
    expect(p.isPremium, isTrue);
    sdk.premium = false;
    await p.onAccount('u2', serverKnows: true);
    await settle();
    expect(p.isPremium, isFalse, reason: 'another account');
    final prefs = (await SharedPreferences.getInstance());
    final kept = {for (final k in prefs.getKeys()) k: prefs.get(k)!};
    final again = await provider(prefs: kept);
    await again.onAccount('u1', serverKnows: false);
    await settle();
    expect([again.isPremium, again.isProvisional], [true, true], reason: 'kept across a restart');
    expect(verify.asked, ['arrival'], reason: 'asked once for that state of the SDK');
  });

  test('a verify that could not reach the server is kept and tried again', () async {
    sdk.premium = true;
    verify.answers.addAll([Exception('offline'), {'checked': true, 'premium': true, 'found': []}]);
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await settle();
    expect([p.isPremium, p.isProvisional, p.hasPendingVerify], [true, true, true]);
    await p.retryPendingVerify();
    expect([p.isPremium, p.isProvisional, p.hasPendingVerify], [true, false, false]);
    expect(verify.asked, ['arrival', 'arrival']);
  });

  test('a restore always asks the server, whatever was asked before (cases 32 to 36)', () async {
    sdk.premium = true;
    verify.answers.addAll([{'checked': true, 'premium': true, 'found': []}, {'checked': true, 'premium': true, 'found': [{'cameFrom': 'here'}]}]);
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await settle();
    final restored = await p.restorePurchases();
    expect(verify.asked, ['arrival', 'restore']);
    expect(restored.sdkFound, isTrue);
    expect(restored.answer?['found'], [{'cameFrom': 'here'}]);
  });

  test('a restore the SDK could not make says so (case 36), and asks nothing', () async {
    final p = await provider();
    final restored = await p.restorePurchases(); // no account: the SDK is not there
    expect([restored.failed, verify.asked], [true, <String>[]]);
  });

  test('after a join RevenueCat did not follow: the store\'s purchases are synced under the account, then checked (case 25)', () async {
    sdk.premium = true;
    verify.answers.add({'checked': true, 'premium': true, 'found': []});
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await settle();
    verify.answers.add({'checked': true, 'premium': true, 'found': []});
    await p.followPurchasesAfterJoin();
    expect(sdk.calls, ['configure u1', 'sync']);
    expect(verify.asked, ['arrival', 'arrival']);
  });

  test('nothing is bought, restored or synced under another account\'s customer; RevenueCat is identified again at the next read (review of lot 4, I4)', () async {
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    sdk.failLogIn = true;
    await p.onAccount('u2', serverKnows: true);
    expect(p.purchaseService.identifiedAs, 'u1', reason: 'the log-in failed: still on u1');
    expect(await p.ensureIdentified(), isFalse);
    final refused = await p.restorePurchases();
    expect(refused.failed, isTrue, reason: 'never a restore that would move u2\'s store purchases to u1');
    await p.followPurchasesAfterJoin();
    expect(sdk.calls.where((c) => c == 'restore' || c == 'sync'), isEmpty);
    sdk.failLogIn = false;
    await p.applyServerPremium(false); // the server answers: identified again
    expect(p.purchaseService.identifiedAs, 'u2');
    expect(await p.ensureIdentified(), isTrue);
    verify.answers.add({'checked': true, 'premium': false, 'found': []});
    final restored = await p.restorePurchases();
    expect([restored.failed, sdk.calls.last], [false, 'restore']);
  });

  test('the first launch after an update keeps the cached Premium for the account (review of lot 4, minor 3)', () async {
    final p = await provider(prefs: {'is_premium': true});
    await p.onAccount('u1', serverKnows: false);
    expect(p.isPremium, isTrue, reason: 'apps 1.4.0 kept no account with the cache: it is this one');
  });

  test('a deletion makes RevenueCat forget its customer', () async {
    final p = await provider();
    await p.onAccount('u1', serverKnows: true);
    await p.forgetAccount();
    expect(sdk.calls, ['configure u1', 'logOut']);
  });

  test('the cursor goes through the queue as one setting {id, enabled}', () async {
    final sink = RecordingSink();
    SettingsSink.sink = sink;
    final p = await provider(prefs: {'is_premium': true});
    await p.setCursorId('cat');
    await p.setCursorEnabled(true);
    await Future<void>.delayed(Duration.zero);
    expect(sink.log, [
      ['setting.set', {'key': 'cursor', 'value': {'id': 'cat', 'enabled': false}}],
      ['setting.set', {'key': 'cursor', 'value': {'id': 'cat', 'enabled': true}}],
    ]);
  });
}
