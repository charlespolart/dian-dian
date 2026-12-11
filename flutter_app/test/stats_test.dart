import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/rhythm.dart';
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
    test('Chiffres, every day: days noted this year, the streak within the year as the sidebar (New Year starts it again), the best streak of any year, the share of the year', () {
      final t = of(tracker(), five, [...run(d(2025, 6, 1), 12, '#A1'), ...run(d(2025, 12, 30), 3, '#A2')], d(2026, 1, 1));
      final f = figures(t, year: 2026);
      expect([f.noted, f.streak, f.best], [1, 1, 12], reason: 'the year\'s cards follow its calendar (spec « La période »), as the sidebar');
      expect(f.percent, 0, reason: 'as the sidebar: days noted over the days of the year');
    });

    test('Chiffres, a past year shown: the streak that ended on its 31 December, as the sidebar; a future year: none', () {
      final t = of(tracker(), five, [...run(d(2024, 12, 25), 7, '#A1'), ...run(d(2025, 12, 1), 5, '#A2'), ...run(d(2026, 3, 1), 9, '#A1')], d(2026, 3, 10));
      expect(figures(t, year: 2025).streak, 0, reason: '31 December 2025 not noted: no streak that year');
      expect(figures(t, year: 2024).streak, 7, reason: 'the run that ended on 31 December 2024');
      expect(figures(t, year: 2027).streak, 0);
      expect(figures(t, year: 2026).streak, 9);
    });

    test('Chiffres, a past year: 31 December empty, the run that ended on the 30th, as the sidebar; never into the year before (review)', () {
      final t = of(tracker(), five, [...run(d(2025, 12, 1), 30, '#A1'), ...run(d(2024, 12, 20), 12, '#A2')], d(2026, 3, 10));
      expect(figures(t, year: 2025).streak, 30, reason: 'the sidebar falls back to 30 December when the 31st is empty');
      final full = of(tracker(), five, [...run(d(2024, 12, 20), 12 + 365, '#A1')], d(2026, 3, 10));
      expect(figures(full, year: 2025).streak, 365, reason: 'from 1 January only, as the sidebar');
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

  group('the Premium cards', () {
    /// Sommeil from its template, its shape kept: 9 h et + … 5 h et −.
    final sleep = [for (var i = 0; i < 5; i++) LegendModel(id: 's$i', pageId: pageId, color: '#S$i', label: ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'][i], position: i, createdAt: '', templateSlot: i)];
    PageModel sleepPage() => tracker(template: 'sleep');

    test('Niveau du mois: between two labels, nearer one, with the counts of each level; 7 days in the scale', () {
      final t = of(tracker(), five, [...run(d(2026, 3, 1), 6, '#A2'), ...run(d(2026, 3, 7), 4, '#A3')], d(2026, 3, 20));
      final m = monthLevel(t, year: 2026)!;
      expect([m.above!.id, m.below!.id, m.nearest.id], ['l1', 'l2', 'l1'], reason: 'L2 ×6, L3 ×4: between L2 and L3, nearer L2');
      expect(m.distribution, {'l0': 0, 'l1': 6, 'l2': 4, 'l3': 0, 'l4': 0});
      final lower = of(tracker(), five, [...run(d(2026, 3, 1), 4, '#A2'), ...run(d(2026, 3, 5), 6, '#A3')], d(2026, 3, 20));
      expect(monthLevel(lower, year: 2026)!.nearest.id, 'l2', reason: 'L2 ×4, L3 ×6: nearer L3');
      expect(m.minutes, isNull);
      final few = of(tracker(), five, [...run(d(2026, 3, 1), 6, '#A2')], d(2026, 3, 20));
      expect(monthLevel(few, year: 2026)!.progress!.have, 6);
    });

    test('… a template with values says it in its unit: Sommeil 8 h 10, rounded to 5 minutes, « environ » when a bound counts', () {
      final t = of(sleepPage(), sleep, [...run(d(2026, 3, 1), 5, '#S1'), ...run(d(2026, 3, 6), 1, '#S2'), (d(2026, 3, 7), '#S0')], d(2026, 3, 20));
      final m = monthLevel(t, year: 2026)!;
      expect(m.minutes, 480, reason: '(5×480 + 420 + 540) / 7 = 480, rounded to 5 minutes');
      expect(m.about, isTrue, reason: '9 h et + counted');
      final odd = of(sleepPage(), sleep, [...run(d(2026, 3, 1), 6, '#S1'), (d(2026, 3, 7), '#S0')], d(2026, 3, 20));
      expect(monthLevel(odd, year: 2026)!.minutes, 490, reason: '(6×480 + 540) / 7 = 488.6 → 490');
      final lost = of(sleepPage(), [...sleep, colour('#ZZ', 9)], [...run(d(2026, 3, 1), 7, '#S1')], d(2026, 3, 20));
      expect(monthLevel(lost, year: 2026)!.minutes, isNull, reason: 'its shape lost: labels, not minutes');
    });

    test('Tendance: a sentence when the nearest label changes between two months of 7 days; « stable » only when every month kept it', () {
      final up = of(tracker(), five, [...run(d(2026, 1, 1), 10, '#A4'), ...run(d(2026, 3, 1), 10, '#A2')], d(2026, 3, 20));
      final tr = trend(t: up, year: 2026)!;
      expect([tr.kind, tr.from, tr.to, tr.fromNearest!.id, tr.toNearest!.id], [TrendKind.changed, DateTime.utc(2026, 1), DateTime.utc(2026, 3), 'l3', 'l1']);
      final flat = of(tracker(), five, [...run(d(2026, 1, 1), 10, '#A2'), ...run(d(2026, 2, 1), 10, '#A2'), ...run(d(2026, 3, 1), 10, '#A2')], d(2026, 3, 20));
      expect(trend(t: flat, year: 2026)!.kind, TrendKind.stable);
      final dip = of(tracker(), five, [...run(d(2026, 1, 1), 10, '#A2'), ...run(d(2026, 2, 1), 10, '#A5'), ...run(d(2026, 3, 1), 10, '#A2')], d(2026, 3, 20));
      expect(trend(t: dip, year: 2026)!.kind, TrendKind.ends, reason: 'a dip in the middle is not hidden');
      final one = of(tracker(), five, [...run(d(2026, 3, 1), 10, '#A2')], d(2026, 3, 20));
      expect([trend(t: one, year: 2026)!.progress!.have, trend(t: one, year: 2026)!.progress!.need], [1, 2]);
    });

    test('… with values: the difference of the two averages shown (1 h 35 adds up)', () {
      final t = of(sleepPage(), sleep, [...run(d(2026, 1, 1), 10, '#S3'), ...run(d(2026, 3, 1), 10, '#S1')], d(2026, 3, 20));
      final tr = trend(t: t, year: 2026)!;
      expect([tr.fromMinutes, tr.toMinutes], [360, 480]);
    });

    test('… with uneven values (Lecture: 1 h et +, 30 min, 15 min, Rien): each month\'s nearest level by its minutes, so 25 min → 10 min is a change', () {
      final lecture = [
        for (final (i, c) in ['#R0', '#R1', '#R2', '#R3'].indexed)
          LegendModel(id: 'r$i', pageId: pageId, color: c, label: c, position: i, createdAt: '', templateSlot: i, nothing: i == 3),
      ];
      // September: 5 × 1 h, 10 × 30 min, 6 × 15 min, 9 × rien = 25 min a day;
      // December: 2 × 30 min, 2 × 15 min, 6 × rien = 10 min a day. By rank
      // both months round to 15 min; by minutes they are 30 min, then 15 min.
      final t = of(tracker(template: 'reading'), lecture, [
        ...run(d(2026, 9, 1), 5, '#R0'), ...run(d(2026, 9, 6), 10, '#R1'), ...run(d(2026, 9, 16), 6, '#R2'), ...run(d(2026, 9, 22), 9, '#R3'),
        ...run(d(2026, 10, 1), 30, '#R2'), ...run(d(2026, 11, 1), 30, '#R2'),
        ...run(d(2026, 12, 1), 2, '#R1'), ...run(d(2026, 12, 3), 2, '#R2'), ...run(d(2026, 12, 5), 6, '#R3'),
      ], d(2026, 12, 10));
      final tr = trend(t: t, year: 2026)!;
      expect([tr.fromMinutes, tr.toMinutes], [25, 10]);
      expect([tr.kind, tr.fromNearest!.id, tr.toNearest!.id], [TrendKind.changed, 'r1', 'r2']);
    });

    test('Combien de fois et à quel niveau, only when: the count in its unit, the days so far, the most frequent levels; the usual intensity from 3 times', () {
      final t = of(tracker(cadence: Cadence.occasional, createdAt: '2026-01-01T09:00:00Z'), five.take(3).toList(),
          [(d(2026, 3, 2), '#A3'), (d(2026, 3, 4), '#A3'), (d(2026, 3, 9), '#A2'), (d(2026, 2, 1), '#A1')], d(2026, 3, 20));
      final h = howMany(t, year: 2026)!;
      expect([h.count, h.days, h.until], [3, 20, 20]);
      expect([for (final e in h.levels) [e.$1.id, e.$2]], [['l2', 2], ['l1', 1]]);
      expect(h.usual!.id, 'l2', reason: '4 times in the 12 months: L3 twice, L2 once, L1 once');
      final twice = of(tracker(cadence: Cadence.occasional, createdAt: '2026-01-01T09:00:00Z'), five, [(d(2026, 3, 2), '#A3'), (d(2026, 3, 9), '#A2')], d(2026, 3, 20));
      expect(howMany(twice, year: 2026)!.usual, isNull, reason: 'under 3 times');
      final young = of(tracker(cadence: Cadence.occasional, createdAt: '2026-03-10T09:00:00Z'), five, [(d(2026, 3, 12), '#A1')], d(2026, 3, 20));
      expect([howMany(young, year: 2026)!.progress!.have, howMany(young, year: 2026)!.progress!.need], [10, 30]);
    });

    test('… every day with a « rien » colour: the days « avec » over the days noted, and per week in that month (review: never the 12 months beside it)', () {
      final sport = [colour('#S1', 0), colour('#S2', 1), colour('#R', 2, inScale: false, nothing: true), colour('#M', 3, inScale: false)];
      final t = of(tracker(), sport, [for (var i = 0; i < 28; i++) (d(2026, 2, 1 + i), i % 7 < 3 ? '#S1' : '#R')], d(2026, 3, 1));
      final h = howMany(t, year: 2026)!;
      expect(h.month, DateTime.utc(2026, 2), reason: 'the first days of March: February');
      expect([h.count, h.days], [12, 28]);
      expect(h.perWeek, closeTo(3.0, 0.01));
      final fiveWeeks = of(tracker(), sport, [for (var i = 0; i < 35; i++) (d(2026, 1, 20 + i), i % 7 < 2 ? '#S1' : '#R')], d(2026, 3, 1));
      expect(howMany(fiveWeeks, year: 2026)!.perWeek, closeTo(6 * 7 / 23, 0.01), reason: 'February: 6 days « avec » over its 23 days noted, January aside');
      expect(howMany(of(tracker(), five, const [], d(2026, 3, 1)), year: 2026), isNull, reason: 'every day without a « rien » colour: no such card');
    });

    test('Mois par mois: each month of the year shown, each colour and the days not noted (every day); none before an occasional tracker\'s start', () {
      final daily = of(tracker(createdAt: '2026-01-01T09:00:00Z'), five.take(2).toList(), [...run(d(2026, 1, 1), 20, '#A1'), ...run(d(2026, 2, 1), 5, '#A2')], d(2026, 2, 10));
      final mm = monthByMonth(daily, year: 2026);
      expect([for (final m in mm) [m.month.month, m.counts['l0'], m.counts['l1'], m.notNoted]], [[1, 20, 0, 11], [2, 0, 5, 5]]);
      final occ = of(tracker(cadence: Cadence.occasional, createdAt: '2026-03-05T09:00:00Z'), five, [(d(2026, 3, 6), '#A1')], d(2026, 4, 10));
      expect([for (final m in monthByMonth(occ, year: 2026)) m.month.month], [3, 4]);
    });

    test('… a template with values: each month\'s average in its unit (Sommeil\'s nights), and the nearest level', () {
      final t = of(sleepPage(), sleep, [...run(d(2026, 1, 1), 4, '#S1'), ...run(d(2026, 1, 5), 4, '#S3'), ...run(d(2026, 2, 1), 3, '#S2')], d(2026, 2, 10));
      final mm = monthByMonth(t, year: 2026);
      expect([for (final m in mm) [m.minutes, m.nearest?.id]], [[420, 's2'], [420, 's2']]);
      final own = of(tracker(), five, [...run(d(2026, 1, 1), 4, '#A1')], d(2026, 1, 10));
      expect([monthByMonth(own, year: 2026).single.minutes, monthByMonth(own, year: 2026).single.nearest?.id], [null, 'l0']);
    });

    test('Jour de la semaine: the colours of each weekday over the last 12 months', () {
      final t = of(tracker(scale: false), five.take(2).toList(), [(d(2026, 3, 1), '#A1'), (d(2026, 3, 8), '#A1'), (d(2026, 3, 9), '#A2'), (d(2024, 3, 2), '#A1')], d(2026, 3, 20));
      final w = weekday(t, year: 2026);
      expect(w[DateTime.sunday]!['l0'], 2, reason: '1 and 8 March 2026 are Sundays');
      expect(w[DateTime.monday]!['l1'], 1);
      expect(w.values.fold<int>(0, (n, m) => n + m.values.fold(0, (a, b) => a + b)), 3, reason: '2024 is out of the 12 months');
    });

    test('the cards of a template, while its shape holds: Sommeil\'s nights of 5 h or less (7 nights), Sport\'s longest run without Repos (14 days)', () {
      final t = of(sleepPage(), sleep, [...run(d(2026, 3, 1), 6, '#S1'), ...run(d(2026, 3, 7), 2, '#S4')], d(2026, 3, 20));
      final s = special(t, year: 2026)!;
      expect([s.kind, s.count, s.of], [SpecialKind.shortNights, 2, 8]);
      final sportLegends = [
        LegendModel(id: 'e0', pageId: pageId, color: '#E0', label: 'Séance', position: 0, createdAt: '', templateSlot: 0),
        LegendModel(id: 'e1', pageId: pageId, color: '#E1', label: 'Un peu', position: 1, createdAt: '', templateSlot: 1),
        LegendModel(id: 'e2', pageId: pageId, color: '#E2', label: 'Repos', position: 2, createdAt: '', inScale: false, nothing: true, templateSlot: 2),
        LegendModel(id: 'e3', pageId: pageId, color: '#E3', label: 'Malade', position: 3, createdAt: '', inScale: false, templateSlot: 3),
      ];
      final sport = of(tracker(template: 'exercise'), sportLegends,
          [...run(d(2026, 3, 1), 5, '#E0'), (d(2026, 3, 6), '#E2'), ...run(d(2026, 3, 7), 6, '#E1'), (d(2026, 3, 13), '#E2'), ...run(d(2026, 3, 14), 2, '#E0')], d(2026, 3, 20));
      final r = special(sport, year: 2026)!;
      expect([r.kind, r.count], [SpecialKind.longestWithoutRest, 6]);
      expect(special(of(tracker(), five, const [], d(2026, 3, 20)), year: 2026), isNull, reason: 'one\'s own tracker: none');
      expect(special(of(sleepPage(), [...sleep, colour('#ZZ', 9)], [...run(d(2026, 3, 1), 8, '#S1')], d(2026, 3, 20)), year: 2026), isNull,
          reason: 'its shape lost: no card of its own');
    });

    test('Dépenses: the « 0 € » days of the month shown, and the card says which month (a past year: its December)', () {
      final spend = [
        for (var i = 0; i < 5; i++)
          LegendModel(id: 'm$i', pageId: pageId, color: '#M$i', label: ['100 € et +', '30–99 €', '10–29 €', '1–9 €', '0 €'][i], position: i, createdAt: '', nothing: i == 4, templateSlot: i),
      ];
      final t = of(tracker(template: 'spending'), spend, [...run(d(2025, 12, 1), 5, '#M2'), ...run(d(2025, 12, 6), 3, '#M4')], d(2026, 3, 20));
      final s = special(t, year: 2025)!;
      expect([s.kind, s.count, s.of, s.month], [SpecialKind.noSpendDays, 3, 8, DateTime.utc(2025, 12)]);
    });
  });

  group('the rhythm card', () {
    /// Starts every [gaps] days from [first], each [length] days long.
    Iterable<(DateTime, String)> starts(DateTime first, List<int> gaps, {int length = 1, String color = '#A1'}) sync* {
      var at = first;
      for (var i = 0; i <= gaps.length; i++) {
        yield* run(at, length, color);
        if (i < gaps.length) at = DateTime(at.year, at.month, at.day + gaps[i]);
      }
    }

    PageModel occ({String? template, bool scale = true}) => tracker(cadence: Cadence.occasional, scale: scale, template: template, createdAt: '2025-01-01T00:00:00Z');

    test('the habitual gap: the median of the last six kept; its range and the gaps counted over 12 months', () {
      final t = of(occ(), five, starts(d(2026, 1, 1), [2, 3, 2, 4, 2, 6, 3, 2]), d(2026, 2, 20));
      final r = rhythmCard(t, year: 2026)!;
      expect(r.habitual, 2.5, reason: 'last six: 2, 4, 2, 6, 3, 2 — in days, nothing set aside');
      expect([r.shortest, r.longest, r.gaps], [2, 6, 8]);
      expect(r.unit, RhythmUnit.days);
      final changed = of(occ(), five, starts(d(2025, 6, 1), [10, 10, 10, 10, 10, 10, 3, 3, 3, 3, 3, 3]), d(2025, 10, 1));
      expect(rhythmCard(changed, year: 2025)!.habitual, 3, reason: 'the last six only: the rhythm as it is now');
    });

    test('a gap over 1.7 times the median of the others is set aside (« sans doute un mois non noté »), unless counted', () {
      final cycle = [for (var i = 0; i < 5; i++) colour(['#C1', '#C2', '#C3', '#C4', '#C5'][i], i)];
      final days = starts(d(2025, 6, 1), [28, 29, 27, 59, 28, 30], length: 5, color: '#C1');
      final t = of(occ(template: null), cycle, days, d(2026, 1, 20));
      final r = rhythmCard(t, year: 2026)!;
      expect(r.unit, RhythmUnit.times, reason: 'lot 1\'s rule: a 59-day gap changes nothing');
      expect(r.habitual, 28, reason: '28, 29, 27, 28, 30 kept');
      final ignored = r.recent.where((e) => e.ignored).single;
      expect(ignored.gapBefore, 59);
      final counted = rhythmCard(t, year: 2026, counted: {ignored.start})!;
      expect(counted.habitual, 28.5, reason: 'the six again');
      expect(counted.recent.where((e) => e.ignored), isEmpty);
      expect(r.duration, 5, reason: 'in times, the usual length of an episode');
    });

    test('under 3 gaps kept, it says where it stands', () {
      final t = of(occ(), five, starts(d(2026, 1, 1), [5, 6]), d(2026, 1, 20));
      final r = rhythmCard(t, year: 2026)!;
      expect([r.progress!.have, r.progress!.need], [2, 3]);
      expect(r.habitual, isNull);
    });

    test('the longest period without: over 12 months, the gap still open up to today counts', () {
      final t = of(occ(), five, starts(d(2026, 1, 1), [3, 3, 3]), d(2026, 2, 20));
      expect(rhythmCard(t, year: 2026)!.longestWithout, 41, reason: 'after 10 January, up to 20 February');
    });

    test('the last times: date, intensity (its highest level), the gap before, the first, the one going on', () {
      final days = [...run(d(2026, 1, 1), 2, '#A3'), (d(2026, 1, 2), '#A1'), ...run(d(2026, 1, 10), 1, '#A2'), ...run(d(2026, 1, 19), 2, '#A4')];
      final t = of(occ(), five, days.where((e) => !(e.$1 == d(2026, 1, 2) && e.$2 == '#A3')), d(2026, 1, 20));
      final r = rhythmCard(t, year: 2026)!;
      final last = r.recent;
      expect([for (final e in last) [e.start.day, e.intensity?.id, e.gapBefore, e.first, e.ongoing]], [
        [1, 'l0', null, true, false],
        [10, 'l1', 9, false, false],
        [19, 'l3', 9, false, true],
      ]);
    });

    test('every day: each colour\'s rhythm; a day not noted breaks « sans »', () {
      final days = [(d(2026, 3, 1), '#A1'), (d(2026, 3, 2), '#A2'), (d(2026, 3, 4), '#A2'), (d(2026, 3, 5), '#A1')];
      final t = of(tracker(), five.take(2).toList(), days, d(2026, 3, 5));
      final r = rhythmCard(t, year: 2026, legendId: 'l0')!;
      expect(r.longestWithout, 1, reason: 'the 3rd not noted cuts the period without L1: 2 then 4');
    });

    test('only when: the chosen subject (« Rythme de … ») never the « rien » colour', () {
      final reading = [colour('#R1', 0), colour('#R2', 1), colour('#R0', 2, nothing: true)];
      final t = of(occ(), reading, starts(d(2026, 1, 1), [2, 2, 2], color: '#R2'), d(2026, 1, 20));
      expect(rhythmCard(t, year: 2026, legendId: 'l1')!.subject.map((l) => l.id), ['l1']);
      expect(rhythmCard(t, year: 2026, legendId: 'l2')!.subject.map((l) => l.id), ['l0', 'l1'], reason: '« rien » is no subject: the default');
    });
  });

  group('after the final review', () {
    test('I1: an occasional tracker\'s months before its start: no previous month said, no month card for a month before it', () {
      final p = tracker(cadence: Cadence.occasional, createdAt: '2026-11-15T09:00:00.000Z');
      final three = five.take(3).toList();
      final young = of(p, three, [(d(2026, 11, 16), '#A1'), (d(2026, 11, 20), '#A2')], d(2026, 11, 23));
      final m = monthVsLast(young, year: 2026)!;
      expect([m.month, m.previous, m.count], [DateTime.utc(2026, 11), null, 2], reason: 'October is before its start');
      final older = of(p, three, [(d(2026, 11, 16), '#A1'), (d(2026, 11, 20), '#A2'), (d(2026, 12, 3), '#A1')], d(2027, 1, 23));
      expect(monthVsLast(older, year: 2025), isNull, reason: 'December 2025 ends before its start');
      expect(howMany(older, year: 2025), isNull, reason: 'never « sur -59 jours »');
      expect(monthVsLast(older, year: 2026)!.previous, DateTime.utc(2026, 11), reason: 'November holds its start');
      final h = howMany(older, year: 2026)!;
      expect([h.month, h.days], [DateTime.utc(2026, 12), 31]);
    });

    test('M1: « Ce jour-là, l\'an dernier » never counts down for a tracker without any day', () {
      expect(lastYear(of(tracker(createdAt: '2026-01-10T09:00:00.000Z'), five, const [], d(2026, 3, 1))), isNull);
      expect(lastYear(of(tracker(createdAt: '2026-01-10T09:00:00.000Z'), five, [(d(2026, 2, 1), '#A1')], d(2026, 3, 1)))!.daysLeft, isNotNull);
    });

    test('M2: the top of the scale is the upper half of the levels in the scale, « rien » counted (Lecture: 2 of 4)', () {
      final lecture = [...five.take(3), colour('#N', 3, nothing: true, label: 'Rien')];
      expect(of(tracker(), lecture, const [], d(2026, 3, 1)).top.map((l) => l.id), ['l0', 'l1']);
      expect(of(tracker(), [five[0], colour('#N', 1, nothing: true)], const [], d(2026, 3, 1)).top.map((l) => l.id), ['l0']);
    });

    test('M3: the trend\'s progress counts the recent months (the 4 months to the window\'s end), not a month far back', () {
      final t = of(tracker(), five, [...run(d(2026, 1, 1), 8, '#A1'), ...run(d(2026, 7, 1), 3, '#A2')], d(2026, 7, 15));
      expect(trend(t: t, year: 2026)!.progress!.have, 0, reason: 'January is not recent; July has 3 days');
      final u = of(tracker(), five, [...run(d(2026, 1, 1), 8, '#A1'), ...run(d(2026, 6, 1), 8, '#A2')], d(2026, 7, 15));
      expect(trend(t: u, year: 2026)!.progress!.have, 1, reason: 'June is recent, January too far from it');
    });

    test('M4: a past year shown: the rhythm\'s last times, length and open gap stop at its end', () {
      final p = tracker(cadence: Cadence.occasional, createdAt: '2025-01-01T09:00:00.000Z');
      final starts = [d(2025, 9, 1), d(2025, 10, 1), d(2025, 11, 1), d(2025, 12, 1), d(2026, 1, 5), d(2026, 2, 5)];
      final t = of(p, five.take(3).toList(), [for (final s in starts) ...run(s, 2, '#A1')], d(2026, 2, 6));
      final r = rhythmCard(t, year: 2025)!;
      expect(r.recent.map((e) => e.start), [for (final s in starts.take(4)) DateTime.utc(s.year, s.month, s.day)]);
      expect(r.recent.any((e) => e.ongoing), isFalse);
      expect(r.longestWithout, 29, reason: '2 to 30 November, then 3 to 31 December — the window ends on 31 December');
    });

    test('M5: an occasional tracker\'s « rien » days count as empty days on every card', () {
      final p = tracker(cadence: Cadence.occasional, createdAt: '2025-01-01T09:00:00.000Z');
      final legends = [...five.take(2), colour('#N', 2, nothing: true, label: 'Rien')];
      final t = of(p, legends, [(d(2025, 3, 10), '#N'), ...run(d(2026, 3, 1), 2, '#A1'), ...run(d(2026, 3, 5), 3, '#N')], d(2026, 3, 10));
      expect(sinceLast(t).map((s) => s.legend.id), ['l0', 'l1'], reason: 'no « Rien : il y a … »');
      expect(colourCounts(t, year: 2026).map((e) => e.$1.id), ['l0', 'l1']);
      expect(monthByMonth(t, year: 2026).last.counts.containsKey('l2'), isFalse);
      expect(weekday(t, year: 2026).values.expand((m) => m.keys), isNot(contains('l2')));
      final y = lastYear(t)!;
      expect([y.noted, y.legend], [false, null], reason: '« Rien ce jour-là », not « l\'an dernier : Rien »');
    });

    test('M6: a colour no legend has counts only in Chiffres: not in the month\'s days nor the thresholds, never taken for a black legend', () {
      final legends = [...five.take(2), colour('#N', 2, nothing: true, label: 'Rien')];
      final t = of(tracker(), legends, [...run(d(2026, 3, 1), 4, '#A1'), ...run(d(2026, 3, 5), 6, '#ZZZZZZ')], d(2026, 3, 10));
      expect(figures(t, year: 2026).noted, 10, reason: 'Chiffres: as the sidebar');
      expect(howMany(t, year: 2026)!.progress!.have, 4, reason: 'the month\'s days: those of a legend');
      final black = [colour('#000000', 0), colour('#A2', 1)];
      final o = of(tracker(cadence: Cadence.occasional, createdAt: '2025-01-01T09:00:00.000Z'), black,
          [for (final m in [1, 2, 3, 4, 5]) ...run(d(2025, m, 1), 1, '#123456')], d(2025, 6, 1));
      expect(rhythmCard(o, year: 2025)!.recent, isEmpty, reason: 'days of no legend are not the black legend\'s');
    });

    test('M10: Dépenses\' card follows the first days\' rule with the month cards above it', () {
      final spend = [
        for (var i = 0; i < 5; i++)
          LegendModel(id: 'm$i', pageId: pageId, color: '#M$i', label: ['100 € et +', '30–99 €', '10–29 €', '1–9 €', '0 €'][i], position: i, createdAt: '', nothing: i == 4, templateSlot: i),
      ];
      final t = of(tracker(template: 'spending'), spend, [...run(d(2026, 12, 1), 20, '#M2'), ...run(d(2026, 12, 21), 5, '#M4'), (d(2027, 1, 2), '#M4')], d(2027, 1, 3));
      expect(howMany(t, year: 2027)!.month, DateTime.utc(2026, 12));
      expect(special(t, year: 2027)!.month, DateTime.utc(2026, 12));
      expect(special(t, year: 2027)!.count, 5);
    });

    test('M16: on 1 January the background cards keep the 12 months, the month cards speak of December against November', () {
      final t = of(tracker(), five, [
        for (var m = 1; m <= 12; m++) ...run(d(2026, m, 1), 10, m.isEven ? '#A1' : '#A3'),
      ], d(2027, 1, 1));
      expect(trend(t: t, year: 2027)!.progress, isNull);
      expect(weekday(t, year: 2027).values.every((m) => m.isNotEmpty), isTrue);
      expect(rhythmCard(t, year: 2027, legendId: 'l0')!.progress, isNull);
      final m = monthVsLast(t, year: 2027)!;
      expect([m.month, m.previous], [DateTime.utc(2026, 12), DateTime.utc(2026, 11)]);
    });

    test('ruling: the longest run without Repos counts days of the scale — Malade (apart) breaks it, and Habitudes\' Raté', () {
      final sport = [
        LegendModel(id: 'e0', pageId: pageId, color: '#E0', label: 'Séance', position: 0, createdAt: '', templateSlot: 0),
        LegendModel(id: 'e1', pageId: pageId, color: '#E1', label: 'Un peu', position: 1, createdAt: '', templateSlot: 1),
        LegendModel(id: 'e2', pageId: pageId, color: '#E2', label: 'Repos', position: 2, createdAt: '', inScale: false, nothing: true, templateSlot: 2),
        LegendModel(id: 'e3', pageId: pageId, color: '#E3', label: 'Malade', position: 3, createdAt: '', inScale: false, templateSlot: 3),
      ];
      final s = of(tracker(template: 'exercise'), sport, [...run(d(2026, 3, 1), 4, '#E0'), ...run(d(2026, 3, 5), 3, '#E3'), ...run(d(2026, 3, 8), 8, '#E1')], d(2026, 3, 20));
      expect(special(s, year: 2026)!.count, 8);
      final habits = [
        LegendModel(id: 'h0', pageId: pageId, color: '#H0', label: 'Fait', position: 0, createdAt: '', templateSlot: 0),
        LegendModel(id: 'h1', pageId: pageId, color: '#H1', label: 'À moitié', position: 1, createdAt: '', templateSlot: 1),
        LegendModel(id: 'h2', pageId: pageId, color: '#H2', label: 'Repos', position: 2, createdAt: '', inScale: false, nothing: true, templateSlot: 2),
        LegendModel(id: 'h3', pageId: pageId, color: '#H3', label: 'Raté', position: 3, createdAt: '', templateSlot: 3),
      ];
      final h = of(tracker(template: 'habits'), habits, [...run(d(2026, 3, 1), 12, '#H3'), ...run(d(2026, 3, 13), 3, '#H0')], d(2026, 3, 20));
      expect(special(h, year: 2026)!.count, 3, reason: '12 days of Raté are no run');
    });
  });

  group('the estimate (lot 3)', () {
    final cycle = [for (var i = 0; i < 3; i++) colour(['#C1', '#C2', '#C3'][i], i, label: ['Abondantes', 'Moyennes', 'Légères'][i])];

    /// Starts every [gaps] days from [first], 5 days each.
    Iterable<(DateTime, String)> starts(DateTime first, List<int> gaps, {int length = 5, String color = '#C1'}) sync* {
      var at = first;
      for (var i = 0; i <= gaps.length; i++) {
        yield* run(at, length, color);
        if (i < gaps.length) at = DateTime(at.year, at.month, at.day + gaps[i]);
      }
    }

    PageModel occ({bool estimate = true, bool scale = true, String? subject, String? template}) => PageModel(
          id: pageId, userId: 'u', title: 'Cycle', year: 2026, position: 0, createdAt: '2025-01-01T00:00:00Z',
          cadence: Cadence.occasional, scale: scale, estimate: estimate, rhythmLegendId: subject,
          template: template, templateForm: template == null ? null : TemplateForm.fresh,
        );

    // Starts 1 June, 29 June, 27 July, 22 August, 22 September 2026.
    final regular = starts(d(2026, 6, 1), [28, 28, 26, 31]).toList();

    test('a regular rhythm: the window goes from the last start plus the shortest gap to the last start plus the longest', () {
      final e = estimate(of(occ(), cycle, regular, d(2026, 10, 10)))!;
      expect(e.on, isTrue);
      expect(e.progress, isNull);
      expect(e.irregular, isFalse);
      expect([e.lastStart, e.from, e.to], [DateTime.utc(2026, 9, 22), DateTime.utc(2026, 10, 18), DateTime.utc(2026, 10, 23)]);
      expect([e.shortest, e.longest], [26, 31]);
      expect(e.passed, isFalse);
      expect(windowDays(e, d(2026, 10, 10)), {for (var i = 18; i <= 23; i++) DateTime.utc(2026, 10, i)});
    });

    test('an irregular rhythm (longest minus shortest over a third of the median): no window, the range said', () {
      final e = estimate(of(occ(), cycle, starts(d(2026, 3, 1), [9, 22, 13, 15, 14]), d(2026, 6, 1)))!;
      expect(e.irregular, isTrue);
      expect([e.shortest, e.longest], [9, 22]);
      expect(e.from, isNull);
      expect(windowDays(e, d(2026, 6, 1)), isEmpty);
      // The edge: a range of exactly a third of the median is regular, just over is not.
      expect(estimate(of(occ(), cycle, starts(d(2026, 3, 1), [24, 30, 34]), d(2026, 6, 20)))!.irregular, isFalse, reason: '10 = 30 / 3');
      expect(estimate(of(occ(), cycle, starts(d(2026, 3, 1), [24, 28, 35]), d(2026, 6, 20)))!.irregular, isTrue, reason: '11 > 28 / 3');
    });

    test('under 3 gaps kept, it says where it stands; no episode at all: 0 / 3', () {
      final e = estimate(of(occ(), cycle, starts(d(2026, 8, 1), [28, 28]), d(2026, 10, 1)))!;
      expect([e.progress!.have, e.progress!.need], [2, 3]);
      expect(windowDays(e, d(2026, 10, 1)), isEmpty);
      expect(estimate(of(occ(), cycle, const [], d(2026, 9, 10)))!.progress!.have, 0);
    });

    test('estimate off: not on, no window days, but its regularity is still known (« Activée, elle ne dirait rien ici »)', () {
      final e = estimate(of(occ(estimate: false), cycle, starts(d(2026, 3, 1), [9, 22, 13, 15, 14]), d(2026, 6, 1)))!;
      expect(e.on, isFalse);
      expect(e.irregular, isTrue);
      final r = estimate(of(occ(estimate: false), cycle, regular, d(2026, 10, 10)))!;
      expect(r.from, DateTime.utc(2026, 10, 18));
      expect(windowDays(r, d(2026, 10, 10)), isEmpty, reason: 'nothing outlined while off');
    });

    test('the estimate carries its rhythm\'s subject (the grid draws the window in its colour)', () {
      final t = of(occ(subject: 'l1'), cycle, [...regular, ...starts(d(2026, 6, 10), [28, 28], color: '#C2')], d(2026, 10, 10));
      expect([for (final l in estimate(t)!.subject) l.id], [for (final l in rhythmCard(t, year: 2026, legendId: 'l1')!.subject) l.id]);
      expect([for (final l in estimate(of(occ(), cycle, regular, d(2026, 10, 10)))!.subject) l.id], isNotEmpty);
    });

    test('a tracker « tous les jours » has no estimate', () {
      expect(estimate(of(tracker(), five, const [], d(2026, 3, 1))), isNull);
    });

    test('the window passed: nothing outlined, never « late »', () {
      final e = estimate(of(occ(), cycle, regular, d(2026, 10, 24)))!;
      expect(e.passed, isTrue);
      expect(windowDays(e, d(2026, 10, 24)), isEmpty);
    });

    test('today inside the window: its days from today only; a new start in it moves the window', () {
      final inside = estimate(of(occ(), cycle, regular, d(2026, 10, 20)))!;
      expect(windowDays(inside, d(2026, 10, 20)), {for (var i = 20; i <= 23; i++) DateTime.utc(2026, 10, i)});
      final started = estimate(of(occ(), cycle, [...regular, ...run(d(2026, 10, 19), 2, '#C2')], d(2026, 10, 20)))!;
      expect(started.lastStart, DateTime.utc(2026, 10, 19));
      expect([started.from, started.to], [DateTime.utc(2026, 11, 14), DateTime.utc(2026, 11, 19)], reason: 'gaps 28, 28, 26, 31, 27');
    });

    test('every gap equal: a window of one day', () {
      final e = estimate(of(occ(), cycle, starts(d(2026, 6, 1), [28, 28, 28]), d(2026, 8, 30)))!;
      expect([e.from, e.to], [DateTime.utc(2026, 9, 21), DateTime.utc(2026, 9, 21)]);
    });

    test('a gap set aside does not count; counted back (« Le compter »), the rhythm becomes irregular', () {
      final days = starts(d(2025, 6, 1), [28, 29, 27, 59, 28, 30]).toList();
      final t = of(occ(), cycle, days, d(2026, 1, 10));
      final e = estimate(t)!;
      expect(e.irregular, isFalse, reason: '28, 29, 27, 28, 30 kept');
      expect([e.shortest, e.longest], [27, 30]);
      final aside = rhythmCard(t, year: 2026)!.recent.where((l) => l.ignored).single.start;
      expect(estimate(t, counted: {aside})!.irregular, isTrue, reason: '27 to 59');
    });

    test('a window across New Year: in January of the next year', () {
      final e = estimate(of(occ(), cycle, starts(d(2026, 9, 24), [29, 28, 30]), d(2026, 12, 28)))!;
      expect(e.lastStart, DateTime.utc(2026, 12, 20));
      expect([e.from, e.to], [DateTime.utc(2027, 1, 17), DateTime.utc(2027, 1, 19)]);
    });

    test('the chosen subject of a kinds tracker: its own starts', () {
      final kinds = [colour('#K1', 0, label: 'Pilule oubliée'), colour('#K2', 1, label: 'Autre')];
      final days = [...starts(d(2026, 6, 1), [10, 10, 10], length: 1, color: '#K1'), (d(2026, 6, 3), '#K2'), (d(2026, 6, 25), '#K2'), (d(2026, 7, 2), '#K2')];
      final e = estimate(of(occ(scale: false, subject: 'l0'), kinds, days, d(2026, 7, 5)))!;
      expect([e.lastStart, e.from, e.to], [DateTime.utc(2026, 7, 1), DateTime.utc(2026, 7, 11), DateTime.utc(2026, 7, 11)]);
    });
  });

  group('the band (lot 3)', () {
    final cycle = [colour('#C1', 0), colour('#C2', 1), colour('#R', 2, nothing: true)];
    PageModel occ() => PageModel(id: pageId, userId: 'u', title: 'Cycle', year: 2026, position: 0, createdAt: '2025-01-01T00:00:00Z', cadence: Cadence.occasional, scale: true, estimate: true);

    test('60 days to today, then up to the window\'s end; the subject\'s days only, « rien » never', () {
      final days = [...run(d(2026, 6, 1), 5, '#C1'), ...run(d(2026, 6, 29), 5, '#C2'), ...run(d(2026, 7, 27), 5, '#C1'), ...run(d(2026, 8, 22), 5, '#C1'), ...run(d(2026, 9, 22), 5, '#C1'), (d(2026, 10, 1), '#R')];
      final t = of(occ(), cycle, days, d(2026, 10, 10));
      final e = estimate(t)!;
      final b = band(t, estimate: e);
      expect(b.first.day, DateTime.utc(2026, 8, 12));
      expect(b.where((x) => !x.day.isAfter(DateTime.utc(2026, 10, 10))).length, 60);
      expect(b.last.day, DateTime.utc(2026, 10, 23));
      expect(b.where((x) => x.window).map((x) => x.day.day), [18, 19, 20, 21, 22, 23]);
      expect(b.firstWhere((x) => x.day == DateTime.utc(2026, 9, 22)).legend!.id, 'l0');
      expect(b.firstWhere((x) => x.day == DateTime.utc(2026, 10, 1)).legend, isNull, reason: '« rien » is an empty day');
      expect(band(t).last.day, DateTime.utc(2026, 10, 10), reason: 'without an estimate: the 60 days');
    });

    test('what follows stops 30 days after today; a window starting later shows nothing after today', () {
      final days = [...run(d(2026, 6, 1), 5, '#C1'), ...run(d(2026, 6, 29), 5, '#C2'), ...run(d(2026, 7, 27), 5, '#C1'), ...run(d(2026, 8, 22), 5, '#C1'), ...run(d(2026, 9, 22), 5, '#C1')];
      final t = of(occ(), cycle, days, d(2026, 9, 24));
      final e = estimate(t)!;
      expect([e.from, e.to], [DateTime.utc(2026, 10, 18), DateTime.utc(2026, 10, 23)]);
      final b = band(t, estimate: e);
      expect(b.last.day, DateTime.utc(2026, 10, 23), reason: '29 days after today: whole');
      final early = of(occ(), cycle, days, d(2026, 9, 22));
      final cut = band(early, estimate: estimate(early));
      expect(cut.last.day, DateTime.utc(2026, 10, 22), reason: '30 days after today, no further');
      expect(cut.where((x) => x.window).map((x) => x.day.day), [18, 19, 20, 21, 22]);
      final long = Estimate(on: true, lastStart: DateTime.utc(2026, 9, 22), from: DateTime.utc(2026, 11, 1), to: DateTime.utc(2026, 11, 5), shortest: 40, longest: 44);
      expect(band(early, estimate: long).last.day, DateTime.utc(2026, 9, 22), reason: 'the window beyond 30 days: no suite');
    });
  });

  group('the weekday note (lot 3)', () {
    // 12 weeks, Monday 5 January to Sunday 29 March 2026, every day noted.
    final today = d(2026, 3, 29);

    /// Each weekday's days in the top (L1) out of its 12, the others L4.
    Iterable<(DateTime, String)> weeks(Map<int, int> topOf, {Set<DateTime> skip = const {}}) sync* {
      for (var i = 0; i < 84; i++) {
        final day = DateTime(2026, 1, 5 + i);
        if (skip.contains(day)) continue;
        final week = i ~/ 7;
        yield (day, week < (topOf[day.weekday] ?? 6) ? '#A1' : '#A4');
      }
    }

    test('a day above the others, past Benjamini-Hochberg over the 7 (p ≈ 0.0002): that day and the lowest one', () {
      final t = of(tracker(), five, weeks({DateTime.sunday: 12, DateTime.friday: 1}), today);
      final n = weekdayNote(t, year: 2026)!;
      expect([n.weekday, n.said, n.all], [DateTime.sunday, 12, 12]);
      expect([n.lowDay, n.lowSaid, n.lowAll], [DateTime.friday, 1, 12]);
      expect(n.days.length, 12);
      expect(n.days.every((x) => x.weekday == DateTime.sunday), isTrue);
    });

    test('a day under 10 noted is not tested', () {
      final sundays = {for (var w = 0; w < 3; w++) DateTime(2026, 1, 11 + 7 * w)};
      expect(weekdayNote(of(tracker(), five, weeks({DateTime.sunday: 12, DateTime.friday: 1}, skip: sundays), today), year: 2026), isNull);
    });

    test('under 30 days noted: nothing', () {
      final few = weeks({DateTime.sunday: 12}).where((e) => e.$1.weekday == DateTime.sunday || e.$1.weekday == DateTime.monday).take(29);
      expect(weekdayNote(of(tracker(), five, few, today), year: 2026), isNull);
    });

    test('a day only below the others says nothing; a uniform tracker neither', () {
      expect(weekdayNote(of(tracker(), five, weeks({DateTime.friday: 1}), today), year: 2026), isNull);
      expect(weekdayNote(of(tracker(), five, weeks(const {}), today), year: 2026), isNull);
    });

    test('only when: its subject\'s days against every other day since its start (a colour no legend has is neither)', () {
      final page = tracker(cadence: Cadence.occasional, createdAt: '2026-01-05T08:00:00Z');
      final coloured = [
        for (var i = 0; i < 84; i++)
          if (DateTime(2026, 1, 5 + i).weekday == DateTime.sunday ? i ~/ 7 < 10 : i % 12 == 3) (DateTime(2026, 1, 5 + i), '#A2'),
        (DateTime(2026, 3, 22), '#ZZ'),
      ];
      final n = weekdayNote(of(page, five, coloured, today), year: 2026)!;
      expect([n.weekday, n.said, n.all], [DateTime.sunday, 10, 11], reason: 'the Sunday in a colour no legend has is out');
      expect([n.lowDay, n.lowSaid, n.lowAll], [DateTime.monday, 1, 12], reason: 'one day of each other weekday; the first of the lowest');
    });

    test('10 days of the subject at least (9 Sundays alone: nothing; 10: Sunday)', () {
      final page = tracker(cadence: Cadence.occasional, createdAt: '2026-01-05T08:00:00Z');
      Iterable<(DateTime, String)> sundays(int n) => [for (var w = 0; w < n; w++) (DateTime(2026, 1, 11 + 7 * w), '#A2')];
      expect(weekdayNote(of(page, five, sundays(9), today), year: 2026), isNull);
      expect(weekdayNote(of(page, five, sundays(10), today), year: 2026)!.weekday, DateTime.sunday);
    });

    test('one colour (« jour préféré »): that colour\'s days against the other noted days', () {
      final kinds = [colour('#K1', 0, label: 'Course'), colour('#K2', 1, label: 'Muscu')];
      final days = [for (var i = 0; i < 84; i++) (DateTime(2026, 1, 5 + i), DateTime(2026, 1, 5 + i).weekday == DateTime.sunday ? '#K1' : (i % 9 == 0 ? '#K1' : '#K2'))];
      final t = of(tracker(scale: false), kinds, days, today);
      final n = weekdayNote(t, year: 2026, colour: kinds[0])!;
      expect([n.weekday, n.said, n.all], [DateTime.sunday, 12, 12]);
      expect(weekdayNote(t, year: 2026), isNull, reason: 'a kinds tracker has no subject of its own');
    });
  });
}
