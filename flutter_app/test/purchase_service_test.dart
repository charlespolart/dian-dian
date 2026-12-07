import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import 'package:dian_dian/services/purchase_service.dart';

import 'fake_rc_sdk.dart';

void main() {
  late FakeSdk sdk;
  late PurchaseService purchases;

  setUp(() {
    sdk = FakeSdk();
    purchases = PurchaseService.custom(sdk: sdk, apiKeyAvailable: true);
  });

  test('never anonymous: nothing is configured before an account is known (principle 3)', () async {
    expect(sdk.calls, isEmpty);
    expect(purchases.identifiedAs, isNull);
    expect(await purchases.restore(), isNull, reason: 'no restore without an account');
    expect(sdk.calls, isEmpty);
  });

  test('identify configures the SDK under the account the first time, then logs in on a change of account', () async {
    await purchases.identify('u1');
    await purchases.identify('u1');
    await purchases.identify('u2');
    expect(sdk.calls, ['configure u1', 'logIn u2']);
    expect(purchases.identifiedAs, 'u2');
  });

  test('what the SDK says of another customer than the account is ignored', () async {
    final seen = <SdkInfo>[];
    purchases.onInfo = seen.add;
    await purchases.identify('u1');
    sdk.listener!(const SdkInfo(appUserId: 'u1', premium: true, stateKey: 's1'));
    sdk.listener!(const SdkInfo(appUserId: r'$RCAnonymousID:x', premium: true, stateKey: 's9'));
    sdk.listener!(const SdkInfo(appUserId: 'u2', premium: false, stateKey: null));
    expect(seen.map((i) => i.appUserId), ['u1', 'u1'], reason: 'the first from configure, then the one of the account; the others are not ours');
  });

  test('a deletion forgets the customer: the SDK goes back to anonymous, and only then', () async {
    await purchases.identify('u1');
    await purchases.forget();
    expect(sdk.calls, ['configure u1', 'logOut']);
    expect(purchases.identifiedAs, isNull);
    await purchases.forget();
    expect(sdk.calls, ['configure u1', 'logOut'], reason: 'once');
    await purchases.identify('u3');
    expect(sdk.calls.last, 'logIn u3', reason: 'configured already: the next account logs in');
  });

  test('restore asks the SDK and says what it found for the account', () async {
    await purchases.identify('u1');
    sdk.premium = true;
    final found = await purchases.restore();
    expect([found?.appUserId, found?.premium, found?.stateKey], ['u1', true, 's1']);
  });

  test('the paywall\'s wait ends once configured, even if reading the customer fails (review of lot 4, minor 2)', () async {
    sdk.failCustomerInfo = true;
    await purchases.identify('u1');
    expect(purchases.identifiedAs, 'u1');
    await purchases.whenIdentified.timeout(const Duration(milliseconds: 100));
  });

  test('two identifications at once configure once, and listen once', () async {
    await Future.wait([purchases.identify('u1'), purchases.identify('u1')]);
    expect([sdk.calls, sdk.listens], [['configure u1'], 1]);
  });

  test('a failed log-in on a change of account leaves the SDK on the previous one, said so', () async {
    await purchases.identify('u1');
    sdk.failLogIn = true;
    await purchases.identify('u2');
    expect(purchases.identifiedAs, 'u1');
    sdk.failLogIn = false;
    await purchases.identify('u2');
    expect(purchases.identifiedAs, 'u2');
  });

  test('without a key for the platform, nothing is ever configured', () async {
    final none = PurchaseService.custom(sdk: sdk, apiKeyAvailable: false);
    await none.identify('u1');
    expect(sdk.calls, isEmpty);
    expect(none.identifiedAs, isNull);
  });

  group('what a purchase came to (chantier 2: the purchase journey)', () {
    PlatformException storeSaid(PurchasesErrorCode code) => PlatformException(code: '${code.index}', message: code.name);
    final yearly = Package('\$rc_annual', PackageType.annual,
        const StoreProduct('yearly', 'Yearly', 'Premium Yearly', 14.99, '\$14.99', 'USD'), const PresentedOfferingContext('default', null, null));

    test('bought: the SDK\'s word comes with it', () async {
      await purchases.identify('u1');
      final r = await purchases.purchasePackage(yearly);
      expect([r.outcome, r.info?.premium], [PurchaseOutcome.bought, true]);
    });

    test('cancelled, pending, already owned and failed are told apart', () async {
      await purchases.identify('u1');
      final seen = <PurchaseOutcome>[];
      for (final error in <Object>[
        storeSaid(PurchasesErrorCode.purchaseCancelledError),
        storeSaid(PurchasesErrorCode.paymentPendingError),
        storeSaid(PurchasesErrorCode.productAlreadyPurchasedError),
        storeSaid(PurchasesErrorCode.storeProblemError),
        PlatformException(code: 'not a number'), // the SDK's parse would throw
        StateError('anything else'),
      ]) {
        sdk.purchaseError = error;
        seen.add((await purchases.purchasePackage(yearly)).outcome);
      }
      expect(seen, [
        PurchaseOutcome.cancelled, PurchaseOutcome.pending, PurchaseOutcome.owned,
        PurchaseOutcome.failed, PurchaseOutcome.failed, PurchaseOutcome.failed,
      ]);
    });

    test('nothing is bought outside an account', () async {
      final r = await purchases.purchasePackage(yearly);
      expect([r.outcome, sdk.calls], [PurchaseOutcome.failed, isEmpty]);
    });
  });

  group('who may have the trial (chantier 2: never « 7 jours gratuits » to whom had it)', () {
    StoreProduct product(String id, {IntroductoryPrice? intro, SubscriptionOption? option}) =>
        StoreProduct(id, id, id, 14.99, '\$14.99', 'USD', introductoryPrice: intro, defaultOption: option);
    const freeWeek = IntroductoryPrice(0, '\$0.00', 'P1W', 1, PeriodUnit.week, 1);
    SubscriptionOption withTrial(String id) => SubscriptionOption(id, id, id, const [], const [], false,
        const Period(PeriodUnit.year, 1, 'P1Y'), false, null,
        const PricingPhase(Period(PeriodUnit.week, 1, 'P1W'), RecurrenceMode.finiteRecurring, 1, Price('Free', 0, 'USD'), OfferPaymentMode.freeTrial),
        null, null, null);

    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('iOS: RevenueCat is asked, for the products that have a free trial, and only « eligible » counts', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await purchases.identify('u1');
      sdk.eligible = {'yearly'};
      final eligible = await purchases.eligibleForTrial([product('yearly', intro: freeWeek), product('lifetime'), product('monthly', intro: freeWeek)]);
      expect(eligible, {'yearly'});
      expect(sdk.askedEligibility.single, ['yearly', 'monthly'], reason: 'never the lifetime, which has no trial');
    });

    test('iOS: RevenueCat unreachable or slow: no trial is written', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await purchases.identify('u1');
      sdk.eligibilityError = Exception('offline');
      expect(await purchases.eligibleForTrial([product('yearly', intro: freeWeek)]), isEmpty);
    });

    test('Android: the offer Google gives the person says it (a free phase, or none)', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await purchases.identify('u1');
      final eligible = await purchases.eligibleForTrial([product('yearly', option: withTrial('yearly')), product('monthly')]);
      expect(eligible, {'yearly'});
      expect(sdk.askedEligibility, isEmpty, reason: 'Android answers « unknown »: not asked');
    });
  });

  group('a lifetime held while a subscription renews (case 26, seen by the SDK)', () {
    SubscriptionInfo sub({bool active = true, bool renews = true, String? billingIssue, String? refunded, OwnershipType owner = OwnershipType.purchased, Store store = Store.appStore, String? url}) =>
        SubscriptionInfo('dian_dian_premium_yearly', '2026-01-01', false, active, renews,
            billingIssuesDetectedAt: billingIssue, refundedAt: refunded, ownershipType: owner, store: store, managementURL: url);

    test('a lifetime and a renewing subscription: the subscription to cancel, where', () {
      expect(doubleOf(premiumActive: true, hasLifetime: true, subscriptions: [sub(url: 'https://apps.apple.com/account/subscriptions')]),
          {'store': 'apple', 'product': 'dian_dian_premium_yearly', 'cancelUrl': 'https://apps.apple.com/account/subscriptions'});
      expect(doubleOf(premiumActive: true, hasLifetime: true, subscriptions: [sub(store: Store.playStore)])!['cancelUrl'],
          'https://play.google.com/store/account/subscriptions', reason: 'no URL from the store: its subscriptions page');
    });

    test('a payment being retried counts: the subscription is not active, and still renews', () {
      expect(doubleOf(premiumActive: true, hasLifetime: true, subscriptions: [sub(active: false, billingIssue: '2026-12-01')]), isNotNull);
    });

    test('of two renewing subscriptions, the one that renews first — as the server names it (review m15)', () {
      final later = SubscriptionInfo('dian_dian_premium_yearly', '2026-01-01', false, true, true, expiresDate: '2027-01-01T00:00:00Z', store: Store.appStore);
      final sooner = SubscriptionInfo('dian_dian_premium_monthly', '2026-11-01', false, true, true, expiresDate: '2026-12-20T00:00:00Z', store: Store.appStore);
      expect(doubleOf(premiumActive: true, hasLifetime: true, subscriptions: [later, sooner])!['product'], 'dian_dian_premium_monthly');
    });

    test('a lifetime is held when the entitlement has no end, from a purchase outside subscriptions (review I-5)', () {
      expect(lifetimeHeld(entitlementActive: true, expirationDate: null, store: Store.appStore, hasNonSubscription: true), isTrue);
      expect(lifetimeHeld(entitlementActive: true, expirationDate: '2027-01-01T00:00:00Z', store: Store.appStore, hasNonSubscription: true), isFalse,
          reason: 'a refunded lifetime may stay in the list: the entitlement then ends with the subscription');
      expect(lifetimeHeld(entitlementActive: true, expirationDate: null, store: Store.promotional, hasNonSubscription: true), isFalse, reason: 'a promotional grant');
      expect(lifetimeHeld(entitlementActive: true, expirationDate: null, store: Store.appStore, hasNonSubscription: false), isFalse);
      expect(lifetimeHeld(entitlementActive: false, expirationDate: null, store: Store.appStore, hasNonSubscription: true), isFalse);
    });

    test('nothing to say otherwise', () {
      expect(doubleOf(premiumActive: true, hasLifetime: false, subscriptions: [sub()]), isNull, reason: 'no lifetime');
      expect(doubleOf(premiumActive: true, hasLifetime: true, subscriptions: [sub(renews: false)]), isNull, reason: 'cancelled already');
      expect(doubleOf(premiumActive: true, hasLifetime: true, subscriptions: [sub(owner: OwnershipType.familyShared)]), isNull);
      expect(doubleOf(premiumActive: true, hasLifetime: true, subscriptions: [sub(refunded: '2026-12-02')]), isNull);
      expect(doubleOf(premiumActive: true, hasLifetime: true, subscriptions: [sub(active: false)]), isNull, reason: 'ended');
      expect(doubleOf(premiumActive: false, hasLifetime: true, subscriptions: [sub()]), isNull);
    });
  });
}

