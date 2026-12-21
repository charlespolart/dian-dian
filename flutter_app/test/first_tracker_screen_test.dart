import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/widgets/press_scale.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/screens/first_tracker_screen.dart';
import 'package:dian_dian/services/audio_service.dart';

import 'helpers.dart';

/// A copy whose writes wait for [gate]: a phone that takes a moment to write.
class SlowSink extends RecordingSink {
  Completer<void>? gate;

  @override
  Future<void> record(String kind, Map<String, dynamic> data, {bool judged = false}) async {
    await gate?.future;
    return super.record(kind, data, judged: judged);
  }
}

/// The colour of today's big dot on « And today? ».
Color? bigDotColor(WidgetTester tester) {
  final dot = tester.widget<Container>(
      find.byWidgetPredicate((w) => w is Container && w.constraints == const BoxConstraints.tightFor(width: 56, height: 56)));
  return (dot.decoration! as BoxDecoration).color;
}

/// Providers writing to a [RecordingSink] around a [FirstTrackerScreen].
class Harness {
  final RecordingSink sink;
  late final PagesProvider pages;
  late final LegendsProvider legends;
  late final CellsProvider cells;
  late final Widget widget;

  Harness({
    required DateTime Function() now,
    VoidCallback? onLater,
    void Function(String pageId, int year)? onOpen,
    List<Map<String, dynamic>> pageRows = const [],
    Map<String, dynamic> legendRows = const {},
    int maxTrackers = 3,
    RecordingSink? sink,
    AudioService? audio,
  }) : sink = sink ?? RecordingSink() {
    pages = PagesProvider(audio: audio ?? AudioService.silent(), sink: this.sink)..applyBootstrap(pageRows);
    legends = LegendsProvider(audio: audio ?? AudioService.silent(), sink: this.sink)..applyBootstrap(legendRows);
    cells = CellsProvider(audio: audio ?? AudioService.silent(), sink: this.sink)
      ..applyBootstrap(now().year, {for (final p in pageRows) p['id'] as String: <dynamic>[]});
    widget = MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        // As in the app: the buttons find the service and play their tic.
        if (audio != null) ChangeNotifierProvider<AudioService>.value(value: audio),
        ChangeNotifierProvider.value(value: pages),
        ChangeNotifierProvider.value(value: legends),
        ChangeNotifierProvider.value(value: cells),
      ],
      child: MaterialApp(
        home: FirstTrackerScreen(
          userId: 'u1',
          maxTrackers: maxTrackers,
          now: now,
          onLater: onLater ?? () {},
          onOpenTracker: onOpen ?? (_, _) {},
        ),
      ),
    );
  }

  List<Map<String, dynamic>> of(String kind) => [for (final c in sink.changes) if (c.$1 == kind) c.$2];
  List<Map<String, dynamic>> get creations => of('page.create');
  List<Map<String, dynamic>> get days => of('cell.set');
  String get createdId => creations.single['id'] as String;
}

final _uuidV4 = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

/// A phone-sized surface (390 × 844 logical): the default 800 × 600 test
/// window puts the lower buttons of screen 2 below the fold.
void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final oct15 = DateTime(2026, 10, 15, 9);

  testWidgets('Mood → Great creates the page with five legends and sets today\'s cell', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await tester.pump();
    expect(find.text('What do you want to track?'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);

    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    expect(find.text('Thursday, October 15'), findsOneWidget);
    expect(find.text('And today?'), findsOneWidget);
    expect(find.text('Not today'), findsOneWidget);
    expect(h.sink.changes, isEmpty, reason: 'nothing is created before a choice');

    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();

    final body = h.creations.single;
    expect(body['title'], 'Mood');
    expect(h.createdId, matches(_uuidV4), reason: 'the app makes the id');
    expect((body['legends'] as List).map((l) => l['label']), ['Great', 'Good', 'Okay', 'Meh', 'Low']);
    expect(h.sink.kinds, ['page.create', 'cell.set'], reason: 'the tracker, then its day');
    expect(h.days.single, {'pageId': h.createdId, 'year': 2026, 'month': 10, 'day': 15, 'color': '#FFEC99', 'comment': null});
    expect(h.legends.legendsFor(h.createdId).length, 5);
    expect(h.cells.getCell(10, 15)!.color, '#FFEC99');
    expect(find.text('Open my tracker'), findsOneWidget);
    expect(find.text('Not today'), findsNothing);
    expect((await SharedPreferences.getInstance()).getBool('first_tracker_done_u1'), isTrue);
  });

  // Charles, 2026-12-10: choosing a colour made the card jump — « Not today »
  // gave way to a taller « Open my tracker », and the chosen answer's border
  // grew by half a point.
  testWidgets('« And today? »: choosing a colour moves nothing — the dot, every answer, the button below', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await tester.pump();
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    Map<String, Rect> places() => {
          for (final t in ['And today?', 'Great', 'Good', 'Okay', 'Meh', 'Low']) t: tester.getRect(find.text(t)),
          'answer': tester.getRect(find.ancestor(of: find.text('Good'), matching: find.byType(PressScale)).first),
        };
    final before = places();
    final notToday = tester.getRect(find.text('Not today'));
    expect(find.text('Open my tracker'), findsNothing, reason: 'not even hidden: the app tests wait for it');
    await tester.tap(find.text('Good'));
    await tester.pumpAndSettle();
    expect(places(), before);
    expect(tester.getCenter(find.text('Open my tracker')).dy, closeTo(notToday.center.dy, 0.01), reason: 'the button takes the place « Not today » kept for it');
  });

  // Charles, 2026-12-21, on his phone: changing the answer, « quelques pixels
  // qui changent en retard » in the dot — the spinner, drawn over it for the
  // few milliseconds the phone takes to write the point.
  testWidgets('« And today? »: a point written in a moment shows no spinner over the dot; a write that drags does', (tester) async {
    phone(tester);
    final sink = SlowSink();
    final h = Harness(now: () => oct15, sink: sink);
    await tester.pumpWidget(h.widget);
    await tester.pump();
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    expect(bigDotColor(tester), const Color(0xFFFFEC99));

    sink.gate = Completer<void>();
    await tester.tap(find.text('Good'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'the write has only begun');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'a write of a few frames is not a wait');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CircularProgressIndicator), findsOneWidget, reason: 'a write that drags says so');

    sink.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(bigDotColor(tester), isNot(const Color(0xFFFFEC99)), reason: 'the dot took the new answer');
    expect(bigDotColor(tester), isNotNull);
    expect(h.days.length, 2);
  });

  // Charles, 2026-12-21: an answer tapped after a pause sounded as the
  // button's tic and the fill together, one tapped at once as the fill alone
  // (the tic yields within 250 ms of a sound) — the fill came one await after
  // the tap, too late for the tic to yield to it.
  testWidgets('« And today? »: changing the answer sounds as the fill alone, after a pause as at once', (tester) async {
    phone(tester);
    final audio = (await tester.runAsync(recordingAudio))!;
    final h = Harness(now: () => oct15, audio: audio.service);
    await tester.pumpWidget(h.widget);
    await tester.pump();
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    final before = audio.players.played.length;

    await tester.runAsync(() => Future<void>.delayed(AudioService.yieldWindow + const Duration(milliseconds: 50)));
    await tester.tap(find.text('Good'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Okay'));
    await tester.pumpAndSettle();
    expect(audio.players.played.sublist(before), [SoundCue.dotFill, SoundCue.dotFill]);
  });

  testWidgets('the tiles, in reading order: Mood, Study, Sleep, Reading, Exercise, Other… — no Habits, no Cycle (Charles, 2026-12-10)', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await tester.pump();
    final names = ['Mood', 'Study', 'Sleep', 'Reading', 'Exercise', 'Other…'];
    final at = [for (final n in names) tester.getCenter(find.text(n))];
    for (var i = 1; i < at.length; i++) {
      final before = at[i - 1], here = at[i];
      // Same row: the labels sit within a tile's height (« Other… » stands
      // higher, its « + Title » under it); else the next row, lower.
      final sameRow = (here.dy - before.dy).abs() < 40;
      expect(sameRow ? here.dx > before.dx : here.dy > before.dy, isTrue, reason: '${names[i]} after ${names[i - 1]}');
    }
    expect(find.text('Habits'), findsNothing);
    expect(find.text('Cycle'), findsNothing);
    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();
    expect(find.text('3 h or more'), findsOneWidget, reason: 'its legend to colour today');
  });

  testWidgets('Open my tracker hands the created page and the current year to the parent', (tester) async {
    phone(tester);
    String? opened;
    final h = Harness(now: () => oct15, onOpen: (id, year) => opened = '$id/$year');
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open my tracker'));
    await tester.pump();
    expect(opened, '${h.createdId}/2026');
  });

  testWidgets('a copy that could not be written still makes the tracker and today\'s colour (nothing to retry)', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    h.sink.fail = true;
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    expect(h.pages.pages.length, 1);
    expect(h.cells.getCell(10, 15)!.color, '#FFEC99');
    expect(find.text("Can't reach the server, try again"), findsNothing);
    expect(find.text('Open my tracker'), findsOneWidget);
  });

  testWidgets('the date is read at tap time (midnight while the screen is open)', (tester) async {
    phone(tester);
    var clock = DateTime(2026, 10, 15, 23, 59);
    final h = Harness(now: () => clock);
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    expect(find.text('Thursday, October 15'), findsOneWidget);

    clock = DateTime(2026, 10, 16, 0, 1);
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    expect(h.days.single, {'pageId': h.createdId, 'year': 2026, 'month': 10, 'day': 16, 'color': '#FFEC99', 'comment': null});
    expect(find.text('Friday, October 16'), findsOneWidget);
  });

  testWidgets('Other… needs a non-blank title before continuing', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Other…'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('And today?'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Water');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Water'), findsOneWidget);
    expect(find.text('Your colors'), findsOneWidget, reason: 'its colours are made next (Charles, 2026-12-10)');
    expect(find.text('Yes'), findsNothing, reason: 'no default answers');
  });

  // Charles, 2026-12-10: « Autre… » gave Yes / A little / No by default; the
  // person now makes the colours, then colours today with them.
  Future<void> toColors(WidgetTester tester, String title) async {
    await tester.tap(find.text('Other…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), title);
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }

  Future<void> add(WidgetTester tester, String name, {String? color}) async {
    if (color != null) {
      await tester.ensureVisible(find.byKey(Key('firstTracker.palette.$color')));
      await tester.tap(find.byKey(Key('firstTracker.palette.$color')));
      await tester.pump();
    }
    await tester.enterText(find.byKey(const Key('firstTracker.colorName')), name);
    await tester.pump();
    await tester.ensureVisible(find.text('+ Add'));
    await tester.tap(find.text('+ Add'));
    await tester.pumpAndSettle();
  }

  testWidgets('Other…: the colours are made on the screen, one per answer, then today is coloured with them', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await toColors(tester, 'Water');
    expect(find.text('One color per answer:\ntap a color, type its name,\nthen +\u00A0Add.'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('And today?'), findsNothing, reason: 'no colour yet: Continue waits');
    await tester.tap(find.text('+ Add'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('firstTracker.remove.0')), findsNothing, reason: 'no name: nothing added');

    await add(tester, 'Enough', color: '#4DABF7');
    await add(tester, 'Not enough', color: '#FFD1B0');
    expect(find.text('Enough'), findsOneWidget);
    expect(find.text('Not enough'), findsOneWidget);
    expect(h.sink.changes, isEmpty, reason: 'nothing is created before today');

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('And today?'), findsOneWidget);
    await tester.tap(find.text('Enough'));
    await tester.pumpAndSettle();

    final made = h.creations.single;
    expect(made['title'], 'Water');
    expect([for (final l in made['legends'] as List) [l['color'], l['label']]], [['#4DABF7', 'Enough'], ['#FFD1B0', 'Not enough']]);
    expect([made['cadence'], made.containsKey('scale'), made['reminder'], made.containsKey('template')], ['daily', false, 'evening', false],
        reason: 'every day, its order asked later by the legend window, in the evening, no template');
    expect(h.days.single['color'], '#4DABF7');
  });

  dynamic dot(WidgetTester tester, String color) => tester.getSemantics(find.byKey(Key('firstTracker.palette.$color')));

  testWidgets('Other…: a colour an answer has is faded and refused, with a line saying so; the pick stays', (tester) async {
    phone(tester);
    final handle = tester.ensureSemantics();
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await toColors(tester, 'Water');
    await add(tester, 'Enough', color: '#4DABF7');
    expect(dot(tester, '#4DABF7'), isSemantics(hasEnabledState: true, isEnabled: false, isButton: true, hasSelectedState: true, label: 'Color 29'), reason: 'faded: refused');
    expect(dot(tester, '#7BC47F'), isSemantics(hasEnabledState: true, isEnabled: true, isButton: true, hasTapAction: true, hasSelectedState: true, isSelected: true, label: 'Color 22'), reason: 'the next free answer colour, picked');
    await tester.tap(find.byKey(const Key('firstTracker.palette.#4DABF7')));
    await tester.pumpAndSettle();
    expect(find.text('Another answer already has this color.'), findsOneWidget);
    expect(dot(tester, '#7BC47F'), isSemantics(hasEnabledState: true, isEnabled: true, isButton: true, hasTapAction: true, hasSelectedState: true, isSelected: true, label: 'Color 22'), reason: 'the tap is refused: the pick stays');
    await add(tester, 'Twice');
    expect(find.text('Another answer already has this color.'), findsNothing);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Twice'));
    await tester.pumpAndSettle();
    expect([for (final l in h.creations.single['legends'] as List) l['color']], ['#4DABF7', '#7BC47F']);
    handle.dispose();
  });

  testWidgets('Other…: answers made without touching the palette get a colour of each hue, never the palest', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await toColors(tester, 'Water');
    for (final n in ['A', 'B', 'C']) {
      await add(tester, n);
    }
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    expect([for (final l in h.creations.single['legends'] as List) l['color']], ['#7BC47F', '#FFE066', '#FF7AA0']);
  });

  testWidgets('Other…: × takes back a middle answer; the next one comes last, in a free colour', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await toColors(tester, 'Water');
    await add(tester, 'Enough', color: '#4DABF7');
    await add(tester, 'Oops', color: '#FFD1B0');
    await add(tester, 'Not enough', color: '#9775FA');
    await tester.tap(find.byKey(const Key('firstTracker.remove.1')));
    await tester.pumpAndSettle();
    expect(find.text('Oops'), findsNothing);
    await add(tester, 'A little');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enough'));
    await tester.pumpAndSettle();
    final made = [for (final l in h.creations.single['legends'] as List) [l['label'], l['color']]];
    expect(made, [['Enough', '#4DABF7'], ['Not enough', '#9775FA'], ['A little', '#7BC47F']]);
  });

  testWidgets('Other…: a name typed and not added goes with « Continue », which it enables; blank names never', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await toColors(tester, 'Water');
    await tester.enterText(find.byKey(const Key('firstTracker.colorName')), '   ');
    await tester.pump();
    await tester.tap(find.text('+ Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('And today?'), findsNothing, reason: 'a blank name is no answer');
    await tester.enterText(find.byKey(const Key('firstTracker.colorName')), 'Enough');
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('And today?'), findsOneWidget);
    expect(find.text('Enough'), findsOneWidget, reason: 'the name typed became the answer');
  });

  testWidgets('Other…: the keyboard\'s ✓ adds the answer and keeps the keyboard for the next one', (tester) async {
    phone(tester);
    await tester.pumpWidget(Harness(now: () => oct15).widget);
    await toColors(tester, 'Water');
    await tester.showKeyboard(find.byKey(const Key('firstTracker.colorName')));
    tester.testTextInput.enterText('Enough');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('firstTracker.remove.0')), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue, reason: 'the next name at once');
    expect(tester.widget<TextField>(find.byKey(const Key('firstTracker.colorName'))).controller!.text, '');
  });

  testWidgets('Other…: twelve answers at most — the palette and the field go, a line says why; × brings them back', (tester) async {
    phone(tester);
    await tester.pumpWidget(Harness(now: () => oct15).widget);
    await toColors(tester, 'Water');
    for (var i = 1; i <= 12; i++) {
      await add(tester, 'A$i');
    }
    expect(find.byKey(const Key('firstTracker.colorName')), findsNothing);
    expect(find.byKey(const Key('firstTracker.palette.#7BC47F')), findsNothing);
    expect(find.text('12 colors at most.'), findsOneWidget);
    expect(find.text('One color per answer:\ntap a color, type its name,\nthen +\u00A0Add.'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('firstTracker.remove.11')));
    await tester.tap(find.byKey(const Key('firstTracker.remove.11')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('firstTracker.colorName')), findsOneWidget);
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('And today?'), findsOneWidget);
  });

  testWidgets('Other…: « Not today » creates the tracker with the answers made, no day', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await toColors(tester, 'Water');
    await add(tester, 'Enough');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not today'));
    await tester.pumpAndSettle();
    expect(h.sink.kinds, ['page.create']);
    expect([for (final l in h.creations.single['legends'] as List) l['label']], ['Enough']);
  });

  testWidgets('Other…: VoiceOver reads each colour, its state, and what × takes back', (tester) async {
    phone(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(Harness(now: () => oct15).widget);
    await toColors(tester, 'Water');
    await add(tester, 'Enough');
    expect(dot(tester, '#FFE5EC'), isSemantics(isButton: true, hasTapAction: true, label: 'Color 1', isEnabled: true, hasEnabledState: true, hasSelectedState: true));
    expect(tester.getSemantics(find.byKey(const Key('firstTracker.remove.0'))), isSemantics(isButton: true, hasTapAction: true, label: 'Delete Enough'));
    expect(tester.getSize(find.byKey(const Key('firstTracker.remove.0'))), const Size(44, 44));
    handle.dispose();
  });

  testWidgets('Not today creates the tracker without a cell and opens it', (tester) async {
    phone(tester);
    String? opened;
    final h = Harness(now: () => oct15, onOpen: (id, year) => opened = '$id/$year');
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Sleep'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not today'));
    await tester.pumpAndSettle();
    expect(h.sink.kinds, ['page.create']);
    expect(opened, '${h.createdId}/2026');
    expect((await SharedPreferences.getInstance()).getBool('first_tracker_done_u1'), isTrue);
  });

  testWidgets('a dormant account\'s empty page is replaced, not doubled', (tester) async {
    phone(tester);
    final h = Harness(
      now: () => oct15,
      pageRows: [pageJson('old', title: 'My Tracker')],
      legendRows: {'old': <dynamic>[]},
    );
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 h'));
    await tester.pumpAndSettle();
    expect(h.sink.kinds, ['page.delete', 'page.create', 'pages.reorder', 'cell.set']);
    expect(h.of('page.delete').single, {'id': 'old'});
    expect(h.pages.pages.map((p) => p.id), [h.createdId]);
  });

  testWidgets('Later leaves without a request and is remembered for this account on this device', (tester) async {
    phone(tester);
    var later = false;
    final h = Harness(now: () => oct15, onLater: () => later = true);
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(later, isTrue);
    expect(h.sink.changes, isEmpty);
    expect((await SharedPreferences.getInstance()).getBool('first_tracker_done_u1'), isTrue);
    expect(await FirstTrackerScreen.isDone('u1'), isTrue);
    expect(await FirstTrackerScreen.isDone('u2'), isFalse);
  });

  testWidgets('at the free limit, the empty tracker is replaced in its place: still three trackers', (tester) async {
    phone(tester);
    final h = Harness(
      now: () => oct15,
      pageRows: [pageJson('old', title: 'My Tracker'), pageJson('p2', position: 1), pageJson('p3', position: 2)],
      legendRows: {
        'old': <dynamic>[],
        'p2': [legendJson('l2', 'p2', '#111111', 0)],
        'p3': [legendJson('l3', 'p3', '#222222', 0)],
      },
      maxTrackers: 3,
    );
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Study'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 h'));
    await tester.pumpAndSettle();
    expect(h.pages.pages.map((p) => p.id), [h.createdId, 'p2', 'p3']);
    expect(h.of('pages.reorder').single, {'ids': [h.createdId, 'p2', 'p3']});
    expect(find.text('Open my tracker'), findsOneWidget);
  });

  testWidgets('a custom title is capped at 35 UTF-16 units, like the server', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Other…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '😀' * 18); // 36 units: refused as a whole
    await tester.pump();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
    await tester.enterText(find.byType(TextField), '😀' * 17); // 34 units: fine
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Your colors'), findsOneWidget);
  });

  testWidgets('tappable controls are announced as buttons', (tester) async {
    phone(tester);
    final handle = tester.ensureSemantics();
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    expect(tester.getSemantics(find.text('Later')), isSemantics(isButton: true, hasTapAction: true, label: 'Later'));
    expect(tester.getSemantics(find.text('Mood')), isSemantics(isButton: true, hasTapAction: true, label: 'Mood'));
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.text('Great')), isSemantics(isButton: true, hasTapAction: true, label: 'Great'));
    expect(tester.getSemantics(find.text('Not today')), isSemantics(isButton: true, hasTapAction: true, label: 'Not today'));
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(find.text('Open my tracker')), isSemantics(isButton: true, hasTapAction: true, label: 'Open my tracker'));
    handle.dispose();
  });

  testWidgets('screen 2 teaches renaming: tap the title, type, and the new title is used at creation', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    expect(find.text('Tap the title to rename it, here and in the tracker.'), findsOneWidget);
    expect(find.byIcon(Icons.edit), findsOneWidget, reason: 'a pencil next to the title');

    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('firstTracker.title'));
    expect(field, findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, 'Mood');
    await tester.enterText(field, 'Vibes');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('firstTracker.title')), findsNothing);
    expect(find.text('Vibes'), findsOneWidget);

    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    expect(h.creations.single['title'], 'Vibes');
    expect(h.of('page.update'), isEmpty);
  });

  testWidgets('a tile makes its template as it is today, with its settings (chantier 5)', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Sleep'));
    await tester.pumpAndSettle();
    expect(find.text('9 h or more'), findsOneWidget, reason: 'today\'s labels');
    await tester.tap(find.text('8 h'));
    await tester.pumpAndSettle();
    final made = h.creations.single;
    expect({for (final k in ['cadence', 'scale', 'reminder', 'template', 'templateForm']) k: made[k]},
        {'cadence': 'daily', 'scale': true, 'reminder': 'morning', 'template': 'sleep', 'templateForm': 'new'});
    expect((made['legends'] as List).map((l) => l['templateSlot']), [0, 1, 2, 3, 4]);
  });

  testWidgets('renaming after the page exists writes its new title', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Sleep'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8 h'));
    await tester.pumpAndSettle();
    expect(h.creations.length, 1);

    await tester.tap(find.text('Sleep'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('firstTracker.title')), 'Nights');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(h.of('page.update').single, {'id': h.createdId, 'title': 'Nights'});
    expect(h.pages.pages.single.title, 'Nights');
    expect(find.text('Nights'), findsOneWidget);
  });

  testWidgets('a blank rename keeps the previous title', (tester) async {
    phone(tester);
    final h = Harness(now: () => oct15);
    await tester.pumpWidget(h.widget);
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('firstTracker.title')), '   ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Mood'), findsOneWidget);
  });
}
