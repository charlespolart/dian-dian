import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/widgets/bottom_row.dart';
import 'package:dian_dian/widgets/undo_delete_bar.dart';

void main() {
  Future<double> rowBottom(WidgetTester tester, double systemBar) async {
    late BuildContext context;
    await tester.pumpWidget(MediaQuery(
      data: MediaQueryData(viewPadding: EdgeInsets.only(bottom: systemBar)),
      child: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      }),
    ));
    return BottomRow.bottom(context);
  }

  // Charles, 2026-12-10, on his iPhone (34 of home indicator): the + button
  // sat 16 above the system bar, « pas assez en bas ».
  testWidgets('the + button sits 4 above the system bar', (tester) async {
    expect(await rowBottom(tester, 34), 38);
    expect(await rowBottom(tester, 48), 52);
  });

  testWidgets('on a screen without a system bar, it keeps 16 from the edge', (tester) async {
    expect(await rowBottom(tester, 0), 16);
    expect(await rowBottom(tester, 8), 16);
  });

  testWidgets('the undo bar ends left of the + button', (tester) async {
    expect(UndoDeleteBar.rightInset, greaterThanOrEqualTo(BottomRow.right + BottomRow.button + 8));
  });

  // The list's bottom right: the + button, and the undo bar beside it for 8
  // seconds after a deletion (the shell's Stack, lib/main.dart).
  Future<({Finder plus, Finder bar, List<String> taps})> pumpRow(WidgetTester tester, {double systemBar = 34, double side = 0}) async {
    SharedPreferences.setMockInitialValues({});
    final lang = LanguageProvider();
    final taps = <String>[];
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.viewPadding = FakeViewPadding(bottom: systemBar * 3, right: side * 3);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: lang,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Stack(children: [
            Positioned.fill(child: GestureDetector(onTap: () => taps.add('list'), child: const ColoredBox(color: Colors.white))),
            Positioned(
              right: BottomRow.end(context),
              bottom: BottomRow.bottom(context),
              child: const SizedBox(key: ValueKey('plus'), width: BottomRow.button, height: BottomRow.button),
            ),
            BesidePlus(
              child: UndoDeleteBar(pageName: 'lol', onUndo: () => taps.add('undo'), duration: const Duration(seconds: 8)),
            ),
          ]),
        ),
      ),
    ));
    await tester.pump();
    return (plus: find.byKey(const ValueKey('plus')), bar: find.byType(UndoDeleteBar), taps: taps);
  }

  testWidgets('the undo bar is centred on the + button, from the left margin to left of it', (tester) async {
    for (final systemBar in [34.0, 0.0, 48.0]) {
      final row = await pumpRow(tester, systemBar: systemBar);
      final bar = tester.getRect(row.bar);
      final plus = tester.getRect(row.plus);
      expect(bar.center.dy, closeTo(plus.center.dy, 0.01), reason: 'system bar $systemBar');
      expect(bar.left, 16, reason: 'system bar $systemBar');
      expect(bar.right, lessThanOrEqualTo(plus.left - 8), reason: 'system bar $systemBar');
    }
  });

  // The iPhone Duo folded keeps a column of 84 on the right (its camera, the
  // time): the + button keeps its 16 from it, the undo bar ends left of it.
  testWidgets('beside a column the system keeps on the right, the + button and the undo bar stay out of it', (tester) async {
    final row = await pumpRow(tester, side: 84);
    final bar = tester.getRect(row.bar);
    final plus = tester.getRect(row.plus);
    expect(plus.right, 393 - 84 - 16);
    expect(bar.right, lessThanOrEqualTo(plus.left - 8));
    expect(bar.center.dy, closeTo(plus.center.dy, 0.01));
  });

  testWidgets('its Undo button takes the tap, and the list around it still gets its taps', (tester) async {
    final row = await pumpRow(tester);
    await tester.tap(find.text('Undo'));
    expect(row.taps, ['undo']);
    final bar = tester.getRect(row.bar);
    // Above the bar, inside the band that centres it: the list's.
    await tester.tapAt(Offset(bar.center.dx, bar.top - 6));
    expect(row.taps, ['undo', 'list']);
  });
}
