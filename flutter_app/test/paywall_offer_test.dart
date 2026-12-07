import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import 'package:dian_dian/data/paywall_offer.dart';
import 'package:dian_dian/providers/language_provider.dart';

/// What the paywall's cards say (chantier 2, docs/PRICING.md « Le paywall »).
void main() {
  String fr(String key) => LanguageProvider.translationFor(Language.fr, key) ?? key;
  const context = PresentedOfferingContext('default', null, null);
  const freeWeek = IntroductoryPrice(0, '0,00 \$', 'P1W', 1, PeriodUnit.week, 1);

  Package yearly({IntroductoryPrice? intro, String? perMonth = '1,25 \$'}) => Package('\$rc_annual', PackageType.annual,
      StoreProduct('yearly', 'Yearly', 'Premium Yearly', 14.99, '14,99 \$', 'USD', introductoryPrice: intro, pricePerMonthString: perMonth), context);
  Package monthly({IntroductoryPrice? intro}) => Package('\$rc_monthly', PackageType.monthly,
      StoreProduct('monthly', 'Monthly', 'Premium Monthly', 2.99, '2,99 \$', 'USD', introductoryPrice: intro), context);
  final lifetime = Package('\$rc_lifetime', PackageType.lifetime, const StoreProduct('lifetime', 'Lifetime', 'Premium Lifetime', 29.99, '29,99 \$', 'USD'), context);

  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('the yearly first, billed price first, then per month, with what it saves', () {
    final offer = PaywallOffer.from([monthly(), yearly(), lifetime], eligible: const {}, t: fr);
    expect([offer.yearly!.label, offer.yearly!.price, offer.yearly!.detail, offer.yearly!.badge],
        ['Annuel', '14,99 \$ par an', 'soit 1,25 \$ par mois', 'Économisez 58%']);
    expect(identical(offer.preselected, offer.yearly!.package), isTrue, reason: 'preselected on every wall');
  });

  test('the saving is rounded down: never more than it saves (review m5)', () {
    final dear = Package('\$rc_annual', PackageType.annual, const StoreProduct('yearly', 'Yearly', 'Premium Yearly', 17.99, '17,99 \$', 'USD'), context);
    expect(PaywallOffer.from([monthly(), dear], eligible: const {}, t: fr).yearly!.badge, 'Économisez 49%', reason: '49.86 %');
  });

  test('the lifetime, second: pay once, keep everything', () {
    final offer = PaywallOffer.from([monthly(), yearly(), lifetime], eligible: const {}, t: fr);
    expect([offer.lifetime!.label, offer.lifetime!.price, offer.lifetime!.detail], ['À vie', '29,99 \$', 'Payez une fois, gardez tout']);
  });

  test('the monthly as a link under the cards', () {
    final offer = PaywallOffer.from([monthly(), yearly(), lifetime], eligible: const {}, t: fr);
    expect(offer.monthlyLink, 'ou 2,99 \$ par mois');
    expect(offer.monthly!.price, '2,99 \$ par mois');
  });

  test('an eligible person reads the trial in the card', () {
    final offer = PaywallOffer.from([monthly(intro: freeWeek), yearly(intro: freeWeek), lifetime], eligible: const {'yearly', 'monthly'}, t: fr);
    expect(offer.yearly!.trial, '7 jours gratuits, puis 14,99 \$ par an');
    expect(offer.monthly!.trial, '7 jours gratuits, puis 2,99 \$ par mois');
  });

  test('an ineligible person sees the price only', () {
    final offer = PaywallOffer.from([monthly(intro: freeWeek), yearly(intro: freeWeek), lifetime], eligible: const {}, t: fr);
    expect([offer.yearly!.trial, offer.monthly!.trial], [null, null]);
    for (final card in [offer.yearly!, offer.lifetime!, offer.monthly!]) {
      for (final text in [card.label, card.price, card.detail, card.badge]) {
        expect(text ?? '', isNot(contains('gratuit')));
      }
    }
  });

  test('a trial counted in months or years is not written in days', () {
    const freeMonth = IntroductoryPrice(0, '0,00 \$', 'P1M', 1, PeriodUnit.month, 1);
    final offer = PaywallOffer.from([yearly(intro: freeMonth)], eligible: const {'yearly'}, t: fr);
    expect(offer.yearly!.trial, isNull);
  });

  test('Android: the days of the free phase Google offers', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const option = SubscriptionOption('yearly', 'yearly', 'yearly', [], [], false, Period(PeriodUnit.year, 1, 'P1Y'), false, null,
        PricingPhase(Period(PeriodUnit.day, 7, 'P7D'), RecurrenceMode.finiteRecurring, 1, Price('Free', 0, 'USD'), OfferPaymentMode.freeTrial),
        null, null, null);
    final android = Package('\$rc_annual', PackageType.annual,
        const StoreProduct('yearly', 'Yearly', 'Premium Yearly', 14.99, '14,99 \$', 'USD', defaultOption: option), context);
    expect(PaywallOffer.from([android], eligible: const {'yearly'}, t: fr).yearly!.trial, '7 jours gratuits, puis 14,99 \$ par an');
  });

  test('missing packages: what exists, and nothing computed from what does not', () {
    final noMonthly = PaywallOffer.from([yearly(), lifetime], eligible: const {}, t: fr);
    expect([noMonthly.monthlyLink, noMonthly.yearly!.badge], [null, null]);
    final noLifetime = PaywallOffer.from([monthly(), yearly()], eligible: const {}, t: fr);
    expect([noLifetime.lifetime, noLifetime.yearly, noLifetime.monthly].whereType<Object>().length, 2);
    final lifetimeOnly = PaywallOffer.from([lifetime], eligible: const {}, t: fr);
    expect(identical(lifetimeOnly.preselected, lifetime), isTrue);
    expect(PaywallOffer.from(const [], eligible: const {}, t: fr).isEmpty, isTrue);
  });

  test('no per-month price from the store: the detail is left out', () {
    expect(PaywallOffer.from([yearly(perMonth: null)], eligible: const {}, t: fr).yearly!.detail, isNull);
  });

  test('the legal notice names the store of the phone', () {
    expect(PaywallOffer.disclaimerKey(), 'premium.disclaimer');
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(PaywallOffer.disclaimerKey(), 'premium.disclaimer.google');
  });

  test('every new text exists in the four languages, and the app\'s Chinese says 你', () {
    const keys = [
      'premium.billedYearly', 'premium.billedMonthly', 'premium.perMonthAs', 'premium.trialThen', 'premium.lifetimeLine', 'premium.orMonthly',
      'premium.pending.apple', 'premium.pending.google', 'premium.failed', 'premium.noOffer', 'common.retry', 'premium.disclaimer.google',
    ];
    for (final lang in Language.values) {
      for (final key in keys) {
        expect(LanguageProvider.translationFor(lang, key), isNotNull, reason: '$key in $lang');
      }
    }
    for (final lang in [Language.zhCN, Language.zhTW]) {
      for (final key in ['premium.disclaimer', 'premium.disclaimer.google', 'premium.failed']) {
        expect(LanguageProvider.translationFor(lang, key), isNot(contains('您')), reason: '$key in $lang');
      }
    }
  });
}
