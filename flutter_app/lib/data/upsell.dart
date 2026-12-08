import '../providers/premium_provider.dart';
import 'legend_colors.dart';
import 'stats.dart';
import 'stats_cards.dart';
import 'stats_links.dart';

/// The occasional Premium pop-up (chantier 6): what the server says of it
/// (the profile's `upsell` block), and which reason is due, from the
/// phone's own copy. The server gives each pop-up through a claim and
/// checks its rules again there; this only decides what to ask for.
///
/// A Cycle tracker is invisible here: never a subject, never in a link,
/// never counted, nor its days — its consent says its data never serves
/// advertising (plan, « Après la relecture des choix »).
class UpsellState {
  /// A pop-up may still come: the switch on, not Premium, not objected to,
  /// the refusals in a row below the limit.
  final bool on;

  /// None before this instant (the account's first days, the interval since the last one).
  final DateTime from;

  /// The triggers already shown (`year_end_2027` with its year).
  final Set<String> shown;

  /// The reasons that are on (`trackers`, `stats_ready`, `link_found`, `year_end`).
  final Set<String> triggers;
  final int trackersDays, trackersWindow, yearEndDays, yearEndFrom;

  const UpsellState({
    required this.on,
    required this.from,
    required this.shown,
    required this.triggers,
    required this.trackersDays,
    required this.trackersWindow,
    required this.yearEndDays,
    required this.yearEndFrom,
  });

  /// The profile's block; null when missing (an older server) or malformed:
  /// a pop-up is always claimed from the server, so none comes then.
  static UpsellState? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = json['from'] is String ? DateTime.tryParse(json['from'] as String) : null;
    final (on, shown, triggers, trackers, yearEnd) = (json['on'], json['shown'], json['triggers'], json['trackers'], json['yearEnd']);
    if (on is! bool || from == null || shown is! List || triggers is! List || trackers is! Map || yearEnd is! Map) return null;
    if (!shown.every((x) => x is String) || !triggers.every((x) => x is String)) return null;
    final (td, tw, yd, yf) = (trackers['days'], trackers['window'], yearEnd['days'], yearEnd['from']);
    if (td is! int || tw is! int || yd is! int || yf is! int) return null;
    return UpsellState(
      on: on,
      from: from,
      shown: {...shown.cast<String>()},
      triggers: {...triggers.cast<String>()},
      trackersDays: td,
      trackersWindow: tw,
      yearEndDays: yd,
      yearEndFrom: yf,
    );
  }

  Map<String, Object?> toJson() => {
        'on': on,
        'from': from.toUtc().toIso8601String(),
        'shown': [...shown],
        'triggers': [...triggers],
        'trackers': {'days': trackersDays, 'window': trackersWindow},
        'yearEnd': {'days': yearEndDays, 'from': yearEndFrom},
      };
}

/// A reason due, with what its pop-up says.
sealed class UpsellDue {
  const UpsellDue();

  /// The name claimed from the server and in the events.
  String get trigger;
}

/// The free limit reached: [count] trackers, [locked] of them locked.
class UpsellTrackers extends UpsellDue {
  final int count, locked;
  const UpsellTrackers({required this.count, required this.locked});
  @override
  String get trigger => 'trackers';
}

/// The first Premium card ready on the tracker just coloured.
class UpsellStatsReady extends UpsellDue {
  final TrackerDays t;
  final CardId card;
  const UpsellStatsReady(this.t, this.card);
  @override
  String get trigger => 'stats_ready';
}

/// The first link between two trackers.
class UpsellLink extends UpsellDue {
  final TrackerLink link;
  const UpsellLink(this.link);
  @override
  String get trigger => 'link_found';
}

/// The year that ends, and its coloured dates over every tracker.
class UpsellYearEnd extends UpsellDue {
  final int year, days;
  const UpsellYearEnd({required this.year, required this.days});
  @override
  String get trigger => 'year_end_$year';
}

/// Which pop-up is due at [now], right after [colouredPageId] got today's
/// point; null: none, and always none when it is a Cycle tracker. The first
/// that holds, each only when its reason is
/// on and it was never shown:
/// 1. the year that ends, 26 December to 7 January, from [UpsellState.yearEndFrom],
///    with [UpsellState.yearEndDays] coloured dates in it — its window is short;
/// 2. the first Premium card ready on the tracker just coloured — the most personal;
/// 3. the first link between two trackers, one with that tracker first — the rarest;
/// 4. the free limit: 3 trackers, [UpsellState.trackersDays] coloured dates
///    among the last [UpsellState.trackersWindow] days, today included.
///
/// [locked]: trackers past the free limit — never a subject, never named
/// in a link (they still count in the links' family, as on the Stats page).
UpsellDue? dueUpsell({
  required UpsellState s,
  required DateTime now,
  required List<TrackerDays> trackers,
  required Set<String> locked,
  required String colouredPageId,
}) {
  if (!s.on || now.isBefore(s.from)) return null;
  // A day coloured in a Cycle tracker starts nothing: never an offer right
  // after a period day (its consent: never for advertising).
  if (trackers.any((t) => t.page.id == colouredPageId && t.page.template == 'cycle')) return null;
  bool may(String trigger, String reason) => s.triggers.contains(reason) && !s.shown.contains(trigger);
  final today = DateTime.utc(now.year, now.month, now.day);
  final seen = [for (final t in trackers) if (t.page.template != 'cycle') t];

  final end = now.month == 12 && now.day >= 26 ? now.year : (now.month == 1 && now.day <= 7 ? now.year - 1 : null);
  if (end != null && end >= s.yearEndFrom && may('year_end_$end', 'year_end')) {
    final dates = {for (final t in seen) for (final x in t.colouredDays) if (x.year == end) x};
    if (dates.length >= s.yearEndDays) return UpsellYearEnd(year: end, days: dates.length);
  }

  if (may('stats_ready', 'stats_ready')) {
    final t = seen.where((t) => t.page.id == colouredPageId && !locked.contains(t.page.id)).firstOrNull;
    final card = t == null ? null : firstPremiumReady(t, year: now.year);
    if (t != null && card != null && _drawnWithoutProgress(t, now.year, card)) return UpsellStatsReady(t, card);
  }

  if (may('link_found', 'link_found')) {
    final all = accountLinks(seen, year: now.year, pageId: colouredPageId, locked: locked);
    final mine = all.where((l) => l.condition.t.page.id == colouredPageId || l.outcome.t.page.id == colouredPageId).firstOrNull;
    if (mine ?? all.firstOrNull case final l?) return UpsellLink(l);
  }

  if (may('trackers', 'trackers') && seen.length >= PremiumProvider.maxFreeTrackers) {
    final first = today.subtract(Duration(days: s.trackersWindow - 1));
    final dates = {for (final t in seen) for (final x in t.colouredDays) if (!x.isBefore(first) && !x.isAfter(today)) x};
    if (dates.length >= s.trackersDays) {
      return UpsellTrackers(count: trackers.length, locked: trackers.where((t) => locked.contains(t.page.id)).length);
    }
  }
  return null;
}

/// The card as the pop-up draws it (statsCard, compact) says something,
/// never a progress line: the rhythm read with the page's own subject
/// (« seulement quand » — firstPremiumReady reads the default one, and
/// takes a scale's rhythm card for its « Combien de fois » line alone);
/// Chaque couleur's first two colours, as the compact card keeps them.
bool _drawnWithoutProgress(TrackerDays t, int year, CardId card) {
  switch (card) {
    case CardId.rhythm:
      final r = rhythmCard(t, year: year, legendId: t.occasional ? t.page.rhythmLegendId : null);
      return r != null && r.progress == null;
    case CardId.colours:
      final shown = [
        for (final l in t.legends)
          if (!l.nothing && identical(legendOfColor(t.legends, l.color), l)) ?rhythmCard(t, year: year, legendId: l.id),
      ].take(2);
      return shown.isNotEmpty && shown.every((r) => r.progress == null);
    default:
      return true;
  }
}
