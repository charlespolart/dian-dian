import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/zoom.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/day_lists.dart';
import 'package:dian_dian/widgets/tracker_grid.dart';
import 'package:dian_dian/widgets/zoom_paths.dart';

// Chantier 7, task 6: the two paths, where every column and row is at e.

void main() {
  const stage = Size(300, 640);
  final layout = TrackerGrid.layout(BoxConstraints.tight(stage), TextScaler.noScaling);
  final g = layout.geometry;
  final origin = Offset((stage.width - g.size.width) / 2, (stage.height - g.size.height) / 2);
  final list = MonthListLayout.of(stage, 30);
  YearMonthPath november({int month = 11}) =>
      YearMonthPath(grid: g, labelSize: layout.labelSize, origin: origin, list: MonthListLayout.of(stage, ZoomPeriod.month(2026, month).days.length), month: month, width: stage.width);

  void near(Offset a, Offset b, {String? reason}) {
    expect((a - b).distance, lessThan(0.01), reason: '$reason: $a vs $b');
  }

  group('year → month', () {
    test('at 0 nothing moves; at 1 each dot of the month sits on its row\'s dot, at the list\'s size', () {
      final path = november();
      final f = path.column(11, 0);
      expect([f.translate, f.scale, f.text, f.dots, f.dotScale, f.badge, f.highlight, f.textScale], [Offset.zero, 1, 1, 1, 1, 1, 1, 1]);
      near(path.dotAt(11, 15, 0), origin + g.center(month: 11, day: 15), reason: 'at 0, the grid\'s own place');
      for (final d in [1, 15, 30]) {
        near(path.dotAt(11, d, 1), list.dotCentre(d), reason: 'day $d');
      }
      final end = path.column(11, 1);
      expect(g.dotSize * end.scale * end.dotScale, closeTo(list.dotSize, 1e-9));
    });

    test('the day numbers land on the list\'s numbers, at the list\'s size', () {
      final path = november();
      near(path.place(0, Offset(g.labelColWidth / 2, g.rowHeight * 15.5), 1), list.numberCentre(15));
      final f = path.column(0, 1);
      expect(layout.labelSize * f.scale * f.textScale, closeTo(0.82 * list.fontSize, 1e-9));
      expect(path.column(0, 0).textScale, 1);
      expect([path.column(0, 0.8).text, path.column(0, 1).text], [1, 0], reason: 'the grid\'s numbers leave at the very end');
    });

    test('the other months part to both sides and are gone by half-way', () {
      final path = november();
      expect([path.column(10, 0.5).text, path.column(10, 0.5).dots, path.column(12, 0.5).badge], [0, 0, 0]);
      expect(path.column(10, 1).dots, 0);
      final right10 = path.place(10, Offset(path.columnLeft(10) + g.cellSize, 0), 1).dx;
      expect(right10, lessThan(0), reason: 'gone off the left');
      final left12 = path.place(12, Offset(path.columnLeft(12), 0), 1).dx;
      final right11 = path.place(11, Offset(path.columnLeft(11) + g.cellSize, 0), 1).dx;
      expect(left12 - right11, closeTo(0.6 * stage.width, 1e-9), reason: 'pushed 60 % of the width beside the target');
      final mid = path.column(12, 0.3);
      expect(path.place(12, Offset(path.columnLeft(12), 0), 0.3).dx - path.place(11, Offset(path.columnLeft(11) + g.cellSize, 0), 0.3).dx,
          closeTo(0.6 * stage.width * along(0.3), 1e-9));
      expect(mid.scale, path.column(11, 0.3).scale, reason: 'one scale for every month');
      final target = path.column(11, 0.35);
      expect([target.text, path.column(11, 0.4).highlight, path.column(11, 0.85).dots, path.column(11, 1).dots, path.column(11, 0.5).badge], [0, 0, 1, 0, 0]);
    });

    test('the target lights only on the way to it', () {
      final path = november();
      expect(path.column(11, 0.1).highlight, closeTo(1 - smoothstep(0, 0.4, 0.1), 1e-9));
      expect(path.column(11, 0.1, lit: 0).highlight, 0);
      expect(path.column(11, 0.1, lit: 0.5).highlight, closeTo(0.5 * (1 - smoothstep(0, 0.4, 0.1)), 1e-9));
      expect(path.column(10, 0.1).highlight, 0, reason: 'only the target');
    });

    test('positions run ahead of the fades', () {
      final path = november();
      expect(along(0.5), 0.75);
      expect([path.parts(0.45), path.parts(1), path.dots(0.75), path.dots(0.95)], [0, 1, 0, 1]);
    });

    test('a 31-day month: day 31 lands on its row too', () {
      final path = november(month: 12);
      near(path.dotAt(12, 31, 1), MonthListLayout.of(stage, 31).dotCentre(31));
    });
  });

  group('month → week', () {
    final week = WeekListLayout.of(stage);
    Offset dot(MonthWeekPath path, MonthListLayout m, int day, double e) {
      final r = path.row(day, e);
      return Offset(0, (day - 1) * m.rowHeight) + r.translate + Offset(m.dotX, m.rowHeight / 2) * r.scale;
    }

    test('the week\'s rows land on the week, the others keep the spacing and leave', () {
      final path = MonthWeekPath(month: list, year: 2026, monthNo: 11, week: week, monday: DateTime.utc(2026, 11, 23));
      expect(path.row(25, 0).translate, Offset.zero);
      expect(path.row(25, 0).scale, 1);
      near(dot(path, list, 25, 1), week.dotCentre(2));
      expect(list.dotSize * path.row(25, 1).scale, closeTo(week.dotSize, 1e-9));
      near(dot(path, list, 22, 1), week.dotCentre(0) - Offset(0, week.rowHeight), reason: 'one week row above');
      expect([path.row(22, 0.5).text, path.row(22, 0.5).dot, path.row(22, 0.2).highlight], [0, 0, 0]);
      expect([path.row(23, 0.45).text, path.row(23, 0.85).dot, path.row(23, 1).dot], [0, 1, 0]);
      expect(path.row(23, 0.1).highlight, closeTo(1 - smoothstep(0, 0.4, 0.1), 1e-9));
      expect(path.row(23, 0.1, lit: 0).highlight, 0);
      expect([path.parts(0.45), path.parts(1), path.dots(0.75), path.dots(0.95)], [0, 1, 0, 1]);
    });

    test('a week across two months: the days of the other month have no starting row', () {
      final path = MonthWeekPath(month: list, year: 2026, monthNo: 11, week: week, monday: DateTime.utc(2026, 11, 30));
      expect(path.solo(DateTime.utc(2026, 12, 1)), isTrue);
      expect(path.solo(DateTime.utc(2026, 11, 30)), isFalse);
      near(dot(path, list, 30, 1), week.dotCentre(0));
    });

    test('February 2027 → the week of 22 February; March 2027 → the week of 29 March', () {
      final feb = MonthListLayout.of(stage, 28);
      final path = MonthWeekPath(month: feb, year: 2027, monthNo: 2, week: week, monday: DateTime.utc(2027, 2, 22));
      near(dot(path, feb, 22, 1), week.dotCentre(0));
      near(dot(path, feb, 28, 1), week.dotCentre(6));
      for (var d = 22; d <= 28; d++) {
        expect(path.solo(DateTime.utc(2027, 2, d)), isFalse, reason: '$d');
      }
      final march = MonthWeekPath(month: MonthListLayout.of(stage, 31), year: 2027, monthNo: 3, week: week, monday: DateTime.utc(2027, 3, 29));
      expect(march.solo(DateTime.utc(2027, 4, 1)), isTrue);
      expect(march.solo(DateTime.utc(2027, 3, 31)), isFalse);
    });
  });

  test('the painter paints every e without throwing, and repaints on t', () {
    final t = AnimationController(vsync: const TestVSync());
    addTearDown(t.dispose);
    final painter = YearPathPainter(
      t: t,
      path: (size) => YearMonthPath(grid: g, labelSize: layout.labelSize, origin: origin, list: list, month: 11, width: size.width),
      year: 2026,
      read: (day) => day.day % 3 == 0 ? (color: '#FFD43B', label: 'Super', comment: day.day % 2 == 0 ? 'mot' : null) : (color: null, label: null, comment: null),
      today: DateTime.utc(2026, 11, 24),
      labelStyle: AppFonts.pixel(fontSize: layout.labelSize, color: AppColors.textMuted),
      textScaler: TextScaler.noScaling,
      outlined: (day) => day.month == 11 && day.day >= 20 && day.day <= 22,
      dayLook: (day) => day.month == 3 ? DayLook.faded : DayLook.plain,
    );
    var repaints = 0;
    painter.addListener(() => repaints++);
    for (final e in [0.0, 0.3, 0.6, 1.0]) {
      t.value = e;
      final recorder = ui.PictureRecorder();
      painter.paint(Canvas(recorder), stage);
      recorder.endRecording().dispose();
    }
    expect(repaints, 4, reason: "every value set on t asks for a paint");
  });
}
