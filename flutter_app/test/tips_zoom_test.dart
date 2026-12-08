import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/data/zoom.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/widgets/tip_host.dart';
import 'package:dian_dian/widgets/tip_overlay.dart';
import 'package:dian_dian/widgets/zoom_stage.dart';

import 'helpers.dart';
import 'tracker_screen_test.dart' show TrackerHarness;

// Chantier 8, lot 2: the zoom's tips on the tracker screen (5, 6, 7), and
// tips 1 and 3 in every view.

CellModel cell(int month, int day, {String color = '#FFEC99', String? comment}) =>
    CellModel(pageId: 'p0', year: 2026, month: month, day: day, color: color, comment: comment, updatedAt: '');

/// December coloured from the 1st to the 9th (today): tips 1 to 3 do not hold.
List<CellModel> december({Map<int, String> comments = const {}, int upTo = 9}) => [for (var d = 1; d <= upTo; d++) cell(12, d, comment: comments[d])];

final long = 'Une journée très longue, avec beaucoup de choses à raconter sur ce qui est arrivé. ' * 3;

const pinchText = 'Spread two fingers on a month to open it. Or tap its letter.';
const monthSwipe = 'Swipe left or right to change the month.';
const weekSwipe = 'Swipe left or right to change the week.';
const barText = 'Push the bar to the left: your comments get the room. To the right, it comes back.';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ZoomController.debugForget(); // the months opened, remembered across screens
  });

  final clock = DateTime(2026, 12, 9, 20);

  Future<TrackerHarness> open(WidgetTester tester,
      {List<CellModel>? days, List<String> notes = const [], Map<String, dynamic> page = const {}, DateTime? at, bool wide = false}) async {
    // The test font is wider than the app's: a phone's sidebar overflows,
    // and the landscape one's stats by a few pixels (here only).
    if (wide) {
      landscape(tester);
      ignoreOverflowUnderTestFont(tester);
    } else {
      tabletPortrait(tester);
    }
    final today = at ?? clock;
    final h = TrackerHarness(tips: true, now: () => today, days: {2026: days ?? december()}, page: page);
    await tester.runAsync(() => h.journal!.sessionStarted('u1'));
    for (final n in notes) {
      h.journal!.note(n);
    }
    await tester.pumpWidget(h.widget);
    return h;
  }

  Future<void> still(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump(const Duration(milliseconds: 300));
  }

  ZoomController zoom(WidgetTester tester) => tester.widget<ZoomStage>(find.byType(ZoomStage)).controller;

  /// The path played (the year to the week passes through the month).
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    for (var i = 0; i < 40 && zoom(tester).busy; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(Duration.zero); // the prompt's at-once timer
    await tester.pump();
  }

  /// A level from the selector, its path played.
  Future<void> select(WidgetTester tester, String level) async {
    await tester.tap(find.byKey(Key('zoom.level.$level')));
    await settle(tester);
  }

  /// Low on the stage, clear of a bubble placed above a course.
  Offset low(WidgetTester tester) {
    final r = tester.getRect(find.byType(ZoomStage));
    return Offset(r.center.dx, r.top + 0.85 * r.height);
  }

  /// Two fingers spreading by [by] about [mid], up and down (December's
  /// column is at the stage's edge), then lifted; the path played.
  Future<void> spread(WidgetTester tester, Offset mid, {double by = 160}) async {
    var clock = Duration.zero;
    final a = await tester.createGesture();
    await a.down(mid - const Offset(0, 20), timeStamp: clock);
    final b = await tester.createGesture();
    await b.down(mid + const Offset(0, 20), timeStamp: clock);
    for (var i = 0; i < 8; i++) {
      clock += const Duration(milliseconds: 16);
      await a.moveBy(Offset(0, -by / 16), timeStamp: clock);
      await b.moveBy(Offset(0, by / 16), timeStamp: clock);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await a.up(timeStamp: clock);
    await b.up(timeStamp: clock);
    await settle(tester);
  }

  Offset dot(WidgetTester tester, int month, int day) => tester.getCenter(find.byKey(Key('grid.day.$month-$day')));

  group('tip 5, open a month', () {
    testWidgets('after 1.5 s on this year: the column lit, two fingers, no frame; a pinch succeeds', (tester) async {
      final h = await open(tester);
      await still(tester);
      expect(find.text(pinchText), findsOneWidget);
      expect(tester.widget<TipOverlay>(find.byType(TipOverlay)).targets, isEmpty, reason: 'no frame');
      final lit = tester.getRect(find.byKey(const Key('grid.lit')));
      expect(lit.center.dx, closeTo(dot(tester, 12, 9).dx, 1.01), reason: "December's column (kept inside the grid: 2 pt less on the right)");
      expect(find.byKey(const Key('tip.finger.a')), findsOneWidget);
      final fingers = (tester.getCenter(find.byKey(const Key('tip.finger.a'))) + tester.getCenter(find.byKey(const Key('tip.finger.b')))) / 2;
      expect(fingers, offsetMoreOrLessEquals(dot(tester, 12, 9), epsilon: 0.5), reason: "at the column, today's height");

      await spread(tester, dot(tester, 12, 9));
      expect(zoom(tester).period, ZoomPeriod.month(2026, 12));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text("THAT'S IT!"), findsOneWidget);
      expect(h.tipEvents, ['tip.shown.open_month', 'tip.done.open_month']);
      expect(find.byKey(const Key('grid.lit')), findsNothing);
      // Back to the year while « THAT'S IT! » holds: no light there.
      await select(tester, 'year');
      expect(h.journal!.showing?.success, isTrue);
      expect(find.byKey(const Key('grid.lit')), findsNothing);
    });

    testWidgets('« GOT IT » puts it away, and the light with it', (tester) async {
      final h = await open(tester);
      await still(tester);
      expect(find.byKey(const Key('grid.lit')), findsOneWidget);
      await tester.tap(find.text('GOT IT'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(); // the light follows the bubble, a frame later
      expect(find.byKey(const Key('grid.lit')), findsNothing);
      expect(h.journal!.record.state(TipId.openMonth).end, TipEnd.dismissed);
    });

    testWidgets('a letter opens the month instead — the tip leaves, counted once', (tester) async {
      final h = await open(tester);
      await still(tester);
      expect(find.text(pinchText), findsOneWidget);
      final rowStep = dot(tester, 12, 2).dy - dot(tester, 12, 1).dy;
      await tester.tapAt(dot(tester, 12, 1) - Offset(0, rowStep)); // the letter « D »
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 400));
      expect(zoom(tester).period, ZoomPeriod.month(2026, 12));
      expect(find.text(pinchText), findsNothing);
      expect(h.journal!.showing, isNull);
      expect(h.journal!.record.state(TipId.openMonth).shows, 1);
      expect(h.journal!.record.state(TipId.openMonth).end, isNull);
    });

    testWidgets('it says « Faster » to someone who opens months with the selector', (tester) async {
      await open(tester, notes: [Usage.zoomSelector]);
      await still(tester);
      expect(find.text('Faster: spread two fingers on a month.'), findsOneWidget);
    });

    testWidgets('it waits: six days this month and no comment; a comment is enough', (tester) async {
      final h = await open(tester, days: december(upTo: 6), page: {'cadence': 'occasional'});
      await still(tester);
      expect(h.journal!.showing, isNull);
    });

    testWidgets('six days with a comment: it shows', (tester) async {
      await open(tester, days: december(upTo: 6, comments: {2: 'ok'}), page: {'cadence': 'occasional'});
      await still(tester);
      expect(find.text(pinchText), findsOneWidget);
    });

    testWidgets('another year on screen: it waits', (tester) async {
      final h = await open(tester);
      zoom(tester).goTo(ZoomPeriod.year(2025));
      await tester.pump(const Duration(milliseconds: 600));
      await still(tester);
      expect(h.journal!.showing, isNull);
      expect(tester.widget<TipHost>(find.byType(TipHost)).facts()!.currentYear, isFalse);
    });

    testWidgets('a trackpad pinch hides it while it plays, then succeeds', (tester) async {
      final h = await open(tester);
      await still(tester);
      expect(find.text(pinchText), findsOneWidget);
      final at = dot(tester, 12, 9);
      final pad = TestPointer(9, PointerDeviceKind.trackpad);
      await tester.sendEventToBinding(pad.panZoomStart(at));
      await tester.sendEventToBinding(pad.panZoomUpdate(at, scale: 1.5));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text(pinchText), findsNothing, reason: 'not over the moving path');
      await tester.sendEventToBinding(pad.panZoomUpdate(at, scale: 3));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.sendEventToBinding(pad.panZoomEnd());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 100));
      expect(zoom(tester).period, ZoomPeriod.month(2026, 12));
      expect(find.text("THAT'S IT!"), findsOneWidget);
      expect(h.tipEvents, ['tip.shown.open_month', 'tip.done.open_month']);
    });

    testWidgets('no tip during a path: a trackpad pinch held from 1.2 s, then 1.5 s calm again', (tester) async {
      final h = await open(tester);
      await tester.pump(const Duration(milliseconds: 1200));
      final at = dot(tester, 12, 9);
      final pad = TestPointer(9, PointerDeviceKind.trackpad);
      await tester.sendEventToBinding(pad.panZoomStart(at));
      await tester.sendEventToBinding(pad.panZoomUpdate(at, scale: 1.02));
      await tester.pump(const Duration(milliseconds: 600));
      expect(h.journal!.showing, isNull);
      await tester.sendEventToBinding(pad.panZoomEnd());
      await tester.pump(const Duration(milliseconds: 1400));
      expect(h.journal!.showing, isNull, reason: 'the full wait after the gesture');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(pinchText), findsOneWidget);
    });
  });

  group('tip 6, turn the pages', () {
    testWidgets('at once on entering the Month view after two arrows; a swipe succeeds', (tester) async {
      final h = await open(tester, notes: [Usage.zoomPinch, Usage.pageArrows, Usage.pageArrows]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'month');
      expect(find.text(monthSwipe), findsOneWidget, reason: 'at once, not after 1.5 s');
      expect(find.byKey(const Key('tip.finger')), findsOneWidget);
      expect(tester.widget<TipOverlay>(find.byType(TipOverlay)).targets, isEmpty);
      await tester.timedDragFrom(low(tester), const Offset(-300, 0), const Duration(milliseconds: 400));
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(zoom(tester).period, ZoomPeriod.month(2027, 1));
      expect(find.text("THAT'S IT!"), findsOneWidget);
      expect(h.tipEvents, ['tip.shown.page_swipe', 'tip.done.page_swipe']);
    });

    testWidgets('in the Week view it says « week »', (tester) async {
      await open(tester, notes: [Usage.zoomPinch, Usage.pageArrows, Usage.pageArrows]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'week');
      expect(find.text(weekSwipe), findsOneWidget);
    });

    testWidgets('a pinch to the Week view keeps it, now « week »', (tester) async {
      final h = await open(tester, notes: [Usage.zoomPinch, Usage.pageArrows, Usage.pageArrows]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'month');
      expect(find.text(monthSwipe), findsOneWidget);
      await spread(tester, low(tester));
      expect(zoom(tester).period.level, ZoomLevel.week);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(weekSwipe), findsOneWidget);
      expect(h.journal!.showing?.id, TipId.pageSwipe);
    });

    testWidgets('read aloud (VoiceOver, TalkBack): not offered — the arrows are its buttons', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final h = await open(tester, notes: [Usage.zoomPinch, Usage.pageArrows, Usage.pageArrows]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'month');
      await still(tester);
      expect(h.journal!.showing, isNull);
    });
  });

  group('tip 7, fold the bar', () {
    testWidgets('at once on a Month view with a cut comment and three zoomed views; a swipe on the bar succeeds', (tester) async {
      final h = await open(tester, days: december(comments: {3: long}), notes: [Usage.zoomPinch, Usage.pageSwipe, Usage.viewZoomed, Usage.viewZoomed]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'month');
      expect(find.text(barText), findsOneWidget);
      final bar = tester.getRect(find.byKey(const Key('tracker.bar')));
      final finger = tester.getCenter(find.byKey(const Key('tip.finger')));
      expect(finger.dy, closeTo(bar.center.dy, 0.5), reason: "the bar's middle");
      await tester.timedDrag(find.byKey(const Key('tracker.bar')), const Offset(-120, 0), const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getSize(find.byKey(const Key('tracker.bar'))).width, lessThan(bar.width));
      expect(find.text("THAT'S IT!"), findsOneWidget);
      expect(h.tipEvents, ['tip.shown.sidebar_swipe', 'tip.done.sidebar_swipe']);
    });

    testWidgets('the chevron folds instead — the tip leaves', (tester) async {
      final h = await open(tester, days: december(comments: {3: long}), notes: [Usage.zoomPinch, Usage.pageSwipe, Usage.viewZoomed, Usage.viewZoomed]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'month');
      expect(find.text(barText), findsOneWidget);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(barText), findsNothing);
      expect(h.journal!.showing, isNull);
      expect(h.journal!.record.state(TipId.sidebarSwipe).shows, 1);
    });

    testWidgets('it waits while no comment is cut', (tester) async {
      final h = await open(tester, days: december(comments: {3: 'ok'}), notes: [Usage.zoomPinch, Usage.pageSwipe, Usage.viewZoomed, Usage.viewZoomed]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'month');
      await still(tester);
      expect(h.journal!.showing, isNull);
    });

    testWidgets('a comment cut over several lines in the Week view counts too', (tester) async {
      await open(tester, days: december(comments: {8: long * 4}), notes: [Usage.zoomPinch, Usage.pageSwipe, Usage.viewZoomed, Usage.viewZoomed]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'week');
      expect(find.text(barText), findsOneWidget);
    });
  });

  group("the notebook's « Montrer »", () {
    for (final (id, text) in [(TipId.pageSwipe, monthSwipe), (TipId.sidebarSwipe, barText)]) {
      testWidgets("from the notebook, ${id.wire} plays on this month's Month view at once", (tester) async {
        tabletPortrait(tester);
        final h = TrackerHarness(tips: true, now: () => clock, days: {2026: december()}, startOnMonth: true);
        await tester.runAsync(() => h.journal!.sessionStarted('u1'));
        await tester.pumpWidget(h.widget);
        expect(zoom(tester).period, ZoomPeriod.month(2026, 12), reason: 'opened on the month, no path');
        h.journal!.showFromNotebook(id);
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text(text), findsOneWidget);
        expect(h.tipEvents, ['tip.shown.${id.wire}.notebook']);
      });
    }

    testWidgets('read aloud: still played from the notebook', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      tabletPortrait(tester);
      final h = TrackerHarness(tips: true, now: () => clock, days: {2026: december()}, startOnMonth: true);
      await tester.runAsync(() => h.journal!.sessionStarted('u1'));
      await tester.pumpWidget(h.widget);
      h.journal!.showFromNotebook(TipId.pageSwipe);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(monthSwipe), findsOneWidget);
    });
  });

  group('after the review', () {
    testWidgets("tip 1 waits for a view that shows a recent empty day: a Monday's week shows none", (tester) async {
      // Monday 7 December: the 1st to the 5th coloured, the 6th and 30 November empty.
      final h = await open(tester, at: DateTime(2026, 12, 7, 20), days: [for (var d = 1; d <= 5; d++) cell(12, d)]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'week');
      await still(tester);
      await still(tester);
      expect(h.tipEvents, isNot(contains('tip.shown.other_day')), reason: 'never today framed as « past days »');
    });

    testWidgets('tip 1 stays when a letter opens its month, on the month\'s row of yesterday', (tester) async {
      final h = await open(tester, days: [cell(12, 9)]);
      await still(tester);
      expect(h.journal!.showing?.id, TipId.otherDay);
      final rowStep = dot(tester, 12, 2).dy - dot(tester, 12, 1).dy;
      await tester.tapAt(dot(tester, 12, 1) - Offset(0, rowStep)); // the letter « D »
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 400));
      expect(zoom(tester).period, ZoomPeriod.month(2026, 12));
      expect(h.journal!.showing?.id, TipId.otherDay);
      final framed = tester.widget<TipOverlay>(find.byType(TipOverlay)).targets.single.shift(tester.getTopLeft(find.byType(TipHost)));
      expect(framed.center, offsetMoreOrLessEquals(tester.getCenter(find.byKey(const Key('month.dot.8'))), epsilon: 0.5));
    });

    testWidgets('a week across New Year: tip 1 frames yesterday, 1 January, in the next year', (tester) async {
      final h = await open(tester, at: DateTime(2027, 1, 2, 20), days: [for (var d = 26; d <= 31; d++) cell(12, d)]);
      await tester.pump(const Duration(milliseconds: 100));
      zoom(tester).goTo(ZoomPeriod.week(DateTime.utc(2027, 1, 2)));
      await settle(tester);
      await still(tester);
      expect(find.text('Yesterday counts too: tap a day to color it.'), findsOneWidget);
      final framed = tester.widget<TipOverlay>(find.byType(TipOverlay)).targets.single.shift(tester.getTopLeft(find.byType(TipHost)));
      expect(framed.center, offsetMoreOrLessEquals(tester.getCenter(find.byKey(const Key('week.dot.4'))), epsilon: 0.5));
      expect(h.tipEvents, ['tip.shown.other_day']);
    });

    testWidgets('under reduced motion, tip 7 still comes at once on entering the Month view', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await open(tester, days: december(comments: {3: long}), notes: [Usage.zoomPinch, Usage.pageSwipe, Usage.viewZoomed, Usage.viewZoomed]);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const Key('zoom.level.month')));
      // A device's order: the event's microtasks and a zero timer run
      // before the next frame lays the Month view out.
      await tester.pump(Duration.zero);
      await tester.pump();
      await tester.pump(Duration.zero);
      await tester.pump();
      expect(find.text(barText), findsOneWidget);
    });

    testWidgets("tip 5's light hides with its bubble while a finger holds it", (tester) async {
      await open(tester);
      await still(tester);
      expect(find.byKey(const Key('grid.lit')), findsOneWidget);
      final g = await tester.startGesture(dot(tester, 6, 15));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(); // the light follows the bubble, a frame later
      expect(find.text(pinchText), findsNothing);
      expect(find.byKey(const Key('grid.lit')), findsNothing);
      await g.cancel();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(pinchText), findsOneWidget);
      expect(find.byKey(const Key('grid.lit')), findsOneWidget);
    });

    testWidgets('in landscape, tip 6 at once on the Month view, its finger at 62 % of the page', (tester) async {
      await open(tester, wide: true, notes: [Usage.zoomPinch, Usage.pageArrows, Usage.pageArrows]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'month');
      expect(find.text(monthSwipe), findsOneWidget);
      final stage = tester.getRect(find.byType(ZoomStage));
      expect(tester.getCenter(find.byKey(const Key('tip.finger'))).dy, closeTo(stage.top + 0.62 * stage.height, 0.5));
    });
  });

  group('tips 1 and 3 in every view', () {
    testWidgets("tip 1 in the Month view: yesterday's row dot, any row is the zone", (tester) async {
      final h = await open(tester, days: [cell(12, 9)]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'month'); // before tip 1's 1.5 s in the Year view
      expect(h.journal!.showing, isNull, reason: 'the prompt never jumps the path: tip 1 comes first, after its wait');
      await still(tester);
      expect(find.text('Yesterday counts too: tap a day to color it.'), findsOneWidget);
      final overlay = tester.widget<TipOverlay>(find.byType(TipOverlay));
      final framed = overlay.targets.single.shift(tester.getTopLeft(find.byType(TipHost)));
      expect(framed.center, offsetMoreOrLessEquals(tester.getCenter(find.byKey(const Key('month.dot.8'))), epsilon: 0.5));
      await tester.tap(find.byKey(const Key('month.row.4')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Sport').last);
      await tester.pump();
      await tester.tap(find.text('OK').last);
      await tester.pump(const Duration(milliseconds: 100));
      expect(h.tipEvents, ['tip.shown.other_day', 'tip.done.other_day']);
    });

    testWidgets("the notebook's tip 1 on November's page: its latest empty day, on its own row's dot", (tester) async {
      final h = await open(tester, notes: [Usage.fillGrid]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'month');
      zoom(tester).shift(-1);
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(zoom(tester).period, ZoomPeriod.month(2026, 11));
      h.journal!.showFromNotebook(TipId.otherDay);
      await tester.pump(const Duration(milliseconds: 400));
      final framed = tester.widget<TipOverlay>(find.byType(TipOverlay)).targets.single.shift(tester.getTopLeft(find.byType(TipHost)));
      expect(framed.center, offsetMoreOrLessEquals(tester.getCenter(find.byKey(const Key('month.dot.30'))), epsilon: 0.5), reason: 'thirty rows');
    });

    testWidgets('tip 3 in the Week view frames the empty days the week shows', (tester) async {
      final h = await open(tester, days: [cell(12, 1), cell(12, 9)], notes: [Usage.fillGrid, Usage.fillToday]);
      await tester.pump(const Duration(milliseconds: 100));
      await select(tester, 'week');
      await still(tester);
      expect(find.text('Several days to color? Tap a color…'), findsOneWidget);
      await tester.tap(find.text('Sport').first);
      await tester.pump(const Duration(milliseconds: 500));
      final overlay = tester.widget<TipOverlay>(find.byType(TipOverlay));
      final origin = tester.getTopLeft(find.byType(TipHost));
      expect(overlay.targets.map((r) => r.shift(origin).center).toList(), [
        offsetMoreOrLessEquals(tester.getCenter(find.byKey(const Key('week.dot.1'))), epsilon: 0.5), // the 8th, Tuesday
        offsetMoreOrLessEquals(tester.getCenter(find.byKey(const Key('week.dot.0'))), epsilon: 0.5), // the 7th, Monday
      ], reason: 'the brush days of this week, the latest first');
      expect(h.journal!.showing?.id, TipId.brush);
    });
  });
}
