import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/zoom.dart';
import 'package:dian_dian/models/cell_change.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/theme/motion.dart';
import 'package:dian_dian/widgets/day_lists.dart';
import 'package:dian_dian/widgets/slide_switcher.dart';
import 'package:dian_dian/widgets/tracker_grid.dart';
import 'package:dian_dian/widgets/zoom_paths.dart';
import 'package:dian_dian/widgets/zoom_stage.dart';

// Chantier 7, task 7: the zoom's controller (7a) and its stage (7b).

final today = DateTime(2026, 11, 24, 10);
var clock = Duration.zero;
// The year grids the stage has asked for.
var yearBuilds = 0;

void main() {
  setUp(ZoomController.debugForget);
  setUp(DotPop.debugForget);

  group('the controller, alone (7a)', () {
    ZoomController make(ZoomPeriod initial, List<ZoomChange> changes, {String page = 'p'}) =>
        ZoomController(initial, pageId: page, now: () => today)..onChanged = changes.add;

    test('the selector from the year opens today\'s month at once, one change, the shell wide', () {
      final changes = <ZoomChange>[];
      final c = make(ZoomPeriod.year(2026), changes);
      addTearDown(c.dispose);
      expect(c.wideness.value, 0);
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2026, 11));
      expect(changes.map((x) => (x.from, x.to, x.cause)), [(ZoomPeriod.year(2026), ZoomPeriod.month(2026, 11), ZoomCause.selector)]);
      expect(c.wideness.value, 1);
      c.zoomTo(ZoomLevel.month);
      expect(changes, hasLength(1), reason: 'the same level: nothing');
      expect(c.busy, isFalse);
      expect(c.tapsBlocked, isFalse);
    });

    test('a letter opens its month; the selector reopens the last month opened in that year; another page has its own', () {
      final changes = <ZoomChange>[];
      final c = make(ZoomPeriod.year(2026), changes);
      addTearDown(c.dispose);
      c.zoomTo(ZoomLevel.month, cause: ZoomCause.letter, month: 2);
      expect([c.period, changes.last.cause], [ZoomPeriod.month(2026, 2), ZoomCause.letter]);
      c.zoomTo(ZoomLevel.year);
      expect(c.wideness.value, 0);
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2026, 2));
      c.shift(1);
      c.zoomTo(ZoomLevel.year);
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2026, 3), reason: 'a month turned to counts as opened');
      final other = make(ZoomPeriod.year(2026), [], page: 'q');
      addTearDown(other.dispose);
      other.zoomTo(ZoomLevel.month);
      expect(other.period, ZoomPeriod.month(2026, 11));
    });

    test('the year 2024 opens November 2024', () {
      final c = make(ZoomPeriod.year(2024), []);
      addTearDown(c.dispose);
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2024, 11));
    });

    test('the week: today\'s from today\'s month, else the one of the 1st, carrying the month it came from', () {
      final changes = <ZoomChange>[];
      final c = make(ZoomPeriod.year(2026), changes);
      addTearDown(c.dispose);
      c.zoomTo(ZoomLevel.week);
      expect(c.period, ZoomPeriod.week(DateTime.utc(2026, 11, 23)));
      expect(changes.map((x) => x.to), [ZoomPeriod.week(DateTime.utc(2026, 11, 23))], reason: 'two levels, one change');
      final d = make(ZoomPeriod.month(2026, 12), []);
      addTearDown(d.dispose);
      d.zoomTo(ZoomLevel.week);
      expect([d.period.monday, d.period.year, d.period.month], [DateTime.utc(2026, 11, 30), 2026, 12]);
      d.zoomTo(ZoomLevel.month);
      expect(d.period, ZoomPeriod.month(2026, 12), reason: 'back to the month it came from');
    });

    test('from January 2027: the week, then the month, is January 2027 again', () {
      final c = make(ZoomPeriod.month(2027, 1), []);
      addTearDown(c.dispose);
      c.zoomTo(ZoomLevel.week);
      expect(c.period.monday, DateTime.utc(2026, 12, 28));
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2027, 1));
      c.zoomTo(ZoomLevel.year);
      expect(c.period, ZoomPeriod.year(2027));
    });

    test('the arrows and Aujourd\'hui turn the page at once, the way it went', () {
      final changes = <ZoomChange>[];
      final c = make(ZoomPeriod.month(2026, 11), changes);
      addTearDown(c.dispose);
      c.shift(1);
      expect([c.period, changes.last.cause, c.arrowDirection], [ZoomPeriod.month(2026, 12), ZoomCause.arrows, 1]);
      c.goTo(ZoomPeriod.month(2025, 3));
      expect([c.period, changes.last.cause, c.arrowDirection], [ZoomPeriod.month(2025, 3), ZoomCause.today, -1]);
      c.goTo(ZoomPeriod.month(2025, 3));
      expect(changes, hasLength(2), reason: 'already there: nothing');
      c.shift(-1);
      expect([c.period, c.arrowDirection], [ZoomPeriod.month(2025, 2), -1]);
      expect(c.wideness.value, 1);
    });
  });

  group('the stage (7b)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    const empty = (color: null, label: null, comment: null);
    DayInfo plain(DateTime day) => day.day % 5 == 0 ? (color: '#8CE99A', label: 'Bien', comment: day.day % 10 == 0 ? 'mot' : null) : empty;

    late LanguageProvider lang;
    late List<ZoomChange> changes;
    final days = <DateTime>[];

    Widget stage(ZoomController c, {DayReader? read, bool reduced = false, CellChange? pop, bool Function(DateTime day)? outlined}) => ChangeNotifierProvider.value(
          value: lang,
          child: MaterialApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
                child: Material(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SizedBox(
                      width: 360,
                      height: 640,
                      child: ZoomStage(
                        controller: c,
                        read: read ?? plain,
                        onDay: (day, _) => days.add(day),
                        pop: pop,
                        outlined: outlined,
                        outlineColor: outlined == null ? null : const Color(0xFF0000FF),
                        labelStyle: (size) => AppFonts.pixel(fontSize: size, color: AppColors.textMuted),
                        yearView: (context, year, live) => (++yearBuilds, TrackerGrid(
                          key: const Key('year.grid'),
                          year: year,
                          today: today,
                          getCellColor: (m, d) => (read ?? plain)(dayOf(year, m, d)).color,
                          onCellPress: (_, _, _) {},
                        )).$2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    Future<ZoomController> start(WidgetTester tester, ZoomPeriod initial, {bool reduced = false, CellChange? pop, bool Function(DateTime day)? outlined}) async {
      lang = LanguageProvider();
      await tester.runAsync(() => lang.setLang(Language.fr));
      changes = [];
      days.clear();
      clock = Duration.zero;
      final c = ZoomController(initial, pageId: 'p', now: () => today)..onChanged = changes.add;
      addTearDown(c.dispose);
      await tester.pumpWidget(stage(c, reduced: reduced, pop: pop, outlined: outlined));
      return c;
    }

    ZoomStageState state(WidgetTester tester) => tester.state<ZoomStageState>(find.byType(ZoomStage));

    testWidgets('the selector plays the path to the month in 440 ms and acquires at the touch', (tester) async {
      final c = await start(tester, ZoomPeriod.year(2026));
      expect(find.byKey(const Key('year.grid')), findsOneWidget);
      c.zoomTo(ZoomLevel.month);
      expect(c.period, ZoomPeriod.month(2026, 11));
      expect(changes.map((x) => x.cause), [ZoomCause.selector]);
      expect(c.busy, isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(state(tester).debugPath, allOf(greaterThan(0), lessThan(1)));
      expect(find.byKey(const Key('zoom.path.year')), findsOneWidget);
      expect(c.wideness.value, state(tester).debugPath, reason: 'the shell widens with the path');
      c.zoomTo(ZoomLevel.year);
      c.shift(1);
      expect(changes, hasLength(1), reason: 'busy: nothing else');
      await tester.pump(const Duration(milliseconds: 220));
      await tester.pump(const Duration(milliseconds: 16)); // an animation is done one frame past its duration
      expect(state(tester).debugPath, isNull);
      expect(find.byType(MonthList), findsOneWidget, reason: 'the month, and no slide after a path');
      expect(find.byKey(const Key('zoom.path.year')), findsNothing);
      expect([c.busy, c.wideness.value], [false, 1]);
    });

    testWidgets('back to the year: the path the other way, the target unlit, the grid at the end', (tester) async {
      final c = await start(tester, ZoomPeriod.month(2026, 11));
      c.zoomTo(ZoomLevel.year);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(state(tester).debugPath, allOf(greaterThan(0.5), lessThan(1)));
      expect(find.byKey(const Key('zoom.path.year')), findsOneWidget);
      final painter = tester.widget<CustomPaint>(find.byKey(const Key('zoom.path.year'))).painter! as YearPathPainter;
      expect(painter.lit!(0.1), 0);
      await tester.pump(const Duration(milliseconds: 340));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byKey(const Key('year.grid')), findsOneWidget);
      expect(c.wideness.value, 0);
    });

    testWidgets('year to week: two steps of 320 ms through the month, one change', (tester) async {
      final c = await start(tester, ZoomPeriod.year(2026));
      c.zoomTo(ZoomLevel.week);
      expect(changes.map((x) => x.to), [ZoomPeriod.week(DateTime.utc(2026, 11, 23))]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(find.byKey(const Key('zoom.path.year')), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 160));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byKey(const Key('zoom.path.month')), findsOneWidget);
      expect(c.wideness.value, 1);
      await tester.pump(const Duration(milliseconds: 320));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byKey(const Key('zoom.path.month')), findsNothing);
      expect(tester.widget<WeekList>(find.byType(WeekList)).monday, DateTime.utc(2026, 11, 23));
      expect(changes, hasLength(1));
    });

    testWidgets('reduced motion: the new view at once, no path', (tester) async {
      final c = await start(tester, ZoomPeriod.year(2026), reduced: true);
      c.zoomTo(ZoomLevel.month);
      await tester.pump();
      expect(state(tester).debugPath, isNull);
      expect(find.byType(MonthList), findsOneWidget);
      expect(find.byKey(const Key('year.grid')), findsNothing, reason: 'no leaving page: the switcher is mounted again');
      expect([c.busy, c.wideness.value], [false, 1]);
    });

    testWidgets('the arrows and Aujourd\'hui slide the page; a jump by the selector does not', (tester) async {
      final c = await start(tester, ZoomPeriod.month(2026, 11));
      c.shift(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(MonthList), findsNWidgets(2), reason: 'the leaving page and the coming one');
      expect(tester.widget<SlideSwitcher>(find.byType(SlideSwitcher)).direction, 1);
      await tester.pumpAndSettle();
      expect(find.byType(MonthList), findsOneWidget);
      c.goTo(ZoomPeriod.month(2025, 3));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(MonthList), findsNWidgets(2));
      expect(tester.widget<SlideSwitcher>(find.byType(SlideSwitcher)).direction, -1);
      await tester.pumpAndSettle();
      c.zoomTo(ZoomLevel.week);
      await tester.pumpAndSettle();
      c.zoomTo(ZoomLevel.month);
      await tester.pumpAndSettle();
      expect(c.period, ZoomPeriod.month(2025, 3));
      expect(find.byType(MonthList), findsOneWidget);
    });

    testWidgets('the Cycle\'s window in the month and the week, and on the way from the year', (tester) async {
      bool window(DateTime d) => d.month == 11 && d.day >= 20 && d.day <= 25;
      final c = await start(tester, ZoomPeriod.year(2026), outlined: window);
      c.zoomTo(ZoomLevel.month);
      await tester.pump();
      await tester.pump(AppMotion.zoomPath ~/ 2);
      expect(state(tester).debugPath, isNotNull);
      expect(find.byKey(const Key('month.window.21')), findsOneWidget, reason: 'the month\'s rows bring it along the path');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('month.window.21')), findsOneWidget);
      c.zoomTo(ZoomLevel.week);
      await tester.pumpAndSettle();
      expect([for (var i = 0; i < 7; i++) find.byKey(Key('week.window.$i')).evaluate().length], [1, 1, 1, 0, 0, 0, 0], reason: 'the week of 23 November');
    });

    testWidgets('the last change pops once: not again when its view comes back after a path or a page', (tester) async {
      final pop = CellChange(pageId: 'p', year: 2026, month: 11, day: 15, color: '#8CE99A', erased: false, seq: 7);
      double scale() {
        final t = find.descendant(of: find.byType(DotPop), matching: find.byType(Transform));
        return t.evaluate().isEmpty ? 1 : tester.widget<Transform>(t.first).transform.storage[0];
      }

      final c = await start(tester, ZoomPeriod.month(2026, 11), pop: pop);
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(DotPop), findsOneWidget);
      expect(scale(), lessThan(1), reason: 'it bounces the first time');
      await tester.pumpAndSettle();
      c.zoomTo(ZoomLevel.week);
      await tester.pumpAndSettle();
      Future<List<double>> sample() async {
        final seen = <double>[];
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          if (find.byType(DotPop).evaluate().isNotEmpty) seen.add(scale());
        }
        return seen;
      }

      c.zoomTo(ZoomLevel.month);
      await tester.pump();
      for (var i = 0; i < 60 && state(tester).debugPath != null; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(state(tester).debugPath, isNull);
      var seen = await sample();
      expect(seen, isNotEmpty);
      expect(seen, everyElement(1.0), reason: 'after the path: already shown, never again');
      // Away by the arrows and back: the month's page mounted again.
      c.shift(1);
      await tester.pumpAndSettle();
      c.shift(-1);
      await tester.pump();
      seen = await sample();
      expect(seen, isNotEmpty);
      expect(seen, everyElement(1.0), reason: 'after a page: never again');
    });

    testWidgets('a path while the stage widens (the shell in landscape): its labels laid out once, not at every frame', (tester) async {
      lang = LanguageProvider();
      await tester.runAsync(() => lang.setLang(Language.fr));
      final c = ZoomController(ZoomPeriod.year(2026), pageId: 'p', now: () => today);
      addTearDown(c.dispose);
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: lang,
        child: MaterialApp(
          home: Material(
            child: Align(
              alignment: Alignment.topLeft,
              child: ValueListenableBuilder<double>(
                valueListenable: c.wideness,
                // As tall as a landscape shell: the height sets the label size.
                builder: (context, w, _) => SizedBox(
                  width: 600 + 300 * w,
                  height: 400,
                  child: ZoomStage(
                    controller: c,
                    read: plain,
                    onDay: (_, _) {},
                    labelStyle: (size) => AppFonts.pixel(fontSize: size, color: AppColors.textMuted),
                    yearView: (context, year, live) => TrackerGrid(year: year, today: today, getCellColor: (m, d) => plain(dayOf(year, m, d)).color, onCellPress: (_, _, _) {}),
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
      PathLabels.debugLaidOut = 0;
      c.zoomTo(ZoomLevel.month);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(state(tester).debugPath, isNotNull);
      expect(tester.getSize(find.byType(ZoomStage)).width, greaterThan(650), reason: 'the stage has widened along the path');
      expect(PathLabels.debugLaidOut, 1);
      await tester.pumpAndSettle();
    });

    testWidgets('the grid\'s layout frees the text it measures with', (tester) async {
      var made = 0, freed = 0;
      void count(ObjectEvent e) {
        if (e.object is! TextPainter) return;
        if (e is ObjectCreated) made++;
        if (e is ObjectDisposed) freed++;
      }

      FlutterMemoryAllocations.instance.addListener(count);
      addTearDown(() => FlutterMemoryAllocations.instance.removeListener(count));
      TrackerGrid.layout(BoxConstraints.loose(const Size(360, 640)), TextScaler.noScaling);
      expect(made, greaterThan(0));
      expect(freed, made);
    });

    testWidgets('data changing mid-path: no exception, the new colour at the end', (tester) async {
      final c = await start(tester, ZoomPeriod.year(2026));
      c.zoomTo(ZoomLevel.month);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      DayInfo coloured(DateTime day) => day.month == 11 && day.day == 12 ? (color: '#FF0000', label: 'Rouge', comment: null) : plain(day);
      await tester.pumpWidget(stage(c, read: coloured));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      final dot = tester.widget<Container>(find.byKey(const Key('month.dot.12')));
      expect((dot.decoration! as BoxDecoration).color, const Color(0xFFFF0000));
    });

    testWidgets('at e = 0 the painter draws the year grid, to 2 per channel', (tester) async {
      final t = AnimationController(vsync: const TestVSync());
      addTearDown(t.dispose);
      final now = DateTime(2026, 11, 24);
      String? color(int m, int d) => (m * 31 + d) % 3 == 0 ? '#FFD43B' : (m + d) % 7 == 0 ? '#74C0FC' : null;
      bool comment(int m, int d) => color(m, d) != null && d % 4 == 0;
      DayInfo read(DateTime day) => (color: color(day.month, day.day), label: null, comment: comment(day.month, day.day) ? 'mot' : null);
      bool window(int m, int d) => m == 11 && d >= 20 && d <= 26;
      bool faded(int m, int d) => m == 3;
      final grid = GlobalKey(), painted = GlobalKey();
      Widget box(Key key, Widget child) =>
          RepaintBoundary(key: key, child: SizedBox(width: 300, height: 600, child: ColoredBox(color: AppColors.backdrop, child: child)));
      await tester.pumpWidget(MaterialApp(
        home: Material(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              box(grid, Center(
                child: TrackerGrid(
                  year: 2026,
                  today: now,
                  getCellColor: color,
                  hasComment: comment,
                  onCellPress: (_, _, _) {},
                  outlined: window,
                  dayLook: (m, d) => faded(m, d) ? DayLook.faded : DayLook.plain,
                ),
              )),
              box(painted, LayoutBuilder(builder: (context, box) {
                final scaler = MediaQuery.textScalerOf(context);
                final layout = TrackerGrid.layout(BoxConstraints.loose(box.biggest), scaler);
                final g = layout.geometry;
                final path = YearMonthPath(
                  grid: g,
                  labelSize: layout.labelSize,
                  origin: Offset((box.maxWidth - g.size.width) / 2, (box.maxHeight - g.size.height) / 2),
                  list: MonthListLayout.of(box.biggest, 30),
                  month: 11,
                  width: box.maxWidth,
                );
                return CustomPaint(
                  size: box.biggest,
                  painter: YearPathPainter(
                    t: t,
                    path: (_) => path,
                    year: 2026,
                    read: read,
                    today: now,
                    labelStyle: ZoomStage.labelStyleOf(context, AppFonts.pixel(fontSize: layout.labelSize, color: AppColors.textMuted)),
                    textScaler: scaler,
                    outlined: (day) => window(day.month, day.day),
                    dayLook: (day) => faded(day.month, day.day) ? DayLook.faded : DayLook.plain,
                    lit: (_) => 0,
                  ),
                );
              })),
            ],
          ),
        ),
      ));
      Future<List<int>> pixels(GlobalKey key) async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
        final bytes = await tester.runAsync(() async {
          final image = await boundary.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          image.dispose();
          return data!;
        });
        return bytes!.buffer.asUint8List();
      }
      final a = await pixels(grid), b = await pixels(painted);
      expect(a.length, b.length);
      var worst = 0, off = 0;
      for (var i = 0; i < a.length; i++) {
        final d = (a[i] - b[i]).abs();
        if (d > worst) worst = d;
        if (d > 2) off++;
      }
      expect(off, 0, reason: 'worst channel difference $worst');
    });

    // The fingers (task 8): events carry a clock, so that the page knows how
    // fast it was thrown.
    Future<TestGesture> touch(WidgetTester tester, Offset at) async {
      final g = await tester.createGesture();
      await g.down(at, timeStamp: clock);
      return g;
    }

    Future<void> moveBy(WidgetTester tester, TestGesture g, Offset by, {int ms = 16}) async {
      clock += Duration(milliseconds: ms);
      await g.moveBy(by, timeStamp: clock);
      await tester.pump(Duration(milliseconds: ms));
    }

    Future<void> dragBy(WidgetTester tester, TestGesture g, Offset total, {required int ms, int steps = 10}) async {
      for (var i = 0; i < steps; i++) {
        await moveBy(tester, g, total / steps.toDouble(), ms: ms ~/ steps);
      }
    }

    const centre = Offset(180, 320);
    Finder month(int m) => find.byWidgetPredicate((w) => w is MonthList && w.month == m);

    group('one finger (8a)', () {
      testWidgets('a swipe turns the page with the next one under the finger; then no second slide', (tester) async {
        final c = await start(tester, ZoomPeriod.month(2026, 11));
        final g = await touch(tester, centre);
        await dragBy(tester, g, const Offset(-150, 0), ms: 1500);
        expect(month(11), findsOneWidget);
        expect(month(12), findsOneWidget, reason: 'the next page beside, under the finger');
        expect(tester.getTopLeft(month(12)).dx, closeTo(360 - 135, 0.5), reason: 'the finger\'s way past its first 15 px, where it was recognised');
        expect(c.busy, isTrue);
        c.shift(1);
        c.zoomTo(ZoomLevel.week);
        expect(changes, isEmpty, reason: 'busy under the finger: the arrows and the selector wait');
        await g.up(timeStamp: clock);
        expect([c.period, changes.single.cause], [ZoomPeriod.month(2026, 12), ZoomCause.swipe]);
        await tester.pump();
        await tester.pump(AppMotion.pageSettle(1 - 135 / 360) ~/ 2);
        expect(c.busy, isTrue, reason: 'and while it settles');
        await tester.pump(AppMotion.pageSettle(1 - 135 / 360));
        await tester.pump();
        expect(c.busy, isFalse);
        expect(month(12), findsOneWidget);
        expect(month(11), findsNothing, reason: 'the page does not slide in a second time');
        expect(tester.getTopLeft(month(12)).dx, 0);
      });

      testWidgets('a short slow drag comes back; a flick turns; a vertical drag does nothing; the year turns too', (tester) async {
        final c = await start(tester, ZoomPeriod.month(2026, 11));
        var g = await touch(tester, centre);
        await dragBy(tester, g, const Offset(-60, 0), ms: 600);
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect([c.period, changes], [ZoomPeriod.month(2026, 11), isEmpty]);
        g = await touch(tester, centre);
        await dragBy(tester, g, const Offset(40, 0), ms: 80, steps: 5);
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect(c.period, ZoomPeriod.month(2026, 10), reason: '40 px at 0.5 px/ms');
        g = await touch(tester, centre);
        await dragBy(tester, g, const Offset(0, -150), ms: 300);
        expect(month(9), findsNothing);
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect(changes, hasLength(1));
        c.zoomTo(ZoomLevel.year);
        await tester.pumpAndSettle();
        g = await touch(tester, centre);
        await dragBy(tester, g, const Offset(-150, 0), ms: 1500);
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect(c.period, ZoomPeriod.year(2027));
      });

      testWidgets('no day is coloured by a gesture, nor while a path plays', (tester) async {
        final c = await start(tester, ZoomPeriod.month(2026, 11));
        final row = tester.getCenter(find.byKey(const Key('month.row.12')));
        // Two fingers down and up without moving.
        final a = await touch(tester, row);
        final b = await touch(tester, tester.getCenter(find.byKey(const Key('month.row.14'))));
        expect(c.tapsBlocked, isTrue);
        await a.up();
        await b.up();
        await tester.pump();
        // 12 px sideways, released over the row.
        var g = await touch(tester, row - const Offset(6, 0));
        await moveBy(tester, g, const Offset(12, 0));
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        // 12 px down, released over the row (amendment 9a: any way).
        g = await touch(tester, row - const Offset(0, 6));
        await moveBy(tester, g, const Offset(0, 12));
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect(days, isEmpty);
        // A tap while the selector's path plays; and a drag started then
        // is ignored whole, even once the path is over.
        c.zoomTo(ZoomLevel.week);
        await tester.pump();
        await tester.tapAt(const Offset(180, 100));
        g = await touch(tester, centre);
        await tester.pump(const Duration(milliseconds: 500));
        expect(c.busy, isFalse);
        await dragBy(tester, g, const Offset(-150, 0), ms: 300);
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect(days, isEmpty);
        expect(changes, hasLength(1), reason: 'the drag begun during the path turned nothing');
        expect(c.tapsBlocked, isFalse, reason: 'all fingers up: the sequence\'s own taps are past');
        await tester.tap(find.byKey(const Key('week.row.2')));
        expect(days, [DateTime.utc(2026, 11, 25)]);
        expect(c.tapsBlocked, isFalse);
      });

      testWidgets('after a swipe, a screen reader\'s tap on a day still goes through', (tester) async {
        final semantics = tester.ensureSemantics();
        final c = await start(tester, ZoomPeriod.month(2026, 11));
        tester.semantics.tap(find.semantics.byLabel(RegExp(r'^jeudi 12 novembre')));
        expect(days, [DateTime.utc(2026, 11, 12)]);
        final g = await touch(tester, centre);
        await dragBy(tester, g, const Offset(-200, 0), ms: 400);
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect([c.period, c.busy], [ZoomPeriod.month(2026, 12), false]);
        tester.semantics.tap(find.semantics.byLabel(RegExp(r'^samedi 12 décembre')));
        expect(days, [DateTime.utc(2026, 11, 12), DateTime.utc(2026, 12, 12)]);
        semantics.dispose();
      });

      testWidgets('the page starts where the swipe is recognised: no jump of the 9 px; the turn still counts the finger\'s way', (tester) async {
        final c = await start(tester, ZoomPeriod.month(2026, 11));
        var g = await touch(tester, centre);
        await moveBy(tester, g, const Offset(-12, 0));
        expect(tester.getTopLeft(month(11)).dx, 0);
        await moveBy(tester, g, const Offset(-10, 0));
        expect(tester.getTopLeft(month(11)).dx, -10);
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect(c.period, ZoomPeriod.month(2026, 11));
        // 112 px of a 360 px page by the finger, 100 shown: past 30 %, it turns.
        g = await touch(tester, centre);
        await moveBy(tester, g, const Offset(-12, 0));
        await moveBy(tester, g, const Offset(-100, 0), ms: 2000);
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect(c.period, ZoomPeriod.month(2026, 12));
      });

      testWidgets('under the finger the two pages are built once, not at every frame', (tester) async {
        final c = await start(tester, ZoomPeriod.year(2026));
        final g = await touch(tester, centre);
        await moveBy(tester, g, const Offset(-20, 0));
        await moveBy(tester, g, const Offset(-10, 0));
        expect(find.byKey(const Key('year.grid')), findsNWidgets(2), reason: 'the year and the next one beside it');
        yearBuilds = 0;
        for (var i = 0; i < 10; i++) {
          await moveBy(tester, g, const Offset(-10, 0));
        }
        expect(yearBuilds, 0, reason: 'only the pages\' offsets change');
        await g.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect(c.period, ZoomPeriod.year(2027));
      });

      testWidgets('a cancelled swipe acquires nothing', (tester) async {
        final c = await start(tester, ZoomPeriod.month(2026, 11));
        final g = await touch(tester, centre);
        await dragBy(tester, g, const Offset(-200, 0), ms: 400);
        await g.cancel();
        await tester.pumpAndSettle();
        expect([c.period, changes, c.busy], [ZoomPeriod.month(2026, 11), isEmpty, false]);
        expect(tester.getTopLeft(month(11)).dx, 0);
      });

      testWidgets('reduced motion: the page follows the finger, and turns at once', (tester) async {
        final c = await start(tester, ZoomPeriod.month(2026, 11), reduced: true);
        final g = await touch(tester, centre);
        await dragBy(tester, g, const Offset(-150, 0), ms: 1500);
        expect(month(12), findsOneWidget);
        await g.up(timeStamp: clock);
        await tester.pump();
        await tester.pump();
        expect(c.period, ZoomPeriod.month(2026, 12));
        expect([month(11), month(12)].map((f) => f.evaluate().length), [0, 1]);
        expect(c.busy, isFalse);
      });
    });

    group('the pinch (8b)', () {
      // November's column in the year, at mid-height.
      Offset novemberColumn() {
        final l = TrackerGrid.layout(BoxConstraints.loose(const Size(360, 640)), TextScaler.noScaling).geometry;
        final origin = Offset((360 - l.size.width) / 2, (640 - l.size.height) / 2);
        return Offset(origin.dx + l.center(month: 11, day: 1).dx, 320);
      }

      Future<(TestGesture, TestGesture)> fingers(WidgetTester tester, Offset mid) async =>
          (await touch(tester, mid - const Offset(20, 0)), await touch(tester, mid + const Offset(20, 0)));

      // Each finger moves half of [by] outward (negative: inward).
      Future<void> spread(WidgetTester tester, (TestGesture, TestGesture) f, double by) async {
        clock += const Duration(milliseconds: 16);
        await f.$1.moveBy(Offset(-by / 2, 0), timeStamp: clock);
        await f.$2.moveBy(Offset(by / 2, 0), timeStamp: clock);
        await tester.pump(const Duration(milliseconds: 16));
      }

      Finder hint(String text) => find.descendant(of: find.byKey(const Key('zoom.hint')), matching: find.text(text));
      BoxDecoration pill(WidgetTester tester) => tester.widget<Container>(find.byKey(const Key('zoom.hint'))).decoration! as BoxDecoration;

      testWidgets('spreading on November opens it: the hint says how far, past half it says let go', (tester) async {
        final c = await start(tester, ZoomPeriod.year(2026));
        var halves = 0;
        c.onHalf = () => halves++;
        final f = await fingers(tester, novemberColumn());
        await spread(tester, f, 8);
        expect(hint('Écartez encore\u00A0: novembre'), findsOneWidget);
        expect(state(tester).debugPath, closeTo(0.207, 1e-3));
        expect(pill(tester).color, AppColors.shell);
        expect(c.busy, isTrue);
        c.zoomTo(ZoomLevel.week);
        expect(changes, isEmpty, reason: 'busy under the fingers');
        await spread(tester, f, 16);
        expect(hint('Lâchez\u00A0: novembre'), findsOneWidget);
        expect(state(tester).debugPath, closeTo(0.654, 1e-3));
        expect(c.wideness.value, closeTo(0.654, 1e-3), reason: 'the shell follows the fingers');
        expect(pill(tester).color, AppColors.accent);
        expect(halves, 1);
        await f.$1.up(timeStamp: clock);
        expect([c.period, changes.single.cause], [ZoomPeriod.month(2026, 11), ZoomCause.pinch]);
        await tester.pump();
        expect(find.byKey(const Key('zoom.hint')), findsNothing, reason: 'the hint goes at the release');
        await tester.pump(AppMotion.zoomRelease(1 - 0.654));
        await tester.pump(const Duration(milliseconds: 16));
        expect(state(tester).debugPath, isNull);
        expect(find.byType(MonthList), findsOneWidget);
        expect([c.busy, c.wideness.value], [false, 1]);
        await f.$2.up(timeStamp: clock);
      });

      testWidgets('not far enough, it comes back, its light going with it; the period never changed', (tester) async {
        final c = await start(tester, ZoomPeriod.year(2026));
        final f = await fingers(tester, novemberColumn());
        await spread(tester, f, 8);
        await f.$1.up(timeStamp: clock);
        await f.$2.up(timeStamp: clock);
        await tester.pump();
        final painter = tester.widget<CustomPaint>(find.byKey(const Key('zoom.path.year'))).painter! as YearPathPainter;
        final released = state(tester).debugPath!;
        expect(painter.lit!(released), closeTo(1, 1e-9));
        expect(painter.lit!(released / 2), closeTo(0.5, 1e-9));
        await tester.pump(AppMotion.zoomRelease(0.207));
        await tester.pump(const Duration(milliseconds: 16));
        expect(state(tester).debugPath, isNull);
        expect(find.byKey(const Key('year.grid')), findsOneWidget);
        expect([c.period, changes, c.busy, c.wideness.value], [ZoomPeriod.year(2026), isEmpty, false, 0]);
      });

      testWidgets('inside the dead zone nothing moves, and no tap goes through', (tester) async {
        final c = await start(tester, ZoomPeriod.year(2026));
        final f = await fingers(tester, novemberColumn());
        await spread(tester, f, 1);
        expect(find.byKey(const Key('zoom.hint')), findsNothing);
        expect(state(tester).debugPath, isNull);
        expect(c.tapsBlocked, isTrue);
        await f.$1.up();
        await f.$2.up();
        await tester.pump();
        expect([changes, c.busy], [isEmpty, false]);
      });

      testWidgets('pinching on the year: « C\'est déjà toute l\'année », for a while after the release, then gone at once', (tester) async {
        final c = await start(tester, ZoomPeriod.year(2026));
        var halves = 0;
        c.onHalf = () => halves++;
        final f = await fingers(tester, novemberColumn());
        await spread(tester, f, -10);
        expect(hint("C'est déjà toute l'année"), findsOneWidget);
        expect(state(tester).debugPath, isNull);
        await f.$1.up();
        await f.$2.up();
        await tester.pump(const Duration(milliseconds: 1200));
        expect(hint("C'est déjà toute l'année"), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('zoom.hint')), findsNothing);
        expect([changes, halves, c.busy], [isEmpty, 0, false]);
      });

      testWidgets('spreading on the week: « C\'est la vue la plus proche »; pinching it goes back to the month it came from', (tester) async {
        final c = await start(tester, ZoomPeriod.week(DateTime.utc(2026, 12, 28), year: 2027, month: 1));
        var f = await fingers(tester, centre);
        await spread(tester, f, 12);
        expect(hint("C'est la vue la plus proche"), findsOneWidget);
        await f.$1.up();
        await f.$2.up();
        await tester.pump(const Duration(milliseconds: 1400));
        f = await fingers(tester, centre);
        await spread(tester, f, -8);
        expect(hint('Rapprochez encore\u00A0: le mois'), findsOneWidget);
        expect(find.byKey(const Key('zoom.path.month')), findsOneWidget);
        await spread(tester, f, -12);
        expect(hint('Lâchez\u00A0: retour au mois'), findsOneWidget);
        await f.$1.up(timeStamp: clock);
        await f.$2.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect(c.period, ZoomPeriod.month(2027, 1));
        expect(changes.single.cause, ZoomCause.pinch);
      });

      testWidgets('in the month, the fingers change their mind: toward the week, then toward the year', (tester) async {
        final c = await start(tester, ZoomPeriod.month(2026, 11));
        var halves = 0;
        c.onHalf = () => halves++;
        final f = await fingers(tester, centre);
        await spread(tester, f, 12);
        expect(find.byKey(const Key('zoom.path.month')), findsOneWidget);
        expect(hint('Écartez encore\u00A0: semaine du 16 nov.'), findsOneWidget, reason: 'the week of the row under the fingers');
        await spread(tester, f, 14);
        expect(halves, 1);
        await spread(tester, f, -10);
        expect(halves, 2, reason: 'back under half (s = 1.4): felt again');
        await spread(tester, f, -28);
        expect(find.byKey(const Key('zoom.path.year')), findsOneWidget);
        expect(find.byKey(const Key('zoom.path.month')), findsNothing);
        expect(hint("Rapprochez encore\u00A0: l'année"), findsOneWidget);
        await f.$1.up(timeStamp: clock);
        await f.$2.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect([c.period, changes], [ZoomPeriod.month(2026, 11), isEmpty]);
      });

      testWidgets('a second finger turns a swipe into a pinch; a third changes nothing', (tester) async {
        final c = await start(tester, ZoomPeriod.month(2026, 11));
        final a = await touch(tester, centre);
        await dragBy(tester, a, const Offset(-30, 0), ms: 300, steps: 3);
        expect(month(12), findsOneWidget);
        final b = await touch(tester, centre + const Offset(10, 0));
        await tester.pump();
        expect(month(12), findsNothing, reason: 'the neighbour gone at once');
        expect(tester.getTopLeft(month(11)).dx, 0);
        clock += const Duration(milliseconds: 16);
        await a.moveBy(const Offset(-3, 0), timeStamp: clock);
        await b.moveBy(const Offset(3, 0), timeStamp: clock);
        await tester.pump(const Duration(milliseconds: 16));
        final path = state(tester).debugPath;
        expect(path, isNotNull);
        final third = await touch(tester, const Offset(100, 100));
        await moveBy(tester, third, const Offset(80, 80));
        expect(state(tester).debugPath, path);
        await third.up();
        await a.up(timeStamp: clock);
        await b.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect([c.period, changes], [ZoomPeriod.month(2026, 11), isEmpty]);
      });

      testWidgets('a finger resting while the selector\'s path plays: neither a second finger nor a slide changes anything', (tester) async {
        final c = await start(tester, ZoomPeriod.year(2026));
        var a = await touch(tester, const Offset(160, 320));
        c.zoomTo(ZoomLevel.month);
        await tester.pump(const Duration(milliseconds: 100));
        final b = await touch(tester, const Offset(200, 320));
        for (var i = 0; i < 2; i++) {
          clock += const Duration(milliseconds: 16);
          await a.moveBy(const Offset(-10, 0), timeStamp: clock);
          await b.moveBy(const Offset(10, 0), timeStamp: clock);
          await tester.pump(const Duration(milliseconds: 16));
          expect(find.byKey(const Key('zoom.path.year')), findsOneWidget, reason: 'the selector\'s path goes on');
          expect(find.byKey(const Key('zoom.path.month')), findsNothing);
        }
        await a.up(timeStamp: clock);
        await b.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect([c.period, changes.map((x) => x.cause)], [ZoomPeriod.month(2026, 11), [ZoomCause.selector]]);
        // One finger resting, then the selector back to the year, then it slides.
        a = await touch(tester, const Offset(160, 320));
        c.zoomTo(ZoomLevel.year);
        await tester.pump(const Duration(milliseconds: 100));
        await dragBy(tester, a, const Offset(-200, 0), ms: 200, steps: 4);
        await a.up(timeStamp: clock);
        await tester.pumpAndSettle();
        expect([c.period, changes.map((x) => x.cause)], [ZoomPeriod.year(2026), [ZoomCause.selector, ZoomCause.selector]]);
      });

      testWidgets('a trackpad\'s pinch (an iPad\'s keyboard) opens and closes a month as two fingers do', (tester) async {
        final c = await start(tester, ZoomPeriod.year(2026));
        final pad = TestPointer(9, PointerDeviceKind.trackpad);
        Future<void> pinch(double scale) async {
          await tester.sendEventToBinding(pad.panZoomStart(novemberColumn()));
          for (final s in [1 + (scale - 1) / 2, scale]) {
            await tester.sendEventToBinding(pad.panZoomUpdate(novemberColumn(), scale: s));
            await tester.pump(const Duration(milliseconds: 16));
          }
          expect(c.busy, isTrue);
          // A finger on the screen meanwhile: ignored whole (begun while busy).
          await tester.tapAt(novemberColumn());
          expect(days, isEmpty);
          await tester.sendEventToBinding(pad.panZoomEnd());
          await tester.pumpAndSettle();
        }

        await pinch(1.6);
        expect(state(tester).debugPath, isNull);
        expect([c.period, changes.map((x) => x.cause)], [ZoomPeriod.month(2026, 11), [ZoomCause.pinch]]);
        await pinch(1.03);
        expect(changes, hasLength(1), reason: 'inside the dead zone: nothing');
        await pinch(0.6);
        expect([c.period, changes.length, c.busy], [ZoomPeriod.year(2026), 2, false]);
      });

      testWidgets('a cancelled pointer acquires nothing', (tester) async {
        final c = await start(tester, ZoomPeriod.year(2026));
        final f = await fingers(tester, novemberColumn());
        await spread(tester, f, 30);
        expect(state(tester).debugPath, greaterThan(0.5));
        await f.$1.cancel();
        await tester.pumpAndSettle();
        expect([c.period, changes, c.busy], [ZoomPeriod.year(2026), isEmpty, false]);
        expect(find.byKey(const Key('year.grid')), findsOneWidget);
        await f.$2.up();
      });

      testWidgets('reduced motion: the hint, no path; past half at the release, the new view at once', (tester) async {
        final c = await start(tester, ZoomPeriod.year(2026), reduced: true);
        final f = await fingers(tester, novemberColumn());
        await spread(tester, f, 24);
        expect(hint('Lâchez\u00A0: novembre'), findsOneWidget);
        expect(state(tester).debugPath, isNull);
        expect(find.byKey(const Key('year.grid')), findsOneWidget);
        await f.$1.up(timeStamp: clock);
        await tester.pump();
        expect(find.byType(MonthList), findsOneWidget);
        expect(find.byKey(const Key('year.grid')), findsNothing);
        expect([c.period, c.busy, c.wideness.value], [ZoomPeriod.month(2026, 11), false, 1]);
        await f.$2.up();
      });
    });
  });
}
