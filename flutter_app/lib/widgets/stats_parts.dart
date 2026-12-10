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
  bool shouldRepaint(StatsDashedBorder old) => old.color != color || old.radius != radius || old.dash != dash || old.gap != gap || old.width != width;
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
              decoration: BoxDecoration(color: AppColors.shell, border: Border.all(color: AppColors.shellBorder), borderRadius: BorderRadius.circular(8)),
              child: label,
            ),
    );
  }
}
