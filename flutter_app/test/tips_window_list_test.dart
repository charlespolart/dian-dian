import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/screens/tracker_screen.dart';
import 'package:dian_dian/services/ad_service.dart';
import 'package:dian_dian/widgets/cell_editor_dialog.dart';
import 'package:dian_dian/widgets/tip_host.dart';
import 'package:dian_dian/widgets/tip_overlay.dart';

import 'helpers.dart';
import 'page_list_screen_test.dart' show ListHarness;
import 'tracker_screen_test.dart' show TrackerHarness;

// Chantier 8, lot 1, task 5: tip 4 in the day's window, tip 9 on the list,
// and the gestures of the window and the list.

CellModel cell(int day, {String? comment}) =>
    CellModel(pageId: 'p0', year: 2026, month: 12, day: day, color: '#FFEC99', comment: comment, updatedAt: '');

const tip4 = "Add a few words: you'll read them at a glance in the Month view.";
const tip9 = 'Track something else alongside: sleep, sport, reading…';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AdService().disable();
  });

  final clock = DateTime(2026, 12, 9, 20);

  /// The tracker screen of five coloured days, tip 1 known: the window's tips only.
  Future<TrackerHarness> tracker(WidgetTester tester, {String? comment}) async {
    tabletPortrait(tester);
    final h = TrackerHarness(tips: true, now: () => clock, days: {2026: [for (var d = 5; d <= 9; d++) cell(d, comment: d == 9 ? comment : null)]});
    await tester.runAsync(() => h.journal!.sessionStarted('u1'));
    h.journal!.note(Usage.fillGrid);
    await tester.pumpWidget(h.widget);
    await tester.pump(const Duration(milliseconds: 100));
    return h;
  }

  Future<void> openDay(WidgetTester tester, int day) async {
    CellEditorDialog.show(tester.element(find.byType(TrackerScreen)), month: 12, day: day, year: 2026, fromDay: true);
    await tester.pump(); // the entrance starts
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
  }

  Rect framed(WidgetTester tester) {
    final overlay = tester.widget<TipOverlay>(find.byType(TipOverlay).last);
    return overlay.targets.first.shift(tester.getTopLeft(find.byType(TipHost).last));
  }

  testWidgets('tip 4 on a coloured day: « + Comment » framed at once; a comment saved succeeds, shown in the window', (tester) async {
    final h = await tracker(tester);
    await openDay(tester, 9);
    expect(find.text(tip4), findsOneWidget);
    await tester.tapAt(framed(tester).center);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField).last, 'Une belle journée');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(tip4), findsNothing, reason: 'hidden while typing');
    expect(h.journal!.showing?.id, TipId.comment, reason: 'hidden, not gone');
    await tester.tap(find.text('OK').last);
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.tipEvents, ['tip.shown.comment', 'tip.done.comment']);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text("THAT'S IT!"), findsOneWidget);
  });

  testWidgets('tip 4 on a new day: the field framed; the colour rows do not chase it; saved with a comment: done, its success, then the window goes', (tester) async {
    final h = await tracker(tester);
    await openDay(tester, 2);
    expect(find.text(tip4), findsOneWidget);
    await tester.tap(find.text('Sport').last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(h.journal!.showing?.id, TipId.comment, reason: 'the colour is the window\'s first step');
    await tester.enterText(find.byType(TextField).last, 'Footing');
    await tester.tap(find.text('OK').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(h.tipEvents, ['tip.shown.comment', 'tip.done.comment']);
    expect(find.text("THAT'S IT!"), findsOneWidget, reason: 'the window waits for its success (final review, M2)');
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(h.journal!.showing, isNull);
  });

  testWidgets('tip 4 never when the account has a comment', (tester) async {
    final h = await tracker(tester, comment: 'déjà');
    await openDay(tester, 2);
    expect(find.text(tip4), findsNothing);
    expect(h.tipEvents, isEmpty);
  });

  testWidgets('the date\'s gesture from the notebook: a ghost finger; a swipe on the date is the gesture', (tester) async {
    final h = await tracker(tester);
    h.journal!.understood(); // nothing showing
    await openDay(tester, 9);
    h.journal!.ignored(); // tip 4 aside
    h.journal!.showFromNotebook(TipId.dateSwipe);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('tip.finger')), findsOneWidget);
    final date = framed(tester);
    await tester.dragFrom(date.center + const Offset(40, 0), const Offset(-120, 0));
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.tipEvents, containsAllInOrder(['tip.shown.date_swipe.notebook', 'tip.done.date_swipe.notebook']));
  });

  Future<ListHarness> list(WidgetTester tester, {int pages = 1, int cells = 5}) async {
    phone(tester);
    var now = DateTime(2026, 12, 7, 20);
    final h = ListHarness(pageCount: pages, tips: true, clock: () => now);
    h.cells.applyCopy({
      'p0': {2026: YearCells.fromList('p0', 2026, [for (var d = 1; d <= cells; d++) cell(d)])},
    });
    await tester.runAsync(() => h.journal!.sessionStarted('u1'));
    for (final d in [8, 9]) {
      now = DateTime(2026, 12, d, 20);
      h.journal!.note(Usage.fillGrid);
    }
    await tester.pumpWidget(h.widget);
    return h;
  }

  testWidgets('tip 9 on arrival on the list: + framed; a tracker made from it succeeds', (tester) async {
    final h = await list(tester);
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(tip9), findsOneWidget);
    await tester.tapAt(framed(tester).center);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cycle').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cycle').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('+ Create').last);
    await tester.tap(find.text('+ Create').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('healthConsent.accept'))); // a Cycle asks its consent first (open points)
    await tester.pump(const Duration(milliseconds: 500));
    expect(h.tipEvents, ['tip.shown.second_tracker', 'tip.done.second_tracker']);
  });

  testWidgets('tip 9 never with two trackers', (tester) async {
    final h = await list(tester, pages: 2);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text(tip9), findsNothing);
    expect(h.tipEvents, isEmpty);
  });

  testWidgets('a tracker moved by its handle: tracker.reorder', (tester) async {
    final h = await list(tester, pages: 2, cells: 0);
    await tester.pump(const Duration(seconds: 1));
    final from = tester.getCenter(find.text('≡').first);
    final to = tester.getCenter(find.text('≡').last);
    final g = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(Offset.lerp(from, to, i / 10)!);
      await tester.pump(const Duration(milliseconds: 30));
    }
    await g.up();
    await tester.pump(const Duration(milliseconds: 500));
    expect(h.journal!.record.count(Usage.reorder), 1);
  });
}
