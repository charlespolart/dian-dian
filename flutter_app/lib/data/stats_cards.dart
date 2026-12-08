import '../models/legend_model.dart';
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

  /// Lot 3: « Prochaine fois, probablement » (only when).
  estimate,

  /// Lot 3: the links with the other trackers (Premium).
  links,

  /// Lot 3: a link's announcement (free view only, never in [freeCards]).
  linkNews,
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
      if (t.scale && _hasLevels(t)) ...[CardId.monthLevel, CardId.trend],
      CardId.monthByMonth,
      CardId.weekday,
      CardId.colours,
    ];
  }
  return t.scale
      ? [if (_hasLevels(t)) ...[CardId.monthLevel, CardId.trend], if (own) CardId.special, CardId.monthByMonth, CardId.weekday]
      : const [CardId.counts, CardId.monthByMonth, CardId.weekday, CardId.colours];
}

/// A level to average: a colour of the scale that is not « rien » (a scale
/// whose colours are all apart has none).
bool _hasLevels(TrackerDays t) => t.levels.any((l) => !l.nothing);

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
/// without threshold. [legendId]: the rhythm's chosen subject; [counted]:
/// the gaps counted back (« Le compter »).
Progress? readiness(TrackerDays t, CardId id, {required int year, String? legendId, Set<DateTime> counted = const {}}) => switch (id) {
      CardId.monthVsLast => monthVsLast(t, year: year)?.progress,
      CardId.monthLevel => monthLevel(t, year: year)?.progress,
      CardId.trend => trend(t: t, year: year)?.progress,
      CardId.howMany => howMany(t, year: year)?.progress,
      CardId.special => special(t, year: year)?.progress,
      CardId.rhythm => rhythmCard(t, year: year, legendId: legendId, counted: counted)?.progress,
      _ => null,
    };

/// A card's days put forward in the grid (task 7): the days (any year),
/// the card's title, its noun — nights for Sommeil, else days.
class GridHighlight {
  final Set<DateTime> days;
  final String title;
  final bool nights;
  const GridHighlight({required this.days, required this.title, this.nights = false});
}

/// The days a ready card's sentence speaks of, put forward in the grid
/// (« Voir ces jours dans la grille › », task 7); null: no link — a chart
/// (Mois par mois, Jour de la semaine, the counts, each colour's lines), a
/// card under its threshold, no day. [legendId]: the rhythm's subject.
Set<DateTime>? daysOf(TrackerDays t, CardId id, {required int year, String? legendId, Set<DateTime> counted = const {}}) {
  if (readiness(t, id, year: year, legendId: legendId, counted: counted) != null) return null;
  final w = windowOf(t, year: year);
  bool inMonth(DateTime d, DateTime m) => d.year == m.year && d.month == m.month;
  bool inWindow(DateTime d) => !d.isBefore(w.from) && !d.isAfter(w.to);
  bool inScale(DateTime d) => t.levels.contains(t.legendOn(d));
  Set<DateTime> where(bool Function(DateTime d) keep) => {for (final d in t.days) if (keep(d)) d};
  // Only when: the rhythm's default subject (neither « rien » nor apart).
  final subject = t.occasional ? (rhythmCard(t, year: year)?.subject ?? const <LegendModel>[]) : const <LegendModel>[];
  bool said(DateTime d) => t.occasional ? subject.contains(t.legendOn(d)) : (t.scale ? t.top.contains(t.legendOn(d)) : t.legendOn(d) != null);
  final days = switch (id) {
    CardId.figures => {for (final d in t.colouredDays) if (d.year == year) d},
    CardId.sinceLast => {
        for (final s in sinceLast(t))
          if (s.daysAgo case final ago?) DateTime.utc(t.today.year, t.today.month, t.today.day - ago),
      },
    CardId.monthVsLast => switch (monthVsLast(t, year: year)) {
        final c? => where((d) => (inMonth(d, c.month) || (c.previous != null && inMonth(d, c.previous!))) && said(d)),
        null => null,
      },
    CardId.lastYear => switch (lastYear(t)) {
        final l? when l.noted => {l.date},
        _ => null,
      },
    CardId.monthLevel => switch (monthLevel(t, year: year)) {
        final l? => where((d) => inMonth(d, l.month) && inScale(d)),
        null => null,
      },
    CardId.trend => switch (trend(t: t, year: year)) {
        Trend(:final from?, :final to?) => where((d) => !d.isBefore(from) && d.isBefore(DateTime.utc(to.year, to.month + 1)) && inScale(d)),
        _ => null,
      },
    CardId.howMany => switch (howMany(t, year: year)) {
        final h? => where((d) => inMonth(d, h.month) && (t.occasional ? subject.contains(t.legendOn(d)) : _avec(t.legendOn(d)))),
        null => null,
      },
    CardId.special => switch (special(t, year: year)) {
        Special(kind: SpecialKind.shortNights) => where((d) => inWindow(d) && identical(t.legendOn(d), t.levels.last)),
        Special(kind: SpecialKind.longestWithoutRest, :final runEnd?, :final count) => {
            for (var i = 0; i < count; i++) DateTime.utc(runEnd.year, runEnd.month, runEnd.day - i),
          },
        Special(kind: SpecialKind.noSpendDays, :final month?) => where((d) => inMonth(d, month) && t.legendOn(d)!.nothing),
        _ => null,
      },
    CardId.rhythm => switch (rhythmCard(t, year: year, legendId: legendId, counted: counted)) {
        final r? => where((d) => inWindow(d) && r.subject.contains(t.legendOn(d))),
        null => null,
      },
    _ => null,
  };
  return days == null || days.isEmpty ? null : days;
}

/// A day « avec » (every day with a « rien » colour): a level, not « rien ».
bool _avec(LegendModel? l) => l != null && !l.nothing && l.inScale;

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
  // Only a card the page has.
  final cards = premiumCards(t, year: year);
  if (cards.contains(CardId.monthLevel) && _levelReady(t, year)) return CardId.monthLevel;
  // Only when · a scale: « Combien de fois » is a line of the rhythm card's header.
  if (_howManyReady(t, year)) {
    if (cards.contains(CardId.howMany)) return CardId.howMany;
    if (t.occasional && t.scale) return CardId.rhythm;
  }
  final card = t.occasional ? CardId.rhythm : CardId.colours;
  if (!cards.contains(card)) return null;
  final subjects = t.occasional ? <String?>[null] : <String?>[for (final l in t.legends) if (!l.nothing) l.id];
  for (final s in subjects) {
    if (rhythmCard(t, year: year, legendId: s) case final r? when r.progress == null) return card;
  }
  return null;
}
