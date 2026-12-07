import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Days in [month] of [year] (Gregorian).
int daysInMonth(int month, int year) {
  if (month == 2) {
    final isLeap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);
    return isLeap ? 29 : 28;
  }
  if (month == 4 || month == 6 || month == 9 || month == 11) return 30;
  return 31;
}

/// The real day [delta] (±1) from [month]/[day] of [year]: never a day that
/// does not exist (31 February), and null out of the year — the day editor
/// stops at 1 January and 31 December (CONFIRMATION, point 27; crossing the
/// year comes with the zoom, chantier 7).
({int month, int day})? stepDay(int year, int month, int day, int delta) {
  final next = DateTime.utc(year, month, day + delta);
  if (next.year != year) return null;
  return (month: next.month, day: next.day);
}

/// The card preview: 12 columns × 31 rows of dots inside a 3 px pad,
/// stretched to the box (the steps are not square), each dot 0.42 of the
/// smaller step in radius. The one source of truth for the preview painter
/// and for the card → tracker morph.
class MiniGridGeometry {
  static const double pad = 3;

  final double stepX;
  final double stepY;
  final double radius;

  const MiniGridGeometry({required this.stepX, required this.stepY, required this.radius});

  factory MiniGridGeometry.of(Size size) {
    final stepX = (size.width - pad * 2) / 12;
    final stepY = (size.height - pad * 2) / 31;
    return MiniGridGeometry(stepX: stepX, stepY: stepY, radius: math.min(stepX, stepY) * 0.42);
  }

  /// Centre of the dot of (month, day), in the preview's own coordinates.
  Offset center({required int month, required int day}) =>
      Offset(pad + stepX * (month - 1) + stepX / 2, pad + stepY * (day - 1) + stepY / 2);
}

/// The tracker grid: one label column on the left, one header row on top,
/// square cells with a dot of [dotSize]. The one source of truth for
/// `TrackerGrid` and for the card → tracker morph.
class TrackerGridGeometry {
  final double labelColWidth;
  final double cellSize;
  final double rowHeight;
  final double dotSize;

  const TrackerGridGeometry({
    required this.labelColWidth,
    required this.cellSize,
    required this.rowHeight,
    required this.dotSize,
  });

  double get radius => dotSize / 2;

  /// 1 label column + 12 months wide, 1 header row + 31 days tall.
  Size get size => Size(labelColWidth + cellSize * 12, rowHeight * 32);

  /// Centre of the dot of (month, day), in the grid's own coordinates.
  Offset center({required int month, required int day}) =>
      Offset(labelColWidth + cellSize * (month - 1) + cellSize / 2, rowHeight * day + rowHeight / 2);
}

/// The badge of a dot that carries a comment, for a dot of `dotSize`: a small
/// disc astride the dot's top-right edge, filled with the dot's own colour
/// 45 % of the way to the screen behind it, ringed by that screen colour so
/// it stands off the dot. Tone on tone and drawn from the theme, so it stays
/// quieter than the dot on light and dark themes alike. It pokes 0.12 dot
/// past the dot's box, inside the cell's margin (0.14 dot). The one spec for
/// `TrackerGrid`, its pop and the card → tracker morph.
abstract final class CommentBadge {
  /// Diameter, ring included.
  static double size(double dotSize) => dotSize * 0.42;

  /// From the dot's centre to the badge's: up and to the right.
  static Offset offset(double dotSize) => Offset(dotSize * 0.41, -dotSize * 0.41);

  /// Width of the ring, inside the diameter.
  static double ring(double dotSize) => math.max(1.0, dotSize / 15);

  /// The fill: the dot's colour mixed 45 % into [backdrop], the screen's.
  static Color fill(Color dot, Color backdrop) => Color.lerp(dot, backdrop, 0.45)!;
}
