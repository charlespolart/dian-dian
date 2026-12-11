import '../models/legend_model.dart';
import 'legend_colors.dart';
import 'stats.dart';
import 'stats_links.dart';
import 'rhythm.dart';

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

  /// Premium, first: the big figure of a tracker whose month level is not
  /// it (every day · kinds, only when) — every day · scale's is Niveau du mois.
  hero,

  /// Premium, after the hero: « Ce que disent vos nuits » — the trend, the
  /// rhythm in days, the weekday sentence, each colour's favourite day, the
  /// template's own card, each as an entry with its counts. A sentence not
  /// ready yet stays its own card (its progress and example) further down.
  sentences,
}

/// The cards whose sentence, once ready, is an entry of [CardId.sentences]
/// (the weekday card keeps its chart). The rhythm when counted in days;
/// in times it is the hero's tiles, its card « Les dernières fois ».
bool inSentences(TrackerDays t, CardId id) => switch (id) {
      CardId.trend || CardId.special => true,
      CardId.rhythm => rhythmUnitOf(t) == RhythmUnit.days && (t.occasional || t.nothing != null),
      _ => false,
    };

const freeCards = [CardId.figures, CardId.sinceLast, CardId.monthVsLast, CardId.lastYear];

/// What the page computes once for lot 3 (plan, « Après la relecture des
/// choix », Technique), handed to the cards: the estimate and the band of a
/// tracker « seulement quand » (none for a past year shown), the page's links
/// with the other trackers, its weekday note, each colour's « jour préféré »
/// (kinds, by legend id).
class StatsExtras {
  final Estimate? estimate;
  final List<BandDay> band;
  final PageLinks links;
  final WeekdayNote? weekday;
  final Map<String, WeekdayNote> favourites;
  const StatsExtras({this.estimate, this.band = const [], this.links = const PageLinks(), this.weekday, this.favourites = const {}});
  static const none = StatsExtras();

  /// The other tracker of each link, in its order.
  List<TrackerDays> linkedTo(TrackerDays t) => [for (final l in links.links) l.condition.t.page.id == t.page.id ? l.outcome.t : l.condition.t];
}

/// [t]'s lot 3 results for [year] shown: [others], every other tracker of the
/// account ([locked] ones counted, never shown); [counted]: the gaps counted
/// back (« Le compter »).
StatsExtras extrasOf(TrackerDays t, {required int year, List<TrackerDays> others = const [], Set<String> locked = const {}, Set<DateTime> counted = const {}}) {
  final current = year >= t.today.year;
  final e = current ? estimate(t, counted: counted) : null;
  final kinds = !t.scale && (t.occasional || t.nothing == null);
  return StatsExtras(
    estimate: e,
    band: t.occasional && current ? band(t, estimate: e) : const [],
    links: others.isEmpty ? const PageLinks() : linksOf(t, others, year: year, locked: locked),
    // Only where the page has a weekday card (« seulement quand · sortes » has none).
    weekday: t.occasional && !t.scale ? null : weekdayNote(t, year: year),
    favourites: !kinds
        ? const {}
        : favouriteDays(t, year: year, colours: [for (final l in t.legends) if (!l.nothing && l.inScale && identical(legendOfColor(t.legends, l.color), l)) l]),
  );
}

/// The Premium cards of [t], in the order of the stories' « 3 mois plus
/// tard » steps (plan, « Après la relecture des choix »), with lot 3's
/// [extras]: the estimate first when on, right after the rhythm when off;
/// the links right before Mois par mois; every day · from most to least,
/// Jour de la semaine (its sentence) right after Tendance.
List<CardId> premiumCards(TrackerDays t, {required int year, StatsExtras extras = StatsExtras.none}) {
  final e = extras.estimate;
  // On, the estimate leads the page — unless it has nothing to say (an
  // irregular rhythm, a window passed): then it goes where it goes off, never
  // a « Pas d'estimation » at the top (Migraine's mockup).
  final leads = e != null && e.on && !e.irregular && !e.passed;
  final follows = e != null && !leads;
  final links = [if (!extras.links.none) CardId.links];
  if (t.occasional && rhythmUnitOf(t) == RhythmUnit.days) {
    // In days (Lecture, Sport, Sorties), as their mockups draw them: the hero,
    // « Quand vous lisez » (levels), the sentences — the rhythm among them —
    // the links, the charts. No « Les dernières fois », no band: a list of
    // runs of days says nothing the sentences don't.
    return [
      if (leads) CardId.estimate,
      CardId.hero,
      if (t.scale) CardId.howMany,
      CardId.sentences,
      if (follows && e.on) CardId.estimate,
      ...links,
      CardId.monthByMonth,
      t.scale ? CardId.weekday : CardId.colours,
    ];
  }
  if (t.occasional) {
    // In times (Migraine, Cycle), as their mockups draw them: the hero and its
    // tiles, « Prochaine fois », « Les dernières fois » (the rhythm card, its
    // band and its table), the links.
    return [
      if (leads) CardId.estimate,
      CardId.hero,
      CardId.sentences,
      if (!t.scale) CardId.howMany,
      if (follows) CardId.estimate,
      CardId.rhythm,
      ...links,
      CardId.monthByMonth,
      t.scale ? CardId.weekday : CardId.counts,
    ];
  }
  final own = special(t, year: year) != null;
  if (t.nothing != null) {
    return [
      CardId.howMany,
      if (t.scale && _hasLevels(t)) CardId.monthLevel,
      CardId.sentences,
      CardId.rhythm,
      if (own) CardId.special,
      if (t.scale && _hasLevels(t)) CardId.trend,
      ...links,
      CardId.monthByMonth,
      CardId.weekday,
      CardId.colours,
    ];
  }
  return t.scale
      // As the Sommeil mockup: the hero, its sentences, the links, then the charts.
      ? [
          if (_hasLevels(t)) CardId.monthLevel,
          CardId.sentences,
          if (_hasLevels(t)) CardId.trend,
          if (own) CardId.special,
          ...links,
          CardId.monthByMonth,
          CardId.weekday,
        ]
      : [CardId.hero, CardId.sentences, CardId.counts, ...links, CardId.monthByMonth, CardId.weekday, CardId.colours];
}

/// A level to average: a colour of the scale that is not « rien » (a scale
/// whose colours are all apart has none).
bool _hasLevels(TrackerDays t) => t.levels.any((l) => !l.nothing);

/// The page's cards: Premium — Chiffres, the Premium cards, then the free
/// cards left (an occasional tracker's rhythm already says « depuis la
/// dernière fois »); free — the free cards (the named list and the button
/// follow them on the page).
List<CardId> pageCards(TrackerDays t, {required int year, required bool premium, StatsExtras extras = StatsExtras.none}) {
  if (!premium) {
    // A link's announcement (lot 3) after « Ce mois-ci comparé au mois dernier ».
    return [CardId.figures, CardId.sinceLast, CardId.monthVsLast, if (extras.links.links.isNotEmpty) CardId.linkNews, CardId.lastYear];
  }
  return [
    // Only when, in times: its hero says what the tiles would (the mockups).
    if (!(t.occasional && rhythmUnitOf(t) == RhythmUnit.times)) CardId.figures,
    ...premiumCards(t, year: year, extras: extras),
    // « Depuis la dernière fois » is the hero's (only when in times; at a
    // level, « Combien de fois » says it): never twice on the page.
    for (final c in freeCards.skip(1))
      if (!(c == CardId.sinceLast && t.occasional && (t.scale || rhythmUnitOf(t) == RhythmUnit.times))) c,
  ];
}

/// Where [id] stands under its threshold; null once ready, or for a card
/// without threshold. [legendId]: the rhythm's chosen subject; [counted]:
/// the gaps counted back (« Le compter »); [extras]: lot 3's — the estimate
/// stands only when on (never an example under « Estimation désactivée »),
/// the links only while no pair passed the thresholds.
Progress? readiness(TrackerDays t, CardId id, {required int year, String? legendId, Set<DateTime> counted = const {}, StatsExtras extras = StatsExtras.none}) => switch (id) {
      CardId.monthVsLast => monthVsLast(t, year: year)?.progress,
      CardId.monthLevel => monthLevel(t, year: year)?.progress,
      CardId.trend => trend(t: t, year: year)?.progress,
      CardId.howMany => howManyProgress(t, year: year),
      CardId.hero => heroProgress(t, year: year),
      CardId.special => special(t, year: year)?.progress,
      CardId.rhythm => rhythmCard(t, year: year, legendId: legendId, counted: counted)?.progress,
      CardId.estimate => extras.estimate?.on == true ? extras.estimate!.progress : null,
      CardId.links => extras.links.links.isEmpty && extras.links.without.isEmpty ? extras.links.nearest?.progress : null,
      _ => null,
    };

/// The hero under its threshold: the month's top colour (every day · kinds)
/// or the month's days (only when, a scale, in days) need 7 in the month;
/// the days a week (only when · kinds · in days) need 14 days counted. null:
/// ready, or nothing to stand for (in times, before a first day: no hero).
Progress? heroProgress(TrackerDays t, {required int year}) {
  if (!t.occasional) return t.scale ? null : monthTop(t, year: year)?.progress;
  if (rhythmUnitOf(t) == RhythmUnit.times) return null;
  if (t.scale) return monthVsLast(t, year: year)?.progress;
  final from = countedFrom(t, year: year);
  if (from == null) return null;
  final total = windowOf(t, year: year).to.difference(from).inDays + 1;
  return total < 14 ? Progress(total, 14) : null;
}

/// « Quand vous lisez » (only when · a scale · in days) under its
/// threshold: its 30 days first, then 3 days at a level in the 12 months.
Progress? howManyProgress(TrackerDays t, {required int year}) {
  final h = howMany(t, year: year);
  if (h == null) return null;
  if (h.progress != null) return h.progress;
  if (t.occasional && t.scale && rhythmUnitOf(t) == RhythmUnit.days) {
    final n = h.usualCounts.values.fold<int>(0, (a, b) => a + b);
    if (n < 3) return Progress(n, 3);
  }
  return null;
}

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
/// card under its threshold, no day. [legendId]: the rhythm's subject;
/// [extras]: the weekday card's days are its sentence's (lot 3); each link
/// has its own (the links card).
Set<DateTime>? daysOf(TrackerDays t, CardId id, {required int year, String? legendId, Set<DateTime> counted = const {}, StatsExtras extras = StatsExtras.none}) {
  if (readiness(t, id, year: year, legendId: legendId, counted: counted, extras: extras) != null) return null;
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
    CardId.weekday => extras.weekday?.days,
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
  if (h == null || h.progress != null) return false;
  // « Quand vous lisez » (only when, levels, in days) speaks from 3 days.
  if (t.occasional && t.scale && rhythmUnitOf(t) == RhythmUnit.days) return h.usualCounts.values.fold<int>(0, (n, c) => n + c) >= 3;
  return true;
}

/// The first Premium card ready, for chantier 6's « stats prêtes » pop-up:
/// Niveau du mois, then Combien de fois et à quel niveau, then the rhythm of
/// a colour; null while none is.
CardId? firstPremiumReady(TrackerDays t, {required int year}) {
  // Only a card the page has.
  final cards = premiumCards(t, year: year);
  if (cards.contains(CardId.monthLevel) && _levelReady(t, year)) return CardId.monthLevel;
  // Only when · a scale in times: how many times is the hero's tiles.
  if (_howManyReady(t, year)) {
    if (cards.contains(CardId.howMany)) return CardId.howMany;
    if (t.occasional && t.scale) return CardId.hero;
  }
  final card = t.occasional ? CardId.rhythm : CardId.colours;
  // Only when in days: the rhythm is a sentence of the page; the pop-up draws it alone.
  if (!cards.contains(card) && !(t.occasional && inSentences(t, CardId.rhythm))) return null;
  final subjects = t.occasional ? <String?>[null] : <String?>[for (final l in t.legends) if (!l.nothing) l.id];
  for (final s in subjects) {
    if (rhythmCard(t, year: year, legendId: s) case final r? when r.progress == null) return card;
  }
  return null;
}
