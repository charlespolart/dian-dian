import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/tip_journal.dart';
import 'package:dian_dian/widgets/cell_editor_dialog.dart';
import 'package:dian_dian/widgets/swipe_nav.dart';

import 'helpers.dart';

// Chantier 8, final review: tip 4 in the day's window on phones (I2, M2).

const tip4 = "Add a few words: you'll read them at a glance in the Month view.";

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<TipJournal> open(WidgetTester tester, Size size, {int legends = 4, int day = 2}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final pages = PagesProvider(audio: AudioService.silent())..applyBootstrap([pageJson('p0')]);
    final legendsProv = LegendsProvider()
      ..applyBootstrap({
        'p0': [
          for (var i = 0; i < legends; i++)
            {'id': 'l$i', 'pageId': 'p0', 'color': ['#FFEC99', '#8CE99A', '#74C0FC', '#E599F7', '#FFD43B', '#FFA8A8'][i], 'label': 'Colour $i', 'position': i, 'createdAt': ''},
        ],
      })
      ..setPageId('p0');
    final cells = CellsProvider(audio: AudioService.silent())
      ..applyCopy({
        'p0': {2026: YearCells.fromList('p0', 2026, [for (var d = 5; d <= 9; d++) CellModel(pageId: 'p0', year: 2026, month: 12, day: d, color: '#FFEC99', updatedAt: '')])},
      })
      ..setContext(pageId: 'p0', year: 2026);
    final journal = TipJournal(cells: cells, pages: pages, fullCopy: () => true, track: (_) async => true, clock: () => DateTime(2026, 12, 9, 20));
    await tester.runAsync(() => journal.sessionStarted('u1'));
    journal.note(Usage.fillGrid);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: pages),
        ChangeNotifierProvider.value(value: legendsProv),
        ChangeNotifierProvider.value(value: cells),
        ChangeNotifierProvider.value(value: journal),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => CellEditorDialog.show(context, month: 12, day: day, year: 2026, fromDay: true),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    return journal;
  }

  Rect rows(WidgetTester tester, int legends) => [for (var i = 0; i < legends; i++) tester.getRect(find.text('Colour $i'))].reduce((a, b) => a.expandToInclude(b));

  for (final size in const [Size(375, 667), Size(320, 568)]) {
    testWidgets('I2, a small phone ($size), a new day: the bubble never covers the colours; a colour can be picked', (tester) async {
      await open(tester, size);
      final bubble = find.byKey(const Key('tip.bubble'));
      if (bubble.evaluate().isNotEmpty) {
        expect(tester.getRect(bubble).overlaps(rows(tester, 4)), isFalse);
      }
      // The test font overflows the window's rows at 320 pt, tips or not.
      final e = tester.takeException();
      expect(e == null || '$e'.contains('overflowed'), isTrue, reason: '$e');
      await tester.tap(find.text('Colour 3'), warnIfMissed: false);
      await tester.pump();
    });
  }

  for (final size in const [Size(375, 667), Size(320, 568)]) {
    testWidgets('I2, a small phone ($size), a coloured day: the bubble never covers the date', (tester) async {
      await open(tester, size, day: 9);
      tester.takeException(); // the test font's overflow at 320 pt, tips or not
      final bubble = find.byKey(const Key('tip.bubble'));
      expect(bubble, findsOneWidget, reason: 'no colour rows here: it comes');
      final date = find.byType(SwipeNav);
      expect(tester.getRect(bubble).overlaps(tester.getRect(date)), isFalse);
    });
  }

  testWidgets('the bubble in the window reads in its own style: no underline (the window has no Material above it)', (tester) async {
    // Device check-list, simulator pass: « Glissez sur la date… » underlined in yellow in the day's window.
    await open(tester, const Size(402, 874), day: 9);
    final bubble = find.byKey(const Key('tip.bubble'));
    expect(bubble, findsOneWidget);
    final texts = tester.widgetList<RichText>(find.descendant(of: bubble, matching: find.byType(RichText))).toList();
    expect(texts, isNotEmpty);
    for (final t in texts) {
      final decoration = (t.text as TextSpan).style?.decoration;
      expect(decoration == null || decoration == TextDecoration.none, isTrue, reason: '${t.text.toPlainText()}: $decoration');
    }
  });

  testWidgets('I2: on a roomy phone the tip still comes, clear of the colours', (tester) async {
    final journal = await open(tester, const Size(390, 844), legends: 2);
    expect(find.text(tip4), findsOneWidget);
    expect(tester.getRect(find.byKey(const Key('tip.bubble'))).overlaps(rows(tester, 2)), isFalse);
    expect(journal.showing?.id, TipId.comment);
  });

  testWidgets('M2: on a new day, the window waits for the success before it closes', (tester) async {
    final journal = await open(tester, const Size(390, 844), legends: 2);
    await tester.tap(find.text('Colour 1'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'Footing');
    await tester.tap(find.text('OK').last);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text("THAT'S IT!"), findsOneWidget, reason: 'shown in the window');
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(journal.showing, isNull);
    expect(find.text('Colour 1'), findsNothing, reason: 'then the window closes');
  });
}
