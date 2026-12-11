import 'stats.dart';
import 'stats_cards.dart';
import 'stats_phrases.dart';

/// A tracker's line in « Mes stats »: [text], and the [note] its card keeps
/// under it on the page (the estimate's mention).
typedef Headline = ({String text, String? note});

/// « Mes stats » (Charles, 2026-12-10, in place of the global stats): one
/// sentence per tracker, taken from its own Stats page — never a figure of
/// its own. Premium: the first Premium card of the page, in its order, that
/// is ready and speaks in a sentence (the estimate when on, under its title
/// and with its mention; the month's level, the trend, how many, the record,
/// the rhythm — on a scale « seulement quand », how many while the rhythm
/// waits, as its card says it; the weekday note); a chart, each colour's
/// lines and the links say nothing here. Else, and for a free account, its
/// figures — the first card of both pages. [extras] and [counted] are the
/// page's own (the estimate, the weekday note, the gaps counted back).
Headline headline(TrackerDays t, {required int year, required bool premium, required StatsWords words, StatsExtras extras = StatsExtras.none, Set<DateTime> counted = const {}}) {
  if (premium) {
    for (final id in premiumCards(t, year: year, extras: extras)) {
      if (_said(t, id, year: year, words: words, extras: extras, counted: counted) case final s?) return s;
    }
  }
  return (text: words.figures(t, figures(t, year: year)), note: null);
}

/// What card [id] says in a sentence once ready; null: not ready, or a card
/// without a sentence of its own.
Headline? _said(TrackerDays t, CardId id, {required int year, required StatsWords words, required StatsExtras extras, required Set<DateTime> counted}) {
  Headline? plain(String? s) => s == null ? null : (text: s, note: null);
  switch (id) {
    case CardId.estimate:
      final e = extras.estimate;
      if (e == null || !e.on || e.progress != null) return null;
      // Never a window alone: « probablement » and the fixed mention go with it.
      final line = words.estimate(t, e).firstOrNull;
      return line == null ? null : (text: '${words.cardTitle(t, id)} · $line', note: words.mentionOf(t));
    case CardId.monthLevel:
      final l = monthLevel(t, year: year);
      return plain(l == null || l.progress != null ? null : words.monthLevel(t, l));
    case CardId.trend:
      final tr = trend(t: t, year: year);
      return plain(tr == null || tr.progress != null ? null : words.trend(t, tr));
    case CardId.howMany:
      return plain(_howMany(t, year, words));
    case CardId.special:
      final s = special(t, year: year);
      return plain(s == null || s.progress != null ? null : words.special(t, s));
    case CardId.rhythm:
      final r = rhythmCard(t, year: year, legendId: t.occasional ? t.page.rhythmLegendId : null, counted: counted);
      if (r == null) return null;
      if (r.progress == null) return plain(words.rhythm(t, r));
      // On a scale « seulement quand », the card says how many under its progress.
      return plain(t.occasional && t.scale ? _howMany(t, year, words) : null);
    case CardId.weekday:
      return plain(switch (extras.weekday) {
        final n? => words.weekdayNote(t, n).firstOrNull,
        null => null,
      });
    default:
      return null;
  }
}

String? _howMany(TrackerDays t, int year, StatsWords words) {
  final h = howMany(t, year: year);
  return h == null || h.progress != null ? null : words.howMany(t, h);
}
