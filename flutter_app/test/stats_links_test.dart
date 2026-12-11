import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/stats.dart';
import 'package:dian_dian/data/stats_links.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/models/year_cells.dart';

// Chantier 5, lot 3, task 3: the links between trackers (pure), the plan's
// « Après la relecture des choix » prevailing.

final today = DateTime(2026, 6, 30);
final _today = today;
DateTime day(int i) => DateTime(2026, 1, 1 + i);

PageModel page(String id, {Cadence cadence = Cadence.daily, bool? scale = true, int position = 0}) => PageModel(
      id: id, userId: 'u', title: id, year: 2026, position: position, createdAt: '2026-01-01T08:00:00Z', cadence: cadence, scale: scale,
    );

/// [n] legends of [id], top first; [nothing]: the last one is its « rien ».
List<LegendModel> legends(String id, int n, {bool nothing = false}) => [
      for (var i = 0; i < n; i++)
        LegendModel(id: '$id$i', pageId: id, color: '#$id$i', label: '$id$i', position: i, createdAt: '', nothing: nothing && i == n - 1),
    ];

TrackerDays tracker(PageModel p, List<LegendModel> ls, Map<int, int> levelOn, {DateTime? today}) {
  final cells = [
    for (final e in levelOn.entries)
      CellModel(pageId: p.id, year: day(e.key).year, month: day(e.key).month, day: day(e.key).day, color: ls[e.value].color, updatedAt: ''),
  ];
  return TrackerDays.of(page: p, legends: ls, cellsByYear: {2026: YearCells.fromList(p.id, 2026, cells)}, today: today ?? _today);
}

/// A daily scale of 5 levels: on (level 0) for the days of [on] among [noted], level 3 otherwise.
TrackerDays scale(String id, Iterable<int> noted, bool Function(int i) on, {int position = 0}) =>
    tracker(page(id, position: position), legends(id, 5), {for (final i in noted) i: on(i) ? 0 : 3});

/// A tracker « seulement quand » coloured on [on].
TrackerDays occasional(String id, Iterable<int> on, {int position = 0}) =>
    tracker(page(id, cadence: Cadence.occasional, position: position), legends(id, 2), {for (final i in on) i: 0});

Iterable<int> range(int from, int to) => [for (var i = from; i < to; i++) i];

void main() {
  test('Sommeil × Humeur: one link, the page\'s own tracker as the condition, the same p from both pages', () {
    final s = scale('S', range(0, 70), (i) => i < 37);
    final h = scale('H', range(0, 70), (i) => i < 29 || (i >= 37 && i < 46), position: 1);
    final fromS = linksOf(s, [h], year: 2026);
    final l = fromS.links.single;
    expect(l.condition.t.page.id, 'S');
    expect([l.onSaid, l.onAll, l.offSaid, l.offAll, l.common], [29, 37, 9, 33, 70]);
    expect(l.days.length, 37);
    final fromH = linksOf(h, [s], year: 2026).links.single;
    expect(fromH.condition.t.page.id, 'H');
    expect([fromH.onSaid, fromH.onAll, fromH.offSaid, fromH.offAll], [29, 38, 8, 32]);
    expect(fromH.p, closeTo(l.p, 1e-12));
  });

  test('Sport « seulement quand » × Énergie: Sport is the condition on both pages; its empty days count « off »', () {
    final sport = occasional('Sport', range(0, 40));
    final energie = scale('E', range(0, 91), (i) => i < 31 || (i >= 40 && i < 62), position: 1);
    for (final (p, o) in [(energie, sport), (sport, energie)]) {
      final l = linksOf(p, [o], year: 2026).links.single;
      expect(l.condition.t.page.id, 'Sport');
      expect([l.onSaid, l.onAll, l.offSaid, l.offAll], [31, 40, 22, 51]);
    }
  });

  test('29 days in common: no link, the nearest pair 29 / 30', () {
    final r = linksOf(scale('A', range(0, 29), (i) => i < 15), [scale('B', range(0, 29), (i) => i < 15)], year: 2026);
    expect(r.links, isEmpty);
    expect([r.nearest!.other.page.id, r.nearest!.progress.have, r.nearest!.progress.need, r.nearest!.group], ['B', 29, 30, null]);
  });

  test('a group of 9: the nearest pair names it, 9 / 10', () {
    final a = scale('A', range(0, 60), (i) => i < 9);
    final r = linksOf(a, [scale('B', range(0, 60), (i) => i < 9)], year: 2026);
    expect(r.links, isEmpty);
    expect([r.nearest!.progress.have, r.nearest!.progress.need, r.nearest!.group!.t.page.id, r.nearest!.onGroup], [9, 10, 'A', true]);
  });

  test('past the thresholds, independent: no link, said « pas de lien net »', () {
    final r = linksOf(scale('A', range(0, 60), (i) => i.isEven), [scale('B', range(0, 60), (i) => i % 4 < 2)], year: 2026);
    expect(r.links, isEmpty);
    expect(r.nearest, isNull);
    expect([for (final w in r.without) [w.other.page.id, w.common]], [['B', 60]]);
  });

  test('two trackers « seulement quand » are never a pair: nothing at all', () {
    final r = linksOf(occasional('A', range(0, 50)), [occasional('B', range(0, 50))], year: 2026);
    expect([r.links, r.without], [isEmpty, isEmpty]);
    expect(r.nearest, isNull);
  });

  group('the sides', () {
    final w = (from: DateTime.utc(2025, 7, 1), to: DateTime.utc(2026, 6, 30));
    test('every day: a scale, its top; kinds, one per colour; with « rien », one side « avec »; two colours exactly, one side', () {
      expect([for (final s in sidesOf(scale('A', range(0, 5), (i) => true), window: w)) s.kind], [SideKind.scale]);
      final kinds = tracker(page('K', scale: false), legends('K', 3), {0: 0, 1: 1, 2: 2});
      expect([for (final s in sidesOf(kinds, window: w)) s.colour!.id], ['K0', 'K1', 'K2']);
      final sport = tracker(page('S', scale: false), legends('S', 3, nothing: true), {0: 0, 1: 2});
      expect([for (final s in sidesOf(sport, window: w)) [s.kind, s.colour, s.on.length, s.noted.length]], [[SideKind.colour, null, 1, 2]]);
      final reading = tracker(page('R'), legends('R', 4, nothing: true), {0: 0, 1: 3});
      expect([for (final s in sidesOf(reading, window: w)) s.kind], [SideKind.colour], reason: 'a scale with « rien »: the days « avec »');
      final pill = tracker(page('P', scale: false), legends('P', 2), {0: 0, 1: 1});
      expect(sidesOf(pill, window: w).length, 1, reason: 'Prise / Oubliée: the same table twice');
      expect(sidesOf(occasional('O', [0]), window: w).single.kind, SideKind.colour);
      expect(sidesOf(tracker(page('One'), legends('One', 1), {0: 0}), window: w), isEmpty, reason: 'a scale of one level says nothing');
    });

    test('a tracker « seulement quand »: a day in a colour no legend has is neither on nor off', () {
      final p = page('O', cadence: Cadence.occasional);
      final ls = legends('O', 2);
      final cells = [CellModel(pageId: 'O', year: 2026, month: 1, day: 1, color: ls[0].color, updatedAt: ''), CellModel(pageId: 'O', year: 2026, month: 1, day: 2, color: '#ZZZZZZ', updatedAt: '')];
      final t = TrackerDays.of(page: p, legends: ls, cellsByYear: {2026: YearCells.fromList('O', 2026, cells)}, today: today);
      final side = sidesOf(t, window: w).single;
      expect(side.noted.contains(DateTime.utc(2026, 1, 2)), isFalse);
      expect(side.noted.contains(DateTime.utc(2026, 1, 3)), isTrue);
      expect(side.on, {DateTime.utc(2026, 1, 1)});
    });
  });

  test('a kinds tracker of several colours against one scale: one link per pair of trackers, the smallest p', () {
    final kinds = tracker(page('K', scale: false), legends('K', 3), {for (final i in range(0, 90)) i: i < 30 ? 0 : (i < 60 ? 1 : 2)});
    final e = scale('E', range(0, 90), (i) => i < 28 || (i >= 30 && i < 50) || (i >= 60 && i < 75), position: 1);
    final r = linksOf(e, [kinds], year: 2026);
    expect(r.links.length, 1);
    expect(r.links.single.condition.colour!.id, 'K0', reason: 'K0: 28 of 30 against 35 of 60, the strongest');
  });

  test('a significant pair of a small effect (|φ| 0.19 < 0.2, p 0.016) is no link; 0.21 is', () {
    final a = scale('A', range(0, 180), (i) => i < 90);
    TrackerDays b(int said) => scale('B', range(0, 180), (i) => i < said || (i >= 90 && i < 90 + (99 - said)), position: 1);
    final small = linksOf(a, [b(58)], year: 2026);
    expect(small.links, isEmpty);
    expect(small.without.single.common, 180);
    expect(linksOf(a, [b(59)], year: 2026).links.single.phi, closeTo(0.212, 0.001));
  });

  test('four strong pairs: three links, the smallest p first', () {
    final a = scale('A', range(0, 80), (i) => i < 40);
    final others = [
      for (final (k, strong) in [(1, 30), (2, 38), (3, 34), (4, 32)])
        scale('B$k', range(0, 80), (i) => i < strong || (i >= 40 && i < 40 + (40 - strong)), position: k),
    ];
    final r = linksOf(a, others, year: 2026);
    expect([for (final l in r.links) l.outcome.t.page.id], ['B2', 'B3', 'B4']);
    expect([for (final l in accountLinks([a, ...others], year: 2026, pageId: 'A')) if (l.condition.t.page.id == 'A') l.outcome.t.page.id]..sort(), ['B1', 'B2', 'B3', 'B4'],
        reason: 'B1 is a link too, the fourth');
    expect([for (final w in r.without) w.other.page.id], isEmpty, reason: 'a fourth link is never « Pas de lien net »');
    expect(r.nearest, isNull);
  });

  test('a locked tracker: never named, but counted in the family — the other links are the same locked or not', () {
    final a = scale('A', range(0, 60), (i) => i < 30);
    final b = scale('B', range(0, 60), (i) => i < 21 || (i >= 30 && i < 39), position: 1);
    final c = scale('C', range(0, 60), (i) => i < 29 || (i >= 30 && i < 31), position: 2);
    final open = linksOf(a, [b, c], year: 2026);
    final locked = linksOf(a, [b, c], year: 2026, locked: {'C'});
    expect([for (final l in open.links) l.outcome.t.page.id], ['C', 'B']);
    expect([for (final l in locked.links) l.outcome.t.page.id], ['B']);
    expect(locked.links.single.p, open.links.last.p);
    final weak = scale('W', range(0, 29), (i) => i < 15, position: 3);
    expect(linksOf(a, [weak], year: 2026, locked: {'W'}).nearest, isNull, reason: 'never named in a progress either');
  });

  test('the family: a pair of p ≈ 0.03 is a link alone, not among 19 tests', () {
    // A and B: [[20, 10], [10, 20]] over 60 days.
    final a = scale('A', range(0, 60), (i) => i < 30);
    final b = scale('B', range(0, 60), (i) => i < 20 || (i >= 30 && i < 40), position: 1);
    final alone = linksOf(a, [b], year: 2026);
    expect(alone.links.single.p, inInclusiveRange(0.005, 0.05));
    // Nine trackers « seulement quand », each on half of every cell of A × B: independent of both (p = 1).
    final cs = [
      for (var k = 0; k < 9; k++) occasional('C$k', [for (final i in range(0, 60)) if ((i ~/ 2 + k).isEven) i], position: 2 + k),
    ];
    final crowded = linksOf(a, [b, ...cs], year: 2026);
    expect(crowded.links, isEmpty);
    expect(linksOf(a, [b, ...cs], year: 2026, locked: {for (final c in cs) c.page.id}).links, isEmpty, reason: 'locked, they still count');
  });

  test('ten independent trackers of random days over a year: no link (fixed seed; the rule is never tuned to pass)', () {
    var seed = 20261208;
    int next(int n) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      return (seed >> 8) % n;
    }

    final trackers = [
      for (var k = 0; k < 10; k++)
        tracker(page('R$k', position: k), legends('R$k', 5), {for (final i in range(0, 365)) if (next(10) < 8) i: next(5)}, today: DateTime(2026, 12, 31)),
    ];
    expect(trackers.first.days.length, greaterThan(250), reason: 'the whole year');
    for (final t in trackers) {
      expect(linksOf(t, [for (final o in trackers) if (!identical(o, t)) o], year: 2026).links, isEmpty, reason: t.page.id);
    }
  });

  test('accountLinks: every link of the account, the page optional', () {
    final s = scale('S', range(0, 70), (i) => i < 37);
    final h = scale('H', range(0, 70), (i) => i < 29 || (i >= 37 && i < 46), position: 1);
    expect(accountLinks([s, h], year: 2026).length, 1);
    expect(accountLinks([s, h], year: 2026, pageId: 'H').single.condition.t.page.id, 'H');
  });

  test('accountLinks with locked trackers: counted in the family, never returned', () {
    final a = scale('A', range(0, 60), (i) => i < 30);
    final b = scale('B', range(0, 60), (i) => i < 21 || (i >= 30 && i < 39), position: 1);
    final c = scale('C', range(0, 60), (i) => i < 29 || (i >= 30 && i < 31), position: 2);
    final open = accountLinks([a, b, c], year: 2026);
    final locked = accountLinks([a, b, c], year: 2026, locked: {'C'});
    expect(open.length, greaterThan(locked.length));
    expect([for (final l in locked) ...[l.condition.t.page.id, l.outcome.t.page.id]], isNot(contains('C')));
    final ab = open.firstWhere((l) => {l.condition.t.page.id, l.outcome.t.page.id}.containsAll({'A', 'B'}));
    expect(locked.single.p, ab.p, reason: 'the same family');
  });

  test('Sport\'s Repos — its « rien », outside the scale — counts « off »; Malade, apart, neither', () {
    final p = page('Sport');
    final ls = [
      LegendModel(id: 'e0', pageId: 'Sport', color: '#e0', label: 'Séance', position: 0, createdAt: ''),
      LegendModel(id: 'e1', pageId: 'Sport', color: '#e1', label: 'Un peu', position: 1, createdAt: ''),
      LegendModel(id: 'e2', pageId: 'Sport', color: '#e2', label: 'Repos', position: 2, createdAt: '', inScale: false, nothing: true),
      LegendModel(id: 'e3', pageId: 'Sport', color: '#e3', label: 'Malade', position: 3, createdAt: '', inScale: false),
    ];
    final t = tracker(p, ls, {0: 0, 1: 1, 2: 2, 3: 2, 4: 3});
    final side = sidesOf(t, window: (from: day(0), to: day(10))).single;
    expect([side.noted.length, side.on.length], [4, 2]);
  });

  test('Habitudes: Raté, its bottom, counts « off » as Repos does — the days « avec » are the days done (Charles, 2026-12-11)', () {
    final p = PageModel(id: 'Hab', userId: 'u', title: 'Méditer', year: 2026, position: 0, createdAt: '2026-01-01T08:00:00Z', cadence: Cadence.daily, scale: true, template: 'habits');
    final ls = [
      LegendModel(id: 'h0', pageId: 'Hab', color: '#h0', label: 'Fait', position: 0, createdAt: ''),
      LegendModel(id: 'h1', pageId: 'Hab', color: '#h1', label: 'À moitié', position: 1, createdAt: ''),
      LegendModel(id: 'h2', pageId: 'Hab', color: '#h2', label: 'Repos', position: 2, createdAt: '', inScale: false, nothing: true),
      LegendModel(id: 'h3', pageId: 'Hab', color: '#h3', label: 'Raté', position: 3, createdAt: ''),
    ];
    final t = tracker(p, ls, {0: 0, 1: 1, 2: 2, 3: 3, 4: 3, 5: 0});
    final side = sidesOf(t, window: (from: day(0), to: day(10))).single;
    expect([side.noted.length, side.on.length], [6, 3]);
    expect([for (final d in side.on) d.day]..sort(), [1, 2, 6], reason: 'Fait, À moitié, Fait: never Raté nor Repos');
  });
}
