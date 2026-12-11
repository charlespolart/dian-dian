import 'dart:math' as math;

import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/tracker_settings.dart';
import '../models/year_cells.dart';
import 'legend_colors.dart';
import 'rhythm.dart';
import 'stats_tests.dart';
import 'tracker_catalogue.dart';
import 'tracker_shape.dart';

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

/// A tracker's days as the stats read them: each day with the legend it
/// belongs to (two of one colour: the first). A colour no legend has counts
/// only in Chiffres (as the sidebar), and so does a « rien » day of a tracker
/// « seulement quand » (an empty day there); days after today count nowhere.
class TrackerDays {
  final PageModel page;

  /// Its legends in their order (position, then id — as the server orders them).
  final List<LegendModel> legends;
  final DateTime today;
  final Map<DateTime, LegendModel> _days;

  /// Every day coloured up to today, with its colour (Chiffres).
  final Map<DateTime, String> _coloured;

  TrackerDays._(this.page, this.legends, this.today, this._days, this._coloured);

  factory TrackerDays.of({
    required PageModel page,
    required List<LegendModel> legends,
    required Map<int, YearCells> cellsByYear,
    required DateTime today,
  }) {
    final sorted = [...legends]..sort((a, b) => a.position != b.position ? a.position.compareTo(b.position) : a.id.compareTo(b.id));
    final now = _day(today);
    final occasional = page.cadence == Cadence.occasional;
    final days = <DateTime, LegendModel>{};
    final coloured = <DateTime, String>{};
    for (final year in cellsByYear.values) {
      for (final c in year.values) {
        final d = DateTime.utc(c.year, c.month, c.day);
        if (d.isAfter(now)) continue;
        coloured[d] = c.color;
        final l = legendOfColor(sorted, c.color);
        if (l != null && !(occasional && l.nothing)) days[d] = l;
      }
    }
    return TrackerDays._(page, sorted, now, days, coloured);
  }

  bool get occasional => page.cadence == Cadence.occasional;
  bool get scale => page.scale == true;

  StatsCombo get combo => occasional
      ? (scale ? StatsCombo.occasionalScale : StatsCombo.occasionalKinds)
      : (scale ? StatsCombo.dailyScale : StatsCombo.dailyKinds);

  /// Coloured that day, in any colour (Chiffres).
  bool noted(DateTime d) => _coloured.containsKey(_day(d));
  LegendModel? legendOn(DateTime d) => _days[_day(d)];

  /// The days of a legend (an occasional tracker's « rien » out).
  Iterable<DateTime> get days => _days.keys;

  /// Every day coloured, in any colour (Chiffres).
  Iterable<DateTime> get colouredDays => _coloured.keys;

  /// The levels of its scale, top first: in the scale, the « rien » colour
  /// included (it is a level: Lecture's Rien = 0), the colours apart out.
  late final List<LegendModel> levels = [
    for (final l in legends)
      if (l.inScale && identical(legendOfColor(legends, l.color), l)) l,
  ];

  /// The top of the scale in sentences: the upper half of the levels in the
  /// scale (« rien » counted, apart out), rounded down, at least one — never
  /// the « rien » colour itself (spec: 2 of 5 or 4, 1 of 3 or 2).
  late final List<LegendModel> top = [
    for (final l in levels.take(math.max(1, levels.length ~/ 2)))
      if (!l.nothing) l,
  ];

  LegendModel? get nothing => legends.where((l) => l.nothing).firstOrNull;

  /// Its first day, in any colour (null: none).
  DateTime? get firstDay => _coloured.isEmpty ? null : _coloured.keys.reduce((a, b) => a.isBefore(b) ? a : b);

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
  int inScaleIn(DateTime month) => _days.entries.where((e) => e.key.year == month.year && e.key.month == month.month && levels.contains(e.value)).length;
}

// ---------------------------------------------------------------------------
// Chiffres
// ---------------------------------------------------------------------------

/// The figures row: every day — days noted in [year], the current streak up
/// to today (across years; a past year: up to its 31 December), the best
/// streak of any year, the share of the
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
    final o = occasionalStats(page: t.page, legends: t.legends, cellsByYear: _cellsByYear(t, coloured: true), year: year, today: t.today);
    return Figures(count: o.count, unit: o.unit, since: o.since);
  }
  final noted = t.colouredDays.where((d) => d.year == year).length;
  // The streak as the sidebar counts it (`CellsProvider._computeStreak`):
  // the year's cards follow its calendar (spec « La période »). It ends
  // today, or yesterday when today is not noted yet; for a past year on its
  // 31 December, or the 30th when the 31st is empty; it never runs into the
  // year before. A future year: none.
  var streak = 0;
  if (year <= t.today.year) {
    var d = year < t.today.year ? DateTime.utc(year, 12, 31) : t.today;
    if (!t.noted(d)) d = _plus(d, -1);
    for (; d.year == year && t.noted(d); d = _plus(d, -1)) {
      streak++;
    }
  }
  final sorted = t.colouredDays.toList()..sort();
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

/// Only when: whether it counts its times (episodes: Migraine, Cycle) or its
/// days (Lecture, Sport).
RhythmUnit rhythmUnitOf(TrackerDays t) => Rhythm.of(page: t.page, legends: t.legends, cellsByYear: _cellsByYear(t), today: t.today).unit;

/// [t]'s days as cells for the rhythm: a legend's days in its colour; with
/// [coloured], every day in its own colour (Chiffres, as the sidebar).
Map<int, YearCells> _cellsByYear(TrackerDays t, {bool coloured = false}) {
  final byYear = <int, List<_Cell>>{};
  for (final d in coloured ? t.colouredDays : t.days) {
    (byYear[d.year] ??= []).add(_Cell(d, coloured ? t._coloured[d]! : t.legendOn(d)!.color));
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

/// The legends a list names: the first of each colour — an occasional
/// tracker's « rien » out (an empty day there).
Iterable<LegendModel> _named(TrackerDays t) => [
      for (final l in t.legends)
        if (identical(legendOfColor(t.legends, l.color), l) && !(t.occasional && l.nothing)) l,
    ];

List<SinceLast> sinceLast(TrackerDays t) => [
      for (final l in _named(t))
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
DateTime _monthEnd(DateTime m) => DateTime.utc(m.year, m.month + 1, 0);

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
    // Months before its start are not 0: none said, no card for them.
    final start = t.start;
    if (start != null && _monthEnd(month).isBefore(start)) return null;
    final prev = _monthBefore(month);
    final hasPrev = start == null || !_monthEnd(prev).isBefore(start);
    return MonthVsLast(
      month: month,
      previous: hasPrev ? prev : null,
      until: isToday(month) ? t.today.day : null,
      count: countIn(month),
      previousCount: hasPrev ? countIn(prev) : 0,
      unit: rhythm.unit,
    );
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
  // Without any day, no countdown (plan: « sans aucun jour, pas de compte à rebours »).
  if (start == null || t.firstDay == null) return null;
  final now = t.today;
  // 29 February → 28 February.
  final date = DateTime.utc(now.year - 1, now.month, math.min(now.day, _daysInMonth(now.year - 1, now.month)));
  if (start.isAfter(date)) {
    final ready = DateTime.utc(start.year + 1, start.month, math.min(start.day, _daysInMonth(start.year + 1, start.month)));
    return LastYear(date, null, false, _between(now, ready));
  }
  // Only when: a « rien » day is an empty one (« Rien ce jour-là »).
  return LastYear(date, t.legendOn(date), t.occasional ? t.legendOn(date) != null : t.noted(date), null);
}

// ---------------------------------------------------------------------------
// The Premium cards
// ---------------------------------------------------------------------------

/// A level's value in minutes and whether it is a bound (« et + », « et − »),
/// while the tracker keeps its template's shape and the form has values.
({int value, bool bound})? _valueOf(TrackerDays t, LegendModel l) {
  if (shapeOf(t.page, t.legends).badge != ShapeBadge.template) return null;
  final template = templateById(t.page.template);
  final slot = l.templateSlot;
  if (template == null || slot == null) return null;
  final form = template.form(t.page.templateForm ?? TemplateForm.fresh);
  if (slot >= form.length) return null;
  final v = form[slot].value;
  if (v == null) return null;
  // The top always is « et + »; the bottom is « et − » when it is not nothing (Sommeil).
  return (value: v, bound: slot == 0 || (slot == form.length - 1 && v > 0));
}

/// [l]'s value in minutes and whether it is a bound (« 9 h et + »), while
/// [t] keeps its template's shape; null: a label only.
({int value, bool bound})? valueOf(TrackerDays t, LegendModel l) => _valueOf(t, l);

/// The month a month card speaks of, the first days' rule applied (a month
/// under 7 on its first six days gives way to the last complete one).
({DateTime month, Progress? current})? _cardMonth(TrackerDays t, int year, int Function(DateTime) weight) {
  final shown = _monthShown(t, year);
  if (shown == null) return null;
  final isToday = shown.year == t.today.year && shown.month == t.today.month;
  if (isToday && t.today.day <= 6 && weight(shown) < _monthNeed && weight(_monthBefore(shown)) >= _monthNeed) {
    return (month: _monthBefore(shown), current: Progress(weight(shown), _monthNeed));
  }
  return (month: shown, current: null);
}

bool _inMonth(DateTime d, DateTime m) => d.year == m.year && d.month == m.month;

/// Levels numbered from the bottom (1) for an average.
int _rank(TrackerDays t, LegendModel l) => t.levels.length - t.levels.indexOf(l);

/// « Niveau du mois », with the counts of each level.
class MonthLevel {
  final DateTime month;
  final int? until;
  final Progress? progress, current;

  /// The labels the average lies between (equal when it is on one), and the nearer.
  final LegendModel? above, below;
  final LegendModel nearest;
  final Map<String, int> distribution;
  final int inScale;

  /// In the template's unit: minutes rounded to 5, and « environ ».
  final int? minutes;
  final bool about;

  /// Where the average lies, 1 the lowest level … the levels' count the
  /// highest (the hero's gauge).
  final double? rank;
  const MonthLevel({
    required this.month,
    this.until,
    this.progress,
    this.current,
    this.above,
    this.below,
    required this.nearest,
    this.distribution = const {},
    this.inScale = 0,
    this.minutes,
    this.about = false,
    this.rank,
  });
}

/// The average of [t]'s days in [days]: by rank, nearest label, minutes.
({double rank, LegendModel nearest, LegendModel above, LegendModel below, int? minutes, bool about})? _average(TrackerDays t, Iterable<DateTime> days) {
  final inScale = [for (final d in days) if (t.levels.contains(t.legendOn(d))) t.legendOn(d)!];
  if (inScale.isEmpty) return null;
  final rank = inScale.fold<double>(0, (n, l) => n + _rank(t, l)) / inScale.length;
  final byRank = {for (final l in t.levels) _rank(t, l): l};
  final low = byRank[rank.floor()] ?? t.levels.last;
  final high = byRank[rank.ceil()] ?? t.levels.first;
  final nearest = byRank[rank.round()] ?? high;
  final values = [for (final l in inScale) _valueOf(t, l)];
  int? minutes;
  var about = false;
  var near = nearest;
  if (values.every((v) => v != null)) {
    final mean = values.fold<int>(0, (n, v) => n + v!.value) / values.length;
    minutes = (mean / 5).round() * 5;
    about = values.any((v) => v!.bound);
    // Values unevenly spaced (Lecture: 1 h et +, 30 min, 15 min, rien): the
    // nearest level is the one whose minutes are closest to the average, not
    // the rounded rank — 25 min is nearer 30 min than 15 min.
    final valued = [for (final l in t.levels) if (_valueOf(t, l) case final v?) (l, v.value)];
    if (valued.length == t.levels.length) {
      near = valued.reduce((a, b) => (b.$2 - mean).abs() < (a.$2 - mean).abs() ? b : a).$1;
    }
  }
  return (rank: rank, nearest: near, above: high, below: low, minutes: minutes, about: about);
}

MonthLevel? monthLevel(TrackerDays t, {required int year}) {
  if (t.occasional || !t.scale || t.levels.isEmpty) return null;
  final picked = _cardMonth(t, year, t.inScaleIn);
  if (picked == null) return null;
  final month = picked.month;
  final until = month.year == t.today.year && month.month == t.today.month ? t.today.day : null;
  final inScale = t.inScaleIn(month);
  if (inScale < _monthNeed) return MonthLevel(month: month, until: until, progress: Progress(inScale, _monthNeed), nearest: t.levels.first);
  final days = t.days.where((d) => _inMonth(d, month));
  final avg = _average(t, days)!;
  return MonthLevel(
    month: month,
    until: until,
    current: picked.current,
    above: avg.above,
    below: avg.below,
    nearest: avg.nearest,
    distribution: {for (final l in t.levels) l.id: days.where((d) => identical(t.legendOn(d), l)).length},
    inScale: inScale,
    minutes: avg.minutes,
    about: avg.about,
    rank: avg.rank,
  );
}

/// Every day · kinds, the Premium hero (« NOVEMBRE », its top colour): the
/// month a card shows, its days noted, each colour's days, most first.
class MonthTop {
  final DateTime month;
  final int? until;
  final Progress? progress;
  final int noted;
  final List<(LegendModel, int)> shares;
  const MonthTop({required this.month, this.until, this.progress, this.noted = 0, this.shares = const []});
}

MonthTop? monthTop(TrackerDays t, {required int year}) {
  if (t.occasional || t.scale) return null;
  final picked = _cardMonth(t, year, t.notedIn);
  if (picked == null) return null;
  final month = picked.month;
  final until = month.year == t.today.year && month.month == t.today.month ? t.today.day : null;
  final noted = t.notedIn(month);
  if (noted < _monthNeed) return MonthTop(month: month, until: until, progress: Progress(noted, _monthNeed));
  final counts = <LegendModel, int>{};
  for (final d in t.days.where((d) => _inMonth(d, month))) {
    final l = legendOfColor(t.legends, t.legendOn(d)!.color) ?? t.legendOn(d)!;
    counts[l] = (counts[l] ?? 0) + 1;
  }
  final shares = [for (final l in t.legends) if (counts[l] case final n?) (l, n)]..sort((a, b) => b.$2.compareTo(a.$2));
  return MonthTop(month: month, until: until, noted: noted, shares: shares);
}

/// Only when, in days: its days a week, from its start or the 12 months'
/// first day, to today (« 2,8 jours de sport par semaine, depuis le 24 août
/// (37 jours sur 92) »); null under two weeks.
class PerWeek {
  final double perWeek;
  final DateTime from;
  final int days, total;
  const PerWeek(this.perWeek, this.from, this.days, this.total);
}

PerWeek? perWeekOf(TrackerDays t, {required int year}) {
  if (!t.occasional) return null;
  final from = countedFrom(t, year: year);
  if (from == null) return null;
  final to = _window(t, year).to;
  final total = to.difference(from).inDays + 1;
  if (total < 14) return null;
  final days = t.days.where((d) => !d.isBefore(from) && !d.isAfter(to) && !t.legendOn(d)!.nothing).length;
  return PerWeek(days * 7 / total, from, days, total);
}

/// The background cards' window: the 12 months up to today, or to the 31
/// December of a past year shown.
({DateTime from, DateTime to}) _window(TrackerDays t, int year) {
  final to = year < t.today.year ? DateTime.utc(year, 12, 31) : t.today;
  return (from: DateTime.utc(to.year - 1, to.month, to.day + 1), to: to);
}

bool _inWindow(DateTime d, ({DateTime from, DateTime to}) w) => !d.isBefore(w.from) && !d.isAfter(w.to);

/// The 12 months the background cards cover (the grid's « Voir ces jours »).
({DateTime from, DateTime to}) windowOf(TrackerDays t, {required int year}) => _window(t, year);

/// From when a background card counts the person's days (« depuis le … »
/// in the free list): its tracker's start, or the first day of what the
/// card covers when older — [yearShown]: the year shown (« Mois par mois »),
/// else the 12 months.
DateTime? countedFrom(TrackerDays t, {required int year, bool yearShown = false}) {
  final start = t.start;
  if (start == null) return null;
  final from = yearShown ? DateTime.utc(year) : _window(t, year).from;
  return start.isBefore(from) ? from : start;
}

/// « Mois par mois » in hours: Sommeil with its shape only (« votre nuit
/// moyenne »); Lecture and Études, in minutes, keep their colours.
bool nightsInHours(TrackerDays t, List<MonthBars> bars) => t.page.template == 'sleep' && bars.any((b) => b.minutes != null);

enum TrendKind { changed, stable, ends }

/// « Tendance »: [from] and [to] months, their nearest labels and values.
class Trend {
  final TrendKind kind;
  final DateTime? from, to;
  final LegendModel? fromNearest, toNearest;
  final int? fromMinutes, toMinutes;
  final int fromDays, toDays;
  final bool about;
  final Progress? progress;
  const Trend({this.kind = TrendKind.stable, this.from, this.to, this.fromNearest, this.toNearest, this.fromMinutes, this.toMinutes, this.fromDays = 0, this.toDays = 0, this.about = false, this.progress});
}

Trend? trend({required TrackerDays t, required int year}) {
  if (t.occasional || !t.scale || t.levels.isEmpty) return null;
  final w = _window(t, year);
  final months = <DateTime>[
    for (var m = DateTime.utc(w.from.year, w.from.month); !m.isAfter(DateTime.utc(w.to.year, w.to.month)); m = DateTime.utc(m.year, m.month + 1))
      if (t.inScaleIn(m) >= _monthNeed) m,
  ];
  final last = months.lastOrNull;
  final earlier = [if (last != null) for (final m in months) if (m.isBefore(last) && !m.isBefore(DateTime.utc(last.year, last.month - 3))) m];
  if (last == null || earlier.isEmpty) {
    // Under it: the months of 7 days among the last four of the window (two
    // of them make a trend), never a month too far back to count.
    final recent = months.where((m) => !m.isBefore(DateTime.utc(w.to.year, w.to.month - 3))).length;
    return Trend(progress: Progress(recent, 2));
  }
  final first = earlier.first;
  ({double rank, LegendModel nearest, LegendModel above, LegendModel below, int? minutes, bool about}) avg(DateTime m) => _average(t, t.days.where((d) => _inMonth(d, m)))!;
  final a = avg(first), b = avg(last);
  final between = [for (final m in months) if (!m.isBefore(first) && !m.isAfter(last)) avg(m).nearest];
  final kind = !identical(a.nearest, b.nearest)
      ? TrendKind.changed
      : between.every((n) => identical(n, a.nearest))
          ? TrendKind.stable
          : TrendKind.ends;
  return Trend(
    kind: kind,
    from: first,
    to: last,
    fromNearest: a.nearest,
    toNearest: b.nearest,
    fromMinutes: a.minutes,
    toMinutes: b.minutes,
    fromDays: t.inScaleIn(first),
    toDays: t.inScaleIn(last),
    about: a.about || b.about,
  );
}

/// « Combien de fois, et à quel niveau »: only when, or every day with a
/// « rien » colour (the days « avec »).
class HowMany {
  final DateTime month;
  final int? until;
  final Progress? progress, current;

  /// In its unit (days, or episodes begun) — the days « avec » for every day.
  final int count;
  final RhythmUnit unit;

  /// The days so far in the month (only when) or the days noted (every day).
  final int days;

  /// The levels of the month, most frequent first (count > 0).
  final List<(LegendModel, int)> levels;

  /// Only when · scale: the usual intensity over the 12 months, from 3 times.
  final LegendModel? usual;
  final Map<String, int> usualCounts;

  /// Every day: the days « avec » per week in the month shown.
  final double? perWeek;
  const HowMany({
    required this.month,
    this.until,
    this.progress,
    this.current,
    this.count = 0,
    this.unit = RhythmUnit.days,
    this.days = 0,
    this.levels = const [],
    this.usual,
    this.usualCounts = const {},
    this.perWeek,
  });
}

HowMany? howMany(TrackerDays t, {required int year}) {
  final nothing = t.nothing;
  if (!t.occasional && nothing == null) return null;
  final w = _window(t, year);
  if (t.occasional) {
    final month = _monthShown(t, year);
    if (month == null) return null;
    final start = t.start;
    if (start != null && _monthEnd(month).isBefore(start)) return null;
    final age = start == null ? 0 : _between(start, t.today);
    final until = _inMonth(t.today, month) ? t.today.day : null;
    if (age < 30) return HowMany(month: month, until: until, progress: Progress(age, 30));
    final rhythm = Rhythm.of(page: t.page, legends: t.legends, cellsByYear: _cellsByYear(t), today: t.today);
    final subject = rhythm.subjectColors;
    bool isSubject(DateTime d) => subject.contains(t.legendOn(d)?.color.toUpperCase());
    // Each day, or each episode at its highest level.
    List<LegendModel> intensities(Iterable<DateTime> range) {
      if (rhythm.unit == RhythmUnit.days) return [for (final d in range) if (isSubject(d)) t.legendOn(d)!];
      return [
        for (final e in rhythm.episodes)
          if (range.contains(e.start))
            () {
              final inIt = [for (var d = e.start; !d.isAfter(e.end); d = _plus(d, 1)) if (isSubject(d) && t.levels.contains(t.legendOn(d))) t.legendOn(d)!];
              inIt.sort((a, b) => _rank(t, b).compareTo(_rank(t, a)));
              return inIt.isEmpty ? t.legendOn(e.start)! : inIt.first;
            }(),
      ];
    }
    final monthDays = t.days.where((d) => _inMonth(d, month)).toList();
    final count = rhythm.unit == RhythmUnit.times ? rhythm.episodes.where((e) => _inMonth(e.start, month)).length : monthDays.where(isSubject).length;
    final firstOfMonth = DateTime.utc(month.year, month.month);
    final from = start != null && start.isAfter(firstOfMonth) ? start : firstOfMonth;
    final to = until != null ? t.today : DateTime.utc(month.year, month.month, _daysInMonth(month.year, month.month));
    final levels = _ranked(intensities(monthDays));
    final yearly = intensities(t.days.where((d) => _inWindow(d, w)));
    final usualCounts = {for (final l in t.levels) l.id: yearly.where((x) => identical(x, l)).length};
    return HowMany(
      month: month,
      until: until,
      count: count,
      unit: rhythm.unit,
      days: _between(from, to) + 1,
      levels: levels,
      usual: t.scale && yearly.length >= 3 ? _ranked(yearly).first.$1 : null,
      usualCounts: t.scale ? usualCounts : const {},
    );
  }
  bool avec(DateTime d) {
    final l = t.legendOn(d);
    return l != null && !l.nothing && l.inScale;
  }
  final picked = _cardMonth(t, year, t.notedIn);
  if (picked == null) return null;
  final month = picked.month;
  final until = _inMonth(t.today, month) ? t.today.day : null;
  final noted = t.notedIn(month);
  if (noted < _monthNeed) return HowMany(month: month, until: until, progress: Progress(noted, _monthNeed));
  final monthAvec = t.days.where((d) => _inMonth(d, month) && avec(d)).toList();
  return HowMany(
    month: month,
    until: until,
    current: picked.current,
    count: monthAvec.length,
    days: noted,
    levels: _ranked([for (final d in monthAvec) t.legendOn(d)!]),
    // The month's own rate, as its count beside it.
    perWeek: noted == 0 ? null : monthAvec.length * 7 / noted,
  );
}

/// Each legend with its count, most frequent first (then in the legend's order).
List<(LegendModel, int)> _ranked(List<LegendModel> all) {
  final counts = <LegendModel, int>{};
  for (final l in all) {
    counts[l] = (counts[l] ?? 0) + 1;
  }
  final out = counts.entries.toList()..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.position.compareTo(b.key.position));
  return [for (final e in out) (e.key, e.value)];
}

/// « Mois par mois »: each month of the year shown up to its month, the days
/// of each colour, and (every day) the days not noted since its start.
class MonthBars {
  final DateTime month;
  final Map<String, int> counts;
  final int notNoted;

  /// A scale: the month's nearest level, and its average in the template's
  /// unit when its colours have values (Sommeil: « votre nuit moyenne »).
  final LegendModel? nearest;
  final int? minutes;
  const MonthBars(this.month, this.counts, this.notNoted, {this.nearest, this.minutes});
}

List<MonthBars> monthByMonth(TrackerDays t, {required int year}) {
  final last = _monthShown(t, year);
  if (last == null) return const [];
  final start = t.start;
  return [
    for (var m = DateTime.utc(year); !m.isAfter(last); m = DateTime.utc(m.year, m.month + 1))
      if (start == null || !DateTime.utc(m.year, m.month + 1, 0).isBefore(start))
        () {
          final firstDay = start != null && start.isAfter(m) ? start : m;
          final lastDay = _inMonth(t.today, m) ? t.today : DateTime.utc(m.year, m.month, _daysInMonth(m.year, m.month));
          final noted = t.notedIn(m);
          final avg = t.scale ? _average(t, t.days.where((d) => _inMonth(d, m))) : null;
          return MonthBars(
            m,
            {for (final l in _named(t)) l.id: t.days.where((d) => _inMonth(d, m) && identical(t.legendOn(d), l)).length},
            t.occasional ? 0 : math.max(0, _between(firstDay, lastDay) + 1 - noted),
            nearest: avg?.nearest,
            minutes: avg?.minutes,
          );
        }(),
  ];
}

/// « Jour de la semaine »: each weekday (1 Monday … 7 Sunday), the days of
/// each colour over the 12 months (the chart; its sentence is lot 3's).
Map<int, Map<String, int>> weekday(TrackerDays t, {required int year}) {
  final w = _window(t, year);
  final out = {for (var i = 1; i <= 7; i++) i: <String, int>{}};
  for (final d in t.days) {
    if (!_inWindow(d, w)) continue;
    final l = t.legendOn(d)!;
    out[d.weekday]![l.id] = (out[d.weekday]![l.id] ?? 0) + 1;
  }
  return out;
}

/// Sommeil's « Par jour de la semaine (durée moyenne) »: each weekday's
/// average night over the 12 months — in minutes, and its nearest level for
/// the bar's colour; null on a day without a night in the scale.
Map<int, ({int minutes, LegendModel nearest})?> weekdayAverages(TrackerDays t, {required int year}) {
  final w = _window(t, year);
  return {
    for (var i = 1; i <= 7; i++)
      i: switch (_average(t, t.days.where((d) => d.weekday == i && _inWindow(d, w)))) {
        (minutes: final m?, nearest: final n, rank: _, above: _, below: _, about: _) => (minutes: m, nearest: n),
        _ => null,
      },
  };
}

/// The month and weekday charts in hours: Sommeil, its levels with values.
bool chartsInHours(TrackerDays t) =>
    t.page.template == 'sleep' && t.scale && t.levels.isNotEmpty && t.levels.every((l) => valueOf(t, l) != null);

enum SpecialKind { shortNights, longestWithoutRest, noSpendDays }

/// A template's own card, while its shape holds.
class Special {
  final SpecialKind kind;
  final int count, of;
  final Progress? progress;

  /// Dépenses: the month counted (the month shown, as the other month cards).
  final DateTime? month;

  /// Sport, Habitudes: the last day of the longest run without rest.
  final DateTime? runEnd;

  /// Sommeil: the last short night, and the month they all fall in (null:
  /// more than one).
  final DateTime? last, allIn;
  const Special(this.kind, {this.count = 0, this.of = 0, this.progress, this.month, this.runEnd, this.last, this.allIn});
}

Special? special(TrackerDays t, {required int year}) {
  if (shapeOf(t.page, t.legends).badge != ShapeBadge.template) return null;
  final w = _window(t, year);
  final yearDays = t.days.where((d) => _inWindow(d, w)).toList()..sort();
  switch (t.page.template) {
    case 'sleep':
      final inScale = yearDays.where((d) => t.levels.contains(t.legendOn(d))).length;
      if (inScale < 7) return Special(SpecialKind.shortNights, progress: Progress(inScale, 7));
      final bottom = t.levels.last;
      final short = [for (final d in yearDays) if (identical(t.legendOn(d), bottom)) d];
      final months = {for (final d in short) DateTime.utc(d.year, d.month)};
      return Special(
        SpecialKind.shortNights,
        count: short.length,
        of: inScale,
        last: short.lastOrNull,
        allIn: months.length == 1 ? months.single : null,
      );
    case 'exercise':
    case 'habits':
      if (yearDays.length < 14) return Special(SpecialKind.longestWithoutRest, progress: Progress(yearDays.length, 14));
      var best = 0, run = 0;
      DateTime? prev, bestEnd;
      // A run: days of the scale — Repos, a colour apart (Malade) and
      // Habitudes' bottom (Raté) break it, as a day not noted does.
      final missed = t.page.template == 'habits' ? t.levels.lastOrNull : null;
      for (final d in yearDays) {
        final l = t.legendOn(d)!;
        final on = t.levels.contains(l) && !l.nothing && !identical(l, missed);
        run = !on ? 0 : (prev != null && _between(prev, d) == 1 ? run + 1 : 1);
        if (run >= best) (best, bestEnd) = (run, d); // as long: the latest
        prev = d;
      }
      return Special(SpecialKind.longestWithoutRest, count: best, of: yearDays.length, runEnd: bestEnd);
    case 'spending':
      // The month of the month cards above it (the first days' rule).
      final month = _cardMonth(t, year, t.notedIn)?.month;
      if (month == null) return null;
      final noted = t.notedIn(month);
      if (noted < _monthNeed) return Special(SpecialKind.noSpendDays, progress: Progress(noted, _monthNeed), month: month);
      return Special(SpecialKind.noSpendDays, count: t.days.where((d) => _inMonth(d, month) && t.legendOn(d)!.nothing).length, of: noted, month: month);
    default:
      return null;
  }
}

/// « Combien de fois chaque couleur » (kinds): each legend (the first of a
/// colour) with its days over the 12 months, in the legend's order.
List<(LegendModel, int)> colourCounts(TrackerDays t, {required int year}) {
  final w = _window(t, year);
  return [
    for (final l in _named(t)) (l, t.days.where((d) => _inWindow(d, w) && identical(t.legendOn(d), l)).length),
  ];
}

// ---------------------------------------------------------------------------
// The rhythm card (task 4)
// ---------------------------------------------------------------------------

/// One of « Les dernières fois ».
class EpisodeLine {
  final DateTime start, end;

  /// Its highest level (a scale), or its colour.
  final LegendModel? intensity;

  /// Days from the start before it; null for the first.
  final int? gapBefore;
  final bool first, ongoing;

  /// Its gap set aside (« ignoré »), « Le compter » to count it.
  final bool ignored;
  const EpisodeLine({required this.start, required this.end, this.intensity, this.gapBefore, this.first = false, this.ongoing = false, this.ignored = false});
}

class RhythmCard {
  final List<LegendModel> subject;
  final RhythmUnit unit;

  /// The median of the last six gaps kept; null under 3 (see [progress]).
  final double? habitual;
  final int shortest, longest, gaps;
  final Progress? progress;

  /// In times: the usual length of an episode, in days.
  final int? duration;

  /// The longest period without, over the 12 months (the open one counts),
  /// and its first and last days (the latest of equals).
  final int? longestWithout;
  final DateTime? withoutFrom, withoutTo;
  final List<EpisodeLine> recent;

  /// The gaps [habitual] is the median of: the last six, those set aside out
  /// (lot 3: the estimate's shortest and longest).
  final List<int> kept;

  /// The start of the last episode up to the window's end (null: none).
  final DateTime? lastStart;
  const RhythmCard({
    required this.subject,
    required this.unit,
    this.habitual,
    this.shortest = 0,
    this.longest = 0,
    this.gaps = 0,
    this.progress,
    this.duration,
    this.longestWithout,
    this.withoutFrom,
    this.withoutTo,
    this.recent = const [],
    this.kept = const [],
    this.lastStart,
  });
}

double _median(List<num> xs) {
  final s = [...xs]..sort();
  final mid = s.length ~/ 2;
  return s.length.isOdd ? s[mid].toDouble() : (s[mid - 1] + s[mid]) / 2;
}

/// The rhythm of [t]'s subject — the chosen legend [legendId] (never its
/// « rien » colour), or the default (only when: the tracker without « rien »
/// nor its colours apart; every day: the days « avec ») — over the 12 months
/// to the year shown's end. [counted]: the starts whose set-aside gap the
/// person counted (« Le compter »).
RhythmCard? rhythmCard(TrackerDays t, {required int year, String? legendId, Set<DateTime> counted = const {}}) {
  final chosen = legendId == null ? null : t.legends.where((l) => l.id == legendId && !l.nothing).firstOrNull;
  final w = _window(t, year);
  final rhythm = Rhythm.of(page: t.page, legends: t.legends, cellsByYear: _cellsByYear(t), today: t.today, until: w.to, subjectLegendId: chosen?.id);
  final subject = [
    for (final l in t.legends)
      if (identical(legendOfColor(t.legends, l.color), l) && rhythm.subjectColors.contains(l.color.toUpperCase())) l,
  ];
  // The episodes up to the window's end (a past year shown: its own).
  final all = [for (final e in rhythm.episodes) if (!e.start.isAfter(w.to)) e];
  final inWindow = [for (var i = 0; i < all.length; i++) if (_inWindow(all[i].start, w)) i];
  // Gaps between starts, each with the start after it.
  final gaps = <({int days, DateTime after, int index})>[
    for (final i in inWindow)
      if (i > 0) (days: _between(all[i - 1].start, all[i].start), after: all[i].start, index: i),
  ];
  final lastSix = gaps.length <= 6 ? gaps : gaps.sublist(gaps.length - 6);
  // A gap far above the others is set aside — in times only (« un mois non noté »).
  final aside = <int>{};
  if (rhythm.unit == RhythmUnit.times && lastSix.length >= 3) {
    for (var k = 0; k < lastSix.length; k++) {
      final others = [for (var j = 0; j < lastSix.length; j++) if (j != k) lastSix[j].days];
      if (lastSix[k].days > 1.7 * _median(others) && !counted.contains(lastSix[k].after)) aside.add(lastSix[k].index);
    }
  }
  final kept = [for (final g in lastSix) if (!aside.contains(g.index)) g.days];
  final counting = [for (final g in gaps) if (!aside.contains(g.index)) g.days];

  int? without;
  DateTime? withoutTo;
  void longer(int n, DateTime to) {
    if (n > 0 && n >= (without ?? 0)) (without, withoutTo) = (n, to);
    without ??= 0;
  }
  if (t.occasional) {
    for (final i in inWindow) {
      if (i > 0) longer(_between(all[i - 1].end, all[i].start) - 1, _plus(all[i].start, -1));
    }
    if (all.isNotEmpty) longer(_between(all.last.end, w.to), w.to);
  } else {
    // Every day: noted days without the subject, one after another; a day not noted cuts it.
    var run = 0;
    DateTime? prev;
    final sorted = t.days.where((d) => _inWindow(d, w)).toList()..sort();
    for (final d in sorted) {
      final isSubject = rhythm.subjectColors.contains(t.legendOn(d)?.color.toUpperCase());
      run = isSubject ? 0 : (prev != null && _between(prev, d) == 1 ? run + 1 : 1);
      longer(run, d);
      prev = d;
    }
  }

  LegendModel? intensityOf(Episode e) {
    LegendModel? best;
    for (var d = e.start; !d.isAfter(e.end); d = _plus(d, 1)) {
      final l = t.legendOn(d);
      if (l == null || !rhythm.subjectColors.contains(l.color.toUpperCase())) continue;
      if (best == null || (t.levels.contains(l) && (!t.levels.contains(best) || _rank(t, l) > _rank(t, best)))) best = l;
    }
    return best;
  }

  final recentFrom = math.max(0, all.length - 6);
  final yesterday = _plus(t.today, -1);
  return RhythmCard(
    subject: subject,
    unit: rhythm.unit,
    habitual: kept.length >= 3 ? _median(kept) : null,
    progress: kept.length >= 3 ? null : Progress(kept.length, 3),
    shortest: counting.isEmpty ? 0 : counting.reduce(math.min),
    longest: counting.isEmpty ? 0 : counting.reduce(math.max),
    gaps: counting.length, // as the range: a gap set aside is in neither
    duration: rhythm.unit == RhythmUnit.times && all.isNotEmpty ? _median([for (final e in all.sublist(math.max(0, all.length - 6))) e.days]).round() : null,
    longestWithout: without,
    withoutFrom: withoutTo == null ? null : _plus(withoutTo!, -(without! - 1)),
    withoutTo: withoutTo,
    kept: kept,
    lastStart: all.lastOrNull?.start,
    recent: [
      for (var i = recentFrom; i < all.length; i++)
        EpisodeLine(
          start: all[i].start,
          end: all[i].end,
          intensity: intensityOf(all[i]),
          gapBefore: i == 0 ? null : _between(all[i - 1].start, all[i].start),
          first: i == 0,
          ongoing: !all[i].end.isBefore(yesterday),
          ignored: aside.contains(i),
        ),
    ],
  );
}

// ---------------------------------------------------------------------------
// The estimate of the next time (lot 3)
// ---------------------------------------------------------------------------

/// « Prochaine fois, probablement » (spec « Le rythme »): from the rhythm of
/// the tracker's subject over the 12 months to today, whatever the year
/// shown. [on]: the tracker's setting; the window is computed either way
/// (« Activée, elle ne dirait rien ici »), shown only when on.
class Estimate {
  final bool on;

  /// Under 3 gaps kept: where it stands.
  final Progress? progress;
  final DateTime? lastStart;

  /// The window, when regular: the last start plus the shortest gap kept, to
  /// the last start plus the longest.
  final DateTime? from, to;
  final int shortest, longest;

  /// The longest gap minus the shortest is over a third of the median.
  final bool irregular;

  /// The window ended before today: nothing is said of it (never « late »).
  final bool passed;

  /// The rhythm's subject the gaps are of (the grid's window in its colour).
  final List<LegendModel> subject;
  const Estimate({
    required this.on,
    this.subject = const [],
    this.progress,
    this.lastStart,
    this.from,
    this.to,
    this.shortest = 0,
    this.longest = 0,
    this.irregular = false,
    this.passed = false,
  });
}

/// The estimate of an occasional tracker (null for « tous les jours »): its
/// rhythm's subject ([PageModel.rhythmLegendId], or the default) and the
/// gaps the person [counted] back.
Estimate? estimate(TrackerDays t, {Set<DateTime> counted = const {}}) {
  if (!t.occasional) return null;
  final r = rhythmCard(t, year: t.today.year, legendId: t.page.rhythmLegendId, counted: counted)!;
  final on = t.page.estimate;
  if (r.kept.length < 3 || r.lastStart == null) return Estimate(on: on, subject: r.subject, progress: Progress(r.kept.length, 3), lastStart: r.lastStart);
  final shortest = r.kept.reduce(math.min), longest = r.kept.reduce(math.max);
  if (longest - shortest > _median(r.kept) / 3) return Estimate(on: on, subject: r.subject, lastStart: r.lastStart, shortest: shortest, longest: longest, irregular: true);
  final from = _plus(r.lastStart!, shortest), to = _plus(r.lastStart!, longest);
  return Estimate(on: on, subject: r.subject, lastStart: r.lastStart, from: from, to: to, shortest: shortest, longest: longest, passed: to.isBefore(t.today));
}

/// The window's days still to come, from today (or its first day) to its
/// end: what the grid outlines and the band dots. Empty when off, under its
/// threshold, irregular or passed.
Set<DateTime> windowDays(Estimate e, DateTime today) {
  final from = e.from, to = e.to;
  if (!e.on || from == null || to == null || e.passed) return const {};
  final now = _day(today);
  return {for (var d = from.isBefore(now) ? now : from; !d.isAfter(to); d = _plus(d, 1)) d};
}

/// One day of the band « Les 60 derniers jours et la suite ».
class BandDay {
  final DateTime day;

  /// The subject's legend that day (null: not a day of the subject).
  final LegendModel? legend;
  final bool window;
  const BandDay(this.day, this.legend, this.window);
}

/// The 60 days to today, then the window's days to come ([estimate]'s
/// [windowDays]) up to 30 days after today — beyond, nothing follows; the
/// subject's days only.
List<BandDay> band(TrackerDays t, {Estimate? estimate}) {
  final r = rhythmCard(t, year: t.today.year, legendId: t.occasional ? t.page.rhythmLegendId : null)!;
  final last = _plus(t.today, 30);
  final window = {
    if (estimate != null)
      for (final d in windowDays(estimate, t.today))
        if (!d.isAfter(last)) d,
  };
  final end = window.isEmpty ? t.today : window.reduce((a, b) => a.isAfter(b) ? a : b);
  return [
    for (var d = _plus(t.today, -59); !d.isAfter(end); d = _plus(d, 1))
      BandDay(d, r.subject.contains(t.legendOn(d)) ? t.legendOn(d) : null, window.contains(d)),
  ];
}

// ---------------------------------------------------------------------------
// A subject's days: the weekday note and the links (lot 3)
// ---------------------------------------------------------------------------

/// The days a sentence counts over [w], and among them its subject's.
class SubjectDays {
  final Set<DateTime> noted, on;
  const SubjectDays(this.noted, this.on);
}

/// [t]'s subject over [w]: [colour]'s days, or the tracker's own — the days
/// « avec » (every day with a « rien » colour: a level that is not « rien »,
/// against « rien »), the top of its scale (two levels at least), the default
/// subject of a tracker « seulement quand » (neither « rien » nor apart).
/// Noted: every day since its start for « seulement quand » (an empty day,
/// a « rien » or a colour apart is « off »), its days in a legend for « tous
/// les jours » (in the scale, for the top; in the scale or « rien », for the
/// days « avec »); a day in a colour no legend has is neither. Null: no
/// subject of its own (« tous les jours », kinds without « rien »; a scale of
/// one level).
SubjectDays? subjectDays(TrackerDays t, ({DateTime from, DateTime to}) w, {LegendModel? colour}) {
  bool inW(DateTime d) => !d.isBefore(w.from) && !d.isAfter(w.to);
  final nothing = t.nothing;
  if (t.occasional) {
    final start = t.start;
    if (start == null) return null;
    bool isOn(LegendModel? l) => l != null && (colour != null ? identical(l, colour) : (l.inScale && !l.nothing));
    final noted = <DateTime>{}, on = <DateTime>{};
    for (var d = start.isAfter(w.from) ? start : w.from; !d.isAfter(w.to); d = _plus(d, 1)) {
      final l = t.legendOn(d);
      final colouredAs = t._coloured[d];
      // A colour no legend has (not the « rien » the stats leave out): neither.
      if (l == null && colouredAs != null && legendOfColor(t.legends, colouredAs) == null) continue;
      noted.add(d);
      if (isOn(l)) on.add(d);
    }
    return SubjectDays(noted, on);
  }
  final days = t.days.where(inW);
  if (colour != null) return SubjectDays(days.toSet(), {for (final d in days) if (identical(t.legendOn(d), colour)) d});
  if (nothing != null) {
    // Its « rien » counts « off » even outside the scale (Sport's Repos); so
    // does Habitudes' bottom (Raté), as in its longest run: a day missed is
    // not a day « avec » (2026-12-11).
    final missed = t.page.template == 'habits' ? t.levels.lastOrNull : null;
    final noted = {for (final d in days) if (t.legendOn(d)!.inScale || t.legendOn(d)!.nothing) d};
    return SubjectDays(noted, {for (final d in noted) if (!t.legendOn(d)!.nothing && !identical(t.legendOn(d), missed)) d});
  }
  if (!t.scale || t.levels.length < 2) return null;
  final noted = {for (final d in days) if (t.levels.contains(t.legendOn(d))) d};
  return SubjectDays(noted, {for (final d in noted) if (t.top.contains(t.legendOn(d))) d});
}

/// « Énergie, le dimanche : Haute ou Bonne 11 dimanches sur 12. Le vendredi :
/// 1 sur 11. » — the day found and the lowest one ([lowDay] null: no other
/// weekday of 10 days noted). Weekdays 1 (Monday) to 7.
class WeekdayNote {
  final int weekday, said, all;
  final int? lowDay;
  final int lowSaid, lowAll;

  /// The day found's days of the subject (« Voir ces jours dans la grille »).
  final Set<DateTime> days;
  const WeekdayNote({required this.weekday, required this.said, required this.all, this.lowDay, this.lowSaid = 0, this.lowAll = 0, required this.days});
}

/// A subject's days by weekday: [said] its days, [all] the days noted, and
/// each weekday's Fisher p against the other days (1 under 10 days noted).
class _WeekdayTable {
  final SubjectDays s;
  final int on, off;
  final List<int> said, all;
  final List<double> p;
  _WeekdayTable(this.s, this.on, this.off, this.said, this.all, this.p);
}

/// Null under the thresholds: 30 days noted, 10 of the subject and 10 without.
_WeekdayTable? _weekdayTable(TrackerDays t, int year, LegendModel? colour) {
  final s = subjectDays(t, _window(t, year), colour: colour);
  if (s == null || s.noted.length < 30) return null;
  final on = s.on.length, off = s.noted.length - on;
  if (on < 10 || off < 10) return null;
  final said = [for (var w = 1; w <= 7; w++) s.on.where((d) => d.weekday == w).length];
  final all = [for (var w = 1; w <= 7; w++) s.noted.where((d) => d.weekday == w).length];
  final p = [
    for (var i = 0; i < 7; i++) all[i] < 10 ? 1.0 : fisherTwoSided(said[i], all[i] - said[i], on - said[i], off - (all[i] - said[i])),
  ];
  return _WeekdayTable(s, on, off, said, all, p);
}

/// The note of [x] among its weekdays [kept] by the correction: only a day
/// above the others (|φ| ≥ 0.2), the smallest p, then the highest share.
WeekdayNote? _weekdayNoteOf(_WeekdayTable x, Iterable<int> kept) {
  final said = x.said, all = x.all, p = x.p, on = x.on, off = x.off;
  int? found;
  for (final i in kept) {
    if (phi(said[i], all[i] - said[i], on - said[i], off - (all[i] - said[i])) < 0.2) continue;
    if (found == null || p[i] < p[found] || (p[i] == p[found] && said[i] * all[found] > said[found] * all[i]) || (p[i] == p[found] && said[i] * all[found] == said[found] * all[i] && i < found)) found = i;
  }
  if (found == null) return null;
  int? low;
  for (var i = 0; i < 7; i++) {
    if (i == found || all[i] < 10) continue;
    if (low == null || said[i] * all[low] < said[low] * all[i]) low = i;
  }
  final day = found + 1;
  return WeekdayNote(
    weekday: day,
    said: said[found],
    all: all[found],
    lowDay: low == null ? null : low + 1,
    lowSaid: low == null ? 0 : said[low],
    lowAll: low == null ? 0 : all[low],
    days: {for (final d in x.s.on) if (d.weekday == day) d},
  );
}

/// The weekday sentence over the 12 months (spec « Les liens »: the same
/// thresholds — 30 days noted, 10 of the subject and 10 without, 10 of the
/// weekday tested — one day against the others, Fisher's test corrected over
/// the 7 days, only a day above the others, |φ| ≥ 0.2); [colour]: one
/// colour's alone. Null when nothing passes.
WeekdayNote? weekdayNote(TrackerDays t, {required int year, LegendModel? colour}) {
  final x = _weekdayTable(t, year, colour);
  return x == null ? null : _weekdayNoteOf(x, benjaminiHochberg(x.p));
}

/// Each colour's « jour préféré » (kinds), by legend id: the weekday test of
/// each colour, corrected at once over every colour's seven days — one claim
/// per colour, so the family is all of them.
Map<String, WeekdayNote> favouriteDays(TrackerDays t, {required int year, required List<LegendModel> colours}) {
  final tables = [
    for (final c in colours)
      if (_weekdayTable(t, year, c) case final x?) (c, x),
  ];
  final kept = benjaminiHochberg([for (final (_, x) in tables) ...x.p]);
  return {
    for (var k = 0; k < tables.length; k++) tables[k].$1.id: ?_weekdayNoteOf(tables[k].$2, [for (final i in kept) if (i ~/ 7 == k) i % 7]),
  };
}
