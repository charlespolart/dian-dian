import '../models/cell_model.dart';
import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/tracker_settings.dart';
import '../models/year_cells.dart';
import '../providers/language_provider.dart';
import 'legend_colors.dart';
import 'stats.dart';
import 'stats_cards.dart';
import 'stats_links.dart';
import 'tracker_catalogue.dart';

/// The example cards (chantier 5, lot 2, task 6b; spec, histoire 9): fictive
/// days built on the tracker's own shape — its levels, its colours apart, its
/// « rien » colour, its template and its values — never on its days, up to a
/// fixed « today » in the past, so an example never moves. Every Premium card
/// of its combination is ready on it (test).
final exampleToday = DateTime.utc(2025, 6, 18);
final _exampleStart = DateTime.utc(2024, 3, 1);

final _cache = <String, TrackerDays?>{};

/// The example of a tracker of [page]'s shape with [legends] (their ids and
/// words: the sentences name them); null without a colour. Kept per shape.
TrackerDays? exampleOf(PageModel page, List<LegendModel> legends) => _cache.putIfAbsent(_keyOf(page, legends), () => _build(page, legends));

/// The shape an example is built on — the estimate setting too: a tracker
/// « seulement quand » that estimates gets a regular rhythm (lot 3).
String _keyOf(PageModel page, List<LegendModel> legends) => [
      page.cadence?.name,
      page.scale,
      page.template,
      page.templateForm?.wire,
      page.estimate,
      for (final l in legends) '${l.id}|${l.color}|${l.label}|${l.position}|${l.inScale}|${l.nothing}|${l.templateSlot}',
    ].join(';');

final _extras = <String, StatsExtras>{};

/// The example's lot 3 results (plan, decision 12): its estimate and band,
/// its weekday note, and a link with a fictive second tracker — the Humeur
/// template in [lang] (Sommeil for a mood tracker) — whose top follows the
/// example's own subject. Kept per shape and language.
StatsExtras exampleExtrasOf(PageModel page, List<LegendModel> legends, Language lang) {
  final ex = exampleOf(page, legends);
  if (ex == null) return StatsExtras.none;
  return _extras.putIfAbsent('${_keyOf(page, legends)}#${lang.name}', () => extrasOf(ex, year: ex.today.year, others: [_partner(ex, lang)]));
}

/// Every day from the start to the fictive today: mostly its top on the
/// example's subject days, mostly below on the others.
TrackerDays _partner(TrackerDays ex, Language lang) {
  final tpl = templateById(ex.page.template == 'mood' ? 'sleep' : 'mood')!;
  const id = 'example.partner';
  final legends = [
    for (final (i, l) in tpl.form(TemplateForm.fresh).indexed)
      LegendModel(id: '$id.$i', pageId: id, color: l.color, label: l.label(lang), position: i, createdAt: '', inScale: l.inScale, nothing: l.nothing, templateSlot: i),
  ];
  final page = PageModel(
    id: id, userId: '', title: tpl.title(lang), year: exampleToday.year, position: 0, createdAt: '2024-03-01T09:00:00.000Z',
    cadence: Cadence.daily, scale: true, template: tpl.id, templateForm: TemplateForm.fresh,
  );
  final on = sidesOf(ex, window: windowOf(ex, year: exampleToday.year)).firstOrNull?.on ?? const <DateTime>{};
  final steps = _Steps();
  final byYear = <int, List<CellModel>>{};
  for (var d = _exampleStart; !d.isAfter(exampleToday); d = DateTime.utc(d.year, d.month, d.day + 1)) {
    final r = steps.next(10);
    final top = on.contains(d) ? r < 8 : r >= 7;
    final l = legends[top ? r % 2 : 2 + r % 3];
    (byYear[d.year] ??= []).add(CellModel(pageId: id, year: d.year, month: d.month, day: d.day, color: l.color, updatedAt: ''));
  }
  return TrackerDays.of(
    page: page,
    legends: legends,
    cellsByYear: {for (final e in byYear.entries) e.key: YearCells.fromList(id, e.key, e.value)},
    today: exampleToday,
  );
}

/// A small deterministic generator: the same days on every phone.
class _Steps {
  int _s = 17;
  int next(int n) {
    _s = (_s * 1103515245 + 12345) & 0x7fffffff;
    return (_s >> 8) % n;
  }
}

TrackerDays? _build(PageModel page, List<LegendModel> legends) {
  if (legends.isEmpty) return null;
  final sorted = [...legends]..sort((a, b) => a.position != b.position ? a.position.compareTo(b.position) : a.id.compareTo(b.id));
  final first = [for (final l in sorted) if (identical(legendOfColor(sorted, l.color), l)) l];
  final levels = [for (final l in first) if (l.inScale && !l.nothing) l];
  final nothing = first.where((l) => l.nothing).firstOrNull;
  final apart = [for (final l in first) if (!l.inScale && !l.nothing) l];
  final steps = _Steps();
  final days = <DateTime, LegendModel>{};

  // Every colour apart (the legend editor allows it): the colours apart
  // play the levels, so the example never runs short of a colour.
  final played = levels.isNotEmpty ? levels : (apart.isNotEmpty ? apart : [first.first]);
  if (page.cadence == Cadence.occasional) {
    _occasional(page, played, apart, steps, days);
  } else {
    _daily(page, levels.isEmpty && nothing == null ? played : levels, nothing, apart, steps, days);
  }

  final byYear = <int, List<CellModel>>{};
  for (final e in days.entries) {
    final d = e.key;
    (byYear[d.year] ??= []).add(CellModel(pageId: page.id, year: d.year, month: d.month, day: d.day, color: e.value.color, updatedAt: ''));
  }
  final fictive = PageModel.fromJson({...page.toJson(), 'createdAt': '2024-03-01T09:00:00.000Z', 'rhythmLegendId': null, 'year': page.year});
  return TrackerDays.of(
    page: fictive,
    legends: legends,
    cellsByYear: {for (final e in byYear.entries) e.key: YearCells.fromList(page.id, e.key, e.value)},
    today: exampleToday,
  );
}

/// Every day from the start to the fictive today: the « rien » colour about
/// three days a week, a colour apart every 13 days, otherwise a level around
/// a centre that drifts from month to month (a trend to tell), the bottom
/// level now and then (Sommeil's short nights).
void _daily(PageModel page, List<LegendModel> levels, LegendModel? nothing, List<LegendModel> apart, _Steps steps, Map<DateTime, LegendModel> days) {
  const drift = [0.45, 0.4, 0.3, 0.35, 0.5, 0.55, 0.45, 0.35, 0.3, 0.4, 0.5, 0.6, 0.5, 0.4, 0.3, 0.25, 0.35];
  var i = 0;
  for (var d = _exampleStart; !d.isAfter(exampleToday); d = DateTime.utc(d.year, d.month, d.day + 1), i++) {
    final month = (d.year - _exampleStart.year) * 12 + d.month - _exampleStart.month;
    LegendModel pick;
    if (apart.isNotEmpty && i % 13 == 5) {
      pick = apart[(i ~/ 13) % apart.length];
    } else if (nothing != null && (levels.isEmpty || (d.weekday + i ~/ 7) % 7 >= 4)) {
      pick = nothing;
    } else if (levels.length == 1) {
      pick = levels.first;
    } else if (i % 23 == 7) {
      pick = levels.last;
    } else if (page.scale != true) {
      // Kinds: the first colours more often than the last.
      final n = levels.length, r = steps.next(n * (n + 1) ~/ 2);
      var k = 0, acc = n;
      while (r >= acc) {
        k++;
        acc += n - k;
      }
      pick = levels[k];
    } else {
      final centre = drift[month % drift.length] * (levels.length - 1);
      final at = (centre + steps.next(3) - 1).round().clamp(0, levels.length - 1);
      pick = levels[at];
    }
    days[d] = pick;
  }
}

/// Only when: episodes from the start to the fictive today — a Cycle-like
/// tracker (estimate, or the Cycle template) every 27 to 30 days for 5 days,
/// from its top level down; any other every 6 to 9 days for a day or two.
/// Kinds: each episode in the next colour; a colour apart now and then.
void _occasional(PageModel page, List<LegendModel> levels, List<LegendModel> apart, _Steps steps, Map<DateTime, LegendModel> days) {
  final cycle = page.template == 'cycle' || page.estimate;
  final gaps = cycle ? const [28, 27, 29, 30, 28, 27, 29] : const [7, 8, 6, 9, 7, 8];
  var start = _exampleStart;
  for (var e = 0; !start.isAfter(exampleToday); e++) {
    final length = cycle ? 5 : 1 + steps.next(2);
    for (var k = 0; k < length; k++) {
      final d = DateTime.utc(start.year, start.month, start.day + k);
      if (d.isAfter(exampleToday)) break;
      final LegendModel l;
      if (page.scale != true) {
        l = levels[e % levels.length];
      } else if (cycle) {
        l = levels[(k * levels.length ~/ length).clamp(0, levels.length - 1)];
      } else {
        l = levels[steps.next(levels.length)];
      }
      days[d] = l;
    }
    if (apart.isNotEmpty && e % 5 == 2) {
      days[DateTime.utc(start.year, start.month, start.day + length + 1)] = apart[(e ~/ 5) % apart.length];
    }
    start = DateTime.utc(start.year, start.month, start.day + gaps[e % gaps.length]);
  }
}
