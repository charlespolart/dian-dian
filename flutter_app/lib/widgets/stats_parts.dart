import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The Stats page's pieces, as the validated mockups draw them (Charles,
/// 2026-12-11: « tout ce qui est dans les maquettes »): a pill, a dashed
/// frame, a card's frame, an entry, a table row, a dot strip, a chip, a
/// lock item, a gauge, a hero value.

/// A dashed rounded border, [color] on nothing: one's own tracker's badge,
/// an example's frame.
class StatsDashedBorder extends CustomPainter {
  final Color color;
  final double radius, dash, gap, width;
  const StatsDashedBorder({required this.color, this.radius = 8, this.dash = 4, this.gap = 3, this.width = 1});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += dash + gap) {
        canvas.drawPath(metric.extractPath(d, math.min(d + dash, metric.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(StatsDashedBorder old) =>
      old.color != color || old.radius != radius || old.dash != dash || old.gap != gap || old.width != width;
}

/// The badge under the title: a pill, its border solid for a template with
/// its shape, dashed for one's own tracker or a template left.
class StatsPill extends StatelessWidget {
  final String text;
  final bool dashed;
  const StatsPill({super.key, required this.text, required this.dashed});

  @override
  Widget build(BuildContext context) {
    final label = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      child: Text(text, style: AppFonts.dot(fontSize: 12, color: AppColors.text)),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: dashed
          ? CustomPaint(key: const Key('stats.badge.dashed'), painter: StatsDashedBorder(color: AppColors.textMuted), child: label)
          : DecoratedBox(
              key: const Key('stats.badge.solid'),
              decoration: BoxDecoration(
                color: AppColors.shell,
                border: Border.all(color: AppColors.shellBorder),
                borderRadius: BorderRadius.circular(8),
              ),
              child: label,
            ),
    );
  }
}

/// A card: its title in small pixel capitals (with what sits at its right,
/// a switch), then its body. [highlight]: the free stat on offer, its border
/// and title in the accent (« Ce mois-ci comparé au mois dernier »).
class StatsFrame extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final bool highlight;
  final List<Widget> children;
  const StatsFrame({super.key, this.title, this.trailing, this.highlight = false, required this.children});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: AppColors.shell,
          border: Border.all(color: highlight ? AppColors.accent : AppColors.shellBorder, width: highlight ? 1.4 : 1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title!.toUpperCase(),
                        style: AppFonts.pixel(fontSize: 10, color: highlight ? AppColors.accent : AppColors.textMuted),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
              ),
            ...children,
          ],
        ),
      );
}

/// An example under a Premium card not ready yet (histoire 9): the same
/// body in a dashed frame, the « EXEMPLE » pill on its top edge, titled
/// « À quoi elle ressemblera ».
class StatsExampleFrame extends StatelessWidget {
  final String pill, title;
  final List<Widget> children;
  const StatsExampleFrame({super.key, required this.pill, required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            CustomPaint(
              // Over its fill: filled as a card, the paper does not show through.
              foregroundPainter: StatsDashedBorder(color: AppColors.accent, radius: 10),
              child: DecoratedBox(
                decoration: BoxDecoration(color: AppColors.shell, borderRadius: BorderRadius.circular(10)),
                child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(title.toUpperCase(), style: AppFonts.pixel(fontSize: 10, color: AppColors.textMuted)),
                    ),
                    ...children,
                  ],
                ),
              ),
              ),
            ),
            Positioned(
              top: -8,
              right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(8)),
                child: Text(pill.toUpperCase(), style: AppFonts.pixel(fontSize: 8, color: Colors.white)),
              ),
            ),
          ],
        ),
      );
}

/// A sentence of a card: its headline, its counts muted under it, its own
/// « Voir ces jours dans la grille › »; a dashed line under it but the last.
class StatsEntry extends StatelessWidget {
  final String headline;
  final String? counts;
  final Widget? link;
  final bool last;
  const StatsEntry({super.key, required this.headline, this.counts, this.link, this.last = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(headline, style: AppFonts.dot(fontSize: 15, color: AppColors.text)),
            if (counts != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(counts!, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
              ),
            ?link,
            if (!last)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SizedBox(height: 1, child: CustomPaint(painter: StatsDashedLine(color: AppColors.shellBorder))),
              ),
          ],
        ),
      );
}

/// A dashed horizontal line across its width.
class StatsDashedLine extends CustomPainter {
  final Color color;
  const StatsDashedLine({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, 0.5), Offset(math.min(x + 3, size.width), 0.5), paint);
    }
  }

  @override
  bool shouldRepaint(StatsDashedLine old) => old.color != color;
}

/// A dot in [color]; [empty]: as the grid draws a day not noted.
class StatsDot extends StatelessWidget {
  final Color? color;
  final double size;
  const StatsDot({super.key, required this.color, this.size = 10});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color ?? AppColors.dotEmpty,
          shape: BoxShape.circle,
          border: color == null ? Border.all(color: AppColors.dotBorder) : null,
        ),
      );
}

/// A row of a table: what leads it (a dot, the dots of an episode), its
/// label, a middle word, the right-hand value; [muted] for a row set aside
/// (« 59 j · ignoré »), [action] after it (« Le compter »).
class StatsRow extends StatelessWidget {
  final Widget? leading;
  final String label;
  final String? middle, right;
  final bool muted;
  final Widget? action;
  const StatsRow({super.key, this.leading, required this.label, this.middle, this.right, this.muted = false, this.action});

  static double _width(BuildContext context, String text, TextStyle style) {
    var effective = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) effective = effective.merge(const TextStyle(fontWeight: FontWeight.bold));
    final painter = TextPainter(
      text: TextSpan(text: text, style: effective),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final color = muted ? AppColors.textMuted : AppColors.text;
    final labelStyle = AppFonts.dot(fontSize: 14, color: color);
    final middleStyle = AppFonts.dot(fontSize: 13, color: color);
    final rightStyle = AppFonts.dot(fontSize: 13, color: AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: LayoutBuilder(builder: (context, constraints) {
        // On one row when it fits; in a large text the words after the
        // label go under it, at the right — nothing overflows.
        final after = [
          if (middle != null) 8 + _width(context, middle!, middleStyle),
          if (right != null) 10 + _width(context, right!, rightStyle),
        ].fold<double>(0, (a, b) => a + b);
        final lead = leading == null ? 0 : 18;
        final oneRow = action != null || lead + _width(context, label, labelStyle) + after <= constraints.maxWidth;
        final words = [
          if (middle != null) Padding(padding: EdgeInsets.only(left: oneRow ? 8 : 0), child: Text(middle!, style: middleStyle)),
          if (right != null)
            Padding(padding: EdgeInsets.only(left: oneRow ? 10 : 8), child: Text(right!, textAlign: TextAlign.right, style: rightStyle)),
        ];
        final top = Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 8)],
            Expanded(child: Text(label, style: labelStyle)),
            if (oneRow) ...words,
            ?action,
          ],
        );
        if (oneRow) return top;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            top,
            Padding(padding: EdgeInsets.only(left: lead.toDouble(), top: 2), child: Wrap(alignment: WrapAlignment.end, children: words)),
          ],
        );
      }),
    );
  }
}

/// The days of a month in a row: one dot per day noted, in its colour.
class StatsDotStrip extends StatelessWidget {
  final String? label;

  /// Each day's colour; null: not noted, outlined as the grid draws it.
  final List<Color?> dots;
  const StatsDotStrip({super.key, this.label, required this.dots});

  @override
  Widget build(BuildContext context) {
    final style = AppFonts.dot(fontSize: 11, color: AppColors.textMuted);
    // The month's margin: 40 pt, or as wide as « nov. » in a large text.
    var margin = 40.0;
    if (label != null) {
      var effective = DefaultTextStyle.of(context).style.merge(style);
      if (MediaQuery.boldTextOf(context)) effective = effective.merge(const TextStyle(fontWeight: FontWeight.bold));
      final painter = TextPainter(
        text: TextSpan(text: label, style: effective),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      margin = math.max(margin, painter.width.ceilToDouble() + 6);
      painter.dispose();
    }
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (label != null) SizedBox(width: margin, child: Text(label!, style: style)),
            Expanded(
              child: Wrap(
                spacing: 2.5,
                runSpacing: 3,
                children: [for (final c in dots) StatsDot(color: c, size: 7.5)],
              ),
            ),
          ],
        ),
      );
  }
}

/// A colour with its count, in a rounded frame (« ● Course 3 »).
class StatsChip extends StatelessWidget {
  final Color color;
  final String label;
  final int count;
  const StatsChip({super.key, required this.color, required this.label, required this.count});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(border: Border.all(color: AppColors.shellBorder), borderRadius: BorderRadius.circular(12)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatsDot(color: color, size: 9),
            const SizedBox(width: 6),
            // Wider than the row in a large text: it wraps inside its frame.
            Flexible(child: Text('$label $count', style: AppFonts.dot(fontSize: 13, color: AppColors.text))),
          ],
        ),
      );
}

/// What Premium adds, in the free view: a lock, its title in the tracker's
/// words, a muted line (its progress, or what it tells).
class StatsLockItem extends StatelessWidget {
  final String title;
  final String? sub;
  final bool last;
  const StatsLockItem({super.key, required this.title, this.sub, this.last = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.lock_outline, size: 15, color: AppColors.textMuted)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppFonts.dot(fontSize: 14, color: AppColors.text)),
                      if (sub != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(sub!, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (!last)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(height: 1, child: CustomPaint(painter: StatsDashedLine(color: AppColors.shellBorder))),
              ),
          ],
        ),
      );
}

/// A card's big figure, its words beside it (« 8 h 10 » « par nuit · sur 21
/// nuits »).
class StatsHero extends StatelessWidget {
  final String value;
  final String? side;
  const StatsHero({super.key, required this.value, this.side});

  @override
  Widget build(BuildContext context) {
    final big = AppFonts.dot(fontSize: 32, color: AppColors.text);
    final valueText = Text(value, style: big);
    if (side == null) return valueText;
    final sideText = Text(side!, style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted));
    return LayoutBuilder(builder: (context, box) {
      // Beside the value while there is room for a few words, under it else
      // (a long value, the largest text).
      final painter = TextPainter(
        text: TextSpan(text: value, style: big),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width;
      painter.dispose();
      if (width + 10 + 110 <= box.maxWidth) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [valueText, const SizedBox(width: 10), Expanded(child: sideText)],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [valueText, const SizedBox(height: 2), sideText],
      );
    });
  }
}

/// The levels from the lowest (left) to the highest, a cursor at the
/// average ([position], 0 the lowest's middle … 1 the highest's), the
/// lowest and highest labels under its ends.
class StatsGauge extends StatelessWidget {
  final List<Color> colors;
  final double? position;
  final String low, high;
  const StatsGauge({super.key, required this.colors, required this.position, required this.low, required this.high});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 18,
            child: LayoutBuilder(
              builder: (context, box) {
                final n = colors.length;
                const gap = 3.0;
                final w = n == 0 ? 0.0 : (box.maxWidth - gap * (n - 1)) / n;
                // The cursor at the average: 0 is the lowest level's middle.
                final x = position == null || n == 0 ? null : w / 2 + position!.clamp(0.0, 1.0) * (n - 1) * (w + gap);
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      top: 4,
                      bottom: 4,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < n; i++) ...[
                            if (i > 0) const SizedBox(width: gap),
                            Expanded(
                              child: DecoratedBox(decoration: BoxDecoration(color: colors[i], borderRadius: BorderRadius.circular(3))),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (x != null)
                      Positioned(
                        key: const Key('stats.gauge.cursor'),
                        left: x - 2,
                        top: 0,
                        bottom: 0,
                        child: Container(
                          width: 4,
                          decoration: BoxDecoration(color: AppColors.text, borderRadius: BorderRadius.circular(2)),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: Text(low, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted))),
              Text(high, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
            ],
          ),
        ],
      );
}
