import 'stats.dart';

/// The cards of the Stats page (chantier 5, lot 2, task 6a).
enum CardId {
  // Free.
  figures,
  sinceLast,
  monthVsLast,
  lastYear,
  // Premium.
  monthLevel,
  trend,
  howMany,
  special,
  monthByMonth,
  weekday,
  rhythm,

  /// Every day: each colour's rhythm (« Chaque couleur »).
  colours,

  /// Each colour's count over the 12 months (kinds).
  counts,
}

const freeCards = [CardId.figures, CardId.sinceLast, CardId.monthVsLast, CardId.lastYear];

/// The Premium cards of [t], in the order of the stories' « 3 mois plus
/// tard » steps (plan, « Après la relecture des choix »). Lot 3 adds the
/// estimation, the links and the weekday sentence in their places.
List<CardId> premiumCards(TrackerDays t, {required int year}) {
  if (t.occasional) {
    return t.scale
        ? const [CardId.rhythm, CardId.monthByMonth, CardId.weekday]
        : const [CardId.howMany, CardId.rhythm, CardId.monthByMonth, CardId.counts];
  }
  final own = special(t, year: year) != null;
  if (t.nothing != null) {
    return [
      CardId.howMany,
      CardId.rhythm,
      if (own) CardId.special,
      if (t.scale) ...[CardId.monthLevel, CardId.trend],
      CardId.monthByMonth,
      CardId.weekday,
      CardId.colours,
    ];
  }
  return t.scale
      ? [CardId.monthLevel, CardId.trend, if (own) CardId.special, CardId.monthByMonth, CardId.weekday]
      : const [CardId.counts, CardId.monthByMonth, CardId.weekday, CardId.colours];
}

/// The page's cards: Premium — Chiffres, the Premium cards, then the free
/// cards left (an occasional tracker's rhythm already says « depuis la
/// dernière fois »); free — the free cards (the named list and the button
/// follow them on the page).
List<CardId> pageCards(TrackerDays t, {required int year, required bool premium}) {
  if (!premium) return freeCards;
  return [
    CardId.figures,
    ...premiumCards(t, year: year),
    for (final c in freeCards.skip(1))
      if (!(c == CardId.sinceLast && t.occasional && t.scale)) c,
  ];
}

/// Where [id] stands under its threshold; null once ready, or for a card
/// without threshold. [legendId]: the rhythm's chosen subject.
Progress? readiness(TrackerDays t, CardId id, {required int year, String? legendId}) => switch (id) {
      CardId.monthVsLast => monthVsLast(t, year: year)?.progress,
      CardId.monthLevel => monthLevel(t, year: year)?.progress,
      CardId.trend => trend(t: t, year: year)?.progress,
      CardId.howMany => howMany(t, year: year)?.progress,
      CardId.special => special(t, year: year)?.progress,
      CardId.rhythm => rhythmCard(t, year: year, legendId: legendId)?.progress,
      _ => null,
    };

bool _levelReady(TrackerDays t, int year) {
  final l = monthLevel(t, year: year);
  return l != null && l.progress == null;
}

bool _howManyReady(TrackerDays t, int year) {
  final h = howMany(t, year: year);
  return h != null && h.progress == null;
}

/// The first Premium card ready, for chantier 6's « stats prêtes » pop-up:
/// Niveau du mois, then Combien de fois et à quel niveau, then the rhythm of
/// a colour; null while none is.
CardId? firstPremiumReady(TrackerDays t, {required int year}) {
  // The engine gives a month level only where the card is (every day, a scale).
  if (_levelReady(t, year)) return CardId.monthLevel;
  if (_howManyReady(t, year)) return CardId.howMany;
  final subjects = t.occasional ? <String?>[null] : <String?>[for (final l in t.legends) if (!l.nothing) l.id];
  for (final s in subjects) {
    if (rhythmCard(t, year: year, legendId: s) case final r? when r.progress == null) return t.occasional ? CardId.rhythm : CardId.colours;
  }
  return null;
}
