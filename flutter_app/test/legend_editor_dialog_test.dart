import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/legend_editor_dialog.dart';
import 'package:dian_dian/widgets/press_scale.dart';

import 'helpers.dart';

class Harness {
  final sink = RecordingSink();
  late final LegendsProvider legends;
  late final CellsProvider cells;
  late final Widget widget;

  Harness({AudioService? audio}) {
    legends = LegendsProvider(audio: AudioService.silent(), sink: sink)
      ..applyBootstrap({
        'p': [legendJson('l1', 'p', '#FFEC99', 0, label: 'Great'), legendJson('l2', 'p', '#FFD43B', 1, label: 'Good')],
      })
      ..setPageId('p');
    cells = CellsProvider(audio: AudioService.silent(), sink: sink)
      ..applyBootstrap(2026, {'p': [[1, 1, '#FFEC99']]})
      ..setContext(pageId: 'p', year: 2026);
    widget = MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: legends),
        ChangeNotifierProvider.value(value: cells),
        if (audio != null) ChangeNotifierProvider<AudioService>.value(value: audio),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => LegendEditorDialog.show(context, pageId: 'p'),
            child: const Text('open'),
          ),
        ),
      ),
    );
  }

}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<Harness> open(WidgetTester tester) async {
    final h = Harness();
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return h;
  }

  testWidgets('the list has no inline label editing: one field only, the add field', (tester) async {
    await open(tester);
    expect(find.text('Great'), findsOneWidget);
    expect(find.text('Good'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byKey(const Key('legend.editLabel')), findsNothing);
  });

  testWidgets('« Back » closing the legend is a finger\'s target, not the height of its words (simulator pass)', (tester) async {
    await open(tester);
    expect(tester.getSize(find.ancestor(of: find.text('Back'), matching: find.byType(PressScale)).first).height, greaterThanOrEqualTo(44));
  });

  testWidgets('every legend row carries a small pencil: a hint that the row opens its editor', (tester) async {
    await open(tester);
    expect(find.byIcon(Icons.edit), findsNWidgets(2), reason: 'one per legend, Great and Good');
    final pencil = tester.widget<Icon>(find.byIcon(Icons.edit).first);
    expect(pencil.size, 12);
  });

  testWidgets('tapping a legend shows only its label field and the picker', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('legend.editLabel'));
    expect(field, findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, 'Great');
    expect(find.byType(TextField), findsOneWidget, reason: 'the add field is gone');
    expect(find.text('Good'), findsNothing, reason: 'the list is gone');
    expect(find.text('Pick a color'), findsOneWidget);
    expect(h.sink.changes, isEmpty);
  });

  testWidgets('a palette tap recolors the legend and its cells, staying in the editor', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('palette.0,3')));
    await tester.pumpAndSettle();
    expect(h.sink.log, [['legend.update', {'id': 'l1', 'color': '#E6F4EA'}]], reason: 'one change: the copy recolours the days with it');
    expect(h.legends.legendsFor('p').first.color, '#E6F4EA');
    expect(h.cells.getCell(1, 1)!.color, '#E6F4EA');
    expect(find.byKey(const Key('legend.editLabel')), findsOneWidget, reason: 'still editing');
  });

  testWidgets('OK saves the new label and returns to the list', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('legend.editLabel')), 'Superb');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(h.sink.log, [['legend.update', {'id': 'l1', 'label': 'Superb'}]]);
    expect(find.text('Superb'), findsOneWidget);
    expect(find.text('Good'), findsOneWidget, reason: 'back on the list');
    expect(find.byKey(const Key('legend.editLabel')), findsNothing);
  });

  testWidgets('OK with an unchanged or blank label sends nothing', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('legend.editLabel')), '   ');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(h.sink.changes, isEmpty);
    expect(find.text('Great'), findsOneWidget, reason: 'label kept');
  });

  testWidgets('the handle and the cross do not open the editor', (tester) async {
    await open(tester);
    await tester.tap(find.byIcon(Icons.drag_handle).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('legend.editLabel')), findsNothing, reason: 'handle: nothing');
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('legend.editLabel')), findsNothing, reason: 'cross: delete, not edit');
    expect(find.text('Delete'), findsWidgets, reason: 'the delete confirmation is up');
  });

  testWidgets('deleting a legend takes its dots with it, as its confirmation says (simulator pass)', (tester) async {
    final h = await open(tester);
    h.cells.setContext(pageId: 'p', year: 2025);
    h.cells.applyBootstrap(2025, {'p': [[6, 6, '#FFEC99']]});
    h.cells.setContext(pageId: 'p', year: 2026);
    await h.cells.setCell(1, 2, '#FFD43B');
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(find.text('Delete this legend and all associated dots?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(h.cells.getCell(1, 1), isNull, reason: "Great's dot");
    expect(h.cells.cellsFor('p', 2025)?.get(6, 6), isNull, reason: 'every year');
    expect(h.cells.getCell(1, 2)?.color, '#FFD43B', reason: "Good's dot stays");
    expect(h.sink.changes.where((c) => c.$1 == 'cell.clear'), isEmpty, reason: 'the legend deleted is the one change');
  });

  testWidgets('dragging the handle reorders at once, no long press needed', (tester) async {
    await open(tester);
    final handle = tester.getCenter(find.byIcon(Icons.drag_handle).first);
    final gesture = await tester.startGesture(handle);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(find.text('Great'), findsNWidgets(2), reason: 'a copy of the row follows the finger');
    expect(
      tester.widget<Opacity>(find.ancestor(of: find.text('Great'), matching: find.byType(Opacity)).first).opacity,
      0.3,
      reason: 'the row left behind is the ghost',
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Great'), findsOneWidget);
    expect(find.byKey(const Key('legend.editLabel')), findsNothing);
  });

  testWidgets('the whole handle box drags, not only the icon', (tester) async {
    await open(tester);
    final iconRect = tester.getRect(find.byIcon(Icons.drag_handle).first);
    // 8 px left of the icon: inside the handle padding, outside the icon.
    final gesture = await tester.startGesture(Offset(iconRect.left - 8, iconRect.center.dy));
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(find.text('Great'), findsNWidgets(2), reason: 'drag started from the padding');
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('dropping the handle on another legend reorders (one legends.reorder with the new ids)', (tester) async {
    final h = await open(tester);
    final handle = tester.getCenter(find.byIcon(Icons.drag_handle).first);
    final target = tester.getCenter(find.text('Good'));
    final gesture = await tester.startGesture(handle);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveTo(target);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(h.sink.log, [['legends.reorder', {'pageId': 'p', 'ids': ['l2', 'l1']}]]);
  });

  testWidgets('a handle drag dropped back where it started leaves the row normal, not greyed', (tester) async {
    await open(tester);
    double opacityOf(String label) =>
        tester.widget<Opacity>(find.ancestor(of: find.text(label), matching: find.byType(Opacity)).first).opacity;
    final handle = tester.getCenter(find.byIcon(Icons.drag_handle).at(1)); // "Good"
    final gesture = await tester.startGesture(handle);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    await gesture.moveBy(const Offset(0, -30));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('Good'), findsOneWidget);
    expect(opacityOf('Good'), 1.0, reason: 'the ghost style must go away when the drag ends');
  });

  testWidgets('tapping a palette swatch plays select', (tester) async {
    final rec = await recordingAudio();
    final h = Harness(audio: rec.service);
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('palette.0,3')));
    await tester.pump();
    expect(rec.players.played, [SoundCue.dialogOpen, SoundCue.select]);
  });

  testWidgets('reordering legends by drag plays dragPick, dragHover and dragDrop', (tester) async {
    final rec = await recordingAudio();
    final h = Harness(audio: rec.service);
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final handle = find.byType(Draggable<int>).first;
    final target = tester.getCenter(find.text('Good'));
    await tester.drag(handle, target - tester.getCenter(handle));
    await tester.pumpAndSettle();
    final played = rec.players.played.skip(1).toList(); // after dialogOpen
    expect(played.first, SoundCue.dragPick);
    expect(played, contains(SoundCue.dragHover));
    expect(played.last, SoundCue.dragDrop);
  });

  // --- Chantier 5, lot 1, task 7: the order of the colours -----------------

  group('the order of the colours', () {
    Future<OrderHarness> openOrder(WidgetTester tester, {Map<String, dynamic> page = const {}, List<Map<String, dynamic>>? legends, bool verifyOrder = false, Language? language, bool days = true, String title = 'Mood'}) async {
      final h = OrderHarness(page: page, legends: legends, verifyOrder: verifyOrder, language: language, days: days, title: title);
      await tester.pumpWidget(h.widget);
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return h;
    }

    const answer = 'You can change this anytime in the tracker\'s settings.';

    testWidgets('two colours never ordered: the card under the list asks how they go', (tester) async {
      final h = await openOrder(tester);
      expect(find.text('Great, Good: these colors go…'), findsOneWidget);
      // The card says first that it is for the stats, as the Stats page's
      // question does (Charles, 2026-12-10: « on comprend pas que c'est un
      // settings qui influe les stats »), then each answer what it changes.
      expect(find.text('For accurate stats'), findsOneWidget);
      expect(tester.getTopLeft(find.text('For accurate stats')).dy, lessThan(tester.getTopLeft(find.text('Great, Good: these colors go…')).dy));
      expect(find.text('like Heavy → Medium → Light\nStats: level and trend'), findsOneWidget);
      expect(find.text('like Running, Weights, Yoga\nStats: how often each'), findsOneWidget);
      expect(find.text(answer), findsOneWidget);
      await tester.tap(find.text('Different kinds'));
      await tester.pumpAndSettle();
      expect(h.sink.log, [['page.settings', {'id': 'p', 'scale': false}]]);
      expect(h.events, ['tracker.order_answered.kinds']);
      expect(find.text('Great, Good: these colors go…'), findsNothing, reason: 'answered for good');
      expect(find.text('TOP'), findsNothing, reason: 'kinds: no scale markers');
      expect(find.textContaining('Check the order'), findsNothing);
    });

    testWidgets('one colour, or the order answered: no card', (tester) async {
      await openOrder(tester, legends: [legendJson('l1', 'p', '#FFEC99', 0, label: 'Great')]);
      expect(find.textContaining('these colors go'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await openOrder(tester, page: {'scale': false});
      expect(find.textContaining('these colors go'), findsNothing);
    });

    testWidgets('« From more to less » on a tracker with days: the markers, and the line asking to check the order', (tester) async {
      final h = await openOrder(tester);
      await tester.tap(find.text('From more to less'));
      await tester.pumpAndSettle();
      expect(h.sink.log, [['page.settings', {'id': 'p', 'scale': true}]]);
      expect(h.events, ['tracker.order_answered.scale']);
      expect(find.text('Check the order: the highest level at the top. Closing the legend means it\'s right.'), findsOneWidget);
      expect(find.text('TOP'), findsOneWidget);
      expect(find.text('BOTTOM'), findsOneWidget);
      expect(find.text('Reverse the order'), findsOneWidget);
    });

    testWidgets('« From more to less » on a tracker without days: nothing to check', (tester) async {
      await openOrder(tester, days: false);
      await tester.tap(find.text('From more to less'));
      await tester.pumpAndSettle();
      expect(find.text('TOP'), findsOneWidget);
      expect(find.textContaining('Check the order'), findsNothing);
    });

    // Charles, 2026-12-10: « moche les alignements », then « trop moche … les
    // btn in the scale on peut peut-être les sortir, on comprend même pas que
    // c'est cliquable »: one line per colour, the scale's tag after the name,
    // ✎ and × on its axis; « in the scale » is set in the colour's window.
    testWidgets('a legend row is one line: the name, its tag, ✎ and × on one axis; no chip in the list', (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await openOrder(tester, page: {'scale': true}, days: false, legends: [
        legendJson('l1', 'p', '#FFEC99', 0, label: 'Great'),
        legendJson('l2', 'p', '#FFD43B', 1, label: 'Okay'),
        legendJson('l3', 'p', '#FAB005', 2, label: 'Low'),
        {...legendJson('l4', 'p', '#74C0FC', 3, label: 'Sick'), 'inScale': false},
      ]);
      Finder row(String label) => find.ancestor(of: find.text(label), matching: find.byKey(const Key('legend.row')));
      Finder inRow(String label, Finder f) => find.descendant(of: row(label), matching: f);
      expect(find.text('in the scale'), findsNothing);
      expect(find.text('out of the scale'), findsNothing);
      for (final (label, marker) in [('Great', 'TOP'), ('Okay', null), ('Low', 'BOTTOM'), ('Sick', 'APART')]) {
        final name = tester.getRect(find.text(label));
        final edit = tester.getCenter(inRow(label, find.byIcon(Icons.edit)));
        final cross = tester.getCenter(inRow(label, find.byIcon(Icons.close)));
        expect(edit.dy, closeTo(cross.dy, 0.5), reason: '$label: ✎ and × on one axis');
        expect(edit.dy, closeTo(name.center.dy, 1), reason: '$label: on the name\'s line');
        final box = tester.getRect(row(label)); // its 4-point margin below included
        expect(name.center.dy, closeTo((box.top + box.bottom - 4) / 2, 1), reason: '$label: one line, centred');
        if (marker != null) {
          expect(tester.getCenter(inRow(label, find.text(marker))).dy, closeTo(name.center.dy, 1), reason: '$label: $marker on the name\'s line');
          expect(tester.getRect(inRow(label, find.text(marker))).left, greaterThan(name.left), reason: '$label: $marker after the name');
        }
      }
    });

    testWidgets('the colour\'s window: « In the scale » on for a colour in it, off when apart; absent without a scale', (tester) async {
      await openOrder(tester, page: {'scale': true}, days: false, legends: [
        legendJson('l1', 'p', '#FFEC99', 0, label: 'Great'),
        {...legendJson('l2', 'p', '#74C0FC', 1, label: 'Sick'), 'inScale': false},
      ]);
      await tester.tap(find.text('Great'));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sick'));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    });

    testWidgets('different kinds: the colour\'s window has no « In the scale »', (tester) async {
      await openOrder(tester, page: {'scale': false}, days: false);
      await tester.tap(find.text('Great'));
      await tester.pumpAndSettle();
      expect(find.text('In the scale'), findsNothing);
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('opened to check the order (the tracker settings): the line is there from the start', (tester) async {
      await openOrder(tester, page: {'scale': true}, verifyOrder: true);
      expect(find.textContaining('Check the order'), findsOneWidget);
    });

    testWidgets('with a scale: TOP on the first in the scale, BOTTOM on its last, APART aside; the colour\'s window puts it apart and back', (tester) async {
      final h = await openOrder(tester, page: {'scale': true}, legends: [
        legendJson('l1', 'p', '#FFEC99', 0, label: 'Great'),
        legendJson('l2', 'p', '#FFD43B', 1, label: 'Good'),
        {...legendJson('l3', 'p', '#74C0FC', 2, label: 'Sick'), 'inScale': false},
      ]);
      Finder inRow(String label, String text) => find.descendant(of: find.ancestor(of: find.text(label), matching: find.byKey(const Key('legend.row'))), matching: find.text(text));
      expect(inRow('Great', 'TOP'), findsOneWidget);
      expect(inRow('Good', 'BOTTOM'), findsOneWidget);
      expect(inRow('Sick', 'APART'), findsOneWidget);
      Future<void> toggleIn(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.text('In the scale'), findsOneWidget);
        expect(find.text('Otherwise apart: neither top nor bottom, like Rest or Sick.'), findsOneWidget);
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }
      await toggleIn('Good');
      expect(h.sink.log, [['legend.settings', {'id': 'l2', 'inScale': false}]]);
      expect(inRow('Good', 'APART'), findsOneWidget);
      expect(inRow('Great', 'TOP'), findsOneWidget);
      expect(find.text('BOTTOM'), findsNothing, reason: 'one colour left in the scale: its top only');
      await toggleIn('Sick');
      expect(h.sink.log.last, ['legend.settings', {'id': 'l3', 'inScale': true}]);
    });

    testWidgets('« ⇅ Reverse the order » (an arrow icon and its words) turns the list over in one change', (tester) async {
      final h = await openOrder(tester, page: {'scale': true}, legends: [
        legendJson('l1', 'p', '#FFEC99', 0, label: 'Great'),
        legendJson('l2', 'p', '#FFD43B', 1, label: 'Good'),
        legendJson('l3', 'p', '#74C0FC', 2, label: 'Meh'),
      ]);
      await tester.tap(find.text('Reverse the order'));
      await tester.pumpAndSettle();
      expect(h.sink.log, [['legends.reorder', {'pageId': 'p', 'ids': ['l3', 'l2', 'l1']}]]);
      expect(tester.getTopLeft(find.text('Meh')).dy, lessThan(tester.getTopLeft(find.text('Great')).dy));
    });

    testWidgets('a colour already in the legend cannot be taken for another, whatever its case', (tester) async {
      final h = await openOrder(tester, page: {'scale': false}, legends: [
        legendJson('l1', 'p', '#ffec99', 0, label: 'Great'),
        legendJson('l2', 'p', '#FFE5EC', 1, label: 'Good'), // the palette's first colour
      ]);
      await tester.tap(find.byKey(const Key('palette.2,2'))); // #FFEC99, Great's
      await tester.pumpAndSettle();
      expect(find.text('This color is already in the legend.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Again');
      await tester.ensureVisible(find.text('+ Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+ Add'));
      await tester.pumpAndSettle();
      expect(h.sink.changes.single.$2['color'], '#7BC47F', reason: 'added in the first free answer colour (review of 2026-12-10), never in a taken one');

      // Editing Good: Great's colour is refused.
      await tester.tap(find.text('Good'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('palette.2,2')));
      await tester.pumpAndSettle();
      expect(h.sink.changes, hasLength(1), reason: 'no recolour');
      expect(find.text('This color is already in the legend.'), findsOneWidget);
      expect(h.legends.legendsFor('p')[1].color, '#FFE5EC');
    });

    testWidgets('two identical colours already there: one line says they count as one; recolouring one moves no day', (tester) async {
      final h = await openOrder(tester, page: {'scale': false}, legends: [
        legendJson('l1', 'p', '#FFEC99', 0, label: 'Run'),
        legendJson('l2', 'p', '#FFEC99', 1, label: 'Gym'),
      ]);
      expect(find.text('Two identical colors: counted as one.'), findsOneWidget);
      await tester.tap(find.text('Gym'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('palette.0,3')));
      await tester.pumpAndSettle();
      expect(h.sink.log, [['legend.update', {'id': 'l2', 'color': '#E6F4EA'}]]);
      expect(h.cells.getCell(1, 1)!.color, '#FFEC99', reason: 'the day is Run\'s, the first one');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Two identical colors: counted as one.'), findsNothing);
    });

    testWidgets('recolouring the first of two identical colours carries its days: they count as its own (final review, M4)', (tester) async {
      final h = await openOrder(tester, page: {'scale': false}, legends: [
        legendJson('l1', 'p', '#FFEC99', 0, label: 'Run'),
        legendJson('l2', 'p', '#FFEC99', 1, label: 'Gym'),
      ]);
      await tester.tap(find.text('Run'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('palette.0,3')));
      await tester.pumpAndSettle();
      expect(h.sink.log, [['legend.update', {'id': 'l1', 'color': '#E6F4EA'}]]);
      expect(h.cells.getCell(1, 1)!.color, '#E6F4EA');
    });

    testWidgets('a template that lost its shape says it in one line; the colour added named when removing it brings the shape back', (tester) async {
      await openOrder(tester, page: {'scale': true, 'cadence': 'occasional', 'template': 'cycle', 'templateForm': 'new', 'estimate': true}, legends: [
        {...legendJson('l1', 'p', '#A61E4D', 0, label: 'Heavy'), 'templateSlot': 0},
        {...legendJson('l2', 'p', '#E64980', 1, label: 'Medium'), 'templateSlot': 1},
        {...legendJson('l3', 'p', '#FAA2C1', 2, label: 'Light'), 'templateSlot': 2},
        {...legendJson('l4', 'p', '#C2255C', 3, label: 'Traces'), 'inScale': false},
      ]);
      expect(find.text('Cycle no longer has the template\'s legend: same calculations and same estimate, with more general sentences. Removing "Traces" brings them back.'), findsOneWidget);
    });

    testWidgets('a template with its shape, or a tracker that estimates nothing: the line says only what holds', (tester) async {
      await openOrder(tester, page: {'scale': true, 'cadence': 'daily', 'template': 'mood', 'templateForm': 'new'}, legends: [
        {...legendJson('l1', 'p', '#FFEC99', 0, label: 'Great'), 'templateSlot': 1},
        {...legendJson('l2', 'p', '#FFD43B', 1, label: 'Super'), 'templateSlot': 0},
      ]);
      expect(find.text('Mood no longer has the template\'s legend: same calculations, with more general sentences.'), findsOneWidget);
    });

    testWidgets('an empty legend: no ready-made legends, a line says how to make one (Charles, 2026-12-10)', (tester) async {
      await openOrder(tester, legends: const [], days: false);
      expect(find.text('One color per answer:\ntap a color, type its name,\nthen +\u00A0Add.'), findsOneWidget);
      for (final gone in ['Yes · A little · No', 'A lot · A little · None', 'One color', 'Or your own colors']) {
        expect(find.text(gone), findsNothing, reason: gone);
      }
    });

    // Review of 2026-12-10: the palette's first row is its palest, close to
    // an empty day; each answer now gets a colour of each hue, and the pick
    // moves on after each one added.
    testWidgets('an empty legend: the answers added get a colour of each hue, the pick moving on', (tester) async {
      final h = await openOrder(tester, legends: const [], days: false);
      for (final n in ['A', 'B']) {
        await tester.enterText(find.byType(TextField), n);
        await tester.ensureVisible(find.text('+ Add'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('+ Add'));
        await tester.pumpAndSettle();
      }
      expect([for (final c in h.sink.changes) c.$2['color']], ['#7BC47F', '#FFE066']);
      expect(find.text('This color is already in the legend.'), findsNothing, reason: 'the second went in a free colour, not the first\'s');
    });

    testWidgets('VoiceOver reads each colour of the palette and what × takes back; × is 44 points', (tester) async {
      final handle = tester.ensureSemantics();
      await openOrder(tester, days: false);
      expect(tester.getSemantics(find.byKey(const Key('palette.0,0'))), isSemantics(isButton: true, hasTapAction: true, label: 'Color 1', hasEnabledState: true, isEnabled: true, hasSelectedState: true));
      final cross = find.bySemanticsLabel('Delete Great');
      expect(cross, findsOneWidget);
      expect(tester.getSize(find.ancestor(of: find.byIcon(Icons.close), matching: find.byType(PressScale)).first), const Size(44, 44));
      handle.dispose();
    });

    testWidgets('the two answers of the order are as tall as each other; the name field suggests « ex. : Oui »', (tester) async {
      tester.view.physicalSize = const Size(1179, 2556); // an iPhone: « From more to less » wraps, « Different kinds » not
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await openOrder(tester, language: Language.fr, legends: [legendJson('l1', 'p', '#7BC47F', 0, label: 'Oui'), legendJson('l2', 'p', '#FFE066', 1, label: 'Lol')], days: false);
      Rect box(String title) => tester.getRect(find.ancestor(of: find.text(title), matching: find.byType(PressScale)).first);
      expect(box('Du plus au moins').height, box('Des sortes différentes').height);
      expect(find.text('ex.\u00A0: Oui'), findsOneWidget, reason: '« ex: 1-5 pages » fit only a reading tracker');
    });

    testWidgets('a legend with colours: no such line', (tester) async {
      await openOrder(tester, days: false);
      expect(find.text('One color per answer:\ntap a color, type its name,\nthen +\u00A0Add.'), findsNothing);
    });

    testWidgets('the hint of the palette speaks the app\'s language', (tester) async {
      await openOrder(tester, language: Language.fr);
      expect(find.text('appui long pour modifier'), findsOneWidget);
      expect(find.text('long press to edit'), findsNothing);
    });

    // --- The mockups of 2026-11-24 (histoires 6 and 7): parity pass ---

    BoxDecoration boxOf(WidgetTester tester, String key) => tester.widget<Container>(find.byKey(Key(key))).decoration! as BoxDecoration;

    testWidgets('as the mockups draw it: « Légende · Pilule », the order to check in an accent box at the top', (tester) async {
      await openOrder(tester, page: {'scale': true}, verifyOrder: true, title: 'Pill');
      expect(find.text('Legend · Pill'), findsOneWidget);
      const check = 'Check the order: the highest level at the top. Closing the legend means it\'s right.';
      expect(find.descendant(of: find.byKey(const Key('legend.verifyBox')), matching: find.text(check)), findsOneWidget);
      expect((boxOf(tester, 'legend.verifyBox').border! as Border).top.color, AppColors.accent);
      expect(tester.widget<Text>(find.text(check)).textAlign, TextAlign.start, reason: 'a box of text, read from the left');
      expect(tester.getTopLeft(find.byKey(const Key('legend.verifyBox'))).dy, lessThan(tester.getTopLeft(find.text('Great')).dy));
    });

    testWidgets('as the mockups draw it: « ⇅ Reverse the order » a framed pill on the right', (tester) async {
      await openOrder(tester, page: {'scale': true});
      final pill = find.byKey(const Key('legend.reversePill'));
      expect(find.descendant(of: pill, matching: find.text('Reverse the order')), findsOneWidget);
      expect(boxOf(tester, 'legend.reversePill').border, isNotNull);
      final add = find.ancestor(of: find.text('+ Add'), matching: find.byType(PressScale)).first;
      expect(tester.getTopRight(pill).dx, closeTo(tester.getTopRight(add).dx, 2), reason: 'on the right, as « + Add » is');
    });

    testWidgets('as the mockups draw it: a template\'s legend that lost its shape says it in an orange box', (tester) async {
      await openOrder(tester, page: {'scale': true, 'cadence': 'occasional', 'template': 'cycle', 'templateForm': 'new', 'estimate': true}, legends: [
        {...legendJson('l1', 'p', '#C92A2A', 0, label: 'Heavy'), 'templateSlot': 0},
        {...legendJson('l2', 'p', '#FA5252', 1, label: 'Medium'), 'templateSlot': 1},
        {...legendJson('l3', 'p', '#FFA8A8', 2, label: 'Light'), 'templateSlot': 2},
        {...legendJson('l4', 'p', '#E599F7', 3, label: 'Traces'), 'inScale': false},
      ], title: 'Cycle');
      expect(find.text('Legend · Cycle'), findsOneWidget);
      final box = find.byKey(const Key('legend.shapeBox'));
      expect(find.descendant(of: box, matching: find.textContaining('Cycle no longer has the template\'s legend')), findsOneWidget);
      expect((boxOf(tester, 'legend.shapeBox').border! as Border).top.color, const Color(0xFFF0A85A));
    });
  });
}

class OrderHarness {
  final sink = RecordingSink();
  final events = <String>[];
  late final PagesProvider pages;
  late final LegendsProvider legends;
  late final CellsProvider cells;
  late final Widget widget;

  OrderHarness({Map<String, dynamic> page = const {}, List<Map<String, dynamic>>? legends, bool verifyOrder = false, Language? language, bool days = true, String title = 'Mood'}) {
    pages = PagesProvider(audio: AudioService.silent(), sink: sink)..applyBootstrap([{...pageJson('p', title: title), ...page}]);
    this.legends = LegendsProvider(audio: AudioService.silent(), sink: sink)
      ..applyBootstrap({'p': legends ?? [legendJson('l1', 'p', '#FFEC99', 0, label: 'Great'), legendJson('l2', 'p', '#FFD43B', 1, label: 'Good')]})
      ..setPageId('p');
    cells = CellsProvider(audio: AudioService.silent(), sink: sink)
      ..applyBootstrap(2026, {'p': [if (days) [1, 1, '#FFEC99']]})
      ..setContext(pageId: 'p', year: 2026);
    final lang = LanguageProvider();
    if (language != null) lang.setLang(language);
    widget = MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: lang),
        ChangeNotifierProvider.value(value: pages),
        ChangeNotifierProvider.value(value: this.legends),
        ChangeNotifierProvider.value(value: cells),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => LegendEditorDialog.show(context, pageId: 'p', verifyOrder: verifyOrder, track: events.add),
            child: const Text('open'),
          ),
        ),
      ),
    );
  }
}

