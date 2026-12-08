import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/widgets/back_swipe.dart';

void main() {
  Future<int> swipe(WidgetTester tester, {bool Function(Offset global)? excludes}) async {
    var backs = 0;
    await tester.pumpWidget(BackSwipe(onBack: () => backs++, excludes: excludes, child: const SizedBox.expand()));
    final g = await tester.startGesture(const Offset(20, 300));
    await g.moveBy(const Offset(80, 0));
    await g.up();
    return backs;
  }

  testWidgets('from the edge, a swipe right goes back', (tester) async {
    expect(await swipe(tester), 1);
  });

  testWidgets('a pointer landing where excludes says no never goes back', (tester) async {
    expect(await swipe(tester, excludes: (p) => p.dx < 40), 0);
    expect(await swipe(tester, excludes: (p) => p.dx > 400), 1, reason: 'elsewhere it still does');
  });
}
