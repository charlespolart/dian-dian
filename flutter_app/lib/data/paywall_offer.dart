import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// One formula as the paywall writes it.
@immutable
class OfferCard {
  const OfferCard({required this.package, required this.label, required this.price, this.detail, this.badge, this.trial});

  final Package package;
  final String label;

  /// The price billed, the largest text of the card (« 14,99 $ par an »).
  final String price;

  /// Under it, smaller: « soit 1,25 $ par mois », « Payez une fois, gardez tout ».
  final String? detail;

  /// « Économisez 58% » — the yearly against twelve monthly payments.
  final String? badge;

  /// « 7 jours gratuits, puis 14,99 $ par an » — only for whom may have it.
  final String? trial;
}

/// What the paywall's cards say (chantier 2, docs/PRICING.md « Le
/// paywall »): the yearly first and preselected, its billed price first;
/// the lifetime second, always there; the monthly as a link under them.
/// The trial is written only for the products in [eligible]
/// (`PurchaseService.eligibleForTrial`). No `intl`: prices are the store's
/// strings, the per-month one included (`pricePerMonthString` — iOS rounds
/// it down, Android to the nearest: a cent may differ).
@immutable
class PaywallOffer {
  const PaywallOffer._({this.yearly, this.lifetime, this.monthly, this.monthlyLink});

  final OfferCard? yearly;
  final OfferCard? lifetime;
  final OfferCard? monthly;

  /// « ou 2,99 $ par mois »; null without a monthly.
  final String? monthlyLink;

  bool get isEmpty => yearly == null && lifetime == null && monthly == null;

  /// Selected when the paywall opens: the yearly, on every wall.
  Package? get preselected => yearly?.package ?? lifetime?.package ?? monthly?.package;

  /// The legal notice under the button names the phone's store.
  static String disclaimerKey() =>
      defaultTargetPlatform == TargetPlatform.android ? 'premium.disclaimer.google' : 'premium.disclaimer';

  factory PaywallOffer.from(List<Package> packages, {required Set<String> eligible, required String Function(String key) t}) {
    Package? of(PackageType type) {
      for (final p in packages) {
        if (p.packageType == type) return p;
      }
      return null;
    }

    final y = of(PackageType.annual);
    final l = of(PackageType.lifetime);
    final m = of(PackageType.monthly);
    String fill(String key, Map<String, String> values) {
      var text = t(key);
      values.forEach((k, v) => text = text.replaceAll('{$k}', v));
      return text;
    }

    String? trialOf(Package p, String billed) {
      if (!eligible.contains(p.storeProduct.identifier)) return null;
      final days = trialDays(p.storeProduct);
      return days == null ? null : fill('premium.trialThen', {'days': '$days', 'price': billed});
    }

    OfferCard? yearly;
    if (y != null) {
      final billed = fill('premium.billedYearly', {'price': y.storeProduct.priceString});
      final perMonth = y.storeProduct.pricePerMonthString;
      int? saves;
      if (m != null && m.storeProduct.price > 0) {
        final ratio = 1 - y.storeProduct.price / (m.storeProduct.price * 12);
        // Rounded down: never more than it saves (review, m5).
        if (ratio > 0) saves = (ratio * 100).floor();
      }
      yearly = OfferCard(
        package: y,
        label: t('premium.yearly'),
        price: billed,
        detail: perMonth == null ? null : fill('premium.perMonthAs', {'price': perMonth}),
        badge: saves == null ? null : fill('premium.savePercent', {'percent': '$saves'}),
        trial: trialOf(y, billed),
      );
    }
    final lifetime = l == null
        ? null
        : OfferCard(package: l, label: t('premium.lifetime'), price: l.storeProduct.priceString, detail: t('premium.lifetimeLine'));
    OfferCard? monthly;
    if (m != null) {
      final billed = fill('premium.billedMonthly', {'price': m.storeProduct.priceString});
      monthly = OfferCard(package: m, label: t('premium.monthly'), price: billed, trial: trialOf(m, billed));
    }
    return PaywallOffer._(
      yearly: yearly,
      lifetime: lifetime,
      monthly: monthly,
      monthlyLink: m == null ? null : fill('premium.orMonthly', {'price': m.storeProduct.priceString}),
    );
  }
}

/// The days of the free trial of [product], counted from its period — never
/// written for a trial counted in months or years (« 30 jours » would be
/// wrong for February). Android: the free phase of the offer Google gives
/// the person; iOS: the free introductory price.
int? trialDays(StoreProduct product) {
  PeriodUnit unit;
  int count;
  if (defaultTargetPlatform == TargetPlatform.android) {
    final phase = product.defaultOption?.freePhase;
    final period = phase?.billingPeriod;
    if (phase == null || period == null) return null;
    unit = period.unit;
    count = period.value * (phase.billingCycleCount ?? 1);
  } else {
    final intro = product.introductoryPrice;
    if (intro == null || intro.price != 0) return null;
    unit = intro.periodUnit;
    count = intro.periodNumberOfUnits * (intro.cycles < 1 ? 1 : intro.cycles);
  }
  final days = switch (unit) {
    PeriodUnit.day => count,
    PeriodUnit.week => count * 7,
    _ => null,
  };
  return days == null || days <= 0 ? null : days;
}
