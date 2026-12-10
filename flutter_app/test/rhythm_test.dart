import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/legend_colors.dart';
import 'package:dian_dian/data/rhythm.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/models/year_cells.dart';

// Chantier 5, lot 1, task 5b: the rhythm of a tracker « seulement quand »
// (spec « Le rythme », amended after the choices review).

const pageId = 'p';

PageModel tracker({Cadence cadence = Cadence.occasional, bool? scale, String? template}) => PageModel(
      id: pageId, userId: 'u', title: 'T', year: 2026, position: 0, createdAt: '',
      cadence: cadence, scale: scale, template: template, templateForm: template == null ? null : TemplateForm.fresh,
    );

LegendModel colour(String color, int position, {bool inScale = true, bool nothing = false}) =>
    LegendModel(id: 'l$position', pageId: pageId, color: color, label: color, position: position, createdAt: '', inScale: inScale, nothing: nothing);

/// Days coloured: each a (date, colour).
Map<int, YearCells> days(Iterable<(DateTime, String)> coloured) {
  final byYear = <int, List<CellModel>>{};
  for (final (d, color) in coloured) {
    (byYear[d.year] ??= []).add(CellModel(pageId: pageId, year: d.year, month: d.month, day: d.day, color: color, updatedAt: ''));
  }
  return {for (final e in byYear.entries) e.key: YearCells.fromList(pageId, e.key, e.value)};
}

DateTime d(int y, int m, int day) => DateTime(y, m, day);

/// [n] calendar days after [from] (never a Duration: a day goes missing across a change of time).
DateTime plus(DateTime from, int n) => DateTime(from.year, from.month, from.day + n);

/// A date as compared: its calendar day.
List<int> ymd(DateTime t) => [t.year, t.month, t.day];

/// [n] periods of [length] days every [every] days from [first], in [color], [skip]ping some days of each.
Iterable<(DateTime, String)> periods(DateTime first, {required int n, int every = 28, int length = 5, String color = '#A61E4D', Set<int> skip = const {}}) sync* {
  for (var i = 0; i < n; i++) {
    for (var k = 0; k < length; k++) {
      if (skip.contains(k)) continue;
      yield (plus(first, i * every + k), color);
    }
  }
}

void main() {
  test('a Cycle: an episode is a run of days; it speaks in times; a forgotten day in the middle does not cut it', () {
    final legends = [colour('#A61E4D', 0), colour('#E64980', 1), colour('#FAA2C1', 2)];
    final r = Rhythm.of(
      page: tracker(scale: true, template: 'cycle'),
      legends: legends,
      cellsByYear: days(periods(d(2026, 1, 3), n: 4, skip: {2})),
      today: d(2026, 5, 20),
    );
    expect(r.episodes.map((e) => [...ymd(e.start), e.days]), [
      [2026, 1, 3, 5], [2026, 1, 31, 5], [2026, 2, 28, 5], [2026, 3, 28, 5],
    ]);
    expect(r.unit, RhythmUnit.times);
    expect(r.countIn(2026), 4);
    expect(r.daysSinceLast(d(2026, 5, 20)), 49, reason: 'from the 1st of April, its last day');
  });

  test('a Cycle with two forgotten days in each period still makes one episode of each (the merge is judged on the merged episodes)', () {
    final r = Rhythm.of(
      page: tracker(scale: true),
      legends: [colour('#A61E4D', 0)],
      cellsByYear: days(periods(d(2026, 1, 3), n: 5, length: 6, skip: {1, 3})),
      today: d(2026, 6, 30),
    );
    expect(r.episodes, hasLength(5));
    expect(r.habitualGap, 28);
    expect(r.unit, RhythmUnit.times);
  });

  test('Lecture one evening in two: each day is an episode, it speaks in days', () {
    final r = Rhythm.of(
      page: tracker(),
      legends: [colour('#FA5252', 0)],
      cellsByYear: days([for (var i = 0; i < 20; i++) (plus(d(2026, 3, 1), 2 * i), '#FA5252')]),
      today: d(2026, 4, 30),
    );
    expect(r.episodes, hasLength(20), reason: 'never one long episode');
    expect(r.habitualGap, 2);
    expect(r.unit, RhythmUnit.days);
    expect(r.countIn(2026), 20);
  });

  test('a « tous les jours » tracker: a day noted in another colour (Lecture\'s « Rien ») is no forgotten day, it cuts the episode (simulator pass)', () {
    // Six weeks of: read, read, Rien, read, read, Rien, Rien — every day noted.
    final week = ['#FA5252', '#FA5252', '#FFC9C9', '#FA5252', '#FA5252', '#FFC9C9', '#FFC9C9'];
    final legends = [colour('#FA5252', 0), colour('#FFC9C9', 1, inScale: false, nothing: true)];
    final noted = days([for (var i = 0; i < 42; i++) (plus(d(2026, 9, 1), i), week[i % 7])]);
    final r = Rhythm.of(page: tracker(cadence: Cadence.daily, scale: true), legends: legends, cellsByYear: noted, today: d(2026, 10, 12));
    expect(r.episodes, hasLength(12), reason: 'two runs a week, never one long episode across a « Rien »');
    expect(r.habitualGap, 3.5);
    expect(r.unit, RhythmUnit.days);
    // « Seulement quand »: a day noted apart inside a period (Cycle\'s spotting) still lies inside it.
    final cycle = [colour('#A61E4D', 0), colour('#FAA2C1', 1, inScale: false)];
    final spotted = days([
      for (final (day, color) in periods(d(2026, 1, 3), n: 4)) (day, color),
      for (var i = 0; i < 4; i++) (plus(d(2026, 1, 5), 28 * i), '#FAA2C1'),
    ].where((e) => !(e.$2 == '#A61E4D' && [for (var i = 0; i < 4; i++) plus(d(2026, 1, 5), 28 * i)].contains(e.$1))));
    final c = Rhythm.of(page: tracker(scale: true, template: 'cycle'), legends: cycle, cellsByYear: spotted, today: d(2026, 5, 20));
    expect(c.episodes, hasLength(4), reason: 'only when: unchanged');
  });

  test('a Migraine every ten days: times; before three gaps, days — except a Cycle, always in times', () {
    final migraine = [for (var i = 0; i < 4; i++) (plus(d(2026, 2, 1), 10 * i), '#C92A2A')];
    final legends = [colour('#C92A2A', 0)];
    expect(Rhythm.of(page: tracker(), legends: legends, cellsByYear: days(migraine), today: d(2026, 3, 30)).unit, RhythmUnit.times);
    final two = days(migraine.take(3));
    expect(Rhythm.of(page: tracker(), legends: legends, cellsByYear: two, today: d(2026, 3, 30)).unit, RhythmUnit.days, reason: 'two gaps');
    expect(Rhythm.of(page: tracker(template: 'cycle'), legends: legends, cellsByYear: two, today: d(2026, 3, 30)).unit, RhythmUnit.times);
  });

  test('the subject: with a scale, without the colours apart; never the « nothing » colour, nor a colour the legend lacks', () {
    final legends = [colour('#51CF66', 0), colour('#8CE99A', 1), colour('#74C0FC', 2, inScale: false, nothing: true), colour('#FFA8A8', 3, inScale: false)];
    final coloured = days([(d(2026, 3, 1), '#51CF66'), (d(2026, 3, 2), '#74C0FC'), (d(2026, 3, 3), '#FFA8A8'), (d(2026, 3, 4), '#123456'), (d(2026, 3, 5), '#8ce99a')]);
    final scaled = Rhythm.of(page: tracker(scale: true), legends: legends, cellsByYear: coloured, today: d(2026, 3, 10));
    expect(scaled.subjectColors, {'#51CF66', '#8CE99A'});
    expect(scaled.countIn(2026), 2, reason: 'the 1st and the 5th (a colour in another case is the same)');
    final kinds = Rhythm.of(page: tracker(scale: false), legends: legends, cellsByYear: coloured, today: d(2026, 3, 10));
    expect(kinds.subjectColors, {'#51CF66', '#8CE99A', '#FFA8A8'}, reason: 'apart means nothing without a scale');
  });

  test('two identical colours count as the first legend\'s', () {
    final legends = [colour('#AAAAAA', 0), colour('#aaaaaa', 1, inScale: false)];
    expect(legendOfColor(legends, '#AaAaAa')!.id, 'l0');
    final r = Rhythm.of(page: tracker(scale: true), legends: legends, cellsByYear: days([(d(2026, 3, 1), '#AAAAAA')]), today: d(2026, 3, 2));
    expect(r.countIn(2026), 1, reason: 'the first one is in the scale');
    final reversed = [colour('#AAAAAA', 0, inScale: false), colour('#AAAAAA', 1)];
    expect(Rhythm.of(page: tracker(scale: true), legends: reversed, cellsByYear: days([(d(2026, 3, 1), '#AAAAAA')]), today: d(2026, 3, 2)).countIn(2026), 0);
  });

  test('a Cycle across New Year: nothing begun in January yet, its last day counted from December', () {
    final r = Rhythm.of(
      page: tracker(scale: true, template: 'cycle'),
      legends: [colour('#A61E4D', 0)],
      cellsByYear: days(periods(d(2026, 10, 20), n: 3)), // 20–24 Oct, 17–21 Nov, 15–19 Dec
      today: d(2027, 1, 10),
    );
    expect(r.countIn(2027), 0);
    expect(r.countIn(2026), 3);
    expect(r.daysSinceLast(d(2027, 1, 10)), 22, reason: 'the 19th of December, its last day');
  });

  test('never coloured: no last day; today: 0', () {
    final legends = [colour('#A61E4D', 0)];
    expect(Rhythm.of(page: tracker(), legends: legends, cellsByYear: const {}, today: d(2026, 3, 2)).daysSinceLast(d(2026, 3, 2)), isNull);
    expect(Rhythm.of(page: tracker(), legends: legends, cellsByYear: days([(d(2026, 3, 2), '#A61E4D')]), today: d(2026, 3, 2)).daysSinceLast(d(2026, 3, 2)), 0);
  });

  test('the unit looks at the twelve months up to its end: a past year up to its 31 December', () {
    final legends = [colour('#C92A2A', 0)];
    final old = days([for (var i = 0; i < 6; i++) (plus(d(2024, 2, 1), 20 * i), '#C92A2A')]);
    expect(Rhythm.of(page: tracker(), legends: legends, cellsByYear: old, today: d(2026, 6, 1)).unit, RhythmUnit.days, reason: 'nothing in the last twelve months');
    expect(Rhythm.of(page: tracker(), legends: legends, cellsByYear: old, today: d(2026, 6, 1), until: d(2024, 12, 31)).unit, RhythmUnit.times);
  });

  test('a day coloured after today is not the last day', () {
    final legends = [colour('#C92A2A', 0)];
    final r = Rhythm.of(page: tracker(), legends: legends, cellsByYear: days([(d(2026, 3, 1), '#C92A2A'), (d(2026, 3, 20), '#C92A2A')]), today: d(2026, 3, 10));
    expect(r.daysSinceLast(d(2026, 3, 10)), 9);
  });

  // --- The STATS block of a tracker « seulement quand » (task 9) ----------

  test('the block: how many in the year shown, and the days since the last one, across years', () {
    final legends = [colour('#A61E4D', 0)];
    final cells = days(periods(d(2026, 10, 20), n: 3)); // 20–24 Oct, 17–21 Nov, 15–19 Dec
    final cycle = tracker(scale: true, template: 'cycle');
    final jan = occasionalStats(page: cycle, legends: legends, cellsByYear: cells, year: 2027, today: d(2027, 1, 10));
    expect([jan.count, jan.unit, jan.since], [0, RhythmUnit.times, 22]);
    final last = occasionalStats(page: cycle, legends: legends, cellsByYear: cells, year: 2026, today: d(2027, 1, 10));
    expect([last.count, last.since], [3, 22], reason: 'a past year: its episodes; the days since, still up to today');
  });

  test('the block of a tracker never coloured: no « since »', () {
    final s = occasionalStats(page: tracker(), legends: [colour('#A61E4D', 0)], cellsByYear: const {}, year: 2026, today: d(2026, 3, 1));
    expect([s.count, s.unit, s.since], [0, RhythmUnit.days, null]);
  });

  test('lot 2: a chosen subject (`rhythm_legend_id`) — that colour alone; a legend no longer there: the default subject', () {
    final legends = [colour('#AA0000', 0), colour('#FFAAAA', 1)];
    final cells = days([(d(2026, 3, 1), '#AA0000'), (d(2026, 3, 2), '#FFAAAA'), (d(2026, 3, 9), '#FFAAAA')]);
    final chosen = Rhythm.of(page: tracker(scale: true), legends: legends, cellsByYear: cells, today: d(2026, 3, 20), subjectLegendId: 'l1');
    expect(chosen.subjectColors, {'#FFAAAA'});
    expect(chosen.countIn(2026), 2);
    final gone = Rhythm.of(page: tracker(scale: true), legends: legends, cellsByYear: cells, today: d(2026, 3, 20), subjectLegendId: 'deleted');
    expect(gone.subjectColors, {'#AA0000', '#FFAAAA'});
  });

  test('lot 2, after the review: the chosen subject is the rhythm card\'s only — by default the tracker\'s subject stays whole', () {
    final legends = [colour('#AA0000', 0), colour('#FFAAAA', 1)];
    final page = PageModel.fromJson({...tracker(scale: true).toJson(), 'rhythmLegendId': 'l1'});
    final r = Rhythm.of(page: page, legends: legends, cellsByYear: days([(d(2026, 3, 1), '#AA0000')]), today: d(2026, 3, 20));
    expect(r.subjectColors, {'#AA0000', '#FFAAAA'});
  });

  test('lot 2, after the review: a day coloured after today counts nowhere', () {
    final legends = [colour('#AA0000', 0)];
    final r = Rhythm.of(page: tracker(), legends: legends, cellsByYear: days([(d(2026, 3, 1), '#AA0000'), (d(2026, 3, 25), '#AA0000')]), today: d(2026, 3, 20));
    expect(r.countIn(2026), 1);
  });
}
