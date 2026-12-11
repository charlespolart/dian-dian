import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/screens/page_list_screen.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/sync_service.dart';
import 'package:dian_dian/services/tip_journal.dart';
import 'package:dian_dian/services/ws_service.dart';
import 'package:dian_dian/widgets/legend_editor_dialog.dart';
import 'package:dian_dian/widgets/press_scale.dart';
import 'package:dian_dian/screens/stats_summary_screen.dart';

import 'helpers.dart';

/// Providers, a server that answers nothing, and a [PageListScreen] with
/// [pageCount] trackers (cells of 2026 loaded, so no bootstrap request).
class ListHarness {
  late final PagesProvider pages;
  late final CellsProvider cells;
  late final LegendsProvider legends;
  late final PremiumProvider premium;
  late final SyncService sync;
  final selected = <String>[];

  /// The days « Mes stats » handed to each tracker it opened.
  final highlights = <String, GridHighlight?>{};
  late final Widget widget;

  /// The tips' journal, when asked for (chantier 8), and its events.
  TipJournal? journal;
  final tipEvents = <String>[];

  ListHarness({int pageCount = 2, bool vip = false, String? revealPageId, AudioService? audio, bool tips = false, DateTime Function()? clock}) {
    final client = MockClient((req) async => http.Response('{"error":"x"}', 404));
    final api = ApiService.custom(client: client, tokens: FakeTokens());
    final rows = [for (var i = 0; i < pageCount; i++) pageJson('p$i', position: i, title: 'T$i')];
    pages = PagesProvider()..applyBootstrap(rows);
    legends = LegendsProvider()..applyBootstrap({});
    cells = CellsProvider(audio: AudioService.silent())
      ..applyBootstrap(2026, {for (final r in rows) r['id'] as String: <dynamic>[]});
    premium = PremiumProvider();
    if (vip) premium.setVip(true);
    if (tips) {
      journal = TipJournal(
        cells: cells,
        pages: pages,
        fullCopy: () => true,
        track: (e) async {
          tipEvents.add(e);
          return true;
        },
        clock: clock ?? DateTime.now,
      );
    }
    sync = SyncService(
      api: api,
      pages: pages,
      cells: cells,
      legends: legends,
      ws: WsService(),
      snapshots: MemorySnapshots(),
      observeLifecycle: false,
    );
    widget = MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider.value(value: pages),
        ChangeNotifierProvider.value(value: cells),
        ChangeNotifierProvider.value(value: legends),
        ChangeNotifierProvider.value(value: premium),
        Provider<SyncService>.value(value: sync),
        if (audio != null) ChangeNotifierProvider<AudioService>.value(value: audio),
        if (journal != null) ChangeNotifierProvider<TipJournal>.value(value: journal!),
      ],
      child: MaterialApp(
        home: PageListScreen(
          selectedYear: 2026,
          onYearChanged: (_) {},
          onSelectPage: (id, _, {highlight}) {
            selected.add(id);
            highlights[id] = highlight;
          },
          onOpenSettings: () {},
          revealPageId: revealPageId,
          entrance: ListEntrance.none,
        ),
      ),
    );
  }
}

/// The grid's own scroll position (the first Scrollable under it; the card
/// titles have marquee scrollables of their own).
ScrollPosition gridPosition(WidgetTester tester) =>
    tester.state<ScrollableState>(find.descendant(of: find.byType(GridView), matching: find.byType(Scrollable)).first).position;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('the stats icon, « My stats » for a screen reader, opens the summary; a tracker it opens with a page\'s days gets them', (tester) async {
    phone(tester);
    StatsSummaryScreen.track = (e) async {};
    addTearDown(() => StatsSummaryScreen.track = StatsSummaryScreen.defaultTrack);
    final semantics = tester.ensureSemantics();
    final h = ListHarness();
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('My stats'));
    await tester.pumpAndSettle();
    expect(find.byType(StatsSummaryScreen), findsOneWidget);
    final highlight = GridHighlight(days: {DateTime.utc(2026, 3, 1)}, title: 'March');
    tester.widget<StatsSummaryScreen>(find.byType(StatsSummaryScreen)).onOpenTracker(h.pages.pages.firstWhere((p) => p.id == 'p1'), highlight);
    await tester.pumpAndSettle();
    expect(h.selected, ['p1']);
    expect(h.highlights['p1'], same(highlight));
    semantics.dispose();
  });

  // Edge to edge (Android 15+, iPhone), the screen runs under the system bar:
  // the + button keeps its distance above it, not above the screen's edge.
  // The same for every account since there is no banner (2.0.0); 4 above it
  // since Charles found 16 « pas assez en bas » (2026-12-10, BottomRow).
  for (final (name, vip, above) in [('a free account', false, 4.0), ('a Premium account', true, 4.0)]) {
    testWidgets('$name: the + button stays above the system bar', (tester) async {
      phone(tester);
      // 48 logical points of system bar (the view's padding is in physical pixels).
      tester.view.viewPadding = FakeViewPadding(bottom: 48 * tester.view.devicePixelRatio);
      tester.view.padding = FakeViewPadding(bottom: 48 * tester.view.devicePixelRatio);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      final h = ListHarness(vip: vip);
      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();
      final button = find.ancestor(of: find.byIcon(Icons.add_rounded), matching: find.byType(PressScale)).first;
      final screenBottom = tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(screenBottom - tester.getBottomLeft(button).dy, above + 48);
    });
  }

  // Scrolled to the end, the last row of cards stays clear of what is pinned
  // to the bottom: the system bar, then the + button (16 above its top).
  double plusTop(WidgetTester tester) => tester.getTopLeft(find.ancestor(of: find.byIcon(Icons.add_rounded), matching: find.byType(PressScale)).first).dy;

  for (final (name, vip) in [('a free account', false), ('a Premium account', true)]) {
    testWidgets('$name, scrolled to the end: the last cards end above the system bar and what sits on it', (tester) async {
      phone(tester);
      tester.view.viewPadding = FakeViewPadding(bottom: 48 * tester.view.devicePixelRatio);
      tester.view.padding = FakeViewPadding(bottom: 48 * tester.view.devicePixelRatio);
      addTearDown(tester.view.resetViewPadding);
      addTearDown(tester.view.resetPadding);
      final h = ListHarness(pageCount: 9, vip: vip);
      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();
      gridPosition(tester).jumpTo(gridPosition(tester).maxScrollExtent);
      await tester.pumpAndSettle();
      final lastCardBottom = find.byType(PageCard).evaluate().map((e) => tester.getBottomLeft(find.byWidget(e.widget)).dy).reduce((a, b) => a > b ? a : b);
      expect(lastCardBottom, lessThanOrEqualTo(plusTop(tester) - 16 + 0.01));
    });
  }

  // The iPhone Duo folded (Charles's store screenshots, 2026-12-11): its
  // outer screen keeps a column of 84 points on the right for the camera and
  // the time, and nothing at the top. The header's buttons, the cards and
  // the + button stay out of it; on a phone held upright the sides are 0.
  // 500 points left of the column (466 on the Duo): the header fits under
  // the test font (helpers.dart, phone()).
  testWidgets('a screen with a column kept on the right (the iPhone Duo folded): nothing of the list sits in it', (tester) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(584 * 3, 844 * 3);
    tester.view.viewPadding = const FakeViewPadding(right: 84 * 3, bottom: 34 * 3);
    tester.view.padding = const FakeViewPadding(right: 84 * 3, bottom: 34 * 3);
    addTearDown(tester.view.reset);
    final h = ListHarness(pageCount: 6);
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    const edge = 584.0 - 84;
    for (final e in find.byType(PageCard).evaluate()) {
      expect(tester.getTopRight(find.byWidget(e.widget)).dx, lessThanOrEqualTo(edge + 0.01), reason: 'a card');
    }
    expect(tester.getTopRight(find.byKey(const ValueKey('pageList.settings'))).dx, lessThanOrEqualTo(edge + 0.01), reason: 'settings');
    final plus = find.ancestor(of: find.byIcon(Icons.add_rounded), matching: find.byType(PressScale)).first;
    expect(tester.getTopRight(plus).dx, closeTo(edge - 16, 0.01), reason: 'the + button keeps its 16 from the column');
  });

  testWidgets('back from a tracker at the end of the list, its card is scrolled above the system bar and the + button', (tester) async {
    phone(tester);
    tester.view.viewPadding = FakeViewPadding(bottom: 48 * tester.view.devicePixelRatio);
    tester.view.padding = FakeViewPadding(bottom: 48 * tester.view.devicePixelRatio);
    addTearDown(tester.view.resetViewPadding);
    addTearDown(tester.view.resetPadding);
    final h = ListHarness(pageCount: 9, revealPageId: 'p8');
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    final card = find.ancestor(of: find.text('T8'), matching: find.byType(PageCard));
    expect(tester.getBottomLeft(card).dy, lessThanOrEqualTo(plusTop(tester) - 16 + 0.01));
  });

  testWidgets('a year change keeps where the list was scrolled', (tester) async {
    phone(tester);
    final h = ListHarness(pageCount: 10, vip: true);
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    expect(gridPosition(tester).maxScrollExtent, greaterThan(300));
    await tester.drag(find.byType(GridView), const Offset(0, -500));
    await tester.pumpAndSettle();
    final before = gridPosition(tester).pixels;
    expect(before, greaterThan(100));
    await tester.tap(find.text('>'));
    await tester.pumpAndSettle();
    expect(gridPosition(tester).pixels, closeTo(before, 1));
  });

  // Seen on the simulator (device check-list, 2026-12-09): « Supprimer cette
  // page ? » — the app says « tracker » everywhere else.
  testWidgets('the deletion asks about the tracker, not a « page »', (tester) async {
    final h = ListHarness();
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(find.text('Delete "T0"?'), findsOneWidget);
    expect(find.textContaining('page'), findsNothing);
  });

  // Seen on the simulator (2026-12-10): the cards had moved, the cross of the
  // tracker beside was touched, and « Supprimer ce tracker ? » never said which.
  test('the deletion names its tracker, in the four languages', () {
    expect(LanguageProvider.textOf(Language.fr, 'tracker.deletePageConfirm'), 'Supprimer «\u00A0{name}\u00A0»\u00A0?');
    expect(LanguageProvider.textOf(Language.en, 'tracker.deletePageConfirm'), 'Delete "{name}"?');
    expect(LanguageProvider.textOf(Language.zhCN, 'tracker.deletePageConfirm'), '删除“{name}”？');
    expect(LanguageProvider.textOf(Language.zhTW, 'tracker.deletePageConfirm'), '刪除「{name}」？');
  });

  testWidgets('a confirmed deletion is committed even if the list unmounts during the shrink', (tester) async {
    final h = ListHarness();
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PressScale, 'Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50)); // mid-shrink
    await tester.pumpWidget(const SizedBox()); // the list goes away
    await tester.pump(const Duration(milliseconds: 300));
    expect(h.pages.pendingDeletePage?.id, 'p0');
    expect(h.pages.pages.map((p) => p.id), ['p1']);
    h.pages.undoDeletePage(); // stops the 8 s undo timer before the test ends
  });

  testWidgets('a tap on a card that is shrinking away opens nothing', (tester) async {
    final h = ListHarness();
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PressScale, 'Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byType(PageCard).first, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(h.selected, isEmpty);
    expect(h.pages.pages.map((p) => p.id), ['p1']);
    h.pages.undoDeletePage(); // stops the 8 s undo timer before the test ends
  });

  testWidgets('confirming a deletion plays trackerDelete alone: not the dialog\'s close, not the button\'s tic', (tester) async {
    final rec = await recordingAudio();
    final h = ListHarness(audio: rec.service);
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(rec.players.played, [SoundCue.dialogOpen]);
    await tester.tap(find.widgetWithText(PressScale, 'Delete'));
    await tester.pumpAndSettle();
    expect(rec.players.played, [SoundCue.dialogOpen, SoundCue.trackerDelete]);
    h.pages.undoDeletePage(); // stops the 8 s undo timer before the test ends
  });

  testWidgets('dragging a card onto another plays dragPick, dragHover and dragDrop', (tester) async {
    phone(tester);
    final rec = await recordingAudio();
    final h = ListHarness(pageCount: 3, audio: rec.service);
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    final handle = find.byType(Draggable<int>).first;
    final target = tester.getCenter(find.byType(PageCard).at(1));
    await tester.drag(handle, target - tester.getCenter(handle));
    await tester.pumpAndSettle();
    expect(rec.players.played.first, SoundCue.dragPick);
    expect(rec.players.played, contains(SoundCue.dragHover));
    expect(rec.players.played.last, SoundCue.dragDrop);
  });

  testWidgets('the new-tracker dialog shows at once and focuses its field only once its entrance is over', (tester) async {
    phone(tester);
    final h = ListHarness();
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50)); // mid-entrance
    bool fieldFocused() => tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;
    expect(find.byType(TextField), findsOneWidget);
    expect(fieldFocused(), isFalse, reason: 'the keyboard must not load while the dialog is still appearing');
    await tester.pumpAndSettle();
    expect(fieldFocused(), isTrue);
  });

  // Chantier 5, lot 1: after « Create », a template opens its tracker; one's own too since Charles, 2026-12-10
  // (a legend window over the list read as a step back; the tracker's tip shows where the colours are made).
  testWidgets('a template made from « + » opens its tracker at once', (tester) async {
    phone(tester);
    final h = ListHarness(); // two trackers: a free account has room for a third
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mood'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create'));
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(h.selected, [h.pages.pages.last.id]);
    expect(h.pages.pages.last.template, 'mood');
    expect(h.legends.legendsFor(h.pages.pages.last.id).map((l) => l.label), ['Great', 'Good', 'Okay', 'Meh', 'Low'],
        reason: 'its legend on screen at once, offline too: no server read brings it (final review, I1)');
    expect(find.text('Or your own colors'), findsNothing, reason: 'no legend to open: it has its own');
  });

  testWidgets('one\'s own tracker opens at once, with no legend window over the list, the keyboard closed', (tester) async {
    phone(tester);
    final h = ListHarness(); // two trackers: a free account has room for a third
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Pill');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Only the days it happens'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create'));
    await tester.tap(find.text('Create'));
    await tester.pump();
    expect(tester.testTextInput.isVisible, isFalse, reason: 'the keyboard goes with the window, not after it');
    await tester.pumpAndSettle();
    expect(h.selected, [h.pages.pages.last.id]);
    expect(find.byType(LegendEditorDialog), findsNothing, reason: 'the tracker first');
  });
}

