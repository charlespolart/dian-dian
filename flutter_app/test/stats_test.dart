import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/stats.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/models/year_cells.dart';

// Chantier 5, lot 2, task 3: the engine of the Stats page (pure), the plan's
// « Après la relecture des choix » prevailing.

const pageId = 'p';

PageModel tracker({Cadence? cadence = Cadence.daily, bool? scale = true, String? template, String createdAt = '2025-01-01T09:00:00.000Z'}) => PageModel(
      id: pageId, userId: 'u', title: 'T', year: 2026, position: 0, createdAt: createdAt,
      cadence: cadence, scale: scale, template: template, templateForm: template == null ? null : TemplateForm.fresh,
    );

LegendModel colour(String color, int position, {bool inScale = true, bool nothing = false, String? label}) =>
    LegendModel(id: 'l$position', pageId: pageId, color: color, label: label ?? color, position: position, createdAt: '', inScale: inScale, nothing: nothing);

/// Five levels, top first.
final five = [for (var i = 0; i < 5; i++) colour(['#A1', '#A2', '#A3', '#A4', '#A5'][i], i, label: 'L${i + 1}')];

Map<int, YearCells> days(Iterable<(DateTime, String)> coloured) {
  final byYear = <int, List<CellModel>>{};
  for (final (d, color) in coloured) {
    (byYear[d.year] ??= []).add(CellModel(pageId: pageId, year: d.year, month: d.month, day: d.day, color: color, updatedAt: ''));
  }
  return {for (final e in byYear.entries) e.key: YearCells.fromList(pageId, e.key, e.value)};
}

DateTime d(int y, int m, int day) => DateTime(y, m, day);

/// [n] consecutive days from [from] in [color].
Iterable<(DateTime, String)> run(DateTime from, int n, String color) sync* {
  for (var i = 0; i < n; i++) {
    yield (DateTime(from.year, from.month, from.day + i), color);
  }
}

TrackerDays of(PageModel page, List<LegendModel> legends, Iterable<(DateTime, String)> coloured, DateTime today) =>
    TrackerDays.of(page: page, legends: legends, cellsByYear: days(coloured), today: today);

void main() {
  group('a tracker\'s days', () {
    test('the four combinations; an order never asked counts as kinds', () {
      expect(of(tracker(), five, const [], d(2026, 3, 1)).combo, StatsCombo.dailyScale);
      expect(of(tracker(scale: false), five, const [], d(2026, 3, 1)).combo, StatsCombo.dailyKinds);
      expect(of(tracker(scale: null), five, const [], d(2026, 3, 1)).combo, StatsCombo.dailyKinds);
      expect(of(tracker(cadence: null), five, const [], d(2026, 3, 1)).combo, StatsCombo.dailyScale, reason: 'never asked counts as every day');
      expect(of(tracker(cadence: Cadence.occasional), five, const [], d(2026, 3, 1)).combo, StatsCombo.occasionalScale);
      expect(of(tracker(cadence: Cadence.occasional, scale: false), five, const [], d(2026, 3, 1)).combo, StatsCombo.occasionalKinds);
    });

    test('two legends of one colour count as the first; a colour no legend has is a day noted but in no level; days after today count nowhere', () {
      final legends = [colour('#AAAAAA', 0), colour('#aaaaaa', 1), colour('#BBBBBB', 2)];
      final t = of(tracker(), legends, [(d(2026, 3, 1), '#aaaaaa'), (d(2026, 3, 2), '#CCCCCC'), (d(2026, 3, 30), '#BBBBBB')], d(2026, 3, 20));
      expect(t.legendOn(d(2026, 3, 1))!.id, 'l0');
      expect(t.noted(d(2026, 3, 2)), isTrue);
      expect(t.legendOn(d(2026, 3, 2)), isNull);
      expect(t.noted(d(2026, 3, 30)), isFalse, reason: 'after today');
    });

    test('the levels and the top of the scale: in the scale only (apart and « rien » out of the top), top first, at least one', () {
      final sport = [colour('#S1', 0), colour('#S2', 1), colour('#R', 2, inScale: false, nothing: true), colour('#M', 3, inScale: false)];
      final t = of(tracker(), sport, const [], d(2026, 3, 1));
      expect(t.levels.map((l) => l.id), ['l0', 'l1']);
      expect(t.top.map((l) => l.id), ['l0']);
      expect(of(tracker(), five, const [], d(2026, 3, 1)).top.length, 2, reason: '2 of 5');
      expect(of(tracker(), five.take(4).toList(), const [], d(2026, 3, 1)).top.length, 2, reason: '2 of 4');
      expect(of(tracker(), five.take(3).toList(), const [], d(2026, 3, 1)).top.length, 1, reason: '1 of 3');
      expect(of(tracker(), five.take(1).toList(), const [], d(2026, 3, 1)).top.length, 1, reason: 'never 0');
    });

    test('its start: the older of its creation (a local day) and its first day; an unreadable creation: its first day', () {
      expect(of(tracker(createdAt: '2026-02-10T23:30:00.000Z'), five, [(d(2026, 2, 1), '#A1')], d(2026, 3, 1)).start, DateTime.utc(2026, 2, 1));
      expect(of(tracker(createdAt: ''), five, [(d(2026, 2, 5), '#A1')], d(2026, 3, 1)).start, DateTime.utc(2026, 2, 5));
      expect(of(tracker(createdAt: ''), five, const [], d(2026, 3, 1)).start, isNull);
    });
  });

  group('the free cards', () {
    test('Chiffres, every day: days noted this year, the streak across New Year, the best streak of any year, the share of the year', () {
      final t = of(tracker(), five, [...run(d(2025, 6, 1), 12, '#A1'), ...run(d(2025, 12, 30), 3, '#A2')], d(2026, 1, 1));
      final f = figures(t, year: 2026);
      expect([f.noted, f.streak, f.best], [1, 3, 12]);
      expect(f.percent, 0, reason: 'as the sidebar: days noted over the days of the year');
    });

    test('Chiffres: today not noted yet does not break the streak (it runs to yesterday)', () {
      final t = of(tracker(), five, [...run(d(2026, 3, 1), 9, '#A1')], d(2026, 3, 10));
      expect(figures(t, year: 2026).streak, 9);
    });

    test('Chiffres, only when: the count in the year and the days since, as the STATS block', () {
      final t = of(tracker(cadence: Cadence.occasional), five, [(d(2026, 3, 1), '#A1'), (d(2026, 3, 5), '#A1')], d(2026, 3, 10));
      final f = figures(t, year: 2026);
      expect([f.count, f.since], [2, 5]);
    });

    test('Depuis la dernière fois: each colour, its days ago; a colour never used yet says so', () {
      final t = of(tracker(), five.take(3).toList(), [(d(2026, 3, 1), '#A1'), (d(2026, 3, 8), '#A2')], d(2026, 3, 10));
      final s = sinceLast(t);
      expect([for (final e in s) [e.legend.id, e.daysAgo]], [['l0', 9], ['l1', 2], ['l2', null]]);
    });

    test('Ce mois-ci comparé au mois dernier, every day · scale: the top of the scale against the days in the scale, two months of 7 days', () {
      final t = of(tracker(), five, [...run(d(2026, 2, 1), 10, '#A1'), ...run(d(2026, 2, 11), 4, '#A5'), ...run(d(2026, 3, 1), 8, '#A2'), (d(2026, 3, 9), '#X')], d(2026, 3, 9));
      final c = monthVsLast(t, year: 2026)!;
      expect([c.month, c.previous], [DateTime.utc(2026, 3), DateTime.utc(2026, 2)]);
      expect([c.top, c.inScale, c.previousTop, c.previousInScale], [8, 8, 10, 14], reason: 'a colour no legend has is in no denominator');
      expect(c.until, 9);
      expect(c.progress, isNull);
    });

    test('… the month before has under 7 days: this month alone', () {
      final t = of(tracker(), five, [...run(d(2026, 2, 1), 3, '#A1'), ...run(d(2026, 3, 1), 8, '#A2')], d(2026, 3, 20));
      final c = monthVsLast(t, year: 2026)!;
      expect(c.previous, isNull);
      expect(c.inScale, 8);
    });

    test('… the first days of a month (January on its 3rd): December against November, this month\'s progress under it', () {
      final t = of(tracker(), five, [...run(d(2025, 11, 1), 9, '#A1'), ...run(d(2025, 12, 1), 20, '#A2'), ...run(d(2026, 1, 1), 2, '#A1')], d(2026, 1, 3));
      final c = monthVsLast(t, year: 2026)!;
      expect([c.month, c.previous], [DateTime.utc(2025, 12), DateTime.utc(2025, 11)]);
      expect([c.current!.have, c.current!.need], [2, 7]);
      expect(c.until, isNull, reason: 'a complete month');
    });

    test('… kinds: each colour\'s count, month against month; only when: the counts, no threshold', () {
      final kinds = of(tracker(scale: false), five.take(2).toList(), [...run(d(2026, 2, 1), 7, '#A1'), ...run(d(2026, 3, 1), 4, '#A1'), ...run(d(2026, 3, 5), 3, '#A2')], d(2026, 3, 9));
      final k = monthVsLast(kinds, year: 2026)!;
      expect(k.counts, {'l0': 4, 'l1': 3});
      expect(k.previousCounts, {'l0': 7, 'l1': 0});
      final occ = of(tracker(cadence: Cadence.occasional), five, [(d(2026, 2, 3), '#A1'), (d(2026, 3, 2), '#A1'), (d(2026, 3, 6), '#A1')], d(2026, 3, 9));
      final o = monthVsLast(occ, year: 2026)!;
      expect([o.count, o.previousCount, o.until], [2, 1, 9]);
      expect(o.progress, isNull);
    });

    test('… a past year shown: its December; a future year: no card', () {
      final t = of(tracker(), five, [...run(d(2025, 11, 1), 9, '#A1'), ...run(d(2025, 12, 1), 9, '#A1')], d(2026, 3, 9));
      expect(monthVsLast(t, year: 2025)!.month, DateTime.utc(2025, 12));
      expect(monthVsLast(t, year: 2027), isNull);
    });

    test('… its 7 days are days in the scale: a colour no legend has does not reach the threshold', () {
      final t = of(tracker(), five, [...run(d(2026, 3, 10), 6, '#A1'), (d(2026, 3, 16), '#X')], d(2026, 3, 20));
      expect(monthVsLast(t, year: 2026)!.progress!.have, 6);
    });

    test('… under its threshold it says where it stands', () {
      final t = of(tracker(), five, [...run(d(2026, 3, 10), 4, '#A1')], d(2026, 3, 20));
      final c = monthVsLast(t, year: 2026)!;
      expect([c.progress!.have, c.progress!.need], [4, 7]);
    });

    test('Ce jour-là, l\'an dernier: the colour of that day, never its comment; 29 February → 28; an empty day; ready after a year', () {
      final t = of(tracker(), five, [(d(2025, 3, 9), '#A2'), (d(2025, 2, 28), '#A1')], d(2026, 3, 9));
      final y = lastYear(t)!;
      expect([y.date, y.legend?.id, y.noted, y.daysLeft], [DateTime.utc(2025, 3, 9), 'l1', true, null]);
      final leap = of(tracker(createdAt: '2023-01-01T00:00:00Z'), five, [(d(2023, 2, 28), '#A1')], d(2024, 2, 29));
      expect(lastYear(leap)!.date, DateTime.utc(2023, 2, 28));
      final empty = of(tracker(), five, [(d(2025, 3, 1), '#A1')], d(2026, 3, 9));
      expect([lastYear(empty)!.noted, lastYear(empty)!.legend], [false, null]);
      final young = of(tracker(createdAt: '2026-03-01T00:00:00Z'), five, [(d(2026, 3, 2), '#A1')], d(2026, 3, 9));
      expect(lastYear(young)!.daysLeft, 357);
      expect(lastYear(of(tracker(createdAt: ''), five, const [], d(2026, 3, 9))), isNull, reason: 'no day at all: no countdown');
    });

    test('dates are calendar days: a streak across the change of time (29–30 March) has no hole', () {
      final t = of(tracker(), five, [...run(d(2026, 3, 27), 6, '#A1')], d(2026, 4, 1));
      expect(figures(t, year: 2026).streak, 6);
    });
  });
}
