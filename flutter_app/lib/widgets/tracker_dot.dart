import 'package:flutter/material.dart';

import '../models/legend_model.dart';
import '../theme/app_theme.dart';
import 'tracker_setting_choices.dart';

/// The colour that stands for a tracker beside its name (the reminders'
/// prompt, Réglages › Rappels): its legend's second colour by position, as
/// the mockups of 2026-11-24 draw them (Sommeil's « 8 h », Humeur's
/// « Super » — the first is often the palest); its only one when it has
/// one; none without a legend.
String? trackerDotColor(List<LegendModel> legends) {
  if (legends.isEmpty) return null;
  final sorted = [...legends]..sort((a, b) => a.position.compareTo(b.position));
  return sorted[sorted.length >= 2 ? 1 : 0].color;
}

/// A tracker's dot, [color] as #RRGGBB; without one, an empty ring.
class TrackerDot extends StatelessWidget {
  final String? color;
  final double size;
  const TrackerDot({super.key, required this.color, this.size = 12});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color == null ? null : LegendPreview.colorOf(color!),
          border: color == null ? Border.all(color: AppColors.dotBorder, width: 1.5) : null,
        ),
      );
}
