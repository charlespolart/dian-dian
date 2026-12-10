import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/cell_change.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import 'grid_geometry.dart';
import 'morph_anchors.dart';

/// How a day's dot is drawn beyond its colour (chantier 5): put forward or
/// faded while a card's days are shown (« Voir ces jours dans la grille »).
/// The estimate's window is a ring of its own ([TrackerGrid.outlined]).
enum DayLook { plain, faded }

/// The year grid widget: 12 months x 31 days of colored dots.
///
/// Fills all available space, using the constraining axis (width or height)
/// to determine the cell size.
class TrackerGrid extends StatelessWidget {
  final int year;
  final String? Function(int month, int day) getCellColor;

  /// Whether the cell carries a comment: such a dot wears a small badge at
  /// its top-right edge ([CommentBadge]), the hint that there is something
  /// to read behind it.
  final bool Function(int month, int day) hasComment;
  /// Called with the global position of the tap, so the editor can be born
  /// from the dot.
  final void Function(int month, int day, Offset globalPosition) onCellPress;
  /// The cell that just changed on this device, drawn once as a [DotPop]
  /// over the grid (null: nothing to pop).
  final CellChange? pop;
  /// When set, the grid registers its box and layout for the card → tracker morph.
  final MorphAnchors? anchors;
  /// Opacity of the grid's chrome — month letters, day numbers, the ring
  /// around today — for the tracker's reveal after the morph. Null: visible.
  final Animation<double>? chrome;

  /// The dots' box and their geometry, at each build: where a day's dot is
  /// on screen (the tips, chantier 8). No global key: two grids live
  /// together while the year slides.
  final void Function(BuildContext box, TrackerGridGeometry geometry)? onBox;

  /// Each day's look (null: every day plain). A faded day still takes its tap.
  final DayLook Function(int month, int day)? dayLook;

  /// The days of the estimate's window (chantier 5, lot 3; null: none): a
  /// dotted ring in [outlineColor] inside the dot — today's ring stays around
  /// it, a comment badge over it.
  final bool Function(int month, int day)? outlined;
  final Color? outlineColor;

  /// A month's letter touched (chantier 7: it opens that month); null: the
  /// letters take no tap. [monthTapLabel] names the button for a screen reader.
  final void Function(int month)? onMonthTap;
  final String Function(int month)? monthTapLabel;

  /// The month whose column is lit under its dots (tip 5: « éclairée comme
  /// une cible de pincement », the zoom path's own light); null: none.
  final int? litMonth;

  /// A day in words for a screen reader (its date, legend and comment):
  /// each day is then a button that does what its touch does. Null: the
  /// cells say nothing.
  final String Function(int month, int day)? dayLabel;

  /// Today, for its ring (null: the clock's). The zoom passes its own, so
  /// that its path and this grid agree to the pixel.
  final DateTime? today;

  const TrackerGrid({
    super.key,
    required this.year,
    required this.getCellColor,
    this.hasComment = _never,
    required this.onCellPress,
    this.pop,
    this.anchors,
    this.chrome,
    this.onBox,
    this.dayLook,
    this.outlined,
    this.outlineColor,
    this.onMonthTap,
    this.monthTapLabel,
    this.dayLabel,
    this.litMonth,
    this.today,
  });

  /// How far a faded dot mixes toward the grid's backdrop.
  static const fade = 0.7;

  static bool _never(int month, int day) => false;

  /// Centre of the dot of (month, day) in the grid's own coordinates: one
  /// label column on the left, one header row on top.
  static Offset cellCenter({
    required int month,
    required int day,
    required double labelColWidth,
    required double cellSize,
    required double rowHeight,
  }) =>
      TrackerGridGeometry(labelColWidth: labelColWidth, cellSize: cellSize, rowHeight: rowHeight, dotSize: cellSize * 0.78)
          .center(month: month, day: day);

  /// The twelve initials of the header (CONFIRMATION, point 2: English,
  /// not translated).
  static const List<String> monthLetters = [
    'J', 'F', 'M', 'A', 'M', 'J',
    'J', 'A', 'S', 'O', 'N', 'D',
  ];

  static const int _cols = 13; // 1 label + 12 months
  static const int _rows = 32; // 1 header + 31 days

  static int getDaysInMonth(int month, int year) => daysInMonth(month, year);

  Color _parseColor(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    return Color(int.parse('FF$cleaned', radix: 16));
  }

  /// Where everything is in a box of [constraints], text at [textScaler]:
  /// the one computation the grid draws with, shared with the zoom's path.
  static ({TrackerGridGeometry geometry, double labelSize}) layout(BoxConstraints constraints, TextScaler textScaler) {
    final hasW = constraints.maxWidth.isFinite;
    final hasH = constraints.maxHeight.isFinite;

    // First pass: estimate cell size from raw constraints, ignoring text scale.
    final estCellW = hasW ? constraints.maxWidth / _cols : 30.0;
    final estCellH = hasH ? constraints.maxHeight / _rows : 30.0;
    final estCellSize = estCellW < estCellH ? estCellW : estCellH;
    final labelSize = (estCellSize * 0.78 * 0.65).clamp(6.0, 12.0);

    // Measure how big the widest day label ("30") actually renders at the
    // user's iOS Dynamic Type scale. Pixel font is proportional, so a
    // scaled "30" (or any wide-digit pair) can overflow a fixed cell.
    final dayPainter = TextPainter(
      text: TextSpan(
        text: '30',
        style: AppFonts.pixel(fontSize: labelSize),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();

    // Label column / row height grow to fit the scaled label.
    // The dot columns then absorb whatever width is left.
    final labelColWidth = dayPainter.width + 4 > estCellSize
        ? dayPainter.width + 4
        : estCellSize;
    final rowHeight = dayPainter.height + 2 > estCellSize
        ? dayPainter.height + 2
        : estCellSize;
    dayPainter.dispose();

    final dotColW = hasW
        ? (constraints.maxWidth - labelColWidth) / 12
        : estCellSize;
    // Dots stay square — pick the smaller of width-budget and row-height.
    final cellSize = dotColW < rowHeight ? dotColW : rowHeight;
    final geometry = TrackerGridGeometry(
      labelColWidth: labelColWidth,
      cellSize: cellSize,
      rowHeight: rowHeight,
      dotSize: cellSize * 0.78,
    );
    return (geometry: geometry, labelSize: labelSize);
  }

  @override
  Widget build(BuildContext context) {
    final today = this.today ?? DateTime.now();
    final showToday = year == today.year;

    return LayoutBuilder(
      builder: (context, constraints) {
        final (:geometry, :labelSize) = layout(constraints, MediaQuery.textScalerOf(context));
        final rowHeight = geometry.rowHeight;
        final labelColWidth = geometry.labelColWidth;
        final cellSize = geometry.cellSize;
        final dotSize = geometry.dotSize;
        // What lies behind the dots, the screen over the shell: the comment
        // badge's ring, and what its fill fades into.
        final backdrop = AppColors.backdrop;
        final gridW = geometry.size.width;
        final gridH = geometry.size.height;

        // A fill pops at the cell's *current* colour (a recolor or a remote
        // edit right after the tap must show), and vanishes with the cell;
        // an erase shrinks the colour that was there.
        final pop = this.pop;
        final popColor = pop == null ? null : pop.erased ? pop.color : getCellColor(pop.month, pop.day);
        final popCenter = pop != null && pop.year == year && (pop.erased || popColor != null)
            ? geometry.center(month: pop.month, day: pop.day)
            : null;

        // Today's ring would cut through the badge of a commented today: the
        // chrome draws that badge again, over the ring.
        final todayHex = showToday ? getCellColor(today.month, today.day) : null;
        // Faded like the dot's own badge under it, when « Voir ces jours »
        // fades today.
        final todayFaded = showToday && dayLook?.call(today.month, today.day) == DayLook.faded;
        final todayBadge = todayHex != null && hasComment(today.month, today.day)
            ? (todayFaded ? Color.lerp(_parseColor(todayHex), backdrop, fade)! : _parseColor(todayHex))
            : null;

        final anchors = this.anchors;
        final box = SizedBox(
          width: gridW,
          height: gridH,
          child: Stack(
            children: [
              // Tip 5's light, under the dots: the column 2 pt wider on each
              // side, kept inside the grid (December's right stroke shows).
              if (litMonth != null)
                Positioned(
                  key: const Key('grid.lit'),
                  left: math.max(0.0, labelColWidth + cellSize * (litMonth! - 1) - 2),
                  top: 0,
                  width: math.min(gridW, labelColWidth + cellSize * litMonth! + 2) - math.max(0.0, labelColWidth + cellSize * (litMonth! - 1) - 2),
                  height: gridH,
                  child: IgnorePointer(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: AppMotion.of(context, AppMotion.quick),
                      builder: (_, v, child) => Opacity(opacity: v, child: child),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft,
                          border: Border.all(color: AppColors.accent, width: 1.5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ),
              // The dots. The header row and the label column are blank
              // here, drawn by the chrome layer above; a repaint boundary so
              // a fading label or a pop never repaints the 372 cells.
              RepaintBoundary(
                child: Column(
                  children: [
                    SizedBox(height: rowHeight),
                    ...List.generate(31, (dayIdx) {
                      final day = dayIdx + 1;
                      return SizedBox(
                        height: rowHeight,
                        child: Row(
                          children: [
                            SizedBox(width: labelColWidth),
                            ...List.generate(12, (mIdx) {
                              final month = mIdx + 1;
                              final maxDays = getDaysInMonth(month, year);
                              final valid = day <= maxDays;
                              final hex = valid ? getCellColor(month, day) : null;
                              final color = hex != null ? _parseColor(hex) : null;
                              final faded = dayLook?.call(month, day) == DayLook.faded;
                              Color look(Color c) => faded ? Color.lerp(c, backdrop, fade)! : c;
                              final ringed = valid && (outlined?.call(month, day) ?? false);
                              final badge = color != null && hasComment(month, day) ? _commentBadge(dotSize, look(color), backdrop) : null;
                              final cell = SizedBox(
                                key: Key('grid.day.$month-$day'),
                                width: cellSize,
                                child: Center(
                                  child: GestureDetector(
                                    onTapUp: valid ? (d) => onCellPress(month, day, d.globalPosition) : null,
                                    child: valid
                                        ? Container(
                                            width: dotSize,
                                            height: dotSize,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: look(color ?? AppColors.dotEmpty),
                                              border: color == null
                                                  ? Border.all(color: look(AppColors.dotBorder), width: 0.5)
                                                  : null,
                                            ),
                                            child: ringed
                                                ? Stack(
                                                    clipBehavior: Clip.none,
                                                    fit: StackFit.expand,
                                                    children: [
                                                      CustomPaint(
                                                        key: Key('grid.window.$month-$day'),
                                                        painter: DottedRing(look(outlineColor ?? AppColors.accent)),
                                                      ),
                                                      ?badge,
                                                    ],
                                                  )
                                                : badge,
                                          )
                                        : SizedBox(width: dotSize, height: dotSize),
                                  ),
                                ),
                              );
                              final label = valid ? dayLabel?.call(month, day) : null;
                              if (label == null) return cell;
                              // For a screen reader: the day in words, and the
                              // touch's own effect, from the cell's centre.
                              return Builder(
                                builder: (context) => Semantics(
                                  container: true,
                                  button: true,
                                  excludeSemantics: true,
                                  label: label,
                                  onTap: () {
                                    final box = context.findRenderObject() as RenderBox?;
                                    onCellPress(month, day, box == null || !box.hasSize ? Offset.zero : box.localToGlobal(box.size.center(Offset.zero)));
                                  },
                                  child: cell,
                                ),
                              );
                            }),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
              // Month letters, day numbers and the ring around today: one
              // layer, so the reveal fades them together; never a tap target.
              IgnorePointer(
                child: FadeTransition(
                  opacity: chrome ?? kAlwaysCompleteAnimation,
                  child: _GridChrome(
                    geometry: geometry,
                    labelSize: labelSize,
                    today: showToday ? today : null,
                    todayBadge: todayBadge,
                    backdrop: backdrop,
                    lettersSpoken: onMonthTap == null,
                  ),
                ),
              ),
              // A month's letter opens its month (chantier 7): the whole
              // header cell is the target, over the chrome that never takes one.
              if (onMonthTap case final open?)
                Positioned(
                  left: labelColWidth,
                  top: 0,
                  height: rowHeight,
                  child: Row(
                    children: [
                      for (var m = 1; m <= 12; m++)
                        Semantics(
                          container: true,
                          button: true,
                          label: monthTapLabel?.call(m),
                          child: GestureDetector(
                            key: Key('grid.month.$m'),
                            behavior: HitTestBehavior.opaque,
                            onTap: () => open(m),
                            child: SizedBox(width: cellSize, height: rowHeight),
                          ),
                        ),
                    ],
                  ),
                ),
              if (popCenter != null)
                Positioned(
                  left: popCenter.dx - dotSize / 2,
                  top: popCenter.dy - dotSize / 2,
                  width: dotSize,
                  height: dotSize,
                  child: IgnorePointer(
                    child: DotPop(
                      key: ValueKey(pop!.seq),
                      color: popColor == null ? AppColors.dotEmpty : _parseColor(popColor),
                      erased: pop.erased,
                      size: dotSize,
                      commentBackdrop: popColor != null && hasComment(pop.month, pop.day) ? backdrop : null,
                      change: pop,
                    ),
                  ),
                ),
            ],
          ),
        );
        final reported = onBox == null ? box : _BoxReport(onBox: onBox!, geometry: geometry, child: box);
        return anchors == null ? reported : MorphAnchor.grid(anchors: anchors, geometry: geometry, child: reported);
      },
    );
  }
}

/// The estimate's window on a day: small dots in [color] along a circle
/// just inside the dot's edge.
class DottedRing extends CustomPainter {
  final Color color;
  const DottedRing(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final dot = (side * 0.07).clamp(0.6, 1.6);
    final radius = side / 2 - dot - side * 0.05;
    final paint = Paint()..color = color;
    const n = 10;
    for (var i = 0; i < n; i++) {
      final a = 2 * math.pi * i / n;
      canvas.drawCircle(size.center(Offset(radius * math.cos(a), radius * math.sin(a))), dot, paint);
    }
  }

  @override
  bool shouldRepaint(DottedRing old) => old.color != color;
}

/// Hands the dots' box to [onBox] at each build.
class _BoxReport extends StatelessWidget {
  final void Function(BuildContext box, TrackerGridGeometry geometry) onBox;
  final TrackerGridGeometry geometry;
  final Widget child;
  const _BoxReport({required this.onBox, required this.geometry, required this.child});

  @override
  Widget build(BuildContext context) {
    onBox(context, geometry);
    return child;
  }
}

/// The grid's chrome: month letters along the top, day numbers down the
/// left and the ring around today, laid out from the same geometry as the
/// dots so each label sits on its row or column.
class _GridChrome extends StatelessWidget {
  final TrackerGridGeometry geometry;
  final double labelSize;
  final DateTime? today;

  /// The colour of today's dot when it carries a comment (null: none): its
  /// badge is drawn again over the ring, which would otherwise cut it.
  final Color? todayBadge;
  final Color backdrop;

  /// The letters are read by a screen reader, unless each is already a
  /// button that says its month (« Ouvrir novembre »).
  final bool lettersSpoken;

  const _GridChrome({
    required this.geometry,
    required this.labelSize,
    required this.today,
    required this.todayBadge,
    required this.backdrop,
    required this.lettersSpoken,
  });

  @override
  Widget build(BuildContext context) {
    final style = AppFonts.pixel(fontSize: labelSize, color: AppColors.textMuted);
    final today = this.today;
    final todayBadge = this.todayBadge;
    final ring = geometry.dotSize + 4;
    final dotSize = geometry.dotSize;
    final todayCenter = today == null ? null : geometry.center(month: today.month, day: today.day);
    return Stack(
      children: [
        Positioned(
          left: geometry.labelColWidth,
          top: 0,
          height: geometry.rowHeight,
          child: ExcludeSemantics(
            excluding: !lettersSpoken,
            child: Row(
              children: [
                for (final label in TrackerGrid.monthLetters)
                  SizedBox(width: geometry.cellSize, child: Center(child: Text(label, style: style))),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          top: geometry.rowHeight,
          width: geometry.labelColWidth,
          child: Column(
            children: [
              for (var day = 1; day <= 31; day++)
                SizedBox(height: geometry.rowHeight, child: Center(child: Text('$day', style: style))),
            ],
          ),
        ),
        if (todayCenter != null)
          Positioned(
            left: todayCenter.dx - ring / 2,
            top: todayCenter.dy - ring / 2,
            width: ring,
            height: ring,
            child: DecoratedBox(
              key: const Key('grid.today'),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.accent, width: 1.5),
              ),
            ),
          ),
        if (todayCenter != null && todayBadge != null)
          Positioned(
            left: todayCenter.dx - dotSize / 2,
            top: todayCenter.dy - dotSize / 2,
            width: dotSize,
            height: dotSize,
            child: _commentBadge(dotSize, todayBadge, backdrop, key: const Key('today.comment')),
          ),
      ],
    );
  }
}

/// The one animated widget of the grid: the dot that just changed, at its
/// new colour, 0.6 → 1.15 → 1 over [AppMotion.pop]; an erase shrinks the old
/// colour to nothing over [AppMotion.quick]. Keyed on the change's seq, so a
/// new change restarts it. Drawn only while it moves: at rest the cell beneath
/// is the dot, with all it wears (its badge, the estimate's window, a faded
/// look) — a pop left over it hid each of them in turn.
class DotPop extends StatefulWidget {
  final Color color;
  final bool erased;
  final double size;

  /// The screen colour behind the dot, set when the cell carries a comment
  /// (null: none): the bouncing dot wears the same badge.
  final Color? commentBackdrop;

  /// The change it shows: it bounces the first time a pop of it is built,
  /// never again when its view is built anew (a path, a page turned and
  /// back, the tracker opened again). Null: it always bounces.
  final Object? change;

  const DotPop({super.key, required this.color, required this.erased, required this.size, this.commentBackdrop, this.change});

  static final Animatable<double> fillScale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.6, end: 1.15).chain(CurveTween(curve: AppMotion.enter)), weight: 60),
    TweenSequenceItem(tween: Tween(begin: 1.15, end: 1.0).chain(CurveTween(curve: AppMotion.exit)), weight: 40),
  ]);

  // The last change that has bounced (only the last change ever pops).
  static Object? _bounced;

  @visibleForTesting
  static void debugForget() => _bounced = null;

  @override
  State<DotPop> createState() => _DotPopState();
}

class _DotPopState extends State<DotPop> {
  late final bool _bounce;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    final change = widget.change;
    _bounce = change == null || !identical(change, DotPop._bounced);
    if (change != null) DotPop._bounced = change;
  }

  @override
  Widget build(BuildContext context) {
    final DotPop(:color, :erased, :size, :commentBackdrop) = widget;
    final backdrop = commentBackdrop;
    final dot = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      child: backdrop != null && !erased ? _commentBadge(size, color, backdrop) : null,
    );
    // Reduced motion, already shown, or bounced: nothing, the cell beneath
    // is already in its final state (a TweenAnimationBuilder would still
    // paint its first frame at 0.6).
    if (AppMotion.reduced(context) || !_bounce || _done) return const SizedBox.shrink();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.of(context, erased ? AppMotion.quick : AppMotion.pop),
      onEnd: () => setState(() => _done = true),
      child: dot,
      builder: (context, t, child) {
        final scale = erased ? 1 - AppMotion.exit.transform(t) : DotPop.fillScale.transform(t);
        return Opacity(
          opacity: erased ? 1 - t : 1,
          child: Transform.scale(scale: scale, child: child),
        );
      },
    );
  }
}

/// The comment badge ([CommentBadge]) of a dot of `dotSize` and colour `dot`,
/// laid over the dot's box: a stack that lets it overflow the box, into the
/// cell's margin.
Widget _commentBadge(double dotSize, Color dot, Color backdrop, {Key key = const Key('dot.comment')}) {
  final size = CommentBadge.size(dotSize);
  final centre = Offset(dotSize / 2, dotSize / 2) + CommentBadge.offset(dotSize);
  return Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned(
        left: centre.dx - size / 2,
        top: centre.dy - size / 2,
        width: size,
        height: size,
        child: Container(
          key: key,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: CommentBadge.fill(dot, backdrop),
            border: Border.all(color: backdrop, width: CommentBadge.ring(dotSize)),
          ),
        ),
      ),
    ],
  );
}
