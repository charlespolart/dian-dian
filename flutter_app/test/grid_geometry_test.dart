import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/widgets/grid_geometry.dart';

void main() {
  group('MiniGridGeometry', () {
    test('matches the card preview: 3 px pad, 12 × 31 steps, radius 0.42 of the smaller step', () {
      final g = MiniGridGeometry.of(const Size(126, 316)); // 120 × 310 inside the pad
      expect(g.stepX, 10);
      expect(g.stepY, 10);
      expect(g.radius, closeTo(4.2, 1e-9));
      expect(g.center(month: 1, day: 1), const Offset(3 + 5, 3 + 5));
      expect(g.center(month: 12, day: 31), const Offset(3 + 115, 3 + 305));
    });
  });

  group('TrackerGridGeometry', () {
    test('cell centres: one label column on the left, one header row on top', () {
      const g = TrackerGridGeometry(labelColWidth: 20, cellSize: 18, rowHeight: 18, dotSize: 14);
      expect(g.center(month: 1, day: 1), const Offset(20 + 9, 18 + 9));
      expect(g.center(month: 12, day: 31), const Offset(20 + 18 * 11 + 9, 18 * 31 + 9));
      expect(g.size, const Size(20 + 18 * 12, 18 * 32));
      expect(g.radius, 7);
    });
  });

  group('the day editor steps through real days, across the year too (CONFIRMATION, point 27; chantier 7)', () {
    test('across the end of a month, never a day that does not exist', () {
      expect(stepDay(2026, 2, 28, 1), (year: 2026, month: 3, day: 1));
      expect(stepDay(2026, 3, 1, -1), (year: 2026, month: 2, day: 28));
      expect(stepDay(2028, 2, 28, 1), (year: 2028, month: 2, day: 29), reason: '2028 is a leap year');
      expect(stepDay(2028, 3, 1, -1), (year: 2028, month: 2, day: 29));
      expect(stepDay(2026, 4, 30, 1), (year: 2026, month: 5, day: 1));
      expect(stepDay(2026, 5, 1, -1), (year: 2026, month: 4, day: 30));
      expect(stepDay(2026, 6, 14, 1), (year: 2026, month: 6, day: 15));
    });

    test('the day after 31 December is 1 January of the next year, and back', () {
      expect(stepDay(2026, 12, 31, 1), (year: 2027, month: 1, day: 1));
      expect(stepDay(2027, 1, 1, -1), (year: 2026, month: 12, day: 31));
      expect(stepDay(2027, 2, 28, 1), (year: 2027, month: 3, day: 1));
    });
  });
}
