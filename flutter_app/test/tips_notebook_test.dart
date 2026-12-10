import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/screens/tips_notebook_screen.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/tip_journal.dart';
import 'package:dian_dian/widgets/top_bar.dart';
import 'package:dian_dian/widgets/dotted_background.dart';

import 'helpers.dart';

// Chantier 8, lot 1, task 6: the notebook (Réglages › Astuces).

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<(TipJournal, List<TipId>)> open(WidgetTester tester, {int trackers = 1}) async {
    tabletPortrait(tester);
    final journal = TipJournal(
      cells: CellsProvider(audio: AudioService.silent()),
      pages: PagesProvider(audio: AudioService.silent())..applyBootstrap([for (var i = 0; i < trackers; i++) pageJson('p$i')]),
      fullCopy: () => true,
      track: (_) async => true,
    );
    await tester.runAsync(() => journal.sessionStarted('u1'));
    journal.note(Usage.fillGrid);
    journal.note(Usage.commentAdd);
    final shown = <TipId>[];
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: journal),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TipsNotebookScreen(onShow: shown.add))),
            child: const Text('settings'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('settings'));
    await tester.pumpAndSettle();
    return (journal, shown);
  }

  // Charles, 2026-12-10: « pk c'est coupé en bas ? Il ne devrait pas y avoir
  // de zone morte ».
  testWidgets('on an iPhone, the list runs to the screen\'s bottom edge; at its end the last tip clears the home indicator', (tester) async {
    await open(tester);
    tester.view.physicalSize = const Size(393, 852) * 3;
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
    tester.view.viewPadding = const FakeViewPadding(top: 59 * 3, bottom: 34 * 3);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(ListView)).bottom, 852, reason: 'no band of bare paper under the list');
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    final last = tester.getRect(find.text('A second tracker'));
    expect(last.bottom, lessThanOrEqualTo(852 - 34), reason: 'the last tip scrolls clear of the home indicator');
  });

  testWidgets('the path in its order, ✓ for what is known, « SHOW » otherwise, the count and the bar; the four gestures', (tester) async {
    await open(tester);
    final names = ['Making your colors', 'Another day', "Today's button", 'The brush', 'A word about the day', 'Open a month', 'Turn the pages', 'Fold the bar', 'The tracker settings',
        'A second tracker'];
    var previous = -1.0;
    for (final n in names) {
      final y = tester.getTopLeft(find.text(n)).dy;
      expect(y, greaterThan(previous), reason: '$n in order');
      previous = y;
    }
    expect(find.text('2 of 10 discovered'), findsOneWidget);
    expect(find.byKey(const Key('tips.known.other_day')), findsOneWidget);
    expect(find.byKey(const Key('tips.known.comment')), findsOneWidget);
    expect(find.byKey(const Key('tips.show.brush')), findsOneWidget);
    expect(find.byKey(const Key('tips.show.other_day')), findsNothing);
    expect(find.text('SHOW'), findsNWidgets(8 + 4));
    for (final g in ["Swipe on a day's date", 'Arrange your trackers', 'Rename a tracker', 'Back from the edge']) {
      expect(find.text(g), findsOneWidget, reason: g);
    }
    expect(tester.widget<FractionallySizedBox>(find.byKey(const Key('tips.bar'))).widthFactor, closeTo(2 / 10, 0.001));
  });

  testWidgets('its back is the app\'s « < », not Material\'s bar (2.0.0, device test)', (tester) async {
    await open(tester);
    expect(find.byType(AppBar), findsNothing);
    expect(find.descendant(of: find.byType(TipsNotebookScreen), matching: find.byType(DottedBackground)), findsOneWidget, reason: 'the dotted paper, as every screen');
    await tester.tap(find.byType(BackChevron));
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsOneWidget);
  });

  testWidgets('« SHOW » closes the notebook and hands the tip over', (tester) async {
    final (_, shown) = await open(tester);
    await tester.tap(find.byKey(const Key('tips.show.brush')));
    await tester.pumpAndSettle();
    expect(shown, [TipId.brush]);
    expect(find.text('settings'), findsOneWidget, reason: 'back under it');
  });

  testWidgets('« SHOW » is a 44 pt target the height of its line, every line as tall, known or not', (tester) async {
    // Device check-list, simulator pass: a tap a few points off « SHOW » (22 pt high) did nothing.
    final (_, shown) = await open(tester);
    final show = find.byKey(const Key('tips.show.back_edge'));
    expect(tester.getSize(show).height, greaterThanOrEqualTo(44));
    final edge = tester.getRect(show);
    await tester.tapAt(Offset(edge.center.dx, edge.top + 3));
    await tester.pumpAndSettle();
    expect(shown, [TipId.backEdge]);
  });

  testWidgets('the lines: known and unknown as tall', (tester) async {
    await open(tester);
    double line(String wire) => tester.getSize(find.byKey(Key('tips.line.$wire'))).height;
    expect(line('other_day'), line('brush'));
    expect(line('other_day'), greaterThanOrEqualTo(44));
  });

  testWidgets("the notebook lists the zoom's three, « SHOW » hands them on", (tester) async {
    final (_, shown) = await open(tester);
    for (final id in [TipId.openMonth, TipId.pageSwipe, TipId.sidebarSwipe]) {
      final show = find.byKey(Key('tips.show.${id.wire}'));
      await tester.ensureVisible(show);
      await tester.pumpAndSettle();
      await tester.tap(show);
      await tester.pumpAndSettle();
      expect(shown.last, id);
      await tester.tap(find.text('settings'));
      await tester.pumpAndSettle();
    }
    expect(shown, [TipId.openMonth, TipId.pageSwipe, TipId.sidebarSwipe]);
  });

  testWidgets('its success ticks the line', (tester) async {
    final (journal, _) = await open(tester);
    journal.note(Usage.fillBrush);
    await tester.pump();
    expect(find.byKey(const Key('tips.known.brush')), findsOneWidget);
    expect(find.text('3 of 10 discovered'), findsOneWidget);
  });

  testWidgets('Réglages: « Tips » with the count, opening the notebook', (tester) async {
    tabletPortrait(tester);
    final journal = TipJournal(
      cells: CellsProvider(audio: AudioService.silent()),
      pages: PagesProvider(audio: AudioService.silent())..applyBootstrap([pageJson('p0')]),
      fullCopy: () => true,
      track: (_) async => true,
    );
    await tester.runAsync(() => journal.sessionStarted('u1'));
    journal.note(Usage.trackerCreate);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: journal),
      ],
      child: MaterialApp(home: Scaffold(body: TipsSettingsLine(onShow: (_) {}))),
    ));
    expect(find.text('Tips'), findsOneWidget);
    expect(find.text('1 of 10'), findsOneWidget);
    await tester.tap(find.text('Tips'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 10 discovered'), findsOneWidget);
  });

  testWidgets('M6: two trackers on the account: « A second tracker » is ticked', (tester) async {
    await open(tester, trackers: 2);
    expect(find.byKey(const Key('tips.known.second_tracker')), findsOneWidget);
    expect(find.text('3 of 10 discovered'), findsOneWidget);
  });
}

