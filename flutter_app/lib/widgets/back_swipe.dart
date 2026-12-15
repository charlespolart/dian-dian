import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/audio_service.dart';

/// iOS-style "swipe from the left edge to go back" for the app's own screen
/// stack (there is no Navigator route per screen). A pointer that lands in
/// the [edgeWidth] band and travels at least [minDistance] to the right,
/// more horizontally than vertically, calls [onBack], with the back button's
/// tic (`press`, which yields to a sound the back raises itself: a tracker
/// closing). Translucent: taps and the year swipes in the middle of the
/// screen are untouched.
class BackSwipe extends StatefulWidget {
  final Widget child;
  final VoidCallback? onBack;

  /// A pointer landing where this says true never goes back (the tracker's
  /// folded bar, which unfolds from the edge).
  final bool Function(Offset global)? excludes;

  static const double edgeWidth = 24;
  static const double minDistance = 60;

  const BackSwipe({super.key, required this.child, required this.onBack, this.excludes});

  @override
  State<BackSwipe> createState() => _BackSwipeState();
}

class _BackSwipeState extends State<BackSwipe> {
  Offset? _start;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        _start = e.localPosition.dx <= BackSwipe.edgeWidth && !(widget.excludes?.call(e.position) ?? false) ? e.localPosition : null;
      },
      onPointerCancel: (_) => _start = null,
      onPointerUp: (e) {
        final start = _start;
        _start = null;
        if (start == null) return;
        final dx = e.localPosition.dx - start.dx;
        final dy = (e.localPosition.dy - start.dy).abs();
        final onBack = widget.onBack;
        if (onBack == null || dx < BackSwipe.minDistance || dx <= dy) return;
        context.read<AudioService?>()?.play(SoundCue.press);
        onBack();
      },
      child: widget.child,
    );
  }
}
