import 'package:flutter/widgets.dart';

import '../data/zoom.dart';
import '../theme/app_theme.dart';
import 'day_lists.dart';
import 'grid_geometry.dart';
import 'tracker_grid.dart';

/// The zoom's two paths (chantier 7, spec « Le chemin du zoom »): where every
/// column of the year and every row of the month is at path position `e`
/// (0 the wide level, 1 the close one). Positions follow [along], the fades
/// follow `e`, so the dots are in place before the new view's text appears.
/// Pure geometry, plus the painter that draws the year on its way.

/// One column of the year at `e`: its content, in the grid's coordinates,
/// is scaled by [scale] about the column's top-left and moved by
/// [translate]; the alphas of its letter or numbers ([text]), dots, comment
/// badges and the target's light; its dots scaled again by [dotScale] about
/// their centres, the day numbers by [textScale] about theirs.
class ColumnFrame {
  final Offset translate;
  final double scale;
  final double text;
  final double dots;
  final double dotScale;
  final double badge;
  final double highlight;
  final double textScale;

  const ColumnFrame({
    required this.translate,
    required this.scale,
    required this.text,
    required this.dots,
    this.dotScale = 1,
    required this.badge,
    this.highlight = 0,
    this.textScale = 1,
  });
}

/// The year → month path (the trial page's formulas, in the grid's own
/// geometry): the month's column becomes the list's dots, the day numbers
/// the list's numbers, the other months part to both sides.
class YearMonthPath {
  /// The year grid, its label size, and its top-left in the stage (centred,
  /// as the static year is).
  final TrackerGridGeometry grid;
  final double labelSize;
  final Offset origin;

  /// The month list it becomes, filling the stage of [width].
  final MonthListLayout list;
  final int month;
  final double width;

  YearMonthPath({required this.grid, required this.labelSize, required this.origin, required this.list, required this.month, required this.width});

  /// The list's row over the grid's: the scale the month reaches.
  double get _k => list.rowHeight / grid.rowHeight;

  /// Column [j]'s left edge and width in the grid: 0 the day numbers, 1–12
  /// the months.
  double columnLeft(int j) => j == 0 ? 0 : grid.labelColWidth + (j - 1) * grid.cellSize;
  double columnWidth(int j) => j == 0 ? grid.labelColWidth : grid.cellSize;

  double _tx(int j, double p) {
    final k = _k;
    if (j == month || j == 0) {
      final land = j == 0 ? list.numberX : list.dotX;
      return p * (land - (origin.dx + columnLeft(j)) - k * columnWidth(j) / 2);
    }
    // Beside the target at the scaled pitch, then pushed away to 60 % of the
    // width.
    final scale = 1 + (k - 1) * p;
    final left = origin.dx + columnLeft(month) + _tx(month, p) + (j - month) * scale * grid.cellSize + (j - month).sign * 0.6 * width * p;
    return left - (origin.dx + columnLeft(j));
  }

  /// Column [j] at [e]; [lit] carries the target's light (1 on the way to
  /// the month, 0 on the way back to the year).
  ColumnFrame column(int j, double e, {double lit = 1}) {
    final p = along(e);
    final k = _k;
    final translate = Offset(_tx(j, p), p * (-origin.dy - list.rowHeight));
    final scale = 1 + (k - 1) * p;
    final away = 1 - smoothstep(0, 0.5, e);
    final late = 1 - smoothstep(0.85, 1, e);
    if (j == month) {
      return ColumnFrame(
        translate: translate,
        scale: scale,
        text: 1 - smoothstep(0, 0.35, e),
        dots: late,
        dotScale: 1 + (list.dotSize / (grid.dotSize * k) - 1) * p,
        badge: away,
        highlight: (1 - smoothstep(0, 0.4, e)) * lit,
      );
    }
    if (j == 0) {
      return ColumnFrame(
        translate: translate,
        scale: scale,
        text: late,
        dots: late,
        badge: late,
        textScale: 1 + (0.82 * list.fontSize / (labelSize * k) - 1) * p,
      );
    }
    return ColumnFrame(translate: translate, scale: scale, text: away, dots: away, badge: away);
  }

  /// Where [gridPoint] (in the grid's coordinates, inside column [j]) is in
  /// the stage at [e].
  Offset place(int j, Offset gridPoint, double e) {
    final f = column(j, e);
    final left = Offset(columnLeft(j), 0);
    return origin + left + f.translate + (gridPoint - left) * f.scale;
  }

  /// The centre of the dot of ([month], [day]) in the stage at [e].
  Offset dotAt(int month, int day, double e) => place(month, grid.center(month: month, day: day), e);

  /// The list's own parts (letters, labels, comments, bands) and its dots.
  double parts(double e) => smoothstep(0.45, 1, e);
  double dots(double e) => smoothstep(0.75, 0.95, e);
}

/// The month → week path: each row of the month goes where its day is in
/// the week, growing to the week's dot; the rows outside keep the spacing
/// and leave above and below.
class MonthWeekPath {
  final MonthListLayout month;
  final int year;
  final int monthNo;
  final WeekListLayout week;
  final DateTime monday;

  MonthWeekPath({required this.month, required this.year, required this.monthNo, required this.week, required this.monday});

  RowMotion row(int day, double e, {double lit = 1}) {
    final p = along(e);
    final k2 = week.dotSize / month.dotSize;
    final i = dayOf(year, monthNo, day).difference(monday).inDays;
    final translate = Offset(
      p * (week.dotX - k2 * month.dotX),
      p * (week.dotY0 + i * week.rowHeight - ((day - 1) * month.rowHeight + k2 * month.rowHeight / 2)),
    );
    final scale = 1 + (k2 - 1) * p;
    if (i >= 0 && i < 7) {
      return RowMotion(
        translate: translate,
        scale: scale,
        text: 1 - smoothstep(0, 0.45, e),
        dot: 1 - smoothstep(0.85, 1, e),
        highlight: (1 - smoothstep(0, 0.4, e)) * lit,
      );
    }
    final away = 1 - smoothstep(0, 0.5, e);
    return RowMotion(translate: translate, scale: scale, text: away, dot: away, highlight: 0);
  }

  double parts(double e) => smoothstep(0.45, 1, e);
  double dots(double e) => smoothstep(0.75, 0.95, e);

  /// A day of the week outside the path's month has no row to come from:
  /// its dot comes with the text.
  bool solo(DateTime day) => !(day.year == year && day.month == monthNo);
}

/// The year on its way to (or back from) a month, drawn like [TrackerGrid]
/// draws it — so that at `e = 0` the two agree to the pixel — column by
/// column inside each [ColumnFrame]. Repaints on [t] (and [chrome]).
/// The year path's labels — the month letters and the day numbers — laid
/// out once for a style and a scaler. The stage keeps them from a path's
/// frame to the next, though the painter changes with the stage's width.
class PathLabels {
  PathLabels(this.style, this.scaler)
      : letters = [for (final l in TrackerGrid.monthLetters) _laid(l, style, scaler)],
        numbers = [for (var d = 1; d <= 31; d++) _laid('$d', style, scaler)] {
    debugLaidOut++;
  }

  final TextStyle style;
  final TextScaler scaler;
  final List<TextPainter> letters;
  final List<TextPainter> numbers;

  /// How many sets have been laid out (tests).
  @visibleForTesting
  static int debugLaidOut = 0;

  static TextPainter _laid(String s, TextStyle style, TextScaler scaler) =>
      TextPainter(text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, textScaler: scaler)..layout();

  bool fits(TextStyle style, TextScaler scaler) => style == this.style && scaler == this.scaler;

  void dispose() {
    for (final p in [...letters, ...numbers]) {
      p.dispose();
    }
  }
}

class YearPathPainter extends CustomPainter {
  final Animation<double> t;
  final YearMonthPath Function(Size size) path;
  final int year;
  final DayReader read;
  final DateTime today;

  /// The grid's label style, merged with the ambient one, and its scaler.
  final TextStyle labelStyle;
  final TextScaler textScaler;
  final bool Function(DateTime day)? outlined;
  final Color? outlineColor;
  final DayLook Function(DateTime day)? dayLook;

  /// The grid's chrome (letters, numbers, today's ring); null: visible.
  final Animation<double>? chrome;

  /// The target's light at `e` (null: 1, the way to the month).
  final double Function(double e)? lit;

  /// The labels, laid out by whoever keeps them (the stage); null: this
  /// painter lays out its own, for [labelStyle] and [textScaler].
  final PathLabels? labels;

  YearPathPainter({
    required this.t,
    required this.path,
    required this.year,
    required this.read,
    required this.today,
    required this.labelStyle,
    required this.textScaler,
    this.outlined,
    this.outlineColor,
    this.dayLook,
    this.chrome,
    this.lit,
    this.labels,
  }) : super(repaint: chrome == null ? t : Listenable.merge([t, chrome]));

  // The labels laid out by this painter, when none were given.
  PathLabels? _own;

  /// Frees the labels this painter laid out itself.
  void dispose() {
    _own?.dispose();
    _own = null;
  }

  static Color _hex(String hex) => Color(int.parse('FF${hex.replaceFirst('#', '')}', radix: 16));
  static Color _fade(Color c, double f) => c.withValues(alpha: c.a * f.clamp(0.0, 1.0));

  /// How far a `BoxDecoration` pulls its fill in under an inside border of
  /// [width]: half of it, when the border is opaque (Flutter's own rule,
  /// against a seam of antialiasing), else nothing.
  static double _under(Color border, double width) => border.a == 1 ? width / 2 : 0;

  static void _alpha(Canvas canvas, double a, void Function() draw) {
    if (a <= 0) return;
    if (a >= 1) return draw();
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, a));
    draw();
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final labels = this.labels ?? (_own ??= PathLabels(labelStyle, textScaler));
    final letters = labels.letters;
    final numbers = labels.numbers;
    final e = t.value;
    final path = this.path(size);
    final g = path.grid;
    final chrome = this.chrome?.value ?? 1;
    final frames = [for (var j = 0; j <= 12; j++) path.column(j, e, lit: lit?.call(e) ?? 1)];
    final backdrop = AppColors.backdrop;

    // Draws in the grid's coordinates, inside column j's frame.
    void inColumn(int j, void Function(ColumnFrame f) draw) {
      final f = frames[j];
      final left = path.columnLeft(j);
      canvas.save();
      canvas.translate(path.origin.dx + left + f.translate.dx, path.origin.dy + f.translate.dy);
      canvas.scale(f.scale);
      canvas.translate(-left, 0);
      draw(f);
      canvas.restore();
    }

    // The target's light, under its dots.
    final target = frames[path.month];
    if (target.highlight > 0) {
      inColumn(path.month, (f) {
        final left = path.columnLeft(path.month);
        final rect = Rect.fromLTRB(left - 2, 0, left + g.cellSize + 2, g.size.height + 2);
        final rrect = RRect.fromRectAndRadius(rect, Radius.circular(8 / f.scale));
        canvas.drawRRect(rrect, Paint()..color = _fade(AppColors.accentSoft, f.highlight));
        canvas.drawRRect(
          rrect.deflate(0.75 / f.scale),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 / f.scale
            ..color = _fade(AppColors.accent, f.highlight),
        );
      });
    }

    // A comment's badge, for a dot of diameter [d] centred on [c].
    void badge(Offset c, double d, Color dot, double a) {
      final size = CommentBadge.size(d);
      final ring = CommentBadge.ring(d);
      final at = c + CommentBadge.offset(d);
      canvas.drawCircle(at, size / 2 - _under(backdrop, ring), Paint()..color = _fade(CommentBadge.fill(dot, backdrop), a));
      canvas.drawCircle(
        at,
        (size - ring) / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = ring
          ..color = _fade(backdrop, a),
      );
    }

    // The dots, as the grid draws them: empty with a thin border, or the
    // colour; the window's dotted ring; the comment's badge.
    for (var m = 1; m <= 12; m++) {
      final f = frames[m];
      if (f.dots <= 0 && f.badge <= 0) continue;
      inColumn(m, (f) {
        final d = g.dotSize * f.dotScale;
        final hair = 0.5 / f.scale;
        for (var day = 1; day <= daysInMonth(m, year); day++) {
          final date = dayOf(year, m, day);
          final info = read(date);
          final c = g.center(month: m, day: day);
          final faded = dayLook?.call(date) == DayLook.faded;
          Color look(Color x) => faded ? Color.lerp(x, backdrop, TrackerGrid.fade)! : x;
          final color = info.color == null ? null : look(_hex(info.color!));
          if (f.dots > 0) {
            final border = look(AppColors.dotBorder);
            canvas.drawCircle(c, d / 2 - (color == null ? _under(border, hair) : 0), Paint()..color = _fade(color ?? look(AppColors.dotEmpty), f.dots));
            if (color == null) {
              canvas.drawCircle(
                c,
                (d - hair) / 2,
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = hair
                  ..color = _fade(border, f.dots),
              );
            }
            if (outlined?.call(date) ?? false) {
              // Inside the border of an empty dot, as the grid's child is.
              final inner = color == null ? d - 2 * hair : d;
              canvas.save();
              canvas.translate(c.dx - inner / 2, c.dy - inner / 2);
              DottedRing(_fade(look(outlineColor ?? AppColors.accent), f.dots)).paint(canvas, Size(inner, inner));
              canvas.restore();
            }
          }
          if (color != null && f.badge > 0 && (info.comment ?? '').isNotEmpty) badge(c, d, color, f.badge);
        }
      });
    }

    // The chrome: the letters, grouped by alpha (one layer per group), then
    // the day numbers, each scaled about its centre.
    final groups = <double, List<int>>{};
    for (var m = 1; m <= 12; m++) {
      groups.putIfAbsent(frames[m].text * chrome, () => []).add(m);
    }
    for (final MapEntry(key: a, value: months) in groups.entries) {
      _alpha(canvas, a, () {
        for (final m in months) {
          inColumn(m, (f) {
            final p = letters[m - 1];
            p.paint(canvas, Offset(path.columnLeft(m) + (g.cellSize - p.width) / 2, (g.rowHeight - p.height) / 2));
          });
        }
      });
    }
    _alpha(canvas, frames[0].text * chrome, () {
      inColumn(0, (f) {
        for (var day = 1; day <= 31; day++) {
          final p = numbers[day - 1];
          canvas.save();
          canvas.translate(g.labelColWidth / 2, g.rowHeight * day + g.rowHeight / 2);
          canvas.scale(f.textScale);
          p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
          canvas.restore();
        }
      });
    });

    // Today's ring goes with its dot, 2 px outside it and 1.5 px wide on
    // screen; a commented today's badge again over it.
    if (today.year == year) {
      final f = frames[today.month];
      final a = f.dots * chrome;
      if (a > 0) {
        inColumn(today.month, (f) {
          final c = g.center(month: today.month, day: today.day);
          final d = g.dotSize * f.dotScale;
          final w = 1.5 / f.scale;
          canvas.drawCircle(
            c,
            d / 2 + 2 / f.scale - w / 2,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = w
              ..color = _fade(AppColors.accent, a),
          );
          final info = read(dayOf(year, today.month, today.day));
          if (info.color != null && (info.comment ?? '').isNotEmpty) {
            final faded = dayLook?.call(dayOf(year, today.month, today.day)) == DayLook.faded;
            final dot = _hex(info.color!);
            badge(c, d, faded ? Color.lerp(dot, backdrop, TrackerGrid.fade)! : dot, f.badge * chrome);
          }
        });
      }
    }
  }

  @override
  bool shouldRepaint(YearPathPainter old) =>
      old.t != t ||
      old.path != path ||
      old.year != year ||
      old.read != read ||
      old.today != today ||
      old.labelStyle != labelStyle ||
      old.textScaler != textScaler ||
      old.outlined != outlined ||
      old.outlineColor != outlineColor ||
      old.dayLook != dayLook ||
      old.chrome != chrome ||
      old.lit != lit ||
      old.labels != labels;
}
