import 'dart:math' as math;

import '../models/legend_model.dart';
import 'legend_colors.dart';
import 'stats.dart';
import 'stats_tests.dart' as st;

/// The links between trackers (chantier 5, lot 3; spec « Les liens », and
/// the plan's « Après la relecture des choix »): the same day only, a scale
/// against a scale or a colour against a scale; 30 days noted in both and 10
/// in each of the four groups; Fisher's exact test on the table the sentence
/// states, Benjamini-Hochberg over every pair tested on the account (locked
/// trackers included: a link never changes with a purchase), |φ| ≥ 0.2.

enum SideKind { scale, colour }

/// What a tracker brings to a pair: its days noted over the window, and the
/// days it is « on » — the top of its scale, or its colour.
class LinkSide {
  final TrackerDays t;
  final SideKind kind;

  /// One colour of a « tous les jours » tracker without scale; null: the top
  /// of its scale, its default subject (« seulement quand »), or its days
  /// « avec » (a « rien » colour).
  final LegendModel? colour;
  final Set<DateTime> noted, on;
  const LinkSide(this.t, this.kind, this.colour, this.noted, this.on);
}

/// [t]'s sides over [window]: one colour side for a tracker « seulement
/// quand » or with a « rien » colour (its days « avec »); one scale side for
/// a scale of two levels at least; else one side per colour — but one only
/// for two colours exactly, the same table twice (Prise / Oubliée).
List<LinkSide> sidesOf(TrackerDays t, {required ({DateTime from, DateTime to}) window}) {
  LinkSide? side(SideKind kind, {LegendModel? colour}) => switch (subjectDays(t, window, colour: colour)) {
        final s? => LinkSide(t, kind, colour, s.noted, s.on),
        null => null,
      };
  if (t.occasional || t.nothing != null) return [?side(SideKind.colour)];
  if (t.scale) return [?side(SideKind.scale)];
  final colours = sideColours(t);
  return [for (final c in colours.length == 2 ? colours.take(1) : colours) ?side(SideKind.colour, colour: c)];
}

/// The colours of a « tous les jours » tracker without scale nor « rien »
/// that may each be a side (one legend per colour, none apart).
List<LegendModel> sideColours(TrackerDays t) =>
    [for (final l in t.legends) if (l.inScale && !l.nothing && identical(legendOfColor(t.legends, l.color), l)) l];

/// A link, oriented: on [condition]'s days « on », [outcome] is on [onSaid]
/// times out of [onAll]; on its days « off », [offSaid] out of [offAll].
class TrackerLink {
  final LinkSide condition, outcome;
  final int onSaid, onAll, offSaid, offAll;
  final double p, phi;

  /// The condition's days « on » among the days in common (« Voir ces jours »).
  final Set<DateTime> days;
  const TrackerLink(this.condition, this.outcome, this.onSaid, this.onAll, this.offSaid, this.offAll, this.p, this.phi, this.days);
  int get common => onAll + offAll;
}

/// A pair of sides of two trackers, with its counts over the days in common.
class _Pair {
  final LinkSide a, b;
  final Set<DateTime> common;
  final int aOn, bOn, both;
  _Pair(this.a, this.b, this.common, this.aOn, this.bOn, this.both);

  factory _Pair.of(LinkSide a, LinkSide b) {
    final common = a.noted.intersection(b.noted);
    final aOn = a.on.intersection(common), bOn = b.on.intersection(common);
    return _Pair(a, b, common, aOn.length, bOn.length, aOn.intersection(bOn).length);
  }

  /// The four groups: a on, a off, b on, b off.
  List<int> get groups => [aOn, common.length - aOn, bOn, common.length - bOn];
  bool get tested => common.length >= 30 && groups.every((g) => g >= 10);
  late final double p = st.fisherTwoSided(both, aOn - both, bOn - both, common.length - aOn - bOn + both);
  late final double phi = st.phi(both, aOn - both, bOn - both, common.length - aOn - bOn + both);

  bool involves(String pageId) => a.t.page.id == pageId || b.t.page.id == pageId;
  TrackerDays other(String pageId) => a.t.page.id == pageId ? b.t : a.t;

  /// Oriented: the colour side is the condition, else the side of [pageId]
  /// (else [a]).
  TrackerLink link(String? pageId) {
    final aFirst = a.kind == SideKind.colour || (b.kind != SideKind.colour && (pageId == null || a.t.page.id == pageId || b.t.page.id != pageId));
    final c = aFirst ? a : b, o = aFirst ? b : a;
    final cOn = c.on.intersection(common);
    final onSaid = cOn.intersection(o.on).length;
    return TrackerLink(c, o, onSaid, cOn.length, o.on.intersection(common).length - onSaid, common.length - cOn.length, p, phi, cOn);
  }
}

/// Every pair of sides of two different trackers that may be tested: a scale
/// against a scale, a colour against a scale — never two colours.
List<_Pair> _pairs(List<TrackerDays> trackers, ({DateTime from, DateTime to}) window) {
  final sides = [for (final t in trackers) sidesOf(t, window: window)];
  return [
    for (var i = 0; i < trackers.length; i++)
      for (var j = i + 1; j < trackers.length; j++)
        for (final a in sides[i])
          for (final b in sides[j])
            if (a.kind == SideKind.scale || b.kind == SideKind.scale) _Pair.of(a, b),
  ];
}

/// The pairs that are links: tested, kept by Benjamini-Hochberg over every
/// pair tested, |φ| ≥ 0.2.
Set<_Pair> _linked(List<_Pair> pairs) {
  final tested = [for (final p in pairs) if (p.tested) p];
  final kept = st.benjaminiHochberg([for (final p in tested) p.p]);
  return {for (final i in kept) if (tested[i].phi.abs() >= 0.2) tested[i]};
}

/// One per pair of trackers: the smallest p (then the first side).
List<_Pair> _onePerTrackers(Iterable<_Pair> pairs) {
  final best = <String, _Pair>{};
  for (final p in pairs) {
    final key = ([p.a.t.page.id, p.b.t.page.id]..sort()).join('|');
    final was = best[key];
    if (was == null || p.p < was.p) best[key] = p;
  }
  return best.values.toList()..sort((x, y) => x.p.compareTo(y.p));
}

/// Every link of the account over the 12 months of [year] (the pop-up of
/// chantier 6 counts by account), oriented for [pageId] when it is one of
/// the two, smallest p first. [locked] trackers count in the family but are
/// never in a link returned (never named).
List<TrackerLink> accountLinks(List<TrackerDays> trackers, {required int year, String? pageId, Set<String> locked = const {}}) {
  if (trackers.isEmpty) return const [];
  final page = trackers.where((t) => t.page.id == pageId).firstOrNull ?? trackers.first;
  bool shown(_Pair p) => !locked.contains(p.a.t.page.id) && !locked.contains(p.b.t.page.id);
  return [for (final p in _onePerTrackers(_linked(_pairs(trackers, windowOf(page, year: year))).where(shown))) p.link(pageId)];
}

/// Where the closest pair stands under the thresholds: the days in common
/// ([group] null), or the smallest of the four groups — [group]'s days « on »
/// ([onGroup]) or « off ».
class PairProgress {
  final TrackerDays other;
  final Progress progress;
  final LinkSide? group;
  final bool onGroup;
  const PairProgress(this.other, this.progress, {this.group, this.onGroup = false});
}

/// A page's links: three at most; the pairs tested without a link (three at
/// most, the most days in common first); the closest pair under the
/// thresholds. A locked tracker is never named, but counted.
class PageLinks {
  final List<TrackerLink> links;
  final List<({TrackerDays other, int common})> without;
  final PairProgress? nearest;
  const PageLinks({this.links = const [], this.without = const [], this.nearest});

  /// No other tracker could make a pair with it: no card at all.
  bool get none => links.isEmpty && without.isEmpty && nearest == null;
}

PageLinks linksOf(TrackerDays page, List<TrackerDays> others, {required int year, Set<String> locked = const {}}) {
  final id = page.page.id;
  final pairs = _pairs([page, ...others], windowOf(page, year: year));
  final linked = _linked(pairs);
  bool shown(_Pair p) => p.involves(id) && !locked.contains(p.other(id).page.id);
  final all = _onePerTrackers(linked.where(shown));
  final links = [for (final p in all.take(3)) p.link(id)];
  // Every tracker linked, the fourth on too: never « Pas de lien net », never a progress.
  final withLink = {for (final p in all) p.other(id).page.id};
  final testedWith = <String, int>{};
  for (final p in pairs) {
    if (!shown(p) || !p.tested || withLink.contains(p.other(id).page.id)) continue;
    testedWith[p.other(id).page.id] = math.max(testedWith[p.other(id).page.id] ?? 0, p.common.length);
  }
  final without = [
    for (final o in others)
      if (testedWith[o.page.id] case final n?) (other: o, common: n),
  ]..sort((x, y) => y.common.compareTo(x.common));

  // The closest pair, among the trackers with neither a link nor a pair tested.
  PairProgress? nearest;
  var best = -1.0;
  for (final p in pairs) {
    if (!shown(p) || p.tested) continue;
    final o = p.other(id);
    if (withLink.contains(o.page.id) || testedWith.containsKey(o.page.id)) continue;
    final mine = p.a.t.page.id == id ? p.a : p.b;
    final theirs = identical(mine, p.a) ? p.b : p.a;
    final n = p.common.length;
    final groups = [
      (mine, true, p.groupOf(mine, on: true)),
      (mine, false, p.groupOf(mine, on: false)),
      (theirs, true, p.groupOf(theirs, on: true)),
      (theirs, false, p.groupOf(theirs, on: false)),
    ];
    var small = groups.first;
    for (final g in groups) {
      if (g.$3 < small.$3) small = g;
    }
    final score = math.min(n / 30, small.$3 / 10);
    if (score <= best) continue;
    best = score;
    nearest = n < 30
        ? PairProgress(o, Progress(n, 30))
        : PairProgress(o, Progress(small.$3, 10), group: small.$1, onGroup: small.$2);
  }
  return PageLinks(links: links, without: without.take(3).toList(), nearest: nearest);
}

extension on _Pair {
  int groupOf(LinkSide s, {required bool on}) {
    final n = identical(s, a) ? aOn : bOn;
    return on ? n : common.length - n;
  }
}
