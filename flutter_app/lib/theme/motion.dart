import 'package:flutter/widgets.dart';

/// The app's one timing rule. Every animation reads its duration through
/// [of], which is zero when the system asks for reduced motion (iOS "Reduce
/// Motion", Android animator scale 0). An entrance always lasts longer than
/// its exit; what arrives decelerates ([enter]), what leaves accelerates
/// ([exit]). Tune here and nowhere else: the first on-device pass (2026-10-22)
/// found the initial values (90 / 160 / 220 / 280 / 320 ms) too quick to see.
class AppMotion {
  AppMotion._();

  /// A button under the finger.
  static const press = Duration(milliseconds: 120);
  /// A dialog leaving, short fades.
  static const quick = Duration(milliseconds: 200);
  /// A dialog arriving, a year change, the list's cascade.
  static const base = Duration(milliseconds: 300);
  /// The dot that fills in.
  static const pop = Duration(milliseconds: 360);
  /// Opening and closing a tracker.
  static const screen = Duration(milliseconds: 420);
  /// Between two groups that enter one after the other (the tracker's
  /// reveal): a couple of frames, felt as one sweep, never as steps.
  static const stagger = Duration(milliseconds: 30);
  /// Where, in the open morph, the real tracker takes over from the layer
  /// (its dots have landed within a few px); the tracker's reveal starts
  /// there. The close morph hands over at 1 − this.
  static const morphHandover = 0.85;

  /// An inspection aid, 1 in normal use: raise it on a debug build to
  /// stretch the tracker open / close morph so every phase can be watched
  /// (8 → about 3.4 s). Never ship it above 1.
  static double debugMorphSlowdown = 1;

  /// The zoom (chantier 7): the path between two levels played alone (the
  /// selector, a month's letter), [AppMotion.morph]'s curve.
  static const zoomPath = Duration(milliseconds: 440);
  /// Each of the two steps when the selector jumps two levels: accelerating
  /// to the month, then decelerating to the week (or the year).
  static const zoomStep = Duration(milliseconds: 320);
  /// A pinch let go: the view finishes (or comes back) from where it is, in
  /// 120 ms plus 280 ms for the whole path ([remaining] in [0, 1]).
  static Duration zoomRelease(double remaining) => Duration(microseconds: ((120 + 280 * remaining.clamp(0.0, 1.0)) * 1000).round());
  /// A page let go past its threshold, or the bar let go past its own: it
  /// finishes in 120 ms plus 220 ms for the whole way left.
  static Duration pageSettle(double remaining) => Duration(microseconds: ((120 + 220 * remaining.clamp(0.0, 1.0)) * 1000).round());
  /// A page or the bar let go short: back where it was.
  static const pageBack = Duration(milliseconds: 200);
  /// How long « C'est déjà toute l'année » stays after the fingers leave
  /// (a message, not a motion: never zero).
  static const hintLinger = Duration(milliseconds: 1300);

  static const Curve enter = Curves.easeOutCubic;
  /// The shared-element morph: symmetrical, reads as a transformation.
  static const Curve morph = Curves.easeInOutCubic;
  static const Curve exit = Curves.easeInCubic;

  /// Android's "animator duration scale 0" arrives as `disableAnimations`;
  /// iOS "Reduce Motion" arrives as the platform's `reduceMotion` flag, which
  /// Flutter deliberately keeps out of MediaQuery. Both mean the same here.
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) || View.of(context).platformDispatcher.accessibilityFeatures.reduceMotion;

  /// [d], or zero under reduced motion.
  static Duration of(BuildContext context, Duration d) => reduced(context) ? Duration.zero : d;
}
