import 'dart:ui' show Color;

import '../models/cell_model.dart';
import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/tracker_settings.dart';
import '../providers/language_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/tracker_grid.dart';

/// What the home-screen widgets read (chantier 12, spec « Le résumé
/// partagé »): one JSON document the app writes through `home_widget` into
/// the App Group (iPhone) or its preferences (Android). Absent: no session.
const widgetSummaryKey = 'dd_widget_summary';

/// `#RRGGBB`, upper case, alpha dropped.
String hex(Color c) {
  String h(double v) => (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${h(c.r)}${h(c.g)}${h(c.b)}'.toUpperCase();
}

/// The words of the widgets in [lang]: the natives assemble them, never
/// translate. `zeroIsOne`: zero takes the singular (French, Chinese).
Map<String, dynamic> widgetWords(Language lang) {
  String t(String key) => LanguageProvider.textOf(lang, key)!;
  return {
    'w': [for (var i = 1; i <= 7; i++) t('date.weekdayShort.$i')],
    'W': [for (var i = 1; i <= 7; i++) t('date.weekday.$i')],
    'wl': [for (var i = 1; i <= 7; i++) t('date.weekdayLetter.$i')],
    'm': [for (var i = 1; i <= 12; i++) t('date.monthShort.$i')],
    'M': [for (var i = 1; i <= 12; i++) t('date.month.$i')],
    'ml': [...TrackerGrid.monthLetters],
    for (final k in _wordKeys) k: t('widget.$k'),
    'zeroIsOne': lang != Language.en,
  };
}

const _wordKeys = [
  'dShort', 'dMedium', 'dLong', 'toColour', 'allDone', 'nothing', 'leftOne', 'leftMany', 'noTracker', 'brand',
  'a11yDay', 'a11yEmpty', 'a11yMonthOne', 'a11yMonthMany', 'a11yYearOne', 'a11yYearMany', 'a11yLockOne', 'a11yLockMany',
];

/// The summary: the open trackers in list order, each with its days from
/// Dec 25 of last year to Dec 31 of [today]'s year (the New Year week),
/// the theme's colours, the words. [today] is a local calendar date.
Map<String, dynamic> widgetSummary({
  required List<PageModel> pages,
  required Iterable<CellModel> Function(String pageId) cellsOf,
  required List<LegendModel> Function(String pageId) legendsOf,
  required Set<String> locked,
  required AppThemeColors theme,
  required Language lang,
  required DateTime today,
}) {
  final from = DateTime.utc(today.year - 1, 12, 25);
  final end = DateTime.utc(today.year, 12, 31);
  final length = end.difference(from).inDays + 1;
  final open = [for (final p in pages) if (!locked.contains(p.id)) p]..sort((a, b) => a.position.compareTo(b.position));
  return {
    'v': 1,
    'theme': {
      'shell': hex(theme.shell),
      'border': hex(theme.shellBorder),
      'text': hex(theme.text),
      'accent': hex(theme.accent),
      'dotEmpty': hex(theme.dotEmpty),
      'dotBorder': hex(theme.dotBorder),
    },
    'words': widgetWords(lang),
    'trackers': [
      for (final p in open) _tracker(p, cellsOf(p.id), legendsOf(p.id), from, length),
    ],
  };
}

Map<String, dynamic> _tracker(PageModel p, Iterable<CellModel> cells, List<LegendModel> legends, DateTime from, int length) {
  final colors = <Map<String, dynamic>>[];
  final index = <String, int>{};
  final days = List<int>.filled(length, -1);
  final legendOf = {for (final l in legends) l.color.toUpperCase(): l};
  for (final c in cells) {
    // Calendar days in UTC: never a local DateTime, whose days are not all 24 h.
    final i = DateTime.utc(c.year, c.month, c.day).difference(from).inDays;
    if (i < 0 || i >= length) continue;
    final key = c.color.toUpperCase();
    days[i] = index.putIfAbsent(key, () {
      final legend = legendOf[key];
      colors.add({'c': key, 'l': legend?.label ?? '', 'id': legend?.id});
      return colors.length - 1;
    });
  }
  String two(int n) => n.toString().padLeft(2, '0');
  return {
    'id': p.id,
    'name': p.title,
    'cycle': p.template == 'cycle',
    'daily': p.cadence != Cadence.occasional,
    'colors': colors,
    'from': '${from.year}-${two(from.month)}-${two(from.day)}',
    'days': days,
  };
}
