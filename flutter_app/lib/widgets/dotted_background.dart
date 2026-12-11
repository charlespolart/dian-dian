import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class DottedBackground extends StatelessWidget {
  final Widget child;

  const DottedBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DottedPainter(),
      child: child,
    );
  }
}

/// A full screen pushed over the app (`Navigator.push`): it covers the
/// home's paper, so it brings its own — every full screen is the dotted
/// paper, the list, the tracker and the settings as the screens over them;
/// only windows (dialogs) are plain (2.0.0, Charles: « pk y a 2 types de
/// pages ? »). The paper fills the screen, so its grid lies on the home's.
class PaperPage extends StatelessWidget {
  final Widget body;

  const PaperPage({super.key, required this.body});

  @override
  Widget build(BuildContext context) {
    // Around the Scaffold, as the home's: the route makes it the whole screen,
    // whatever size its body takes (a body sized to its content kept the paper
    // to that size); the Scaffold transparent over it, its body laid out as before.
    return DottedBackground(
      child: Scaffold(backgroundColor: Colors.transparent, body: body),
    );
  }
}

class _DottedPainter extends CustomPainter {
  // The mockups' grid (a small dot every 16 pt), lighter than the old paper
  // (24 / 2) so text laid on it reads easily, its dots in the theme's own
  // colour (AppColors.bgDot), not the mockups' — Charles, 2026-12-11.
  static const double _spacing = 16.0;
  static const double _radius = 1.4;

  @override
  void paint(Canvas canvas, Size size) {
    // Background fill
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = AppColors.bg,
    );

    // Dots — a dot at the centre of the screen and the grid growing from it,
    // so margins are equal on both sides and the native launch screens, which
    // draw the same grid centred the same way, hand over without a jump.
    final dotPaint = Paint()..color = AppColors.bgDot;
    final cx = size.width / 2;
    final cy = size.height / 2;
    final cols = (cx / _spacing).floor();
    final rows = (cy / _spacing).floor();

    for (int c = -cols; c <= cols; c++) {
      final x = cx + c * _spacing;
      for (int r = -rows; r <= rows; r++) {
        final y = cy + r * _spacing;
        canvas.drawCircle(Offset(x, y), _radius, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
