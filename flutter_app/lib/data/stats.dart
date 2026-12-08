import 'dart:math' as math;

import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/tracker_settings.dart';
import '../models/year_cells.dart';
import 'legend_colors.dart';
import 'rhythm.dart';

/// The engine of the Stats page (chantier 5, lot 2; spec
/// `2026-11-24-stats-design.md` « Les stats », and the plan's « Après la
/// relecture des choix »): typed results from a tracker's days, no words.
/// Every date is a calendar day (UTC midnight): never a Duration across a
/// change of time.

/// The four combinations of a tracker's two settings.
enum StatsCombo { dailyScale, dailyKinds, occasionalScale, occasionalKinds }

/// Where a card stands under its threshold.
class Progress {
  final int have;
  final int need;
  const Progress(this.have, this.need);
}

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
DateTime _plus(DateTime d, int days) => DateTime.utc(d.year, d.month, d.day + days);
int _between(DateTime a, DateTime b) => _day(b).difference(_day(a)).inDays;
int _daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

/// A tracker's days as the stats read them: each noted day with the legend
/// it belongs to (two of one colour: the first; a colour no legend has: a day
/// noted, in no level); days after today count nowhere.
class TrackerDays {
  final PageModel page;

  /// Its legends in their order (position, then id — as the server orders them).
  final List<LegendModel> legends;
  final DateTime today;
  final Map<DateTime, LegendModel?> _days;

  TrackerDays._(this.page, this.legends, this.today, this._days);

  factory TrackerDays.of({
    required PageModel page,
    required List<LegendModel> legends,
    required Map<int, YearCells> cellsByYear,
    required DateTime today,
  }) {
    final sorted = [...legends]..sort((a, b) => a.position != b.position ? a.position.compareTo(b.position) : a.id.compareTo(b.id));
    final now = _day(today);
    final days = <DateTime, LegendModel?>{};
    for (final year in cellsByYear.values) {
      for (final c in year.values) {
        final d = DateTime.utc(c.year, c.month, c.day);
        if (d.isAfter(now)) continue;
        days[d] = legendOfColor(sorted, c.color);
      }
    }
    return TrackerDays._(page, sorted, now, days);
  }

  bool get occasional => page.cadence == Cadence.occasional;
  bool get scale => page.scale == true;

  StatsCombo get combo => occasional
      ? (scale ? StatsCombo.occasionalScale : StatsCombo.occasionalKinds)
      : (scale ? StatsCombo.dailyScale : StatsCombo.dailyKinds);

  bool noted(DateTime d) => _days.containsKey(_day(d));
  LegendModel? legendOn(DateTime d) => _days[_day(d)];
  Iterable<DateTime> get days => _days.keys;

  /// The levels of its scale, top first: in the scale, the « rien » colour
  /// included (it is a level: Lecture's Rien = 0), the colours apart out.
  List<LegendModel> get levels => [
        for (final l in legends)
          if (l.inScale && identical(legendOfColor(legends, l.color), l)) l,
      ];

  /// The top of the scale in sentences: the upper half of the levels in the
  /// scale, without the « rien » colour, rounded down, at least one.
  List<LegendModel> get top {
    final real = [for (final l in levels) if (!l.nothing) l];
    return real.take(math.max(1, real.length ~/ 2)).toList();
  }

  LegendModel? get nothing => legends.where((l) => l.nothing).firstOrNull;

  /// Its first day (null: none).
  DateTime? get firstDay => _days.isEmpty ? null : _days.keys.reduce((a, b) => a.isBefore(b) ? a : b);

  /// The older of its creation (a local day) and its first day; null when
  /// neither is known.
  DateTime? get start {
    final created = DateTime.tryParse(page.createdAt);
    final c = created == null ? null : _day(created.toLocal());
    final f = firstDay;
    if (c == null) return f;
    if (f == null) return c;
    return f.isBefore(c) ? f : c;
  }

  /// Days of [month] (its first day) noted, and noted in the scale.
  int notedIn(DateTime month) => _days.keys.where((d) => d.year == month.year && d.month == month.month).length;
  int inScaleIn(DateTime month) => _days.entries.where((e) => e.key.year == month.year && e.key.month == month.month && e.value != null && levels.contains(e.value)).length;
}

// ---------------------------------------------------------------------------
// Chiffres
// ---------------------------------------------------------------------------

/// The figures row: every day — days noted in [year], the current streak up
/// to today (across years), the best streak of any year, the share of the
/// year (as the sidebar); only when — the count in [year] and the days since.
class Figures {
  final int noted, streak, best, percent;
  final int count;
  final RhythmUnit unit;
  final int? since;
  const Figures({this.noted = 0, this.streak = 0, this.best = 0, this.percent = 0, this.count = 0, this.unit = RhythmUnit.days, this.since});
}

Figures figures(TrackerDays t, {required int year}) {
  if (t.occasional) {
    final o = occasionalStats(page: t.page, legends: t.legends, cellsByYear: _cellsByYear(t), year: year, today: t.today);
    return Figures(count: o.count, unit: o.unit, since: o.since);
  }
  final noted = t.days.where((d) => d.year == year).length;
  var streak = 0;
  for (var d = t.today; t.noted(d); d = _plus(d, -1)) {
    streak++;
  }
  // A day not noted yet today does not break it: it runs to yesterday.
  if (streak == 0) {
    for (var d = _plus(t.today, -1); t.noted(d); d = _plus(d, -1)) {
      streak++;
    }
  }
  final sorted = t.days.toList()..sort();
  var best = 0, run = 0;
  DateTime? prev;
  for (final d in sorted) {
    run = prev != null && _between(prev, d) == 1 ? run + 1 : 1;
    best = math.max(best, run);
    prev = d;
  }
  final inYear = DateTime.utc(year + 1).difference(DateTime.utc(year)).inDays;
  return Figures(noted: noted, streak: streak, best: best, percent: (noted / inYear * 100).round());
}

Map<int, YearCells> _cellsByYear(TrackerDays t) {
  final byYear = <int, List<_Cell>>{};
  for (final d in t.days) {
    final l = t.legendOn(d);
    (byYear[d.year] ??= []).add(_Cell(d, l?.color ?? '#000000'));
  }
  return {
    for (final e in byYear.entries)
      e.key: YearCells.fromCompact(t.page.id, e.key, [for (final c in e.value) [c.day.month, c.day.day, c.color]]),
  };
}

class _Cell {
  final DateTime day;
  final String color;
  _Cell(this.day, this.color);
}

// ---------------------------------------------------------------------------
// Depuis la dernière fois
// ---------------------------------------------------------------------------

class SinceLast {
  final LegendModel legend;

  /// Days from its last day to today; null: never yet.
  final int? daysAgo;
  const SinceLast(this.legend, this.daysAgo);
}

List<SinceLast> sinceLast(TrackerDays t) => [
      for (final l in t.legends)
        if (identical(legendOfColor(t.legends, l.color), l))
          SinceLast(l, () {
            DateTime? last;
            for (final d in t.days) {
              if (identical(t.legendOn(d), l) && (last == null || d.isAfter(last))) last = d;
            }
            return last == null ? null : _between(last, t.today);
          }()),
    ];

// ---------------------------------------------------------------------------
// Ce mois-ci comparé au mois dernier
// ---------------------------------------------------------------------------

/// The month card's months: [month] and [previous] (null: this month alone).
class MonthVsLast {
  final DateTime month;
  final DateTime? previous;

  /// [month] is today's: its last day so far (« jusqu'au 23 »); null: complete.
  final int? until;

  /// Under the threshold: where [month] stands (its days in the scale).
  final Progress? progress;

  /// The first days of a month: this month's progress under last month's card.
  final Progress? current;

  /// Every day · scale: the top's days and the days in the scale, each month.
  final int top, inScale, previousTop, previousInScale;

  /// Every day · kinds: each colour's days (legend id → count), each month.
  final Map<String, int> counts, previousCounts;

  /// Only when: the count (days or episodes begun) in each month.
  final int count, previousCount;
  final RhythmUnit unit;

  const MonthVsLast({
    required this.month,
    this.previous,
    this.until,
    this.progress,
    this.current,
    this.top = 0,
    this.inScale = 0,
    this.previousTop = 0,
    this.previousInScale = 0,
    this.counts = const {},
    this.previousCounts = const {},
    this.count = 0,
    this.previousCount = 0,
    this.unit = RhythmUnit.days,
  });
}

/// The month a month card speaks of for the year shown: today's month this
/// year, December of a past year, none for a future year.
DateTime? _monthShown(TrackerDays t, int year) {
  if (year > t.today.year) return null;
  return year < t.today.year ? DateTime.utc(year, 12) : DateTime.utc(year, t.today.month);
}

DateTime _monthBefore(DateTime m) => DateTime.utc(m.year, m.month - 1);

const _monthNeed = 7;

MonthVsLast? monthVsLast(TrackerDays t, {required int year}) {
  var month = _monthShown(t, year);
  if (month == null) return null;
  int weight(DateTime m) => t.scale ? t.inScaleIn(m) : t.notedIn(m);
  bool isToday(DateTime m) => m.year == t.today.year && m.month == t.today.month;

  if (t.occasional) {
    final rhythm = Rhythm.of(page: t.page, legends: t.legends, cellsByYear: _cellsByYear(t), today: t.today);
    int countIn(DateTime m) => rhythm.unit == RhythmUnit.times
        ? rhythm.episodes.where((e) => e.start.year == m.year && e.start.month == m.month).length
        : t.days.where((d) => d.year == m.year && d.month == m.month && rhythm.subjectColors.contains(t.legendOn(d)?.color.toUpperCase())).length;
    final prev = _monthBefore(month);
    return MonthVsLast(month: month, previous: prev, until: isToday(month) ? t.today.day : null, count: countIn(month), previousCount: countIn(prev), unit: rhythm.unit);
  }

  Progress? current;
  if (isToday(month) && t.today.day <= 6 && weight(month) < _monthNeed && weight(_monthBefore(month)) >= _monthNeed) {
    // The first days of a month: the last complete month, this one's progress under it.
    current = Progress(weight(month), _monthNeed);
    month = _monthBefore(month);
  }
  if (weight(month) < _monthNeed) {
    return MonthVsLast(month: month, until: isToday(month) ? t.today.day : null, progress: Progress(weight(month), _monthNeed));
  }
  final prev = _monthBefore(month);
  final hasPrev = weight(prev) >= _monthNeed;
  int topIn(DateTime m) => t.days.where((d) => d.year == m.year && d.month == m.month && t.top.contains(t.legendOn(d))).length;
  Map<String, int> countsIn(DateTime m) => {
        for (final l in t.legends)
          if (identical(legendOfColor(t.legends, l.color), l)) l.id: t.days.where((d) => d.year == m.year && d.month == m.month && identical(t.legendOn(d), l)).length,
      };
  return MonthVsLast(
    month: month,
    previous: hasPrev ? prev : null,
    until: isToday(month) ? t.today.day : null,
    current: current,
    top: t.scale ? topIn(month) : 0,
    inScale: t.scale ? t.inScaleIn(month) : 0,
    previousTop: t.scale && hasPrev ? topIn(prev) : 0,
    previousInScale: t.scale && hasPrev ? t.inScaleIn(prev) : 0,
    counts: t.scale ? const {} : countsIn(month),
    previousCounts: t.scale || !hasPrev ? const {} : countsIn(prev),
  );
}

// ---------------------------------------------------------------------------
// Ce jour-là, l'an dernier
// ---------------------------------------------------------------------------

class LastYear {
  final DateTime date;

  /// Its colour (never its comment); null: not noted, or a colour no legend has.
  final LegendModel? legend;
  final bool noted;

  /// Not a year old yet: the days until it is; null: ready.
  final int? daysLeft;
  const LastYear(this.date, this.legend, this.noted, this.daysLeft);
}

LastYear? lastYear(TrackerDays t) {
  final start = t.start;
  if (start == null) return null;
  final now = t.today;
  // 29 February → 28 February.
  final date = DateTime.utc(now.year - 1, now.month, math.min(now.day, _daysInMonth(now.year - 1, now.month)));
  if (start.isAfter(date)) {
    final ready = DateTime.utc(start.year + 1, start.month, math.min(start.day, _daysInMonth(start.year + 1, start.month)));
    return LastYear(date, null, false, _between(now, ready));
  }
  return LastYear(date, t.legendOn(date), t.noted(date), null);
}
