import 'dart:convert';
import 'dart:io';

import 'package:dian_dian/data/widget_summary.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

PageModel _page(String id, int position, {Cadence? cadence, String? template}) => PageModel(
      id: id, userId: 'u', title: 'T $id', year: 2026, position: position,
      createdAt: '2026-01-01T00:00:00Z', cadence: cadence, template: template,
    );

CellModel _cell(String page, int y, int m, int d, String color, {String? comment}) =>
    CellModel(pageId: page, year: y, month: m, day: d, color: color, comment: comment, updatedAt: '2026-01-01T00:00:00Z');

LegendModel _legend(String id, String page, String color, String label, {int position = 0}) =>
    LegendModel(id: id, pageId: page, color: color, label: label, position: position, createdAt: '2026-01-01T00:00:00Z');

Map<String, dynamic> _summary({
  required List<PageModel> pages,
  Map<String, List<CellModel>> cells = const {},
  Map<String, List<LegendModel>> legends = const {},
  Set<String> locked = const {},
  Language lang = Language.fr,
  DateTime? today,
  String account = 'u1',
}) =>
    widgetSummary(
      account: account,
      pages: pages,
      cellsOf: (id) => cells[id] ?? const [],
      legendsOf: (id) => legends[id] ?? const [],
      locked: locked,
      theme: AppColors.colorsFor(AppThemeType.defaultTheme),
      lang: lang,
      today: today ?? DateTime(2026, 12, 9),
    );

List<Map<String, dynamic>> _trackers(Map<String, dynamic> s) => (s['trackers'] as List).cast<Map<String, dynamic>>();

void main() {
  test('the golden summary the natives read (test/fixtures/widget_summary_golden.json)', () {
    // Final review: Swift's WidgetSummaryTests and Kotlin's SummaryTest read
    // this very file — a key renamed here fails there, not on a phone.
    final s = _summary(
      pages: [_page('p1', 0), _page('p2', 1, template: 'cycle'), _page('p3', 2, cadence: Cadence.occasional), _page('p4', 3)],
      cells: {
        'p1': [_cell('p1', 2025, 12, 31, '#FFEC99'), _cell('p1', 2026, 12, 8, '#123456'), _cell('p1', 2026, 12, 9, '#8ce99a', comment: 'ok')],
        'p2': [_cell('p2', 2026, 12, 9, '#E599F7')],
      },
      legends: {
        'p1': [_legend('l1', 'p1', '#FFEC99', 'Bof'), _legend('l2', 'p1', '#8CE99A', 'Bien', position: 1), _legend('l4', 'p1', '#74C0FC', '', position: 2)],
        'p2': [_legend('l3', 'p2', '#E599F7', 'Règles')],
      },
      locked: {'p4'},
    );
    final json = '${jsonEncode(s)}\n';
    final file = File('test/fixtures/widget_summary_golden.json');
    if (Platform.environment['UPDATE_WIDGET_GOLDEN'] == '1') file.writeAsStringSync(json);
    expect(file.readAsStringSync(), json,
        reason: 'the summary changed: write it again with UPDATE_WIDGET_GOLDEN=1, then run the Swift and Kotlin golden tests');
  });

  test('the key the natives read', () {
    expect(widgetSummaryKey, 'dd_widget_summary');
  });

  test('open trackers only, in list order', () {
    final s = _summary(pages: [_page('a', 2), _page('b', 0), _page('c', 1)], locked: {'c'});
    expect(s['v'], 1);
    expect([for (final t in _trackers(s)) t['id']], ['b', 'a']);
    expect(_trackers(s).first['name'], 'T b');
  });

  test('days run from Dec 25 of last year to Jan 31 of the next, -1 where empty', () {
    final s = _summary(pages: [_page('a', 0)], cells: {
      'a': [
        _cell('a', 2025, 12, 24, '#111111'),
        _cell('a', 2025, 12, 25, '#111111'),
        _cell('a', 2026, 1, 1, '#111111'),
        _cell('a', 2026, 12, 31, '#111111'),
        _cell('a', 2027, 1, 31, '#111111'),
        _cell('a', 2027, 2, 1, '#111111'),
      ],
    });
    final t = _trackers(s).single;
    expect(t['from'], '2025-12-25');
    final days = (t['days'] as List).cast<int>();
    // January of the next year too: widget 5 still colours on New Year's
    // Day before the app is opened (final review, M1).
    expect(days, hasLength(7 + 365 + 31));
    expect(days[0], 0);
    expect(days[7], 0);
    expect(days[7 + 364], 0);
    expect(days.last, 0);
    expect([for (var i = 0; i < days.length; i++) if (days[i] >= 0) i], [0, 7, 7 + 364, days.length - 1]);

    final leap = _trackers(_summary(pages: [_page('a', 0)], today: DateTime(2028, 3, 1))).single;
    expect(leap['from'], '2027-12-25');
    expect(leap['days'] as List, hasLength(7 + 366 + 31));
    expect((leap['days'] as List).every((d) => d == -1), isTrue);
  });

  test('colours are indexed once, labels come from the legend of the same colour', () {
    final s = _summary(
      pages: [_page('a', 0)],
      cells: {'a': [_cell('a', 2026, 3, 1, '#8ce99a'), _cell('a', 2026, 3, 2, '#8CE99A'), _cell('a', 2026, 3, 3, '#123456')]},
      legends: {'a': [_legend('lg1', 'a', '#8CE99A', 'Bien')]},
    );
    final t = _trackers(s).single;
    expect(t['colors'], [
      {'c': '#8CE99A', 'l': 'Bien', 'id': 'lg1'},
      {'c': '#123456', 'l': '', 'id': null},
    ]);
    final days = (t['days'] as List).cast<int>();
    // 2026-03-01 is day 7 + 31 + 28 = 66 after 2025-12-25.
    expect(days.sublist(66, 69), [0, 0, 1]);
  });

  test('daily unless occasional; cycle from the template', () {
    final s = _summary(pages: [
      _page('a', 0),
      _page('b', 1, cadence: Cadence.occasional),
      _page('c', 2, cadence: Cadence.daily, template: 'cycle'),
    ]);
    final t = _trackers(s);
    expect([for (final x in t) x['daily']], [true, false, true]);
    expect([for (final x in t) x['cycle']], [false, false, true]);
  });

  test('theme colours as #RRGGBB', () {
    final theme = _summary(pages: const [])['theme'] as Map<String, dynamic>;
    expect(theme['shell'], '#FAF5EA');
    expect(theme['border'], '#D8CDB5');
    expect(theme['text'], '#6A6880');
    expect(theme['accent'], '#8080A8');
    expect(theme['dotEmpty'], '#EFE8D0');
    expect(theme['dotBorder'], '#D0C8B0');
  });

  test('the words, in each language', () {
    final fr = widgetWords(Language.fr);
    expect((fr['w'] as List).first, 'lun.');
    expect((fr['W'] as List).first, 'lundi');
    expect((fr['wl'] as List)[2], 'M');
    expect((fr['m'] as List)[11], 'déc.');
    expect((fr['M'] as List)[11], 'décembre');
    expect((fr['ml'] as List)[11], 'D');
    expect(fr['dShort'], '{w} {d}');
    expect(fr['dMedium'], '{w} {d} {m}');
    expect(fr['dLong'], '{W} {d} {M}');
    expect(fr['toColour'], 'À colorier');
    expect(fr['leftMany'], '{n} trackers à colorier');
    expect(fr['a11yDay'], contains(' :'));
    expect(fr['zeroIsOne'], isTrue);
    final en = widgetWords(Language.en);
    expect(en['dMedium'], '{w}, {m} {d}');
    expect(en['zeroIsOne'], isFalse);
    expect(widgetWords(Language.zhCN)['dMedium'], '{m}{d}日 {w}');
    for (final l in Language.values) {
      final w = widgetWords(l);
      expect(w.keys.toSet(), fr.keys.toSet(), reason: l.name);
      for (final MapEntry(:key, :value) in w.entries) {
        if (value is List) {
          expect(value, hasLength(key.startsWith('w') || key.startsWith('W') ? 7 : 12), reason: '${l.name} $key');
          expect(value.every((x) => x is String && x.isNotEmpty), isTrue, reason: '${l.name} $key');
        } else if (value is String) {
          expect(value, isNotEmpty, reason: '${l.name} $key');
          if (l == Language.zhCN || l == Language.zhTW) expect(value, isNot(contains('您')), reason: '${l.name} $key');
        }
      }
    }
  });

  test('every widget text exists in the four languages', () {
    final keys = LanguageProvider.keysOf(Language.fr).where((k) => k.startsWith('widget.')).toSet();
    expect(keys, hasLength(greaterThanOrEqualTo(16)));
    for (final l in Language.values) {
      expect(LanguageProvider.keysOf(l).where((k) => k.startsWith('widget.')).toSet(), keys, reason: l.name);
    }
  });

  test('the summary carries the words of its language', () {
    final s = _summary(pages: const [], lang: Language.en);
    expect((s['words'] as Map)['dMedium'], '{w}, {m} {d}');
  });

  // Lot 2: what widget 5 needs.
  test('the account, the whole legend in order, and the noted days', () {
    final s = _summary(
      account: 'acc-1',
      pages: [_page('a', 0)],
      cells: {
        'a': [
          _cell('a', 2026, 12, 8, '#FFD43B', comment: 'hier'),
          _cell('a', 2026, 12, 9, '#8CE99A', comment: 'ok'),
          _cell('a', 2026, 12, 1, '#8CE99A', comment: 'old'),
          _cell('a', 2026, 12, 7, '#8CE99A', comment: ''),
        ],
      },
      legends: {
        'a': [_legend('l2', 'a', '#8ce99a', 'Bien', position: 1), _legend('l1', 'a', '#FFD43B', 'Super', position: 0), _legend('l3', 'a', '#74C0FC', '', position: 2)],
      },
    );
    expect(s['account'], 'acc-1');
    final t = _trackers(s).single;
    expect(t['legend'], [
      {'c': '#FFD43B', 'l': 'Super', 'id': 'l1'},
      {'c': '#8CE99A', 'l': 'Bien', 'id': 'l2'},
      {'c': '#74C0FC', 'l': '', 'id': 'l3'},
    ]);
    final from = DateTime.utc(2025, 12, 25);
    int index(int m, int d) => DateTime.utc(2026, m, d).difference(from).inDays;
    expect(t['noted'], [index(12, 8), index(12, 9)]);
  });

  test('no comment, nothing noted', () {
    final t = _trackers(_summary(pages: [_page('a', 0)], cells: {'a': [_cell('a', 2026, 12, 9, '#8CE99A')]})).single;
    expect(t['noted'], isEmpty);
    expect(t['legend'], isEmpty);
  });

  test('the new words, in each language', () {
    final fr = widgetWords(Language.fr);
    expect(fr['noColour'], 'Ajoutez des couleurs dans Dian Dian');
    expect(fr['a11yPick'], 'Colorier\u00A0: {label}');
    expect(fr['a11yPicked'], '{label}, choisi');
    expect(fr['a11yMore'], 'Toutes les couleurs, dans Dian Dian');
    expect(fr['colourN'], 'Couleur {n}');
    for (final l in Language.values) {
      final w = widgetWords(l);
      for (final k in ['noColour', 'a11yPick', 'a11yPicked', 'a11yMore', 'colourN']) {
        expect(w[k], isA<String>().having((v) => v.isNotEmpty, 'not empty', isTrue), reason: '${l.name} $k');
      }
      expect(w['a11yPick'], contains('{label}'), reason: l.name);
      expect(w['colourN'], contains('{n}'), reason: l.name);
    }
  });
}
