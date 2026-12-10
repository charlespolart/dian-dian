import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/models/cell_change.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/grid_geometry.dart';
import 'package:dian_dian/widgets/tracker_grid.dart';

void main() {
  setUp(DotPop.debugForget);

  Widget host({required void Function(int month, int day, Offset at) onPress}) => MaterialApp(
        home: Center(
          child: SizedBox(
            width: 260,
            height: 640,
            child: TrackerGrid(year: 2026, getCellColor: (_, _) => null, onCellPress: onPress),
          ),
        ),
      );

  testWidgets('a tap on a day reports month, day and where the finger was', (tester) async {
    final calls = <(int, int, Offset)>[];
    await tester.pumpWidget(host(onPress: (m, d, at) => calls.add((m, d, at))));
    // The first dot in tree order is January 1st (the header row has no detector).
    final jan1 = find.byType(GestureDetector).first;
    final center = tester.getCenter(jan1);
    await tester.tap(jan1);
    expect(calls, [(1, 1, center)]);
  });

  testWidgets('the labels live in one fading layer, at their places next to the dots, and never take a tap', (tester) async {
    final calls = <(int, int, Offset)>[];
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 260,
          height: 640,
          child: TrackerGrid(
            year: 2026,
            getCellColor: (_, _) => null,
            onCellPress: (m, d, at) => calls.add((m, d, at)),
            chrome: const AlwaysStoppedAnimation(0.0),
          ),
        ),
      ),
    ));
    // Dots come in tree order, rows of 12: February 15th is (15 - 1) * 12 + 1.
    final feb15 = find.byType(GestureDetector).at(14 * 12 + 1);
    expect(tester.getCenter(find.text('15')).dy, closeTo(tester.getCenter(feb15).dy, 0.01));
    expect(tester.getCenter(find.text('F')).dx, closeTo(tester.getCenter(feb15).dx, 0.01));
    // One layer for all of them, driven by [chrome].
    FadeTransition fadeOf(String label) =>
        tester.widget<FadeTransition>(find.ancestor(of: find.text(label), matching: find.byType(FadeTransition)).first);
    expect(fadeOf('15').opacity.value, 0);
    expect(identical(fadeOf('15'), fadeOf('F')), isTrue);
    // The layer sits over the dots but never takes their taps.
    await tester.tap(feb15);
    expect(calls, [(2, 15, tester.getCenter(feb15))]);
  });

  group('cellCenter', () {
    test('January 1st and December 31st', () {
      const c = (labelColWidth: 20.0, cellSize: 18.0, rowHeight: 18.0);
      expect(TrackerGrid.cellCenter(month: 1, day: 1, labelColWidth: c.labelColWidth, cellSize: c.cellSize, rowHeight: c.rowHeight),
          const Offset(20 + 9, 18 + 9));
      expect(TrackerGrid.cellCenter(month: 12, day: 31, labelColWidth: c.labelColWidth, cellSize: c.cellSize, rowHeight: c.rowHeight),
          const Offset(20 + 18 * 11 + 9, 18 * 31 + 9));
    });
  });

  testWidgets('a commented cell wears a badge astride its top-right edge, the dot\'s colour 45 % into the screen\'s, ringed by the screen; plain cells have none', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 260,
          height: 640,
          child: TrackerGrid(
            year: 2026,
            getCellColor: (m, d) => (m == 2 && d == 5) || (m == 3 && d == 1) ? '#FF0000' : null,
            hasComment: (m, d) => m == 2 && d == 5,
            onCellPress: (_, _, _) {},
          ),
        ),
      ),
    ));
    final badges = find.byKey(const Key('dot.comment'));
    expect(badges, findsOneWidget, reason: 'one commented cell, one badge');
    final dot = find.ancestor(of: badges, matching: find.byType(Container)).first;
    final w = tester.getSize(dot).width;
    // 0.42 of the dot, its centre up and to the right of the dot's: it pokes
    // 0.12 dot past the dot's box, inside the cell's margin.
    expect(tester.getSize(badges).width, closeTo(w * 0.42, 0.01));
    final off = tester.getCenter(badges) - tester.getCenter(dot);
    expect(off.dx, closeTo(w * 0.41, 0.01));
    expect(off.dy, closeTo(-w * 0.41, 0.01));
    final cell = w / 0.78;
    expect(tester.getRect(badges).right - tester.getCenter(dot).dx, lessThan(cell / 2), reason: 'never into the next cell');
    final deco = tester.widget<Container>(badges).decoration! as BoxDecoration;
    final backdrop = Color.alphaBlend(AppColors.screen, AppColors.shell);
    expect(deco.shape, BoxShape.circle);
    expect(deco.color, Color.lerp(const Color(0xFFFF0000), backdrop, 0.45), reason: 'tone on tone, faded into the theme\'s screen');
    expect(deco.border, Border.all(color: backdrop, width: math.max(1.0, w / 15)), reason: 'the screen colour sets it off the dot');
  });

  testWidgets('a commented today wears its badge over the today ring too, at the same place; a plain today has none there', (tester) async {
    final now = DateTime.now();
    Widget host({required bool commented}) => MaterialApp(
          home: Center(
            child: SizedBox(
              width: 260,
              height: 640,
              child: TrackerGrid(
                year: now.year,
                getCellColor: (m, d) => m == now.month && d == now.day ? '#FF0000' : null,
                hasComment: (m, d) => commented && m == now.month && d == now.day,
                onCellPress: (_, _, _) {},
              ),
            ),
          ),
        );
    await tester.pumpWidget(host(commented: true));
    final over = find.byKey(const Key('today.comment'));
    expect(over, findsOneWidget, reason: 'the ring would cut through the badge');
    expect(tester.getRect(over), tester.getRect(find.byKey(const Key('dot.comment'))));
    await tester.pumpWidget(host(commented: false));
    expect(over, findsNothing);
  });

  // The popped cell is filled (a fill pop over an empty cell draws nothing).
  Widget popHost(CellChange? pop) => MaterialApp(
        home: Center(
          child: SizedBox(
            width: 260,
            height: 640,
            child: TrackerGrid(
              year: 2026,
              getCellColor: (m, d) => m == 2 && d == 5 ? '#FF0000' : null,
              onCellPress: (_, _, _) {},
              pop: pop,
            ),
          ),
        ),
      );

  testWidgets('a change pops once: the grid built anew (a year away and back, the tracker reopened) does not pop it again', (tester) async {
    final pop = CellChange(pageId: 'a', year: 2026, month: 2, day: 5, color: '#FF0000', erased: false, seq: 3);
    double scale() => tester.widget<Transform>(find.descendant(of: find.byType(DotPop), matching: find.byType(Transform)).first).transform.storage[0];
    await tester.pumpWidget(popHost(pop));
    await tester.pump(const Duration(milliseconds: 16));
    expect(scale(), lessThan(1));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(popHost(pop));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(DotPop), findsOneWidget);
    expect(find.descendant(of: find.byType(DotPop), matching: find.byType(Transform)), findsNothing, reason: 'at rest at once');
  });

  testWidgets('exactly one DotPop for the changed cell, none without a change', (tester) async {
    await tester.pumpWidget(popHost(null));
    expect(find.byType(DotPop), findsNothing);
    await tester.pumpWidget(popHost(const CellChange(pageId: 'a', year: 2026, month: 2, day: 5, color: '#FF0000', erased: false, seq: 1)));
    await tester.pump();
    expect(find.byType(DotPop), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(DotPop), findsOneWidget);
  });

  testWidgets('a window day just coloured keeps its dotted ring: at rest the pop draws nothing over the cell (simulator pass)', (tester) async {
    const pop = CellChange(pageId: 'a', year: 2026, month: 2, day: 5, color: '#FF0000', erased: false, seq: 1);
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 260,
          height: 640,
          child: TrackerGrid(
            year: 2026,
            getCellColor: (m, d) => m == 2 && d == 5 ? '#FF0000' : null,
            hasComment: (m, d) => m == 2 && d == 5,
            outlined: (m, d) => m == 2 && d == 5,
            outlineColor: const Color(0xFF0000AA),
            onCellPress: (_, _, _) {},
            pop: pop,
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.descendant(of: find.byType(DotPop), matching: find.byType(Container)), findsWidgets, reason: 'the bounce draws the dot');
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(DotPop), matching: find.byType(Container)), findsNothing, reason: 'nothing over the cell once it has bounced');
    expect(find.byKey(const Key('grid.window.2-5')), findsOneWidget, reason: 'the cell beneath wears its window');
    expect(find.byKey(const Key('dot.comment')), findsOneWidget, reason: 'and its badge, once');
  });

  testWidgets('the pop over a commented cell wears the badge too while it bounces', (tester) async {
    const pop = CellChange(pageId: 'a', year: 2026, month: 2, day: 5, color: '#FF0000', erased: false, seq: 1);
    Widget host({required bool commented}) => MaterialApp(
          home: Center(
            child: SizedBox(
              width: 260,
              height: 640,
              child: TrackerGrid(
                year: 2026,
                getCellColor: (m, d) => m == 2 && d == 5 ? '#FF0000' : null,
                hasComment: (m, d) => commented && m == 2 && d == 5,
                onCellPress: (_, _, _) {},
                pop: pop,
              ),
            ),
          ),
        );
    final popBadge = find.descendant(of: find.byType(DotPop), matching: find.byKey(const Key('dot.comment')));
    await tester.pumpWidget(host(commented: true));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.byType(DotPop), findsOneWidget);
    expect(popBadge, findsOneWidget, reason: 'the pop is drawn like the dot it covers');
    await tester.pumpWidget(host(commented: false));
    await tester.pump(const Duration(milliseconds: 16));
    expect(popBadge, findsNothing);
  });

  testWidgets('under reduced motion the pop draws nothing: no bounce, no first frame at 60 %, the cell beneath at once', (tester) async {
    const pop = CellChange(pageId: 'a', year: 2026, month: 2, day: 5, color: '#FF0000', erased: false, seq: 1);
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: popHost(pop),
    ));
    await tester.pump();
    expect(find.byType(DotPop), findsOneWidget);
    expect(find.descendant(of: find.byType(DotPop), matching: find.byType(TweenAnimationBuilder<double>)), findsNothing);
    expect(find.descendant(of: find.byType(DotPop), matching: find.byType(Transform)), findsNothing);
    expect(find.descendant(of: find.byType(DotPop), matching: find.byType(Container)), findsNothing, reason: 'the cell beneath is the dot');
  });

  testWidgets('a change on another year draws nothing', (tester) async {
    await tester.pumpWidget(popHost(const CellChange(pageId: 'a', year: 2025, month: 2, day: 5, color: '#FF0000', erased: false, seq: 1)));
    expect(find.byType(DotPop), findsNothing);
  });

  testWidgets('the pop follows the cell\'s current colour (a recolor right after the tap), and vanishes with the cell', (tester) async {
    const pop = CellChange(pageId: 'a', year: 2026, month: 2, day: 5, color: '#FF0000', erased: false, seq: 1);
    Widget host(String? Function(int, int) colorOf) => MaterialApp(
          home: Center(
            child: SizedBox(
              width: 260,
              height: 640,
              child: TrackerGrid(year: 2026, getCellColor: colorOf, onCellPress: (_, _, _) {}, pop: pop),
            ),
          ),
        );
    await tester.pumpWidget(host((m, d) => m == 2 && d == 5 ? '#00FF00' : null));
    await tester.pumpAndSettle();
    expect(tester.widget<DotPop>(find.byType(DotPop)).color, const Color(0xFF00FF00));
    await tester.pumpWidget(host((_, _) => null));
    await tester.pump();
    expect(find.byType(DotPop), findsNothing);
  });

  testWidgets('a look per day (chantier 5, task 7): a faded day mixes toward the grid\'s backdrop, coloured or empty, and still takes its tap', (tester) async {
    final calls = <(int, int)>[];
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 260,
          height: 640,
          child: TrackerGrid(
            year: 2026,
            getCellColor: (m, d) => d <= 2 && m == 1 ? '#FF0000' : null,
            onCellPress: (m, d, _) => calls.add((m, d)),
            dayLook: (m, d) => m == 1 && d == 1 ? DayLook.plain : DayLook.faded,
            hasComment: (m, d) => m == 1 && d == 2,
          ),
        ),
      ),
    ));
    BoxDecoration dot(int month, int day) => (tester.widget<Container>(find.descendant(of: find.byType(GestureDetector).at((day - 1) * 12 + month - 1), matching: find.byType(Container)).first).decoration! as BoxDecoration);
    final backdrop = Color.alphaBlend(AppColors.screen, AppColors.shell);
    expect(dot(1, 1).color, const Color(0xFFFF0000), reason: 'put forward: as it is');
    expect(dot(1, 2).color, Color.lerp(const Color(0xFFFF0000), backdrop, 0.7), reason: 'faded, toward the backdrop — never white or black');
    expect(dot(2, 1).color, Color.lerp(AppColors.dotEmpty, backdrop, 0.7));
    expect(dot(2, 1).border, Border.all(color: Color.lerp(AppColors.dotBorder, backdrop, 0.7)!, width: 0.5), reason: 'an empty dot\'s outline too');
    final badge = tester.widget<Container>(find.byKey(const Key('dot.comment'))).decoration! as BoxDecoration;
    expect(badge.color, CommentBadge.fill(Color.lerp(const Color(0xFFFF0000), backdrop, 0.7)!, backdrop), reason: 'its comment badge fades with it');
    await tester.tap(find.byType(GestureDetector).at(1)); // February 1st, faded
    expect(calls, [(2, 1)]);
  });

  testWidgets('the estimate\'s window (chantier 5, lot 3): a dotted ring inside the day\'s dot, under its comment badge, faded with it; the other days none', (tester) async {
    Widget grid({DayLook Function(int, int)? look}) => MaterialApp(
          home: Center(
            child: SizedBox(
              width: 260,
              height: 640,
              child: TrackerGrid(
                year: 2026,
                getCellColor: (m, d) => m == 3 && d == 21 ? '#FF0000' : null,
                hasComment: (m, d) => m == 3 && d == 21,
                onCellPress: (_, _, _) {},
                outlined: (m, d) => m == 3 && d >= 20 && d <= 22,
                outlineColor: const Color(0xFF0000FF),
                dayLook: look,
              ),
            ),
          ),
        );
    await tester.pumpWidget(grid());
    for (final d in [20, 21, 22]) {
      expect(find.byKey(Key('grid.window.3-$d')), findsOneWidget, reason: '$d');
    }
    expect(find.byKey(const Key('grid.window.3-19')), findsNothing);
    expect(find.byKey(const Key('grid.window.3-23')), findsNothing);
    final ring = find.byKey(const Key('grid.window.3-20'));
    final dot = find.ancestor(of: ring, matching: find.byType(Container)).first;
    expect(tester.getRect(dot).expandToInclude(tester.getRect(ring)), tester.getRect(dot), reason: 'inside the dot: today\'s ring stays around it');
    final stack = tester.widget<Stack>(find.ancestor(of: find.byKey(const Key('grid.window.3-21')), matching: find.byType(Stack)).first);
    expect((stack.children.first.key), const Key('grid.window.3-21'));
    expect(find.descendant(of: find.byWidget(stack.children.last), matching: find.byKey(const Key('dot.comment'))), findsOneWidget, reason: 'the badge over the ring');
    Color ringColor(int day) => (tester.widget<CustomPaint>(find.byKey(Key('grid.window.3-$day'))).painter as DottedRing).color;
    expect(ringColor(22), const Color(0xFF0000FF));
    await tester.pumpWidget(grid(look: (m, d) => DayLook.faded));
    final backdrop = Color.alphaBlend(AppColors.screen, AppColors.shell);
    expect(find.byKey(const Key('grid.window.3-22')), findsOneWidget, reason: 'a faded day keeps its ring');
    expect(ringColor(22), Color.lerp(const Color(0xFF0000FF), backdrop, TrackerGrid.fade));
  });

  testWidgets('a faded, commented today: the badge drawn again over its ring is faded like the dot\'s own', (tester) async {
    final now = DateTime.now();
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 260,
          height: 560,
          child: TrackerGrid(
            year: now.year,
            getCellColor: (m, d) => m == now.month && d == now.day ? '#FF0000' : null,
            hasComment: (m, d) => m == now.month && d == now.day,
            onCellPress: (_, _, _) {},
            dayLook: (m, d) => DayLook.faded,
          ),
        ),
      ),
    ));
    final faded = Color.lerp(const Color(0xFFFF0000), AppColors.backdrop, TrackerGrid.fade)!;
    final decoration = tester.widget<Container>(find.byKey(const Key('today.comment'))).decoration! as BoxDecoration;
    expect(decoration.color, CommentBadge.fill(faded, AppColors.backdrop));
  });

  group('what the zoom takes from the grid (chantier 7, task 4)', () {
    Widget sized(Widget grid, {double w = 360, double h = 600}) => MaterialApp(home: Center(child: SizedBox(width: w, height: h, child: Center(child: grid))));

    testWidgets('litMonth lights the column under its dots, as the zoom lights its target (tip 5)', (tester) async {
      await tester.pumpWidget(sized(TrackerGrid(year: 2026, getCellColor: (_, _) => '#FFEC99', onCellPress: (_, _, _) {}, litMonth: 11)));
      await tester.pump(const Duration(milliseconds: 300));
      final g = TrackerGrid.layout(BoxConstraints.loose(const Size(360, 600)), TextScaler.noScaling).geometry;
      final origin = tester.getTopLeft(find.byKey(const Key('grid.day.1-1'))) - Offset(g.labelColWidth, g.rowHeight);
      final lit = tester.getRect(find.byKey(const Key('grid.lit')));
      expect(lit.left, closeTo(origin.dx + g.labelColWidth + 10 * g.cellSize - 2, 0.01));
      expect(lit.width, closeTo(g.cellSize + 4, 0.01));
      expect([lit.top, lit.height], [closeTo(origin.dy, 0.01), closeTo(g.size.height, 0.01)]);
      final box = tester.widget<DecoratedBox>(find.descendant(of: find.byKey(const Key('grid.lit')), matching: find.byType(DecoratedBox))).decoration as BoxDecoration;
      expect(box.color, AppColors.accentSoft);
      expect((box.border! as Border).top, BorderSide(color: AppColors.accent, width: 1.5));
      expect(box.borderRadius, BorderRadius.circular(8));
      // Under the dots: drawn before them.
      final stack = find.ancestor(of: find.byKey(const Key('grid.lit')), matching: find.byType(Stack)).first;
      final children = tester.widget<Stack>(stack).children;
      expect(children.indexWhere((w) => w.key == const Key('grid.lit')), lessThan(children.indexWhere((w) => w is RepaintBoundary)));
      // December: kept inside the grid, its right stroke seen.
      await tester.pumpWidget(sized(TrackerGrid(year: 2026, getCellColor: (_, _) => null, onCellPress: (_, _, _) {}, litMonth: 12)));
      expect(tester.getRect(find.byKey(const Key('grid.lit'))).right, closeTo(origin.dx + g.size.width, 0.01));
      await tester.pumpWidget(sized(TrackerGrid(year: 2026, getCellColor: (_, _) => null, onCellPress: (_, _, _) {})));
      expect(find.byKey(const Key('grid.lit')), findsNothing);
    });

    testWidgets('layout is the one the grid draws with', (tester) async {
      for (final size in [const Size(360, 600), const Size(260, 560), const Size(500, 300)]) {
        await tester.pumpWidget(sized(TrackerGrid(year: 2026, getCellColor: (_, _) => null, onCellPress: (_, _, _) {}), w: size.width, h: size.height));
        final drawn = tester.getSize(find.descendant(of: find.byType(TrackerGrid), matching: find.byType(SizedBox)).first);
        final l = TrackerGrid.layout(BoxConstraints.tight(size), TextScaler.noScaling);
        expect(l.geometry.size, drawn, reason: '$size');
        expect(l.labelSize, (math.min(size.width / 13, size.height / 32) * 0.78 * 0.65).clamp(6.0, 12.0), reason: '$size');
      }
    });

    testWidgets('a month letter opens its month when asked, and is a button for a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      final opened = <int>[];
      await tester.pumpWidget(sized(TrackerGrid(
        year: 2026,
        getCellColor: (_, _) => null,
        onCellPress: (_, _, _) {},
        onMonthTap: opened.add,
        monthTapLabel: (m) => 'Ouvrir $m',
      )));
      await tester.tap(find.byKey(const Key('grid.month.11')));
      expect(opened, [11]);
      final l = TrackerGrid.layout(const BoxConstraints.tightFor(width: 360, height: 600), TextScaler.noScaling).geometry;
      expect(tester.getSize(find.byKey(const Key('grid.month.2'))), Size(l.cellSize, l.rowHeight), reason: 'the whole header cell');
      expect(tester.getSemantics(find.byKey(const Key('grid.month.2'))), isSemantics(isButton: true, hasTapAction: true, label: 'Ouvrir 2'));
      expect(find.semantics.byLabel('N'), findsNothing, reason: 'the button says it: the letter is not read a second time');
      semantics.dispose();
    });

    testWidgets('each day is a button for a screen reader, in its words; its tap is the cell\'s, from its centre', (tester) async {
      final semantics = tester.ensureSemantics();
      final pressed = <(int, int, Offset)>[];
      await tester.pumpWidget(sized(TrackerGrid(
        year: 2026,
        getCellColor: (_, _) => null,
        onCellPress: (m, d, at) => pressed.add((m, d, at)),
        dayLabel: (m, d) => 'day $m-$d',
      )));
      expect(tester.getSemantics(find.byKey(const Key('grid.day.2-5'))), isSemantics(isButton: true, hasTapAction: true, label: 'day 2-5'));
      tester.semantics.tap(find.semantics.byLabel('day 2-5'));
      expect(pressed.single.$1, 2);
      expect(pressed.single.$2, 5);
      expect(pressed.single.$3, tester.getCenter(find.byKey(const Key('grid.day.2-5'))));
      expect(find.semantics.byLabel('day 2-30'), findsNothing, reason: 'no 30 February');
      semantics.dispose();
    });

    testWidgets('without onMonthTap the letters take no tap', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(sized(TrackerGrid(year: 2026, getCellColor: (_, _) => null, onCellPress: (_, _, _) {})));
      expect(find.semantics.byLabel('N'), findsOneWidget, reason: 'no button: the letter is read');
      semantics.dispose();
      expect(find.byKey(const Key('grid.month.1')), findsNothing);
      expect(TrackerGrid.monthLetters, ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D']);
    });

    testWidgets('today is the one it is given: its ring around that day', (tester) async {
      await tester.pumpWidget(sized(TrackerGrid(year: 2026, today: DateTime(2026, 3, 5), getCellColor: (_, _) => null, onCellPress: (_, _, _) {})));
      final l = TrackerGrid.layout(const BoxConstraints.tightFor(width: 360, height: 600), TextScaler.noScaling).geometry;
      final origin = tester.getTopLeft(find.descendant(of: find.byType(TrackerGrid), matching: find.byType(SizedBox)).first);
      expect(tester.getCenter(find.byKey(const Key('grid.today'))), origin + l.center(month: 3, day: 5));
      await tester.pumpWidget(sized(TrackerGrid(year: 2025, today: DateTime(2026, 3, 5), getCellColor: (_, _) => null, onCellPress: (_, _, _) {})));
      expect(find.byKey(const Key('grid.today')), findsNothing, reason: 'another year: no ring');
    });
  });
}
