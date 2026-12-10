import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/widgets/cell_editor_dialog.dart';

// Seen on the simulator (device check-list, 2026-12-10): a day's window left
// open in the app, the day coloured « Joie » from the home screen's widget —
// back in the app the window still said « Calme ». The window follows its
// day when it changes elsewhere (the widget, another phone), but never
// under someone typing.

const calme = '#8CE99A';
const joie = '#FFD43B';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Map<String, Map<int, YearCells>> copy(String? color, {String? comment}) => {
        'p0': {
          2026: YearCells.fromList('p0', 2026, [
            if (color != null) CellModel(pageId: 'p0', year: 2026, month: 12, day: 10, color: color, comment: comment, updatedAt: ''),
          ]),
        },
      };

  Future<CellsProvider> open(WidgetTester tester, {String? color = calme, String? comment = 'ok'}) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final legends = LegendsProvider(audio: AudioService.silent())
      ..applyBootstrap({
        'p0': [
          {'id': 'l0', 'pageId': 'p0', 'color': joie, 'label': 'Joie', 'position': 0, 'createdAt': ''},
          {'id': 'l1', 'pageId': 'p0', 'color': calme, 'label': 'Calme', 'position': 1, 'createdAt': ''},
        ],
      })
      ..setPageId('p0');
    final cells = CellsProvider(audio: AudioService.silent())
      ..applyCopy(copy(color, comment: comment))
      ..setContext(pageId: 'p0', year: 2026);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: legends),
        ChangeNotifierProvider.value(value: cells),
      ],
      child: const MaterialApp(home: Scaffold(body: CellEditorDialog(month: 12, day: 10, year: 2026))),
    ));
    await tester.pump();
    return cells;
  }

  testWidgets('the day coloured elsewhere while the window is open: the window shows the new colour', (tester) async {
    final cells = await open(tester);
    expect(find.text('Calme'), findsOneWidget);
    cells.applyCopy(copy(joie, comment: 'ok'));
    await tester.pump();
    expect(find.text('Joie'), findsOneWidget);
    expect(find.text('Calme'), findsNothing);
    expect(find.text('ok'), findsOneWidget, reason: 'the comment kept');
  });

  testWidgets('an empty day coloured elsewhere: the window turns to that colour', (tester) async {
    final cells = await open(tester, color: null, comment: null);
    expect(find.text('Joie'), findsOneWidget, reason: 'the colour rows');
    expect(find.text('Calme'), findsOneWidget);
    cells.applyCopy(copy(calme));
    await tester.pump();
    expect(find.text('Calme'), findsOneWidget);
    expect(find.text('Joie'), findsNothing, reason: 'no colour rows any more: the day as it is');
  });

  testWidgets('the day emptied elsewhere: the window offers the colours again', (tester) async {
    final cells = await open(tester);
    cells.applyCopy(copy(null));
    await tester.pump();
    expect(find.text('Joie'), findsOneWidget);
    expect(find.text('Calme'), findsOneWidget);
    expect(find.text('ok'), findsNothing);
  });

  testWidgets('someone typing a comment: a change elsewhere never takes their text', (tester) async {
    final cells = await open(tester);
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'ok, then a walk');
    cells.applyCopy(copy(joie, comment: 'ok'));
    await tester.pump();
    expect(find.text('ok, then a walk'), findsOneWidget);
  });

  testWidgets('an empty day being filled in (a colour picked, a comment typed): a change elsewhere never takes them (review)', (tester) async {
    final cells = await open(tester, color: null, comment: null);
    await tester.tap(find.text('Calme'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'mal dormi');
    cells.applyCopy(copy(joie));
    await tester.pump();
    expect(find.text('mal dormi'), findsOneWidget, reason: 'their text kept');
    expect(find.text('Calme'), findsOneWidget, reason: 'the colour rows still there, theirs still picked');
    expect(find.text('Joie'), findsOneWidget);
  });

  testWidgets('an empty day only looked at (nothing picked, nothing typed): it follows the change', (tester) async {
    final cells = await open(tester, color: null, comment: null);
    cells.applyCopy(copy(joie));
    await tester.pump();
    expect(find.text('Calme'), findsNothing, reason: 'no colour rows any more: the day as it is');
  });

  testWidgets('…and once they cancel their typing, the day as it is now: the colour changed meanwhile', (tester) async {
    final cells = await open(tester);
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'ok, then a walk');
    cells.applyCopy(copy(joie, comment: 'ok'));
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(find.text('Joie'), findsOneWidget);
    expect(find.text('Calme'), findsNothing);
    expect(find.text('ok'), findsOneWidget);
  });
}
