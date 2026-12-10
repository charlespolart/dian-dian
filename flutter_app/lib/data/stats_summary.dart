import 'stats.dart';
import 'stats_cards.dart';
import 'stats_phrases.dart';

/// « Mes stats » (Charles, 2026-12-10, in place of the global stats): one
/// sentence per tracker, taken from its own Stats page — never a figure of
/// its own. Premium: the first Premium card of the page, in its order, that
/// is ready and speaks in a sentence (the estimate when on, the month's
/// level, the trend, how many, the record, the rhythm; a chart says nothing
/// here); else, and for a free account, its figures — the first card of
/// both pages. [extras] and [counted] are the page's own (the estimate, the
/// gaps counted back).
String headline(TrackerDays t, {required int year, required bool premium, required StatsWords words, StatsExtras extras = StatsExtras.none, Set<DateTime> counted = const {}}) {
  if (premium) {
    for (final id in premiumCards(t, year: year, extras: extras)) {
      if (_said(t, id, year: year, words: words, extras: extras, counted: counted) case final s?) return s;
    }
  }
  return words.figures(t, figures(t, year: year));
}

/// What card [id] says in a sentence once ready; null: not ready, or a card
/// without a sentence of its own.
String? _said(TrackerDays t, CardId id, {required int year, required StatsWords words, required StatsExtras extras, required Set<DateTime> counted}) {
  switch (id) {
    case CardId.estimate:
      final e = extras.estimate;
      if (e == null || !e.on || e.progress != null) return null;
      return words.estimate(t, e).firstOrNull;
    case CardId.monthLevel:
      final l = monthLevel(t, year: year);
      return l == null || l.progress != null ? null : words.monthLevel(t, l);
    case CardId.trend:
      final tr = trend(t: t, year: year);
      return tr == null || tr.progress != null ? null : words.trend(t, tr);
    case CardId.howMany:
      final h = howMany(t, year: year);
      return h == null || h.progress != null ? null : words.howMany(t, h);
    case CardId.special:
      final s = special(t, year: year);
      return s == null || s.progress != null ? null : words.special(t, s);
    case CardId.rhythm:
      final r = rhythmCard(t, year: year, legendId: t.occasional ? t.page.rhythmLegendId : null, counted: counted);
      return r == null || r.progress != null ? null : words.rhythm(t, r);
    default:
      return null;
  }
}
