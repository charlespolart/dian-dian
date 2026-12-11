import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// The row pinned at the bottom of the list: the + button at the right and,
/// for a few seconds after a deletion, the undo bar beside it.
///
/// Charles, 2026-12-10, on his iPhone: the + button sat 16 above the system
/// bar, « pas assez en bas », and the undo bar, taller and 24 above it, did
/// not line up with it. The + button now sits 4 above the system bar and the
/// bar is centred on it.
class BottomRow {
  BottomRow._();

  /// The + button's size, and its distance from the right edge.
  static const double button = 48;
  static const double right = 16;

  /// The + button's right: 16 from the right edge, or from what the system
  /// keeps on that side (the iPhone Duo folded: a column for its camera and
  /// the time; 0 on a phone held upright).
  static double end(BuildContext context) => right + MediaQuery.viewPaddingOf(context).right;

  /// The + button's bottom: 4 above the system bar (an iPhone's home
  /// indicator, Android's gesture bar or buttons), and never less than 16
  /// from the edge of a screen that has none.
  static double bottom(BuildContext context) => math.max(MediaQuery.viewPaddingOf(context).bottom + 4, 16);

  /// The line through the + button's centre, measured from the screen's
  /// bottom edge.
  static double centre(BuildContext context) => bottom(context) + button / 2;
}

/// Puts [child] in the bottom row, from the left margin to left of the +
/// button, centred on the + button's centre line whatever its height. A
/// child of the shell's Stack.
class BesidePlus extends StatelessWidget {
  final Widget child;

  /// Where its right edge stops: left of the + button, with 8 between.
  static const double rightInset = BottomRow.right + BottomRow.button + 8;

  /// The same, from the screen's right edge, past what the system keeps on
  /// that side ([BottomRow.end]).
  static double rightOf(BuildContext context) => rightInset + MediaQuery.viewPaddingOf(context).right;

  const BesidePlus({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    // A band twice as high as the centre line, from the screen's bottom edge:
    // its middle is the + button's centre. Align only takes the taps that land
    // on [child]; the rest of the band goes to the list underneath.
    return Positioned(
      left: 16 + MediaQuery.viewPaddingOf(context).left,
      right: rightOf(context),
      bottom: 0,
      height: BottomRow.centre(context) * 2,
      child: Align(child: child),
    );
  }
}
