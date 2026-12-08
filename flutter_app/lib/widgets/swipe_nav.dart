import 'package:flutter/material.dart';

/// A navigation row with left/right arrows and a center label.
/// Supports both tap on arrows and horizontal swipe.
class SwipeNav extends StatefulWidget {
  final Widget center;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final double arrowSize;
  final Color? arrowColor;
  final EdgeInsets arrowPadding;

  /// After [onPrev] or [onNext] when a swipe did it, not an arrow (the tips'
  /// `editor.date_swipe`, chantier 8).
  final VoidCallback? onSwiped;

  /// What a screen reader says of each arrow (null: its glyph).
  final String? prevLabel;
  final String? nextLabel;

  const SwipeNav({
    super.key,
    required this.center,
    required this.onPrev,
    required this.onNext,
    this.arrowSize = 16,
    this.arrowColor,
    this.arrowPadding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.onSwiped,
    this.prevLabel,
    this.nextLabel,
  });

  @override
  State<SwipeNav> createState() => _SwipeNavState();
}

class _SwipeNavState extends State<SwipeNav> {
  Offset? _downPos;
  bool _handled = false;

  Widget _arrow(String glyph, VoidCallback go, String? label) {
    final arrow = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _handled = true;
        go();
      },
      child: Padding(
        padding: widget.arrowPadding,
        child: Text(glyph, style: TextStyle(fontSize: widget.arrowSize, color: widget.arrowColor)),
      ),
    );
    // A label replaces the glyph's; the tap is the Semantics' own then.
    return label == null ? arrow : Semantics(button: true, label: label, onTap: go, excludeSemantics: true, child: arrow);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        _downPos = e.localPosition;
        _handled = false;
      },
      onPointerUp: (e) {
        if (_downPos == null || _handled) return;
        final dx = e.localPosition.dx - _downPos!.dx;
        final dy = (e.localPosition.dy - _downPos!.dy).abs();
        _downPos = null;

        // Horizontal swipe
        if (dx.abs() > 40 && dx.abs() > dy) {
          if (dx < 0) {
            widget.onNext();
          } else {
            widget.onPrev();
          }
          widget.onSwiped?.call();
        }
      },
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _arrow('<', widget.onPrev, widget.prevLabel),
          widget.center,
          _arrow('>', widget.onNext, widget.nextLabel),
        ],
      ),
    );
  }
}
