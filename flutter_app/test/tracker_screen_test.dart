import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/screens/stats_screen.dart';
import 'package:dian_dian/screens/tracker_screen.dart';
import 'package:dian_dian/widgets/paywall_dialog.dart';
import 'package:dian_dian/widgets/ad_banner.dart';
import 'package:dian_dian/widgets/cell_editor_dialog.dart';
import 'package:dian_dian/widgets/dashed_border.dart';
import 'package:dian_dian/widgets/morph_anchors.dart';
import 'package:dian_dian/services/ad_service.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/sync_service.dart';
import 'package:dian_dian/services/ws_service.dart';
import 'package:dian_dian/theme/motion.dart';
import 'package:dian_dian/widgets/press_scale.dart';
import 'package:dian_dian/widgets/swipe_nav.dart';
import 'package:dian_dian/widgets/tracker_grid.dart';
import 'package:dian_dian/services/tip_journal.dart';
import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/data/zoom.dart';
import 'package:dian_dian/widgets/day_lists.dart';
import 'package:dian_dian/widgets/tip_host.dart';
import 'package:dian_dian/widgets/zoom_stage.dart';
import 'package:dian_dian/widgets/back_swipe.dart';

import 'helpers.dart';

/// Providers, a server that answers nothing, and a [TrackerScreen] on
/// tracker p0 for 2026 (its cells loaded, so no bootstrap request).
class TrackerHarness {
  late final Widget widget;
  late final PagesProvider pages;
  late final CellsProvider cells;

  /// The tips' journal, when asked for (chantier 8), and its events.
  TipJournal? journal;
  final tipEvents = <String>[];

  /// The usages noted, when asked for: a journal with no session, so no tip
  /// shows (chantier 7).
  List<String> get noted => (journal as UsageLog).noted;

  TrackerHarness({
    TrackerEntrance entrance = TrackerEntrance.none,
    AudioService? audio,
    MorphAnchors? anchors,
    String title = 'Mood',
    bool vip = false,
    VoidCallback? onBack,
    Map<String, dynamic> page = const {},
    Map<int, List<CellModel>>? days,
    int year = 2026,
    DateTime Function()? now,
    ValueNotifier<int>? openToday,
    bool tips = false,
    List<Map<String, dynamic>> morePages = const [],
    bool usages = false,
    ValueChanged<int>? onYearChanged,
    int moreLegends = 0,
    bool startOnMonth = false,
    ValueNotifier<(int, ZoomPeriod?)>? openPeriod,
    String? language,
    GridHighlight? highlight,
  }) {
    final client = MockClient((req) async => http.Response('{"error":"x"}', 404));
    final api = ApiService.custom(client: client, tokens: FakeTokens());
    final rows = [{...pageJson('p0', title: title), ...page}, ...morePages];
    pages = PagesProvider()..applyBootstrap(rows);
    final legends = LegendsProvider()
      ..applyBootstrap({
        'p0': [
          {'id': 'l1', 'pageId': 'p0', 'color': '#FFEC99', 'label': 'Sport', 'position': 0, 'createdAt': ''},
          for (var i = 1; i <= moreLegends; i++) {'id': 'm$i', 'pageId': 'p0', 'color': '#A5D8FF', 'label': 'More $i', 'position': i, 'createdAt': ''},
        ],
      })
      ..setPageId('p0');
    // The same service as the screen's, as the app's singleton is.
    cells = CellsProvider(audio: audio ?? AudioService.silent());
    if (tips) {
      journal = TipJournal(
        cells: cells,
        pages: pages,
        fullCopy: () => true,
        track: (e) async {
          tipEvents.add(e);
          return true;
        },
        clock: now ?? DateTime.now,
      );
    } else if (usages) {
      journal = UsageLog(cells: cells, pages: pages);
    }
    if (days == null) {
      cells.applyBootstrap(2026, {'p0': <dynamic>[]});
    } else {
      cells.applyCopy({'p0': {for (final e in days.entries) e.key: YearCells.fromList('p0', e.key, e.value)}});
    }
    cells.setContext(pageId: 'p0', year: year); // as the shell does before showing a tracker
    final sync = SyncService(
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
        ChangeNotifierProvider(create: (_) => LanguageProvider()..applyServerSettings(language)),
        ChangeNotifierProvider.value(value: pages),
        ChangeNotifierProvider.value(value: cells),
        ChangeNotifierProvider.value(value: legends),
        ChangeNotifierProvider(create: (_) => vip ? (PremiumProvider()..setVip(true)) : PremiumProvider()),
        Provider<SyncService>.value(value: sync),
        if (audio != null) ChangeNotifierProvider<AudioService>.value(value: audio),
        if (journal != null) ChangeNotifierProvider<TipJournal>.value(value: journal!),
      ],
      child: MaterialApp(
        home: ValueListenableBuilder<(int, ZoomPeriod?)>(
          valueListenable: openPeriod ?? ValueNotifier((0, null)),
          builder: (_, period, _) => ValueListenableBuilder<int>(
            valueListenable: openToday ?? ValueNotifier(0),
            builder: (_, tap, _) => TrackerScreen(
                anchors: anchors, pageId: 'p0', initialYear: year, onBack: onBack ?? () {}, onOpenSettings: () {}, entrance: entrance, now: now ?? DateTime.now, openToday: tap, onYearChanged: onYearChanged,
                startOnMonth: startOnMonth, openPeriodTap: period.$1, openPeriod: period.$2, highlight: highlight),
          ),
        ),
      ),
    );
  }
}

/// A journal with no session (no tip ever shows) that keeps what is noted.
class UsageLog extends TipJournal {
  final noted = <String>[];
  UsageLog({required super.cells, required super.pages}) : super(fullCopy: () => true);

  @override
  void note(String usage) {
    noted.add(usage);
    super.note(usage);
  }
}

/// The nearest fade over the first match of [of]: 1 when nothing fades it.
double opacityOver(WidgetTester tester, Finder of) => tester
    .widget<FadeTransition>(find.ancestor(of: of.first, matching: find.byType(FadeTransition)).first)
    .opacity
    .value;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AdService().disable();
  });

  // A day number (the grid's chrome); the sidebar's collapse chevron (its
  // year sits in a switcher with a fade of its own); the bar's back button.
  final grid = find.text('15');
  final sidebar = find.byIcon(Icons.chevron_left);
  final bar = find.text('<');
  final groups = {'grid': grid, 'sidebar': sidebar, 'bar': bar};

  // A free account's banner is pinned above the system bar (AdBannerFrame):
  // in portrait the grid ends above it, or the banner hides the 31st row.
  testWidgets('portrait, free account: the grid ends above the banner, which sits above the home indicator', (tester) async {
    // Portrait tablet, an iPad's home indicator (20 points): the phone sizes
    // overflow the sidebar's year row under the test font, not the real one;
    // the banner is the same 320 × 50 in portrait on both.
    tabletPortrait(tester);
    tester.view.viewPadding = const FakeViewPadding(top: 24 * 3, bottom: 20 * 3);
    tester.view.padding = const FakeViewPadding(top: 24 * 3, bottom: 20 * 3);
    // Ads on, as for a free account on a phone: the screen keeps the banner's room
    // whether or not an ad loads (none can in a test).
    AdService().enable();
    addTearDown(AdService().disable);
    final anchors = MorphAnchors();
    await tester.pumpWidget(TrackerHarness(anchors: anchors).widget);
    await tester.pumpAndSettle();
    final screenBottom = tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final bannerTop = screenBottom - 20 - AdBannerWidget.reservedHeight(premium: false);
    expect(anchors.rect(MorphAnchors.shell)!.bottom, lessThanOrEqualTo(bannerTop));
  });

  /// Portrait tablet with an iPad's 20-point home indicator and ads on, as
  /// for a free account on a device; [keyboard] points of keyboard open.
  void bannerScreen(WidgetTester tester, {double keyboard = 0}) {
    tabletPortrait(tester);
    final dpr = tester.view.devicePixelRatio;
    tester.view.viewPadding = FakeViewPadding(top: 24 * dpr, bottom: 20 * dpr);
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard * dpr);
    tester.view.padding = FakeViewPadding(top: 24 * dpr, bottom: (20 - keyboard).clamp(0, 20) * dpr);
    addTearDown(tester.view.resetViewInsets);
    AdService().enable();
    addTearDown(AdService().disable);
  }

  double bannerTop(WidgetTester tester) =>
      tester.view.physicalSize.height / tester.view.devicePixelRatio - 20 - AdBannerWidget.reservedHeight(premium: false);

  // Creating a tracker opens it while the dialog's keyboard is still closing:
  // the room kept for the banner must not depend on that moment.
  testWidgets('opened while the keyboard closes, a free account\'s grid still ends above the banner', (tester) async {
    bannerScreen(tester, keyboard: 300);
    final anchors = MorphAnchors();
    await tester.pumpWidget(TrackerHarness(anchors: anchors).widget);
    await tester.pump();
    bannerScreen(tester, keyboard: 12); // padding 8: the keyboard almost gone
    await tester.pump();
    bannerScreen(tester); // closed
    await tester.pumpAndSettle();
    expect(anchors.rect(MorphAnchors.shell)!.bottom, lessThanOrEqualTo(bannerTop(tester)));
  });

  testWidgets('the banner does not follow the keyboard: it keeps the system bar\'s height under it', (tester) async {
    bannerScreen(tester, keyboard: 300);
    await tester.pumpWidget(TrackerHarness().widget);
    await tester.pumpAndSettle();
    expect(MediaQuery.viewPaddingOf(tester.element(find.byType(AdBannerWidget))).bottom, 20);
  });

  testWidgets('portrait, Premium account: no room is kept for a banner', (tester) async {
    bannerScreen(tester);
    final anchors = MorphAnchors();
    await tester.pumpWidget(TrackerHarness(anchors: anchors, vip: true).widget);
    await tester.pumpAndSettle();
    expect(anchors.rect(MorphAnchors.shell)!.bottom, greaterThan(bannerTop(tester)));
  });

  testWidgets('arriving by the morph, the chrome is unseen until the handover, then comes in by groups', (tester) async {
    tabletPortrait(tester);
    // Clock from the first frame, the one the stage's morph starts on too.
    var elapsed = Duration.zero;
    Future<void> pumpTo(Duration target) async {
      await tester.pump(target - elapsed);
      elapsed = target;
    }

    final handover = AppMotion.screen * AppMotion.morphHandover;
    const frame = Duration(milliseconds: 16);
    await tester.pumpWidget(TrackerHarness(entrance: TrackerEntrance.morph).widget);
    for (final g in groups.entries) {
      expect(opacityOver(tester, g.value), 0, reason: '${g.key} on the first frame');
    }
    await pumpTo(handover - frame);
    for (final g in groups.entries) {
      expect(opacityOver(tester, g.value), 0, reason: '${g.key} just before the handover');
    }
    // Three staggers past the handover: the grid's chrome leads, the sidebar
    // follows a stagger behind, the bar another one behind — and is on its way.
    await pumpTo(handover + AppMotion.stagger * 3);
    final a = opacityOver(tester, grid);
    final b = opacityOver(tester, sidebar);
    final c = opacityOver(tester, bar);
    expect(a, greaterThan(b));
    expect(b, greaterThan(c));
    expect(c, greaterThan(0));
    // Each group is a short entrance: the last is over `quick` after it
    // started, two staggers past the handover.
    await pumpTo(handover + AppMotion.stagger * 2 + AppMotion.quick + frame);
    for (final g in groups.entries) {
      expect(opacityOver(tester, g.value), 1, reason: '${g.key} once the reveal is over');
    }
  });

  testWidgets('in landscape, the title\'s pencil sits on the title\'s line, to its right, and grows with the title', (tester) async {
    landscape(tester);
    ignoreOverflowUnderTestFont(tester);
    await tester.pumpWidget(TrackerHarness().widget);
    await tester.pumpAndSettle();
    final title = tester.getRect(find.text('Mood').first);
    // The title's pencil is the only one beside a 36 px title: it grows with it.
    final pencil = find.byWidgetPredicate((w) => w is Icon && w.icon == Icons.edit && (w.size ?? 0) >= 18);
    expect(pencil, findsOneWidget);
    final p = tester.getRect(pencil);
    expect(p.height, closeTo(36 * 0.55, 0.5), reason: 'about half the title');
    expect(p.left, greaterThanOrEqualTo(title.right), reason: 'to the right of the title');
    expect((p.center.dy - title.center.dy).abs(), lessThan(title.height / 2), reason: 'on the title\'s line');
  });

  testWidgets('in landscape the title registers its morph anchor: the glyph block, with its fitted size, centred, one line for a short title', (tester) async {
    landscape(tester);
    ignoreOverflowUnderTestFont(tester);
    final anchors = MorphAnchors();
    await tester.pumpWidget(TrackerHarness(anchors: anchors).widget);
    await tester.pumpAndSettle();
    expect(anchors.rect(MorphAnchors.barTitle), tester.getRect(find.text('Mood').first));
    final end = anchors.titleEnd!;
    expect(end.fontSize, 36);
    expect(end.letterSpacing, 2);
    expect(end.centred, isTrue);
    expect(end.wraps, isFalse);
  });

  testWidgets('in landscape a long title says it wraps: the morph will dissolve its one-line run into the block', (tester) async {
    landscape(tester);
    ignoreOverflowUnderTestFont(tester);
    final anchors = MorphAnchors();
    await tester.pumpWidget(TrackerHarness(anchors: anchors, title: 'Un titre vraiment très long pour un tracker').widget);
    await tester.pumpAndSettle();
    expect(anchors.titleEnd!.wraps, isTrue);
  });

  testWidgets('arriving by the morph in landscape, the title never fades (it is the morph\'s landing) and the panel comes in by steps: back, year, stars, actions', (tester) async {
    landscape(tester);
    ignoreOverflowUnderTestFont(tester);
    var elapsed = Duration.zero;
    Future<void> pumpTo(Duration target) async {
      await tester.pump(target - elapsed);
      elapsed = target;
    }

    Iterable<double> fadesOver(Finder of) =>
        tester.widgetList<FadeTransition>(find.ancestor(of: of.first, matching: find.byType(FadeTransition))).map((f) => f.opacity.value);
    final handover = AppMotion.screen * AppMotion.morphHandover;
    const frame = Duration(milliseconds: 16);
    final title = find.text('Mood');
    final back = find.text('<');
    final year = find.text('~ 2026 ~');
    final stars = find.byIcon(Icons.star_border);
    final actions = find.byIcon(Icons.bar_chart);
    await tester.pumpWidget(TrackerHarness(entrance: TrackerEntrance.morph).widget);
    expect(fadesOver(title).where((o) => o < 1), isEmpty, reason: 'the title is there from the first frame, under the layer');
    for (final f in [back, year, stars, actions]) {
      expect(opacityOver(tester, f), 0, reason: 'the rest waits for the handover');
    }
    // Three staggers past the handover plus a frame: the back button is on its
    // way, the year has just started, the stars and the actions have not.
    await pumpTo(handover + AppMotion.stagger * 3 + frame);
    expect(opacityOver(tester, back), greaterThan(opacityOver(tester, year)));
    expect(opacityOver(tester, year), greaterThan(0));
    expect(opacityOver(tester, stars), 0);
    expect(opacityOver(tester, actions), 0);
    await pumpTo(handover + AppMotion.stagger * 5 + AppMotion.quick + frame);
    for (final f in [back, year, stars, actions]) {
      expect(opacityOver(tester, f), 1, reason: 'all in once the reveal is over');
    }
  });

  testWidgets('the expanded sidebar keeps a dashed line under each section title (Legend, Stats) and none under Today', (tester) async {
    tabletPortrait(tester);
    await tester.pumpWidget(TrackerHarness().widget);
    await tester.pumpAndSettle();
    final dashed = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_DashedLinePainter');
    expect(dashed, findsNWidgets(2), reason: 'one per section title');
    final today = tester.getRect(find.text('Today'));
    final stats = tester.getRect(find.text('Stats'));
    for (final r in dashed.evaluate().map((e) => tester.getRect(find.byWidget(e.widget)))) {
      expect(r.top > today.bottom && r.top < stats.top, isFalse, reason: 'no line between Today and the Stats title');
    }
  });

  testWidgets('Today sits a little higher: closer to the legend tools, with more room before the Stats title', (tester) async {
    tabletPortrait(tester);
    await tester.pumpWidget(TrackerHarness().widget);
    await tester.pumpAndSettle();
    final today = tester.getRect(find.text('Today'));
    final stats = tester.getRect(find.text('Stats'));
    expect(stats.top - today.bottom, greaterThanOrEqualTo(24));
    // The dashed frame breathes the same on top, left and right, and a hair
    // more at the bottom against the optical weight of the label.
    final frame = tester.getRect(find.ancestor(of: find.text('Today'), matching: find.byType(DashedBorder)).first);
    final content = tester.getRect(find.ancestor(of: find.text('Today'), matching: find.byType(Column)).first);
    expect(content.top - frame.top, closeTo(8, 0.5));
    expect(content.left - frame.left, closeTo(8, 0.5));
    expect(frame.right - content.right, closeTo(8, 0.5));
    expect(frame.bottom - content.bottom, closeTo(10, 0.5));
  });

  testWidgets('in landscape the ad banner spans the space left of the shell, centred there, and asks for a banner as wide as that space', (tester) async {
    landscape(tester);
    ignoreOverflowUnderTestFont(tester);
    final anchors = MorphAnchors();
    await tester.pumpWidget(TrackerHarness(anchors: anchors).widget);
    await tester.pumpAndSettle();
    await tester.pump(); // the shell's edge is measured after the first layout
    final shellLeft = anchors.rect(MorphAnchors.shell)!.left;
    final slot = tester.widget<Positioned>(find.ancestor(of: find.byType(AdBannerWidget), matching: find.byType(Positioned)).first);
    expect(slot.left, 0);
    expect(slot.right, closeTo(900 - shellLeft, 0.5), reason: 'the slot ends at the shell');
    expect(tester.widget<AdBannerWidget>(find.byType(AdBannerWidget)).width, closeTo(shellLeft, 0.5));
  });

  testWidgets('a tracker deleted on another device while open says so, and goes back (case 53)', (tester) async {
    phone(tester);
    ignoreOverflowUnderTestFont(tester);
    var backs = 0;
    final h = TrackerHarness(onBack: () => backs++);
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    h.pages.applyPages([]); // the copy no longer has it: the server deleted it
    await tester.pumpAndSettle();
    expect(backs, 1);
    expect(find.text('This tracker was deleted on another device.'), findsOneWidget);
  });

  testWidgets('a tracker gone because the session ended goes back without a word', (tester) async {
    phone(tester);
    ignoreOverflowUnderTestFont(tester);
    var backs = 0;
    final h = TrackerHarness(onBack: () => backs++);
    await tester.pumpWidget(h.widget);
    await tester.pumpAndSettle();
    h.pages.clear();
    await tester.pumpAndSettle();
    expect(backs, 1);
    expect(find.text('This tracker was deleted on another device.'), findsNothing);
  });

  testWidgets('without the morph, the chrome is there on the first frame', (tester) async {
    tabletPortrait(tester);
    await tester.pumpWidget(TrackerHarness().widget);
    for (final g in groups.entries) {
      expect(opacityOver(tester, g.value), 1, reason: g.key);
    }
  });

  testWidgets('under reduced motion, the chrome is there on the first frame', (tester) async {
    tabletPortrait(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(TrackerHarness(entrance: TrackerEntrance.morph).widget);
    for (final g in groups.entries) {
      expect(opacityOver(tester, g.value), 1, reason: g.key);
    }
  });

  testWidgets('a year change after the reveal does not replay it', (tester) async {
    tabletPortrait(tester);
    await tester.pumpWidget(TrackerHarness(entrance: TrackerEntrance.morph).widget);
    await tester.pump(AppMotion.screen + AppMotion.base + AppMotion.stagger * 2);
    expect(opacityOver(tester, grid), 1);
    tester.widget<SwipeNav>(find.byType(SwipeNav).first).onNext();
    await tester.pump();
    // The slide is over, the new grid stands alone — and its labels are there
    // (a replay would still be in its handover delay).
    await tester.pump(AppMotion.base + const Duration(milliseconds: 50));
    expect(find.text('2027'), findsOneWidget);
    expect(opacityOver(tester, grid), 1);
  });

  testWidgets('a year change plays stepNext', (tester) async {
    tabletPortrait(tester);
    final rec = await recordingAudio();
    await tester.pumpWidget(TrackerHarness(audio: rec.service).widget);
    tester.widget<SwipeNav>(find.byType(SwipeNav).first).onNext();
    await tester.pump();
    expect(rec.players.played, [SoundCue.stepNext]);
    await tester.pump(AppMotion.base + const Duration(milliseconds: 50));
  });

  testWidgets('the side panel arrow plays panelClose when folding and panelOpen when unfolding', (tester) async {
    tabletPortrait(tester);
    final rec = await recordingAudio();
    await tester.pumpWidget(TrackerHarness(audio: rec.service).widget);
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(rec.players.played, [SoundCue.panelClose]);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(rec.players.played, [SoundCue.panelClose, SoundCue.panelOpen]);
  });

  testWidgets('picking a legend as the brush plays select', (tester) async {
    tabletPortrait(tester);
    final rec = await recordingAudio();
    await tester.pumpWidget(TrackerHarness(audio: rec.service).widget);
    await tester.tap(find.text('Sport'));
    await tester.pump();
    expect(rec.players.played, [SoundCue.select]);
  });

  testWidgets('a brush selected is known to the shell, until unselected or the tracker left: no Premium pop-up in a catch-up (chantier 6)', (tester) async {
    tabletPortrait(tester);
    await tester.pumpWidget(TrackerHarness().widget);
    expect(TrackerScreen.brushing.value, isFalse);
    await tester.tap(find.text('Sport'));
    await tester.pump();
    expect(TrackerScreen.brushing.value, isTrue);
    await tester.tap(find.text('Sport'));
    await tester.pump();
    expect(TrackerScreen.brushing.value, isFalse);
    await tester.tap(find.text('Sport'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    expect(TrackerScreen.brushing.value, isFalse, reason: 'the tracker left');
  });

  testWidgets('in the cell editor, choosing a legend plays select after the dialog opened', (tester) async {
    tabletPortrait(tester);
    final rec = await recordingAudio();
    await tester.pumpWidget(TrackerHarness(audio: rec.service).widget);
    await tester.tap(find.descendant(of: find.byType(TrackerGrid), matching: find.byType(GestureDetector)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sport').last);
    await tester.pump();
    expect(rec.players.played, [SoundCue.dialogOpen, SoundCue.select]);
  });

  testWidgets('in the cell editor, the day arrows play stepNext and stepPrev, like the year arrows', (tester) async {
    tabletPortrait(tester);
    final rec = await recordingAudio();
    await tester.pumpWidget(TrackerHarness(audio: rec.service).widget);
    await tester.tap(find.descendant(of: find.byType(TrackerGrid), matching: find.byType(GestureDetector)).first);
    await tester.pumpAndSettle();
    final nav = find.byType(SwipeNav).last; // the sidebar has the year's, the dialog the day's
    tester.widget<SwipeNav>(nav).onNext();
    await tester.pump();
    tester.widget<SwipeNav>(nav).onPrev();
    await tester.pump();
    expect(rec.players.played, [SoundCue.dialogOpen, SoundCue.stepNext, SoundCue.stepPrev]);
  });

  testWidgets('the editor\'s arrow crosses into the next year and colours that year\'s day (chantier 7)', (tester) async {
    tabletPortrait(tester);
    final h = TrackerHarness(days: {2026: [], 2027: []});
    await tester.pumpWidget(h.widget);
    CellEditorDialog.show(tester.element(find.byType(TrackerGrid)), month: 12, day: 31, year: 2026);
    await tester.pumpAndSettle();
    expect(find.text('31 Dec 2026'), findsOneWidget);
    tester.widget<SwipeNav>(find.byType(SwipeNav).last).onNext();
    await tester.pump();
    expect(find.text('1 Jan 2027'), findsOneWidget);
    await tester.tap(find.text('Sport').last);
    await tester.pump();
    await tester.tap(find.widgetWithText(PressScale, 'OK'));
    await tester.pumpAndSettle();
    expect(h.cells.cellsFor('p0', 2027)!.get(1, 1)?.color, '#FFEC99');
    expect(h.cells.cellsFor('p0', 2026)!.get(12, 31), isNull);
    expect(h.cells.currentYear, 2026, reason: 'the grid behind stays on its year');
  });

  testWidgets('saving a cell from the editor plays the fill, not the close that follows the server', (tester) async {
    tabletPortrait(tester);
    final rec = await recordingAudio();
    await tester.pumpWidget(TrackerHarness(audio: rec.service).widget);
    await tester.tap(find.descendant(of: find.byType(TrackerGrid), matching: find.byType(GestureDetector)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sport').last);
    await tester.pump();
    await tester.tap(find.widgetWithText(PressScale, 'OK'));
    await tester.pumpAndSettle();
    expect(find.text('OK'), findsNothing, reason: 'the editor closed');
    expect(rec.players.played, [SoundCue.dialogOpen, SoundCue.select, SoundCue.dotFill]);
  });

  // Chantier 5, lot 1: the gear opens the tracker settings, beside the stats and the export.
  testWidgets('portrait: the gear beside the stats opens the tracker settings', (tester) async {
    tabletPortrait(tester); // a phone's size overflows the sidebar's year row under the test font only
    await tester.pumpWidget(TrackerHarness().widget);
    await tester.pumpAndSettle();
    final gear = find.byIcon(Icons.tune);
    expect(gear, findsOneWidget);
    expect(tester.getTopLeft(gear).dx, lessThan(tester.getTopLeft(find.byIcon(Icons.bar_chart)).dx));
    await tester.tap(gear);
    await tester.pumpAndSettle();
    expect(find.text('Tracker settings'), findsOneWidget);
  });

  testWidgets('landscape: the gear sits with the stats and the export icons of the panel', (tester) async {
    landscape(tester);
    ignoreOverflowUnderTestFont(tester);
    await tester.pumpWidget(TrackerHarness().widget);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune));
    await tester.pumpAndSettle();
    expect(find.text('Tracker settings'), findsOneWidget);
  });

  // Chantier 5, lot 1, task 9: the STATS block by cadence.
  Finder inStat(String key, String text) => find.descendant(of: find.byKey(Key(key)), matching: find.text(text));
  CellModel cycleDay(DateTime d) => CellModel(pageId: 'p0', year: d.year, month: d.month, day: d.day, color: '#FFEC99', updatedAt: '');
  List<CellModel> period(DateTime first) => [for (var i = 0; i < 5; i++) cycleDay(DateTime(first.year, first.month, first.day + i))];

  testWidgets('a tracker « every day » keeps its days, its streak and its share of the year', (tester) async {
    tabletPortrait(tester);
    await tester.pumpWidget(TrackerHarness(page: {'cadence': 'daily'}).widget);
    await tester.pumpAndSettle();
    for (final label in ['days', 'streak', 'year']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('times'), findsNothing);
  });

  testWidgets('a Cycle in January: « 0 times · since 22 d », its last day counted from December', (tester) async {
    tabletPortrait(tester);
    final days = {2026: [...period(DateTime(2026, 10, 20)), ...period(DateTime(2026, 11, 17)), ...period(DateTime(2026, 12, 15))]};
    await tester.pumpWidget(TrackerHarness(page: {'cadence': 'occasional', 'scale': true, 'template': 'cycle', 'templateForm': 'new'}, days: days, year: 2027, now: () => DateTime(2027, 1, 10)).widget);
    await tester.pumpAndSettle();
    expect(inStat('stats.count', '0'), findsOneWidget);
    expect(inStat('stats.count', 'times'), findsOneWidget);
    expect(inStat('stats.since', '22 d'), findsOneWidget);
    expect(inStat('stats.since', 'since'), findsOneWidget);
    expect(find.text('streak'), findsNothing, reason: 'a streak means nothing here');
  });

  testWidgets('coloured today: « since » says today; never coloured: no « since »', (tester) async {
    tabletPortrait(tester);
    await tester.pumpWidget(TrackerHarness(page: {'cadence': 'occasional'}, days: {2026: [cycleDay(DateTime(2026, 3, 4))]}, now: () => DateTime(2026, 3, 4)).widget);
    await tester.pumpAndSettle();
    expect(inStat('stats.since', 'today'), findsOneWidget);
    expect(inStat('stats.count', '1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(TrackerHarness(page: {'cadence': 'occasional'}, now: () => DateTime(2026, 3, 4)).widget);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stats.since')), findsNothing);
    expect(inStat('stats.count', '0'), findsOneWidget);
  });

  // Seen on the simulator (device check-list, 2026-12-09): in French on a
  // phone, « AUJOURD / 'HUI » on two lines under the count.
  testWidgets('on a phone in French, « aujourd\'hui » stays on one line in the STATS block', (tester) async {
    phone(tester);
    ignoreOverflowUnderTestFont(tester);
    await tester.pumpWidget(TrackerHarness(language: 'fr', page: {'cadence': 'occasional'}, days: {2026: [cycleDay(DateTime(2026, 3, 4))]}, now: () => DateTime(2026, 3, 4)).widget);
    await tester.pumpAndSettle();
    final since = inStat('stats.since', "aujourd'hui");
    expect(since, findsOneWidget);
    expect(tester.getSize(since).height, tester.getSize(inStat('stats.count', '1')).height, reason: 'one line, as the count');
  });

  testWidgets('on a phone in French, the today dot\'s « Aujourd\'hui » is whole, never cut to « AUJOURD\'H »', (tester) async {
    phone(tester);
    ignoreOverflowUnderTestFont(tester);
    await tester.pumpWidget(TrackerHarness(language: 'fr').widget);
    await tester.pumpAndSettle();
    final label = find.text("Aujourd'hui");
    expect(label, findsOneWidget);
    expect(tester.renderObject<RenderParagraph>(label).didExceedMaxLines, isFalse);
  });

  testWidgets('folded, the bar shows the count and the days since', (tester) async {
    tabletPortrait(tester);
    final days = {2026: [...period(DateTime(2026, 2, 1)), ...period(DateTime(2026, 3, 1))]};
    await tester.pumpWidget(TrackerHarness(page: {'cadence': 'occasional'}, days: days, now: () => DateTime(2026, 3, 10)).widget);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('stats.count')), matching: find.byIcon(Icons.repeat)), findsOneWidget);
    expect(inStat('stats.count', '10'), findsOneWidget, reason: 'days, not episodes: fewer than three gaps');
    expect(find.descendant(of: find.byKey(const Key('stats.since')), matching: find.byIcon(Icons.history)), findsOneWidget);
    expect(inStat('stats.since', '5'), findsOneWidget, reason: 'the 5th of March, five days ago');
  });

  // Chantier 4: a tapped reminder opens the day it asks for.
  testWidgets('opened from a reminder, the tracker shows today\'s day editor at once', (tester) async {
    tabletPortrait(tester);
    await tester.pumpWidget(TrackerHarness(openToday: ValueNotifier(1)).widget);
    await tester.pumpAndSettle();
    expect(find.byType(CellEditorDialog), findsOneWidget);
  });

  testWidgets('a second reminder tapped the next day on the tracker still open: the editor again, never on a mere rebuild', (tester) async {
    tabletPortrait(tester);
    final tap = ValueNotifier(1);
    await tester.pumpWidget(TrackerHarness(openToday: tap).widget);
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(CellEditorDialog))).pop();
    await tester.pumpAndSettle();
    tap.notifyListeners(); // a rebuild, the same tap
    await tester.pumpAndSettle();
    expect(find.byType(CellEditorDialog), findsNothing);
    tap.value = 2;
    await tester.pumpAndSettle();
    expect(find.byType(CellEditorDialog), findsOneWidget);
  });

  testWidgets('opened as usual, no editor', (tester) async {
    tabletPortrait(tester);
    await tester.pumpWidget(TrackerHarness().widget);
    await tester.pumpAndSettle();
    expect(find.byType(CellEditorDialog), findsNothing);
  });

  testWidgets('the stats icon opens the Stats page for everyone — a free account too, no wall at once (chantier 5, lot 2)', (tester) async {
    final events = <String>[];
    StatsScreen.track = (e) async => events.add(e);
    addTearDown(() => StatsScreen.track = StatsScreen.defaultTrack);
    tabletPortrait(tester); // the test font is wider than the app's: a phone's sidebar overflows
    final h = TrackerHarness();
    await tester.pumpWidget(h.widget);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byIcon(Icons.bar_chart).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(StatsScreen), findsOneWidget);
    expect(find.byType(PaywallDialog), findsNothing);
    expect(events, ['stats.opened.free']);
  });

  group('« Voir ces jours dans la grille › » (chantier 5, lot 2, task 7)', () {
    Map<int, List<CellModel>> twoYears() => {
          2025: [for (var i = 1; i <= 10; i++) CellModel(pageId: 'p0', year: 2025, month: 12, day: i, color: '#FFEC99', updatedAt: '')],
          2026: [for (var i = 1; i <= 8; i++) CellModel(pageId: 'p0', year: 2026, month: 1, day: i, color: '#FFEC99', updatedAt: '')],
        };

    /// From the tracker, the Stats page, then « Ce mois-ci comparé au mois dernier »'s days.
    Future<TrackerHarness> fromStats(WidgetTester tester) async {
      StatsScreen.track = (e) async {};
      addTearDown(() => StatsScreen.track = StatsScreen.defaultTrack);
      tabletPortrait(tester);
      final h = TrackerHarness(days: twoYears(), now: () => DateTime(2026, 1, 20, 12));
      await tester.pumpWidget(h.widget);
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byIcon(Icons.bar_chart).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const Key('stats.seeDays.monthVsLast')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      return h;
    }

    DayLook? look(WidgetTester tester, int month, int day) => tester.widget<TrackerGrid>(find.byType(TrackerGrid).last).dayLook?.call(month, day);
    const banner = 'This month against last month: 8 days in 2026 · 10 days in 2025'; // the harness speaks English

    testWidgets('the page closes; the grid fades every other day; the banner says how many, and how many in the other year', (tester) async {
      await fromStats(tester);
      expect(find.byType(StatsScreen), findsNothing);
      expect(find.text(banner), findsOneWidget);
      expect(look(tester, 1, 3), DayLook.plain);
      expect(look(tester, 1, 15), DayLook.faded);
    });

    testWidgets('opened from « Mes stats » with a page\'s days (« Voir ces jours dans la grille › »): the grid puts them forward from the start', (tester) async {
      tabletPortrait(tester);
      final days = {for (var d = 1; d <= 8; d++) DateTime.utc(2026, 1, d)};
      final h = TrackerHarness(days: twoYears(), now: () => DateTime(2026, 1, 20, 12), highlight: GridHighlight(days: days, title: 'This month against last month'));
      await tester.pumpWidget(h.widget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('grid.highlight')), findsOneWidget);
      expect(look(tester, 1, 3), DayLook.plain);
      expect(look(tester, 1, 15), DayLook.faded);
    });

    testWidgets('its × takes it away', (tester) async {
      await fromStats(tester);
      await tester.tap(find.byKey(const Key('grid.highlight.close')));
      await tester.pump();
      expect(find.byKey(const Key('grid.highlight')), findsNothing);
      expect(look(tester, 1, 15), isNull);
    });

    testWidgets('it holds from one year to the other, the banner saying the year shown first', (tester) async {
      await fromStats(tester);
      tester.widget<SwipeNav>(find.byType(SwipeNav).first).onPrev();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('This month against last month: 10 days in 2025 · 8 days in 2026'), findsOneWidget);
      expect(look(tester, 12, 5), DayLook.plain);
      expect(look(tester, 12, 20), DayLook.faded);
    });

    testWidgets('it stays in the month, its days plain there and the others faded; the tips\' dot targets follow, on the month\'s dots (chantier 8, lot 2)', (tester) async {
      await fromStats(tester);
      TipTarget? otherDay() => tester.widget<TipHost>(find.byType(TipHost)).target(TipId.otherDay);
      expect(otherDay(), isNotNull, reason: 'at the year, a day of the grid');
      await tester.tap(find.byKey(const Key('grid.month.1')));
      await tester.pumpAndSettle();
      expect(find.text(banner), findsOneWidget, reason: 'only its × closes it (amendment 4)');
      final list = tester.widget<MonthList>(find.byType(MonthList));
      expect(list.dayLook?.call(DateTime.utc(2026, 1, 3)), DayLook.plain);
      expect(list.dayLook?.call(DateTime.utc(2026, 1, 15)), DayLook.faded);
      // Tips 1 and 3 in every view: a dot of the month's rows.
      final at = otherDay()!.rects.single.center;
      final dots = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('month.dot.'));
      expect(dots.evaluate().map((e) => tester.getCenter(find.byWidget(e.widget))).where((c) => (c - at).distance < 0.5), hasLength(1));
    });

    testWidgets('it goes when the tracker is left', (tester) async {
      final h = await fromStats(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(h.widget);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const Key('grid.highlight')), findsNothing);
      expect(look(tester, 1, 15), isNull);
    });
  });

  group('the estimate\'s window in the grid (chantier 5, lot 3)', () {
    Map<int, List<CellModel>> starts(List<DateTime> days) {
      final byYear = <int, List<CellModel>>{};
      for (final d in days) {
        (byYear[d.year] ??= []).add(CellModel(pageId: 'p0', year: d.year, month: d.month, day: d.day, color: '#FFEC99', updatedAt: ''));
      }
      return byYear;
    }

    // Gaps of 27, 28 and 29 days: the window from 20 to 22 March 2026.
    final regular = [DateTime(2025, 11, 29), DateTime(2025, 12, 26), DateTime(2026, 1, 23), DateTime(2026, 2, 21)];

    Future<void> show(WidgetTester tester, {required List<DateTime> days, required DateTime today, bool estimate = true, bool premium = true, int year = 2026}) async {
      tabletPortrait(tester);
      final h = TrackerHarness(page: {'cadence': 'occasional', 'scale': true, 'estimate': estimate}, days: starts(days), now: () => today, year: year);
      await tester.pumpWidget(h.widget);
      if (premium) await tester.runAsync(() => tester.element(find.byType(TrackerScreen)).read<PremiumProvider>().applyServerPremium(true));
      await tester.pump(const Duration(seconds: 1));
    }

    bool? ringed(WidgetTester tester, int month, int day) => tester.widget<TrackerGrid>(find.byType(TrackerGrid).last).outlined?.call(month, day);

    testWidgets('Premium, the estimate on, a regular rhythm: the window\'s days ringed in the subject\'s colour, the others not', (tester) async {
      await show(tester, days: regular, today: DateTime(2026, 3, 10, 12));
      expect([for (final d in [19, 20, 21, 22, 23]) ringed(tester, 3, d)], [false, true, true, true, false]);
      expect(tester.widget<TrackerGrid>(find.byType(TrackerGrid).last).outlineColor, const Color(0xFFFFEC99));
      expect(find.byKey(const Key('grid.window.3-21')), findsOneWidget);
    });

    testWidgets('free: none — it would give a Premium value away', (tester) async {
      await show(tester, days: regular, today: DateTime(2026, 3, 10, 12), premium: false);
      expect(ringed(tester, 3, 21), isNull);
    });

    testWidgets('the estimate off: none', (tester) async {
      await show(tester, days: regular, today: DateTime(2026, 3, 10, 12), estimate: false);
      expect(ringed(tester, 3, 21), isNull);
    });

    testWidgets('the window passed: none, nothing said of lateness', (tester) async {
      await show(tester, days: regular, today: DateTime(2026, 3, 25, 12));
      expect(ringed(tester, 3, 21), isNull);
    });

    testWidgets('today inside the window: from today on', (tester) async {
      await show(tester, days: regular, today: DateTime(2026, 3, 21, 12));
      expect([for (final d in [20, 21, 22]) ringed(tester, 3, d)], [false, true, true]);
    });

    testWidgets('a window across New Year shows in January of the next year', (tester) async {
      await show(tester, days: [DateTime(2025, 9, 23), DateTime(2025, 10, 21), DateTime(2025, 11, 19), DateTime(2025, 12, 19)], today: DateTime(2025, 12, 28, 12));
      expect([for (final d in [15, 16, 17, 18, 19]) ringed(tester, 1, d)], [false, true, true, true, false]);
    });

    testWidgets('the gaps counted back are read from the phone, again on return from the Stats page', (tester) async {
      StatsScreen.track = (e) async {};
      addTearDown(() => StatsScreen.track = StatsScreen.defaultTrack);
      // A 50-day gap set aside: the four others make a window, 8 to 10 April.
      final days = [DateTime(2025, 10, 1), DateTime(2025, 10, 29), DateTime(2025, 11, 25), DateTime(2025, 12, 24), DateTime(2026, 1, 21), DateTime(2026, 3, 12)];
      await show(tester, days: days, today: DateTime(2026, 3, 20, 12));
      expect(ringed(tester, 4, 9), isTrue);
      await tester.runAsync(() async => (await SharedPreferences.getInstance()).setStringList('stats_counted_p0', ['2026-03-12']));
      await tester.tap(find.byIcon(Icons.bar_chart).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(StatsScreen), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(ringed(tester, 4, 9), isNull, reason: 'counted back, the 50 days make the rhythm irregular');
    });
  });
  group('the zoom in the tracker (chantier 7, task 9)', () {
    setUp(ZoomController.debugForget);
    final now = DateTime(2026, 11, 24, 12);
    ZoomController zoom(WidgetTester tester) => tester.widget<ZoomStage>(find.byType(ZoomStage)).controller;
    MonthList month(WidgetTester tester) => tester.widget<MonthList>(find.byType(MonthList));
    CellModel cell(int year, int month, int day) => CellModel(pageId: 'p0', year: year, month: month, day: day, color: '#FFEC99', updatedAt: '');

    testWidgets('a month letter opens its month, with its sound and its usages', (tester) async {
      tabletPortrait(tester);
      final rec = await recordingAudio();
      final h = TrackerHarness(audio: rec.service, usages: true, now: () => now);
      await tester.pumpWidget(h.widget);
      await tester.tap(find.byKey(const Key('grid.month.2')));
      await tester.pumpAndSettle();
      expect([month(tester).year, month(tester).month], [2026, 2]);
      expect(rec.players.played, [SoundCue.panelOpen]);
      expect(h.noted, containsAll([Usage.zoomLetter, Usage.viewZoomed]));
    });

    testWidgets('a finger moved past 9 px opens nothing: no day, no letter (amendment 9)', (tester) async {
      tabletPortrait(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      final today = find.byKey(const Key('grid.today')); // a day's cell, under its ring
      Future<void> moved(Finder target) async {
        final g = await tester.startGesture(tester.getCenter(target));
        await g.moveBy(const Offset(0, 6));
        await g.moveBy(const Offset(0, 6));
        await g.up();
        await tester.pumpAndSettle();
      }

      await moved(today);
      expect(find.text('24 Nov 2026'), findsNothing, reason: 'no editor');
      await moved(find.byKey(const Key('grid.month.2')));
      expect(find.byType(MonthList), findsNothing, reason: 'no month');
      await tester.tap(today);
      await tester.pumpAndSettle();
      expect(find.text('24 Nov 2026'), findsOneWidget, reason: 'the same day, touched still, opens its editor');
    });

    testWidgets('after a swipe turned the year, a screen reader\'s tap on a day opens it, on a letter opens its month', (tester) async {
      tabletPortrait(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(TrackerHarness(now: () => now, days: {2026: [], 2027: []}).widget);
      await tester.timedDrag(find.byType(ZoomStage), const Offset(-300, 0), const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(zoom(tester).period, ZoomPeriod.year(2027));
      tester.semantics.tap(find.semantics.byLabel(LanguageProvider.formatLongDate(Language.en, DateTime.utc(2027, 3, 5))));
      await tester.pumpAndSettle();
      expect(find.text('5 Mar 2027'), findsOneWidget, reason: 'a day of the grid, read and touched: its editor');
      Navigator.of(tester.element(find.byType(CellEditorDialog))).pop();
      await tester.pumpAndSettle();
      tester.semantics.tap(find.semantics.byLabel('Open March'));
      await tester.pumpAndSettle();
      expect(zoom(tester).period, ZoomPeriod.month(2027, 3));
      semantics.dispose();
    });

    testWidgets('the arrows turn the months, and the year follows into January', (tester) async {
      tabletPortrait(tester);
      final rec = await recordingAudio();
      final years = <int>[];
      final h = TrackerHarness(audio: rec.service, usages: true, now: () => now, days: {2026: [], 2027: []}, onYearChanged: years.add);
      await tester.pumpWidget(h.widget);
      await tester.tap(find.byKey(const Key('grid.month.12')));
      await tester.pumpAndSettle();
      tester.widget<SwipeNav>(find.byType(SwipeNav).first).onNext();
      await tester.pumpAndSettle();
      expect([month(tester).year, month(tester).month], [2027, 1]);
      expect(years, [2027]);
      expect(h.cells.currentYear, 2027);
      expect(rec.players.played, [SoundCue.panelOpen, SoundCue.stepNext]);
      expect(h.noted, contains(Usage.pageArrows));
      expect(h.noted.where((u) => u == Usage.viewZoomed), hasLength(1), reason: '« une entrée dans la vue Mois ou Semaine », not a page turned');
    });

    testWidgets('in the month, a row coloured with the brush, the editor on a row without', (tester) async {
      tabletPortrait(tester);
      final h = TrackerHarness(usages: true, now: () => now);
      await tester.pumpWidget(h.widget);
      await tester.tap(find.byKey(const Key('grid.month.11')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sport').first);
      await tester.pump();
      await tester.tap(find.byKey(const Key('month.row.12')));
      await tester.pump();
      expect(h.cells.getCell(11, 12)?.color, '#FFEC99');
      expect(h.noted, contains(Usage.fillBrush));
      await tester.tap(find.text('Sport').first); // the brush put down
      await tester.pump();
      await tester.tap(find.byKey(const Key('month.row.13')));
      await tester.pumpAndSettle();
      expect(find.text('13 Nov 2026'), findsOneWidget);
    });

    testWidgets('the week of 28 December: the 1st of January is 2027\'s, and it pops there', (tester) async {
      tabletPortrait(tester);
      final h = TrackerHarness(now: () => now, days: {2026: [], 2027: []});
      await tester.pumpWidget(h.widget);
      await tester.tap(find.byKey(const Key('grid.month.12')));
      await tester.pumpAndSettle();
      zoom(tester).zoomTo(ZoomLevel.week); // December is not today's month: the week of its 1st
      await tester.pumpAndSettle();
      for (var i = 0; i < 4; i++) {
        tester.widget<SwipeNav>(find.byType(SwipeNav).first).onNext();
        await tester.pumpAndSettle();
      }
      expect(tester.widget<WeekList>(find.byType(WeekList)).monday, DateTime.utc(2026, 12, 28));
      await tester.tap(find.text('Sport').first);
      await tester.pump();
      await tester.tap(find.byKey(const Key('week.row.4')));
      await tester.pump();
      expect(h.cells.cellsFor('p0', 2027)!.get(1, 1)?.color, '#FFEC99');
      expect(h.cells.cellsFor('p0', 2026)!.values, isEmpty);
      expect(h.cells.currentYear, 2026, reason: 'the week is its Thursday\'s: 2026');
      expect(find.descendant(of: find.byType(WeekList), matching: find.byType(DotPop)), findsOneWidget, reason: 'the pop by page, not by the year shown (amendment 8)');
    });

    testWidgets('Aujourd\'hui from March 2025 goes to November 2026 and opens today', (tester) async {
      tabletPortrait(tester);
      final years = <int>[];
      final h = TrackerHarness(now: () => now, year: 2025, days: {2025: [], 2026: []}, onYearChanged: years.add);
      await tester.pumpWidget(h.widget);
      await tester.tap(find.byKey(const Key('grid.month.3')));
      await tester.pumpAndSettle();
      expect([month(tester).year, month(tester).month], [2025, 3]);
      await tester.tap(find.text('Today').first);
      await tester.pumpAndSettle();
      expect([month(tester).year, month(tester).month], [2026, 11]);
      expect(find.text('24 Nov 2026'), findsOneWidget);
      expect(years, [2026]);
      expect(h.cells.currentYear, 2026);
    });

    testWidgets('Aujourd\'hui touched while a path plays does nothing; a reminder then waits for the path, and goes to today', (tester) async {
      tabletPortrait(tester);
      final tap = ValueNotifier(0);
      final h = TrackerHarness(now: () => now, year: 2025, days: {2025: [], 2026: []}, openToday: tap);
      await tester.pumpWidget(h.widget);
      await tester.tap(find.byKey(const Key('grid.month.3')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('zoom.level.week')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(zoom(tester).busy, isTrue);
      await tester.tap(find.text('Today').first);
      await tester.pumpAndSettle();
      expect(find.byType(CellEditorDialog), findsNothing, reason: 'the tap, like the selector\'s, does nothing meanwhile');
      expect([zoom(tester).period.level, zoom(tester).period.year], [ZoomLevel.week, 2025]);
      await tester.tap(find.byKey(const Key('zoom.level.month')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(zoom(tester).busy, isTrue);
      tap.value = 1;
      await tester.pumpAndSettle();
      expect(find.text('24 Nov 2026'), findsOneWidget, reason: 'the reminder is not lost');
      expect(zoom(tester).period, ZoomPeriod.month(2026, 11), reason: 'and the view went to today');
    });

    // Chantier 12, amendment A1: a widget tapped while its tracker is on screen.
    testWidgets('a widget tap moves the open tracker to its period', (tester) async {
      tabletPortrait(tester);
      final period = ValueNotifier<(int, ZoomPeriod?)>((0, null));
      final years = <int>[];
      final h = TrackerHarness(now: () => now, year: 2025, days: {2025: [], 2026: []}, openPeriod: period, onYearChanged: years.add);
      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();
      expect(zoom(tester).period, ZoomPeriod.year(2025), reason: 'restored on another year');
      period.value = (1, ZoomPeriod.month(2026, 11));
      await tester.pumpAndSettle();
      expect(zoom(tester).period, ZoomPeriod.month(2026, 11), reason: 'widget 3: this month');
      await tester.tap(find.byKey(const Key('zoom.level.year')));
      await tester.pumpAndSettle();
      expect(zoom(tester).period.level, ZoomLevel.year);
      period.notifyListeners(); // a rebuild, the same tap
      await tester.pumpAndSettle();
      expect(zoom(tester).period.level, ZoomLevel.year, reason: 'never on a mere rebuild');
      period.value = (2, ZoomPeriod.year(2026));
      await tester.pumpAndSettle();
      expect(zoom(tester).period, ZoomPeriod.year(2026), reason: 'widget 4: this year');
      expect(years.last, 2026);
      expect(find.byType(CellEditorDialog), findsNothing);
    });

    testWidgets('a tracker opened by a widget starts on its period', (tester) async {
      tabletPortrait(tester);
      final h = TrackerHarness(now: () => now, year: 2026, days: {2025: [], 2026: []}, openPeriod: ValueNotifier((1, ZoomPeriod.month(2026, 11))));
      await tester.pumpWidget(h.widget);
      await tester.pumpAndSettle();
      expect(zoom(tester).period, ZoomPeriod.month(2026, 11));
    });

    testWidgets('today is the screen\'s clock: the grid\'s ring and Aujourd\'hui\'s dot (amendment 5)', (tester) async {
      tabletPortrait(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now, days: {2026: [cell(2026, 11, 24)]}).widget);
      final today = tester.widget<TrackerGrid>(find.byType(TrackerGrid)).today!;
      expect([today.year, today.month, today.day], [2026, 11, 24]);
      expect(find.byIcon(Icons.add), findsNothing, reason: 'today coloured: the dot wears its colour');
    });

    Finder inPeriod(Object text) => find.descendant(of: find.byKey(const Key('zoom.period')), matching: text is Type ? find.byType(text) : find.text(text as String));
    Rect shell(WidgetTester tester) => tester.getRect(find.byKey(const Key('tracker.shell')));

    testWidgets('a tracker opens on the year: its period, and the year marked in the selector', (tester) async {
      tabletPortrait(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      expect(inPeriod('2026'), findsOneWidget);
      expect(tester.getSemantics(find.byKey(const Key('zoom.level.year'))), isSemantics(isButton: true, isSelected: true, label: 'YEAR'));
      expect(tester.getSemantics(find.byKey(const Key('zoom.level.month'))), isSemantics(isButton: true, isSelected: false, label: 'MONTH'));
      semantics.dispose();
    });

    testWidgets('the period\'s arrows say what they do; the period is read whole', (tester) async {
      tabletPortrait(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      await tester.tap(find.byKey(const Key('zoom.level.week')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Previous period'), findsOneWidget);
      expect(find.bySemanticsLabel('Next period'), findsOneWidget);
      expect(find.bySemanticsLabel('23 – 29 NOV 2026'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('MONTH opens this month, with its sound and its usages; the period says it', (tester) async {
      tabletPortrait(tester);
      final rec = await recordingAudio();
      final h = TrackerHarness(audio: rec.service, usages: true, now: () => now);
      await tester.pumpWidget(h.widget);
      await tester.tap(find.byKey(const Key('zoom.level.month')));
      await tester.pumpAndSettle();
      expect([month(tester).year, month(tester).month], [2026, 11]);
      expect(inPeriod('NOVEMBER'), findsOneWidget);
      expect(inPeriod('2026'), findsOneWidget);
      expect(rec.players.played, [SoundCue.panelOpen]);
      expect(h.noted, containsAll([Usage.zoomSelector, Usage.viewZoomed]));
    });

    testWidgets('a week in the bar: its start, its end and its year, each on its line', (tester) async {
      tabletPortrait(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      await tester.tap(find.byKey(const Key('zoom.level.week')));
      await tester.pumpAndSettle();
      expect(tester.widget<WeekList>(find.byType(WeekList)).monday, DateTime.utc(2026, 11, 23), reason: 'from the year, through the month: today\'s week');
      for (final line in ['23 – 29', 'NOV', '2026']) {
        expect(inPeriod(line), findsOneWidget, reason: line);
      }
    });

    testWidgets('the shell takes the whole width in the month, the year\'s width at the year; folding keeps the month\'s', (tester) async {
      tabletPortrait(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      final year = shell(tester).width;
      expect(year, lessThan(591));
      await tester.tap(find.byKey(const Key('zoom.level.month')));
      await tester.pumpAndSettle();
      expect(shell(tester).width, closeTo(592, 0.5));
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(shell(tester).width, closeTo(592, 0.5), reason: 'folded, the list takes the room');
      await tester.tap(find.byKey(const Key('zoom.level.year')));
      await tester.pumpAndSettle();
      expect(shell(tester).width, lessThan(year - 50), reason: 'the year, folded: its own narrower width');
    });

    testWidgets('landscape: the left panel stays where the year puts it, the shell grows to 4 px from the right edge, the banner keeps its slot', (tester) async {
      landscape(tester);
      ignoreOverflowUnderTestFont(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      await tester.pump();
      final atYear = shell(tester);
      final banner = tester.getRect(find.byType(AdBannerWidget));
      expect(atYear.right, lessThan(880));
      await tester.tap(find.byKey(const Key('zoom.level.month')));
      await tester.pumpAndSettle();
      expect(shell(tester).left, closeTo(atYear.left, 0.01));
      expect(shell(tester).right, closeTo(896, 0.01));
      expect(tester.getRect(find.byType(AdBannerWidget)), banner);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect([shell(tester).left, shell(tester).right], [closeTo(atYear.left, 0.01), closeTo(896, 0.01)], reason: 'folded in the month: the same shell');
    });

    testWidgets('landscape: the period\'s box keeps one height, so the selector and the arrows stay put from the year to the month to the week (Charles, 2026-12-10)', (tester) async {
      landscape(tester);
      ignoreOverflowUnderTestFont(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      await tester.pump();
      final period = find.byKey(const Key('zoom.period'));
      final prev = find.bySemanticsLabel('Previous period');
      Rect at(String key) => tester.getRect(find.byKey(Key(key)));
      final year = (box: tester.getSize(period).height, level: at('zoom.level.year').top, arrow: tester.getCenter(prev).dy);
      for (final level in ['zoom.level.month', 'zoom.level.week']) {
        await tester.tap(find.byKey(Key(level)));
        await tester.pumpAndSettle();
        expect(tester.getSize(period).height, closeTo(year.box, 0.01), reason: level);
        expect(at('zoom.level.year').top, closeTo(year.level, 0.01), reason: '$level: the buttons do not move');
        expect(tester.getCenter(prev).dy, closeTo(year.arrow, 0.01), reason: '$level: nor the arrows');
      }
    });

    testWidgets('landscape: folding the bar at the year moves neither the panel nor the banner\'s width — the ad is never reloaded by a fold', (tester) async {
      landscape(tester);
      ignoreOverflowUnderTestFont(tester);
      // The banner's width is the room left of the shell, read from its anchor.
      await tester.pumpWidget(TrackerHarness(anchors: MorphAnchors(), now: () => now).widget);
      await tester.pumpAndSettle();
      double? banner() => tester.widget<AdBannerWidget>(find.byType(AdBannerWidget)).width;
      final before = (shell(tester).left, banner());
      expect(before.$2, isNotNull);
      final seen = <double?>{};
      await tester.tap(find.byIcon(Icons.chevron_left));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        seen.add(banner());
      }
      expect(tester.getSize(find.byKey(const Key('tracker.bar'))).width, 32);
      expect(seen, {before.$2}, reason: 'one width all along the fold');
      expect(shell(tester).left, before.$1);
    });

    testWidgets('folded, the selector is Y · M · W and still works; the period on its side, without arrows', (tester) async {
      tabletPortrait(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      for (final (level, letter) in [('year', 'Y'), ('month', 'M'), ('week', 'W')]) {
        expect(find.descendant(of: find.byKey(Key('zoom.level.$level')), matching: find.text(letter)), findsOneWidget, reason: level);
      }
      await tester.tap(find.byKey(const Key('zoom.level.month')));
      await tester.pumpAndSettle();
      expect([month(tester).year, month(tester).month], [2026, 11]);
      expect(inPeriod(RotatedBox), findsOneWidget);
      expect(inPeriod('NOVEMBER 2026'), findsOneWidget);
      expect(inPeriod(SwipeNav), findsNothing);
    });

    testWidgets('under reduced motion the bar folds at once', (tester) async {
      tabletPortrait(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pump();
      expect(tester.getSize(find.byKey(const Key('tracker.bar'))).width, 32);
    });

    testWidgets('the selector or an arrow touched while a finger turns the page does nothing (amendment 16)', (tester) async {
      tabletPortrait(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      final g = await tester.startGesture(tester.getCenter(find.byType(ZoomStage)));
      await g.moveBy(const Offset(-20, 0));
      await g.moveBy(const Offset(-20, 0));
      await tester.pump();
      await tester.tap(find.byKey(const Key('zoom.level.month')));
      tester.widget<SwipeNav>(find.byType(SwipeNav).first).onNext();
      await tester.pump();
      expect(zoom(tester).period, ZoomPeriod.year(2026));
      await g.moveBy(const Offset(40, 0)); // back where it began: the page stays
      await g.up();
      await tester.pumpAndSettle();
      expect(zoom(tester).period, ZoomPeriod.year(2026));
      expect(find.byType(MonthList), findsNothing);
    });

    double bar(WidgetTester tester) => tester.getSize(find.byKey(const Key('tracker.bar'))).width;

    testWidgets('a swipe left on the bar folds it, right unfolds it, each with its sound and usage', (tester) async {
      tabletPortrait(tester);
      final rec = await recordingAudio();
      final h = TrackerHarness(audio: rec.service, usages: true, now: () => now);
      await tester.pumpWidget(h.widget);
      await tester.timedDrag(find.text('Sport').first, const Offset(-60, 0), const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(bar(tester), 32);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      expect(find.descendant(of: find.byKey(const Key('zoom.level.year')), matching: find.text('Y')), findsOneWidget);
      expect(rec.players.played, [SoundCue.panelClose]);
      expect(h.noted, contains(Usage.sidebarSwipe));
      await tester.timedDrag(find.byKey(const Key('tracker.bar')), const Offset(60, 0), const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(bar(tester), 140);
      expect(find.byIcon(Icons.chevron_left), findsOneWidget);
      expect(rec.players.played, [SoundCue.panelClose, SoundCue.panelOpen]);
    });

    testWidgets('the bar follows the finger, and a short slow drag goes back without a sound', (tester) async {
      tabletPortrait(tester);
      final rec = await recordingAudio();
      await tester.pumpWidget(TrackerHarness(audio: rec.service, now: () => now).widget);
      final g = await tester.startGesture(tester.getCenter(find.text('Sport').first));
      await g.moveBy(const Offset(-12, 0));
      await tester.pump();
      expect(bar(tester), 140, reason: 'recognised past 9 px, it starts from there: no jump of the slop');
      await g.moveBy(const Offset(-10, 0));
      await tester.pump();
      expect(bar(tester), closeTo(130, 0.01), reason: 'then it follows the finger');
      await g.moveBy(const Offset(-10, 0));
      await tester.pump();
      expect(opacityOver(tester, find.text('Sport')), allOf(greaterThan(0.2), lessThan(0.9)), reason: 'what goes fades');
      expect(opacityOver(tester, find.text('YEAR')), 1, reason: 'the selector swaps at the half, unfaded');
      await g.up();
      await tester.pumpAndSettle();
      expect(bar(tester), 140);
      expect(rec.players.played, isEmpty);
    });

    testWidgets('a drag on the period row changes the period, never folds', (tester) async {
      tabletPortrait(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now, days: {2026: [], 2027: []}).widget);
      await tester.timedDrag(find.byKey(const Key('zoom.period')), const Offset(-60, 0), const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(zoom(tester).period, ZoomPeriod.year(2027));
      expect(bar(tester), 140);
    });

    testWidgets('a vertical drag on a long legend scrolls it; a tap on a legend still picks the brush', (tester) async {
      tabletPortrait(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now, moreLegends: 20).widget);
      final list = find.descendant(of: find.byKey(const Key('tracker.bar')), matching: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down));
      await tester.drag(find.text('More 3'), const Offset(-4, -80));
      await tester.pumpAndSettle();
      expect(tester.state<ScrollableState>(list).position.pixels, greaterThan(0));
      expect(bar(tester), 140);
      await tester.tap(find.text('More 6'));
      await tester.pump();
      expect(TrackerScreen.brushing.value, isTrue);
    });

    testWidgets('read by a screen reader, the chevron says what it does; the drag is a touch shortcut', (tester) async {
      tabletPortrait(tester);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      expect(find.bySemanticsLabel('Fold the panel'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Unfold the panel'), findsOneWidget);
      expect(find.bySemanticsLabel('2026'), findsOneWidget, reason: 'the period, a node of its own');
      semantics.dispose();
    });

    testWidgets('the chevron notes its usage', (tester) async {
      tabletPortrait(tester);
      final h = TrackerHarness(usages: true, now: () => now);
      await tester.pumpWidget(h.widget);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(h.noted, contains(Usage.sidebarChevron));
    });

    testWidgets('folded, the bar unfolds from its inner edge and the way back ignores it; the margin still goes back', (tester) async {
      tabletPortrait(tester);
      var backs = 0;
      await tester.pumpWidget(BackSwipe(
        onBack: () => backs++,
        excludes: (p) => TrackerScreen.foldedBarHit?.call(p) ?? false,
        child: TrackerHarness(now: () => now).widget,
      ));
      await tester.tap(find.byKey(const Key('zoom.level.month'))); // the shell from edge to edge
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      final left = tester.getTopLeft(find.byKey(const Key('tracker.bar')));
      expect(left.dx + 6, lessThan(BackSwipe.edgeWidth));
      await tester.timedDragFrom(left + const Offset(6, 200), const Offset(80, 0), const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(bar(tester), 140);
      expect(backs, 0);
      await tester.timedDragFrom(Offset(4, left.dy + 200), const Offset(80, 0), const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(backs, 1);
      await tester.pumpWidget(const SizedBox());
      expect(TrackerScreen.foldedBarHit, isNull, reason: 'the screen gone, its test goes with it');
    });

    testWidgets('the way back\'s tip waits for the bar unfolded (amendment 13)', (tester) async {
      tabletPortrait(tester);
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      TipTarget? backEdge() => tester.widget<TipHost>(find.byType(TipHost)).target(TipId.backEdge);
      expect(backEdge(), isNotNull);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(backEdge(), isNull);
    });

    testWidgets('under reduced motion the bar still follows the finger, and its end comes at once', (tester) async {
      tabletPortrait(tester);
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await tester.pumpWidget(TrackerHarness(now: () => now).widget);
      final g = await tester.startGesture(tester.getCenter(find.text('Sport').first));
      await g.moveBy(const Offset(-30, 0));
      await g.moveBy(const Offset(-40, 0));
      await tester.pump();
      expect(bar(tester), allOf(greaterThan(32), lessThan(140)), reason: 'under the finger');
      await g.up();
      await tester.pump();
      expect(bar(tester), 32);
    });

    testWidgets('closing from the month: no grid anchored, so the close fades (amendment 16)', (tester) async {
      tabletPortrait(tester);
      final anchors = MorphAnchors();
      await tester.pumpWidget(TrackerHarness(anchors: anchors, now: () => now).widget);
      expect(anchors.gridGeometry, isNotNull);
      await tester.tap(find.byKey(const Key('grid.month.11')));
      await tester.pumpAndSettle();
      expect(anchors.gridGeometry, isNull);
      zoom(tester).zoomTo(ZoomLevel.year);
      await tester.pumpAndSettle();
      expect(anchors.gridGeometry, isNotNull);
    });
  });
}
