import 'dart:math' as math;

import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/tracker_settings.dart';
import '../models/year_cells.dart';
import 'legend_colors.dart';

/// Whether a tracker « seulement quand » speaks in days or in times.
enum RhythmUnit { days, times }

/// A run of the subject's days (one forgotten day inside may be part of it).
class Episode {
  final DateTime start;
  final DateTime end;
  const Episode(this.start, this.end);

  /// Its length in days, from its first to its last.
  int get days => end.difference(start).inDays + 1;
}

/// The rhythm of a tracker (chantier 5, spec « Le rythme », amended after
/// the choices review): its subject's days, made into episodes; the habitual
/// gap between their starts; whether it speaks in days or in times. Nothing
/// is stored: computed from the days each time.
class Rhythm {
  /// The colours of the subject (upper case).
  final Set<String> subjectColors;

  /// Every episode, in order.
  final List<Episode> episodes;
  final RhythmUnit unit;

  /// The median of the last six gaps between episode starts, in the twelve
  /// months up to the rhythm's end; null before three gaps.
  final double? habitualGap;

  /// The subject's last day up to today, any year; null: never coloured.
  final DateTime? lastDay;

  /// The subject's days, for counting them.
  final List<DateTime> _days;

  const Rhythm._(this.subjectColors, this.episodes, this.unit, this.habitualGap, this.lastDay, this._days);

  /// One forgotten day does not cut an episode when the habitual gap is at
  /// least this (Cycle, Migraine); below it (Lecture one evening in two),
  /// each run is an episode. Also the gap from which a tracker speaks in times.
  static const _longGap = 6;

  /// The rhythm of [page] from [cellsByYear] (every year the phone has).
  /// [until]: the end of the period looked at — today, or the 31 December of
  /// a past year shown — the unit and the habitual gap look at the twelve
  /// months before it.
  static Rhythm of({
    required PageModel page,
    required List<LegendModel> legends,
    required Map<int, YearCells> cellsByYear,
    required DateTime today,
    DateTime? until,
    String? subjectLegendId,
  }) {
    // The chosen subject only when asked (the rhythm card of a « seulement
    // quand »): the STATS block and the other cards keep the whole tracker.
    final subject = _subjectOf(page, legends, subjectLegendId);
    final now = _day(today);
    // A day coloured after today counts nowhere (stats lot 2, review).
    final days = <DateTime>[
      for (final year in cellsByYear.values)
        for (final c in year.values)
          if (subject.contains(c.color.toUpperCase())) DateTime.utc(c.year, c.month, c.day),
    ].where((d) => !d.isAfter(now)).toList()..sort();
    final end = _day(until ?? today);
    DateTime? last;
    for (final d in days) {
      if (!d.isAfter(now)) last = d;
    }

    // Only a day not noted lies inside an episode (spec « Un épisode »). In a
    // « tous les jours » tracker a day noted in another colour — Lecture's
    // « Rien », another mood — is no forgotten day: it cuts. (« Seulement
    // quand »: unchanged, a day noted apart inside a period stays inside.)
    final noted = page.cadence == Cadence.occasional
        ? const <DateTime>{}
        : <DateTime>{
            for (final year in cellsByYear.values)
              for (final c in year.values)
                if (!subject.contains(c.color.toUpperCase())) DateTime.utc(c.year, c.month, c.day),
          };
    final runs = _runs(days, hole: 0);
    final merged = _runs(days, hole: 1, cuts: noted);
    final cycle = page.template == 'cycle';
    final mergedGap = _habitualGap(merged, end);
    final episodes = cycle || (mergedGap != null && mergedGap >= _longGap) ? merged : runs;
    final gap = _habitualGap(episodes, end);
    final unit = cycle || (gap != null && gap >= _longGap) ? RhythmUnit.times : RhythmUnit.days;
    return Rhythm._(subject, episodes, unit, gap, last, days);
  }

  /// How many in [year]: the subject's days, or the episodes begun in it.
  int countIn(int year) => unit == RhythmUnit.times
      ? episodes.where((e) => e.start.year == year).length
      : _days.where((d) => d.year == year).length;

  /// Days from the subject's last day to [today]; null: never coloured.
  int? daysSinceLast(DateTime today) {
    final last = lastDay;
    return last == null ? null : _day(today).difference(last).inDays;
  }

  /// The subject: the tracker without its « nothing » colour, and without its
  /// colours apart when its colours go from more to less. A colour two
  /// legends share is the first one's; a day in a colour no legend has is
  /// not the subject's.
  static Set<String> _subjectOf(PageModel page, List<LegendModel> legends, String? chosen) {
    // A chosen subject (lot 2, `rhythm_legend_id`): that colour alone; a
    // legend no longer there: the default.
    final picked = chosen == null ? null : legends.where((l) => l.id == chosen).firstOrNull;
    if (picked != null) return {legendOfColor(legends, picked.color)!.color.toUpperCase()};
    final subject = <String>{};
    for (final l in legends) {
      final first = legendOfColor(legends, l.color)!;
      if (first.nothing || (page.scale == true && !first.inScale)) continue;
      subject.add(first.color.toUpperCase());
    }
    return subject;
  }

  /// Consecutive days as runs; [hole]: how many days without may lie inside
  /// one, none of them in [cuts] (days noted in another colour).
  static List<Episode> _runs(List<DateTime> days, {required int hole, Set<DateTime> cuts = const {}}) {
    bool cut(DateTime from, DateTime to) {
      for (var x = DateTime.utc(from.year, from.month, from.day + 1); x.isBefore(to); x = DateTime.utc(x.year, x.month, x.day + 1)) {
        if (cuts.contains(x)) return true;
      }
      return false;
    }
    final out = <Episode>[];
    for (final d in days) {
      if (out.isNotEmpty && d.difference(out.last.end).inDays <= hole + 1 && !cut(out.last.end, d)) {
        if (d.isAfter(out.last.end)) out[out.length - 1] = Episode(out.last.start, d);
      } else {
        out.add(Episode(d, d));
      }
    }
    return out;
  }

  /// The median of the last six gaps between starts of the episodes begun in
  /// the twelve months up to [end]; null before three gaps.
  static double? _habitualGap(List<Episode> episodes, DateTime end) {
    final from = DateTime.utc(end.year - 1, end.month, end.day);
    final starts = [for (final e in episodes) if (e.start.isAfter(from) && !e.start.isAfter(end)) e.start];
    if (starts.length < 4) return null;
    final gaps = [for (var i = 1; i < starts.length; i++) starts[i].difference(starts[i - 1]).inDays];
    final last = gaps.sublist(math.max(0, gaps.length - 6))..sort();
    final mid = last.length ~/ 2;
    return last.length.isOdd ? last[mid].toDouble() : (last[mid - 1] + last[mid]) / 2;
  }

  static DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
}

/// The STATS block of a tracker « seulement quand » (chantier 5, « Bandeau du
/// tracker »): how many in [year] — the subject's days, or the episodes begun
/// in it — and the days from its last day to [today], across years (null:
/// never coloured). A past year looks at its twelve months to its 31 December.
({int count, RhythmUnit unit, int? since}) occasionalStats({
  required PageModel page,
  required List<LegendModel> legends,
  required Map<int, YearCells> cellsByYear,
  required int year,
  required DateTime today,
}) {
  final rhythm = Rhythm.of(
    page: page,
    legends: legends,
    cellsByYear: cellsByYear,
    today: today,
    until: year < today.year ? DateTime(year, 12, 31) : today,
  );
  return (count: rhythm.countIn(year), unit: rhythm.unit, since: rhythm.daysSinceLast(today));
}
