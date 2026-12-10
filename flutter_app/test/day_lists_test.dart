import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/models/cell_change.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/day_lists.dart';
import 'package:dian_dian/widgets/tracker_grid.dart';

// Chantier 7, task 5: the month view (a row per day) and the week view
// (seven rows, the comments in full).

DateTime d(int y, int m, int day) => DateTime.utc(y, m, day);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  setUp(DotPop.debugForget);

  final today = d(2026, 11, 24);
  final long = 'Journée chargée : réunion à 8 h, puis trois heures sur le même bug. ' * 3;
  final days = <DateTime, DayInfo>{
    d(2026, 11, 2): (color: '#8CE99A', label: 'Bien', comment: long.substring(0, 200)),
    d(2026, 11, 12): (color: '#FFD43B', label: 'Super', comment: null),
    d(2026, 11, 16): (color: '#FFD43B', label: 'Super', comment: null),
    d(2026, 11, 30): (color: '#8CE99A', label: 'Bien', comment: null),
  };
  DayInfo read(DateTime day) => days[day] ?? (color: null, label: null, comment: null);

  Future<void> host(WidgetTester tester, Widget child, {Size size = const Size(360, 600), Language lang = Language.fr}) async {
    final provider = LanguageProvider();
    await tester.runAsync(() => provider.setLang(lang));
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: provider,
      child: MaterialApp(home: Scaffold(body: Align(alignment: Alignment.topLeft, child: SizedBox(width: size.width, height: size.height, child: child)))),
    ));
  }

  final taps = <DateTime>[];
  void onDay(DateTime day, Offset at) => taps.add(day);
  MonthList november({double parts = 1, double dots = 1, RowMotion Function(int day)? rowMotion, CellChange? pop}) =>
      MonthList(year: 2026, month: 11, read: read, today: today, onDay: onDay, parts: parts, dots: dots, rowMotion: rowMotion, pop: pop);

  Finder inRow(String key, Finder f) => find.descendant(of: find.byKey(Key(key)), matching: f);
  double textAlpha(WidgetTester tester, String row, String text) => tester.widget<Text>(inRow(row, find.text(text))).style!.color!.a;
  Color dotColor(WidgetTester tester, String key) => (tester.widget<Container>(find.byKey(Key(key))).decoration! as BoxDecoration).color!;

  group('the month view', () {
    testWidgets('November: one row per day filling the height, sizes from the row', (tester) async {
      await host(tester, november());
      expect(find.byKey(const Key('month.row.30')), findsOneWidget);
      expect(find.byKey(const Key('month.row.31')), findsNothing);
      expect(tester.getSize(find.byKey(const Key('month.row.1'))).height, 20);
      expect(tester.getTopLeft(find.byKey(const Key('month.row.30'))).dy, 29 * 20);
      final l = MonthListLayout.of(const Size(360, 600), 30);
      expect([l.rowHeight, l.fontSize, l.dotSize], [20, closeTo(10.4, 1e-9), closeTo(13.6, 1e-9)]);
      final f = MonthListLayout.of(const Size(360, 280), 28);
      expect([f.rowHeight, f.fontSize, f.dotSize], [10, 9, 9], reason: 'the floors');
      final big = MonthListLayout.of(const Size(360, 1200), 28);
      expect([big.fontSize, big.dotSize], [13.5, 18], reason: 'the ceilings');
      expect(l.dotCentre(3), Offset(l.dotX, 2.5 * 20));
      expect(l.numberCentre(3), Offset(l.numberX, 2.5 * 20));
      expect(l.dotX, 4 + 1.9 * l.fontSize + 6 + 1.1 * l.fontSize + 6 + l.dotSize / 2);
    });

    testWidgets('a row: its number, its weekday letter, its label, its comment cut on one line, no badge', (tester) async {
      await host(tester, november());
      expect(inRow('month.row.2', find.text('2')), findsOneWidget);
      expect(inRow('month.row.2', find.text('L')), findsOneWidget, reason: '2 November 2026 is a Monday');
      expect(inRow('month.row.2', find.text('Bien')), findsOneWidget);
      final comment = tester.widget<Text>(inRow('month.row.2', find.text(long.substring(0, 200))));
      expect([comment.maxLines, comment.overflow], [1, TextOverflow.ellipsis]);
      expect(find.byKey(const Key('dot.comment')), findsNothing);
      expect(dotColor(tester, 'month.dot.2'), const Color(0xFF8CE99A));
    });

    testWidgets('a label as long as « 9 h et + » or « Tristesse » is never cut on a phone: its column fits the month\'s longest, the comment after it', (tester) async {
      // Device check-list, simulator pass: Sommeil's « 9 h et + » read « 9 h e… » with the row empty after it.
      final sleep = <DateTime, DayInfo>{
        d(2026, 11, 5): (color: '#1864AB', label: '9 h et +', comment: 'ok'),
        d(2026, 11, 6): (color: '#74C0FC', label: '7 h', comment: null),
        d(2026, 11, 7): (color: '#FFD43B', label: 'Tristesse', comment: null),
      };
      await host(tester, MonthList(year: 2026, month: 11, read: (day) => sleep[day] ?? (color: null, label: null, comment: null), today: today, onDay: onDay),
          size: const Size(273, 600));
      for (final label in ['9 h et +', 'Tristesse']) {
        expect(tester.renderObject<RenderParagraph>(find.text(label)).didExceedMaxLines, isFalse, reason: label);
      }
      expect(tester.getTopLeft(find.byKey(const Key('month.comment.5'))).dx, greaterThan(tester.getTopRight(find.text('9 h et +')).dx));
      expect(tester.getTopLeft(find.byKey(const Key('month.comment.5'))).dx, greaterThan(tester.getTopRight(find.text('Tristesse')).dx),
          reason: 'one comment column for the month');
    });

    testWidgets('the marks: weekend bands, a line after Sunday but the last day, today\'s band and ring, the future faded', (tester) async {
      await host(tester, november());
      expect(find.byKey(const Key('month.weekend.7')), findsOneWidget);
      expect(find.byKey(const Key('month.weekend.8')), findsOneWidget);
      expect(find.byKey(const Key('month.weekend.9')), findsNothing);
      expect(find.byKey(const Key('month.sunday.8')), findsOneWidget);
      expect(find.byKey(const Key('month.sunday.7')), findsNothing);
      expect(inRow('month.row.24', find.byKey(const Key('month.today'))), findsOneWidget);
      expect(inRow('month.row.24', find.byKey(const Key('month.todayRing'))), findsOneWidget);
      expect(textAlpha(tester, 'month.row.25', '25'), closeTo(AppColors.textMuted.a * 0.45, 1e-6));
      expect(textAlpha(tester, 'month.row.24', '24'), closeTo(AppColors.textMuted.a, 1e-6));
      await host(tester, MonthList(year: 2027, month: 2, read: read, today: today, onDay: onDay));
      expect(find.byKey(const Key('month.sunday.21')), findsOneWidget);
      expect(find.byKey(const Key('month.sunday.28')), findsNothing, reason: 'the month\'s last day: no line under it');
    });

    testWidgets('a touch anywhere on a row gives its day', (tester) async {
      taps.clear();
      await host(tester, november());
      await tester.tapAt(tester.getTopRight(find.byKey(const Key('month.row.12'))) + const Offset(-10, 10));
      expect(taps, [d(2026, 11, 12)]);
    });

    testWidgets('the path\'s fades by alpha: parts and dots apart; a moving row lit when targeted', (tester) async {
      await host(tester, november(parts: 0, dots: 1));
      expect(textAlpha(tester, 'month.row.2', 'L'), 0);
      expect(textAlpha(tester, 'month.row.2', 'Bien'), 0);
      expect(textAlpha(tester, 'month.row.2', '2'), closeTo(AppColors.textMuted.a, 1e-6), reason: 'the numbers come with the dots');
      expect(dotColor(tester, 'month.dot.2').a, 1);
      expect(find.byType(Opacity), findsNothing, reason: 'no layer per row during a path');
      await host(tester, november(dots: 0));
      expect(dotColor(tester, 'month.dot.2').a, 0);
      await host(tester, november(rowMotion: (day) => RowMotion(translate: const Offset(0, 10), scale: 2, text: 0.5, dot: 1, highlight: day == 3 ? 1 : 0)));
      expect(find.byKey(const Key('month.target.3')), findsOneWidget);
      expect(find.byKey(const Key('month.target.4')), findsNothing);
      expect(textAlpha(tester, 'month.row.2', 'Bien'), closeTo(AppColors.text.a * 0.5, 1e-6));
      final t = tester.widget<Transform>(find.ancestor(of: find.byKey(const Key('month.row.2')), matching: find.byType(Transform)).first);
      expect(t.transform.getTranslation().y, 10);
      expect(t.transform.getMaxScaleOnAxis(), 2);
    });

    testWidgets('the target week lights as one block: accentSoft inside, an accent outline around the rows together', (tester) async {
      await host(tester, november(rowMotion: (day) => RowMotion(translate: Offset.zero, scale: 1, text: 1, dot: 1, highlight: day >= 2 && day <= 4 ? 0.5 : 0)));
      Border border(int day) => (tester.widget<DecoratedBox>(find.byKey(Key('month.target.$day'))).decoration as BoxDecoration).border! as Border;
      final side = BorderSide(color: AppColors.accent.withValues(alpha: AppColors.accent.a * 0.5), width: 1.5);
      expect([border(2).top, border(2).bottom, border(2).left, border(2).right], [side, BorderSide.none, side, side]);
      expect([border(3).top, border(3).bottom], [BorderSide.none, BorderSide.none]);
      expect([border(4).top, border(4).bottom], [BorderSide.none, side]);
      expect((tester.widget<DecoratedBox>(find.byKey(const Key('month.target.3'))).decoration as BoxDecoration).color,
          AppColors.accentSoft.withValues(alpha: AppColors.accentSoft.a * 0.5));
    });

    testWidgets('a faded day mixes toward the backdrop, as in the grid; the pop over its dot', (tester) async {
      await host(tester, MonthList(year: 2026, month: 11, read: read, today: today, onDay: onDay, dayLook: (day) => day.day == 12 ? DayLook.faded : DayLook.plain));
      expect(dotColor(tester, 'month.dot.12'), Color.lerp(const Color(0xFFFFD43B), AppColors.backdrop, TrackerGrid.fade));
      expect(dotColor(tester, 'month.dot.2'), const Color(0xFF8CE99A));
      const pop = CellChange(pageId: 'p', year: 2026, month: 11, day: 12, color: '#FFD43B', erased: false, seq: 1);
      await host(tester, november(pop: pop));
      expect(inRow('month.row.12', find.byType(DotPop)), findsOneWidget);
      expect(find.byType(DotPop), findsOneWidget);
    });
  });

  testWidgets('the Cycle\'s window: a dotted ring inside each of its dots, in its colour, in the month and the week', (tester) async {
    bool window(DateTime d) => d.month == 11 && d.day >= 20 && d.day <= 22;
    const blue = Color(0xFF0000FF);
    Color ring(String key) => (tester.widget<CustomPaint>(find.byKey(Key(key))).painter as DottedRing).color;
    await host(tester, MonthList(year: 2026, month: 11, read: read, today: today, onDay: onDay, outlined: window, outlineColor: blue));
    for (final d in [20, 21, 22]) {
      expect(find.byKey(Key('month.window.$d')), findsOneWidget, reason: '$d');
    }
    expect(find.byKey(const Key('month.window.19')), findsNothing);
    expect(find.byKey(const Key('month.window.23')), findsNothing);
    final dot = tester.getRect(find.byKey(const Key('month.dot.21')));
    expect(dot.expandToInclude(tester.getRect(find.byKey(const Key('month.window.21')))), dot, reason: 'inside the dot');
    expect(ring('month.window.20'), blue);
    await host(tester, WeekList(monday: DateTime.utc(2026, 11, 16), read: read, today: today, onDay: onDay, outlined: window, outlineColor: blue));
    expect([for (var i = 0; i < 7; i++) find.byKey(Key('week.window.$i')).evaluate().length], [0, 0, 0, 0, 1, 1, 1]);
    expect(ring('week.window.4'), blue);
  });

  group('the week view', () {
    WeekList week(DateTime monday, {double parts = 1, double dots = 1, bool Function(DateTime day)? solo}) =>
        WeekList(monday: monday, read: read, today: today, onDay: onDay, parts: parts, dots: dots, solo: solo);

    testWidgets('the week of 30 November: Monday to Sunday, the month written on the first row and on the 1st', (tester) async {
      await host(tester, week(d(2026, 11, 30)));
      expect(inRow('week.row.0', find.text('LUN.')), findsOneWidget);
      expect(inRow('week.row.0', find.text('30')), findsOneWidget);
      expect(inRow('week.row.0', find.text('nov.')), findsOneWidget);
      expect(inRow('week.row.1', find.text('MAR.')), findsOneWidget);
      expect(inRow('week.row.1', find.text('1')), findsOneWidget);
      expect(inRow('week.row.1', find.text('déc.')), findsOneWidget);
      expect(inRow('week.row.2', find.text('déc.')), findsNothing);
      expect(inRow('week.row.6', find.text('6')), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('week.row.0'))).height, 600 / 7);
      final l = WeekListLayout.of(const Size(360, 600));
      expect(l.dotSize, (600 / 7 * 0.28).clamp(16, 26));
      expect(l.dotCentre(2), Offset(8 + 42 + 10 + l.dotSize / 2, 2 * 600 / 7 + 8 + 2 + l.dotSize / 2));
    });

    testWidgets('without comment: « + commentaire », « Toucher pour colorier » up to today, nothing to come', (tester) async {
      await host(tester, week(d(2026, 11, 16)));
      expect(inRow('week.row.0', find.text('+ commentaire')), findsOneWidget, reason: 'coloured, no comment');
      expect(inRow('week.row.0', find.text('SUPER')), findsOneWidget);
      expect(inRow('week.row.1', find.text('PAS ENCORE NOTÉ')), findsOneWidget);
      expect(inRow('week.row.1', find.text('Toucher pour colorier')), findsOneWidget);
      await host(tester, week(d(2026, 11, 23)));
      expect(inRow('week.row.1', find.text('Toucher pour colorier')), findsOneWidget, reason: 'today counts as past');
      expect(inRow('week.row.2', find.text('Toucher pour colorier')), findsNothing, reason: '25 November is to come');
      expect(inRow('week.row.2', find.text('PAS ENCORE NOTÉ')), findsNothing);
      expect(textAlpha(tester, 'week.row.2', '25'), closeTo(AppColors.text.a * 0.45, 1e-6), reason: 'the future faded');
      expect(inRow('week.row.1', find.byKey(const Key('week.today'))), findsOneWidget);
      expect(inRow('week.row.5', find.byKey(const Key('week.weekend'))), findsOneWidget);
      expect(inRow('week.row.4', find.byKey(const Key('week.weekend'))), findsNothing);
    });

    testWidgets('the app\'s own words in a narrow row are made smaller, never cut; a legend\'s name is', (tester) async {
      await host(tester, week(d(2026, 11, 16)), size: const Size(190, 600));
      for (final (row, words) in [('week.row.0', '+ commentaire'), ('week.row.1', 'PAS ENCORE NOTÉ'), ('week.row.1', 'Toucher pour colorier')]) {
        final text = inRow(row, find.text(words));
        expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse, reason: words);
        final right = tester.getTopRight(find.byKey(Key(row))).dx;
        expect(tester.getRect(text).right, lessThanOrEqualTo(right), reason: '$words: within its row');
      }
      expect(tester.widget<Text>(inRow('week.row.0', find.text('SUPER'))).overflow, TextOverflow.ellipsis);
    });

    testWidgets('a long comment takes the lines the row allows', (tester) async {
      days[d(2026, 11, 18)] = (color: '#FFD43B', label: 'Super', comment: long);
      addTearDown(() => days.remove(d(2026, 11, 18)));
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await host(tester, week(d(2026, 11, 16)), size: const Size(360, 700));
      expect(WeekListLayout.of(const Size(360, 700)).commentLines, 3);
      expect(tester.widget<Text>(inRow('week.row.2', find.text(long))).maxLines, 3);
    });

    testWidgets('the path\'s fades: the days of another month come with the text', (tester) async {
      // 26 October – 1 November 2026, all past: 1 November has no row in October.
      await host(tester, week(d(2026, 10, 26), parts: 1, dots: 0, solo: (day) => day.month == 11));
      expect(dotColor(tester, 'week.dot.0').a, 0);
      expect(dotColor(tester, 'week.dot.6').a, 1);
      await host(tester, week(d(2026, 10, 26), parts: 0, dots: 1));
      expect(textAlpha(tester, 'week.row.0', 'LUN.'), 0);
      expect(dotColor(tester, 'week.dot.0').a, 1);
      await host(tester, week(d(2026, 11, 30), parts: 1, dots: 1));
      expect(dotColor(tester, 'week.dot.1').a, closeTo(0.45, 1e-6), reason: 'a day to come at 45 %');
    });

    testWidgets('a touch on a week row gives its day', (tester) async {
      taps.clear();
      await host(tester, week(d(2026, 11, 30)));
      await tester.tap(find.byKey(const Key('week.row.3')));
      expect(taps, [d(2026, 12, 3)]);
    });
  });

  testWidgets('in Chinese, at text 1.3 on a small phone: nothing overflows, long labels cut', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final chinese = '很长的标签' * 8;
    days[d(2026, 11, 3)] = (color: '#FFD43B', label: chinese, comment: '评论' * 60);
    addTearDown(() => days.remove(d(2026, 11, 3)));
    for (final view in [
      MonthList(year: 2026, month: 12, read: read, today: today, onDay: onDay),
      november(),
      WeekList(monday: d(2026, 11, 2), read: read, today: today, onDay: onDay),
    ]) {
      await host(tester, view, size: const Size(280, 480), lang: Language.zhCN);
      expect(tester.takeException(), isNull);
    }
    final label = tester.widget<Text>(find.text(chinese.toUpperCase()));
    expect([label.maxLines, label.overflow], [1, TextOverflow.ellipsis]);
  });

  testWidgets('read by a screen reader: each row a button with its date, label and comment', (tester) async {
    final semantics = tester.ensureSemantics();
    await host(tester, november());
    expect(tester.getSemantics(find.byKey(const Key('month.row.12'))), isSemantics(isButton: true, hasTapAction: true, label: 'jeudi 12 novembre, Super'));
    semantics.dispose();
  });
}
