import 'dart:math' as math;

import '../providers/language_provider.dart';
import '../widgets/grid_geometry.dart';

/// The zoom of a tracker (chantier 7, spec `2026-11-25-tracker-zoom-design.md`):
/// three fixed levels, the periods they show, the rules of the fingers and
/// the words. Pure: no widget, no clock. Every date here is a UTC midnight.

/// Année, Mois, Semaine.
enum ZoomLevel {
  year(0),
  month(1),
  week(2);

  const ZoomLevel(this.depth);

  /// 0 the widest, 2 the closest.
  final int depth;
}

/// A day as the zoom counts it: UTC midnight, so that day arithmetic never
/// meets a daylight-saving hour.
DateTime dayOf(int year, int month, int day) => DateTime.utc(year, month, day);

/// The Monday of [day]'s week (weeks start on Monday in every language).
DateTime mondayOf(DateTime day) => DateTime.utc(day.year, day.month, day.day - (day.weekday - 1));

/// What one view shows: a year, a month, or a week from Monday to Sunday.
///
/// A week carries a [year] and a [month] too: the month it was opened from
/// (the selector, a pinch, Aujourd'hui), else its Thursday's (turned by an
/// arrow or a swipe). They say which year the list follows and which month
/// the selector goes back to; two weeks are the same week by their Monday.
class ZoomPeriod {
  final ZoomLevel level;
  final int year;

  /// 1–12; the year level keeps 1.
  final int month;

  /// The week's Monday; for a year or a month, the Monday of its first day.
  final DateTime monday;

  const ZoomPeriod._(this.level, this.year, this.month, this.monday);

  factory ZoomPeriod.year(int year) => ZoomPeriod._(ZoomLevel.year, year, 1, mondayOf(dayOf(year, 1, 1)));

  factory ZoomPeriod.month(int year, int month) {
    final first = dayOf(year, month, 1); // normalises month 0 or 13
    return ZoomPeriod._(ZoomLevel.month, first.year, first.month, mondayOf(first));
  }

  /// The week of [anyDay]; [year] and [month] default to its Thursday's.
  factory ZoomPeriod.week(DateTime anyDay, {int? year, int? month}) {
    final monday = mondayOf(anyDay);
    final thursday = DateTime.utc(monday.year, monday.month, monday.day + 3);
    return ZoomPeriod._(ZoomLevel.week, year ?? thursday.year, month ?? thursday.month, monday);
  }

  /// The first day shown: 1 January, the 1st, the Monday.
  DateTime get start => switch (level) {
        ZoomLevel.year => dayOf(year, 1, 1),
        ZoomLevel.month => dayOf(year, month, 1),
        ZoomLevel.week => monday,
      };

  /// The next ([dir] 1) or previous (−1) period of the same level. A turned
  /// week takes its Thursday's year and month.
  ZoomPeriod shifted(int dir) => switch (level) {
        ZoomLevel.year => ZoomPeriod.year(year + dir),
        ZoomLevel.month => ZoomPeriod.month(year, month + dir),
        ZoomLevel.week => ZoomPeriod.week(DateTime.utc(monday.year, monday.month, monday.day + 7 * dir)),
      };

  /// Every day of a month or a week, in order; a year lists none (its grid
  /// draws its own).
  List<DateTime> get days => switch (level) {
        ZoomLevel.year => const [],
        ZoomLevel.month => [for (var d = 1; d <= daysInMonth(month, year); d++) dayOf(year, month, d)],
        ZoomLevel.week => [for (var i = 0; i < 7; i++) DateTime.utc(monday.year, monday.month, monday.day + i)],
      };

  bool contains(DateTime day) {
    final d = dayOf(day.year, day.month, day.day);
    return switch (level) {
      ZoomLevel.year => d.year == year,
      ZoomLevel.month => d.year == year && d.month == month,
      ZoomLevel.week => !d.isBefore(monday) && d.isBefore(DateTime.utc(monday.year, monday.month, monday.day + 7)),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is ZoomPeriod &&
      other.level == level &&
      switch (level) {
        ZoomLevel.year => other.year == year,
        ZoomLevel.month => other.year == year && other.month == month,
        ZoomLevel.week => other.monday == monday,
      };

  @override
  int get hashCode => switch (level) {
        ZoomLevel.year => Object.hash(level, year),
        ZoomLevel.month => Object.hash(level, year, month),
        ZoomLevel.week => Object.hash(level, monday),
      };

  @override
  String toString() => switch (level) {
        ZoomLevel.year => 'year $year',
        ZoomLevel.month => 'month $year-$month',
        ZoomLevel.week => 'week ${monday.year}-${monday.month}-${monday.day} ($year-$month)',
      };
}

/// The period of [today] at [level] (the Aujourd'hui button).
ZoomPeriod todayPeriod(ZoomLevel level, DateTime today) => switch (level) {
      ZoomLevel.year => ZoomPeriod.year(today.year),
      ZoomLevel.month => ZoomPeriod.month(today.year, today.month),
      ZoomLevel.week => ZoomPeriod.week(dayOf(today.year, today.month, today.day), year: today.year, month: today.month),
    };

/// The week the selector opens from a month: today's when the month is
/// today's, else the one of its 1st (which may start in the month before).
DateTime defaultWeek(int year, int month, DateTime today) =>
    today.year == year && today.month == month ? mondayOf(dayOf(today.year, today.month, today.day)) : mondayOf(dayOf(year, month, 1));

/// Which way the page turns from [from] to [to]: 1 forward, −1 back, 0 same start.
int pageDirection(ZoomPeriod from, ZoomPeriod to) => to.start.compareTo(from.start).sign;

// ---------------------------------------------------------------------------
// The fingers
// ---------------------------------------------------------------------------

/// The dead zone: nothing moves until the spread has changed by 5 %.
final double _deadband = math.log(1.05);

/// The path is complete when the spread doubles or halves (« Moyen »).
final double _full = math.log(2);

/// How far along its path a pinch is, from the spread now over the spread
/// at the start: 0 inside the dead zone, 1 once doubled or halved, never more.
double pinchProgress(double spreadRatio) {
  if (spreadRatio <= 0) return 1;
  final q = (math.log(spreadRatio).abs() - _deadband) / (_full - _deadband);
  return q.clamp(0.0, 1.0);
}

/// 1 spreading, −1 pinching, null inside the dead zone.
int? pinchDirection(double spreadRatio) {
  if (spreadRatio <= 0) return -1;
  final ls = math.log(spreadRatio);
  if (ls.abs() < _deadband) return null;
  return ls > 0 ? 1 : -1;
}

/// A page under the finger turns past 30 % of the width, or past 30 px with
/// more than 0.35 px/ms the same way ([velocity] signed like [offset]).
bool pageTurns({required double offset, required double width, required double velocity}) =>
    offset.abs() > width * 0.3 || (offset.abs() > 30 && velocity.abs() > 0.35 && velocity.sign == offset.sign);

/// The bar folds or unfolds once past half its travel, or past 15 % of it
/// with more than 0.35 px/ms toward its end ([moved] in [0, 1]).
bool foldCommits({required double moved, required double velocity}) => moved >= 0.5 || (moved >= 0.15 && velocity > 0.35);

/// 0 before [a], 1 after [b], smooth between (the trial page's `smooth`).
double smoothstep(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Where the moving things are at path position [e]: ahead of the fades, so
/// that the dots are in place before the new view's text appears.
double along(double e) => 1 - (1 - e) * (1 - e);

// ---------------------------------------------------------------------------
// The words
// ---------------------------------------------------------------------------

String _t(Language lang, String key) => LanguageProvider.textOf(lang, key)!;

bool _zh(Language lang) => lang == Language.zhCN || lang == Language.zhTW;

/// « novembre », « November », « 11月 ».
String monthName(Language lang, int month) => _t(lang, 'date.month.$month');

/// « nov. », « Nov », « 11月 ».
String monthShort(Language lang, int month) => _t(lang, 'date.monthShort.$month');

/// « lun. », « Mon », « 周一 » ([weekday] 1 = Monday).
String weekdayShort(Language lang, int weekday) => _t(lang, 'date.weekdayShort.$weekday');

/// « L », « M », « 一 ».
String weekdayLetter(Language lang, int weekday) => _t(lang, 'date.weekdayLetter.$weekday');

/// The period at the head of the bar: « 2026 », « NOVEMBRE 2026 »,
/// « 23 – 29 NOV. 2026 », « 30 NOV. – 6 DÉC. 2026 », a week across two
/// years with both.
String periodLabel(Language lang, ZoomPeriod p) {
  switch (p.level) {
    case ZoomLevel.year:
      return '${p.year}';
    case ZoomLevel.month:
      return _zh(lang) ? '${p.year}年${monthName(lang, p.month)}' : '${monthName(lang, p.month).toUpperCase()} ${p.year}';
    case ZoomLevel.week:
      final a = p.monday;
      final b = DateTime.utc(a.year, a.month, a.day + 6);
      if (_zh(lang)) {
        if (a.year != b.year) return '${a.year}年${a.month}月${a.day}日–${b.year}年${b.month}月${b.day}日';
        if (a.month != b.month) return '${a.year}年${a.month}月${a.day}日–${b.month}月${b.day}日';
        return '${a.year}年${a.month}月${a.day}日–${b.day}日';
      }
      String m(DateTime d) => monthShort(lang, d.month).toUpperCase();
      if (a.year != b.year) return '${a.day} ${m(a)} ${a.year} – ${b.day} ${m(b)} ${b.year}';
      if (a.month != b.month) return '${a.day} ${m(a)} – ${b.day} ${m(b)} ${b.year}';
      return '${a.day} – ${b.day} ${m(b)} ${b.year}';
  }
}

/// [periodLabel] cut at its seams for the bar (amendment 12): at most three
/// lines — the start, the end, the year — each fitted on its own, never cut
/// short. Joined again (with spaces, without in Chinese), the same words.
List<String> periodLines(Language lang, ZoomPeriod p) {
  switch (p.level) {
    case ZoomLevel.year:
      return ['${p.year}'];
    case ZoomLevel.month:
      return _zh(lang) ? ['${p.year}年', monthName(lang, p.month)] : [monthName(lang, p.month).toUpperCase(), '${p.year}'];
    case ZoomLevel.week:
      final a = p.monday;
      final b = DateTime.utc(a.year, a.month, a.day + 6);
      if (_zh(lang)) {
        if (a.year != b.year) return ['${a.year}年${a.month}月${a.day}日', '–${b.year}年${b.month}月${b.day}日'];
        if (a.month != b.month) return ['${a.year}年', '${a.month}月${a.day}日', '–${b.month}月${b.day}日'];
        return ['${a.year}年', '${a.month}月', '${a.day}日–${b.day}日'];
      }
      String m(DateTime d) => monthShort(lang, d.month).toUpperCase();
      if (a.year != b.year) return ['${a.day} ${m(a)} ${a.year}', '– ${b.day} ${m(b)} ${b.year}'];
      if (a.month != b.month) return ['${a.day} ${m(a)}', '– ${b.day} ${m(b)}', '${b.year}'];
      return ['${a.day} – ${b.day}', m(b), '${b.year}'];
  }
}

/// The date of « semaine du {date} »: « 23 nov. », « 23 Nov », « 11月23日 ».
String weekOfLabel(Language lang, DateTime monday) =>
    _zh(lang) ? '${monday.month}月${monday.day}日' : '${monday.day} ${monthShort(lang, monday.month)}';
