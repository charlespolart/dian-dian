import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/widgets/marquee_text.dart';
import 'package:dian_dian/widgets/tip_host.dart';
import 'package:dian_dian/widgets/tip_overlay.dart';

import 'helpers.dart';
import 'tracker_screen_test.dart' show TrackerHarness;

// Chantier 8, lot 1, task 4: the tips on the tracker screen (1, 2, 3, 8).

class RecordingAudio extends AudioService {
  RecordingAudio() : super.silent();
  final cues = <SoundCue>[];
  @override
  void play(SoundCue cue) => cues.add(cue);
}

CellModel cell(int month, int day, {String color = '#FFEC99'}) =>
    CellModel(pageId: 'p0', year: 2026, month: month, day: day, color: color, updatedAt: '');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  var clock = DateTime(2026, 12, 9, 20);

  Future<TrackerHarness> open(WidgetTester tester, {List<CellModel> days = const [], Map<String, dynamic> page = const {}, void Function(TrackerHarness h)? before, AudioService? audio, bool noLegend = false}) async {
    tabletPortrait(tester); // the test font is wider than the app's: a phone's sidebar overflows
    final h = TrackerHarness(tips: true, now: () => clock, days: {2026: days}, page: page, audio: audio, noLegend: noLegend);
    await tester.runAsync(() => h.journal!.sessionStarted('u1'));
    before?.call(h);
    await tester.pumpWidget(h.widget);
    return h;
  }

  /// The tip's first framed target, on screen.
  Rect framed(WidgetTester tester) {
    final overlay = tester.widget<TipOverlay>(find.byType(TipOverlay));
    return overlay.targets.first.shift(tester.getTopLeft(find.byType(TipHost)));
  }

  Future<void> still(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump(const Duration(milliseconds: 300));
  }

  setUp(() => clock = DateTime(2026, 12, 9, 20));

  testWidgets('tip 1 on a fresh daily tracker: yesterday framed; colouring it from its window succeeds, shown once back', (tester) async {
    final audio = RecordingAudio();
    final h = await open(tester, days: [cell(12, 9)], audio: audio);
    await still(tester);
    expect(find.text('Yesterday counts too: tap a day to color it.'), findsOneWidget);
    final before = framed(tester);
    await tester.tapAt(before.center);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Yesterday counts too: tap a day to color it.'), findsNothing, reason: 'hidden under the window');
    await tester.tap(find.text('Sport').last); // in the window, above the sidebar's
    await tester.pump();
    await tester.tap(find.text('OK').last);
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.tipEvents, ['tip.shown.other_day', 'tip.done.other_day']);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text("THAT'S IT!"), findsOneWidget);
    expect(audio.cues, contains(SoundCue.select));
    expect(framed(tester).center, offsetMoreOrLessEquals(before.center, epsilon: 0.5), reason: 'I1: the success on the day coloured, not the next empty one');
  });

  testWidgets('M5: « touchez un jour » — another day coloured from the grid is the gesture too, its success on that day', (tester) async {
    final h = await open(tester, days: [cell(12, 9)]);
    await still(tester);
    final yesterday = framed(tester);
    final other = yesterday.shift(Offset(0, -3 * yesterday.height * 1.28)); // three rows up: the 5th
    await tester.tapAt(other.center);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Sport').last);
    await tester.pump();
    await tester.tap(find.text('OK').last);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 400));
    expect(h.tipEvents, ['tip.shown.other_day', 'tip.done.other_day']);
    expect(find.text("THAT'S IT!"), findsOneWidget);
    expect(framed(tester).center.dy, lessThan(yesterday.center.dy - yesterday.height), reason: 'on the day coloured');
  });

  testWidgets('a window the app opens over it: gone, no showing counted', (tester) async {
    final h = await open(tester, days: [cell(12, 9)]);
    await still(tester);
    expect(h.journal!.showing?.id, TipId.otherDay);
    showDialog<void>(context: tester.element(find.text('Sport').first), builder: (_) => const Text('a notice'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(h.journal!.showing, isNull);
    expect(h.journal!.record.state(TipId.otherDay).shows, 0);
  });

  testWidgets('tip 2 on the second usage day: Aujourd\'hui framed; its touch succeeds', (tester) async {
    clock = DateTime(2026, 12, 8, 20);
    final h = await open(tester, days: [cell(12, 1)], before: (h) {
      h.journal!.note(Usage.fillGrid);
      clock = DateTime(2026, 12, 9, 20);
      h.journal!.note(Usage.fillGrid);
    });
    await still(tester);
    expect(find.text("Each day, tap here: today's square opens, even from another year."), findsOneWidget);
    await tester.tapAt(framed(tester).center);
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.tipEvents, ['tip.shown.today_button', 'tip.done.today_button']);
  });

  testWidgets('tip 3, the brush: the last colour, then the days; one showing; its success names the colour', (tester) async {
    final h = await open(tester, days: [cell(12, 1), cell(12, 9)], before: (h) {
      h.journal!.note(Usage.fillGrid);
      h.journal!.note(Usage.fillToday);
    });
    await still(tester);
    expect(find.text('Several days to color? Tap a color…'), findsOneWidget);
    expect(find.text('1/2'), findsOneWidget);
    await tester.tapAt(framed(tester).center);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('…then tap the squares: each one colors in a single tap.'), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);
    await tester.tapAt(framed(tester).center);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(h.tipEvents, ['tip.shown.brush', 'tip.done.brush']);
    expect(find.text('Tap Sport again to put the brush away.'), findsOneWidget);
  });

  testWidgets('tip 3: the brush put away without a day: ignored', (tester) async {
    final h = await open(tester, days: [cell(12, 1), cell(12, 9)], before: (h) {
      h.journal!.note(Usage.fillGrid);
      h.journal!.note(Usage.fillToday);
    });
    await still(tester);
    final chip = framed(tester).center;
    await tester.tapAt(chip);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(chip); // the brush put away
    await tester.pump(const Duration(milliseconds: 400));
    expect(h.journal!.showing, isNull);
    expect(h.tipEvents, ['tip.shown.brush']);
  });

  testWidgets('a tracker without a legend: « Edit » framed; its touch opens the legend and ends the tip (Charles, 2026-12-10)', (tester) async {
    final h = await open(tester, noLegend: true);
    await still(tester);
    expect(find.text('Tap here to create your colors: one per answer.'), findsOneWidget);
    expect(framed(tester).contains(tester.getCenter(find.text('Edit'))), isTrue, reason: 'the legend button');
    await tester.tapAt(framed(tester).center);
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.tipEvents, ['tip.shown.legend', 'tip.done.legend']);
  });

  testWidgets('another tip took the opening: the legend tip still comes; a touch elsewhere, and not again (review of 2026-12-10, C1)', (tester) async {
    await open(tester, noLegend: true, before: (h) {
      h.journal!.showFromNotebook(TipId.reorder);
      h.journal!.ignored();
    });
    await still(tester);
    expect(find.text('Tap here to create your colors: one per answer.'), findsOneWidget);
    await tester.tapAt(tester.getCenter(find.text('Add legends to get started')));
    await still(tester);
    await still(tester);
    expect(find.text('Tap here to create your colors: one per answer.'), findsNothing);
  });

  testWidgets('tip 8: ten coloured days and four usage days: the settings wheel', (tester) async {
    final h = await open(tester, days: [for (var d = 1; d <= 10; d++) cell(11, d), cell(12, 3), cell(12, 4), cell(12, 5), cell(12, 6), cell(12, 7), cell(12, 8), cell(12, 9)], before: (h) {
      // Seven days this month: tip 5 (lot 2) comes before 8 in the path.
      for (final u in [Usage.fillGrid, Usage.fillToday, Usage.fillBrush, Usage.zoomPinch]) {
        h.journal!.note(u);
      }
      for (var d = 6; d <= 9; d++) {
        clock = DateTime(2026, 12, d, 20);
        h.journal!.note(Usage.fillGrid);
      }
    });
    await still(tester);
    expect(find.text('The name, the legend, the habit, the reminder: change it all here.'), findsOneWidget);
    await tester.tapAt(framed(tester).center);
    await tester.pump(const Duration(milliseconds: 100));
    expect(h.tipEvents, ['tip.shown.tracker_settings', 'tip.done.tracker_settings']);
  });

  testWidgets('an occasional tracker: none of tips 1 to 3', (tester) async {
    final h = await open(tester, days: [cell(12, 1)], page: {'cadence': 'occasional'});
    await still(tester);
    expect(h.journal!.showing, isNull);
    expect(h.tipEvents, isEmpty);
  });

  testWidgets('a phone: the title renamed shows « THAT\'S IT! » over it, it does not end unseen', (tester) async {
    // Device check-list, simulator pass: the rename tip ended without its success (the title's field had no target).
    final h = await open(tester, before: (h) => h.journal!.note(Usage.fillGrid));
    phone(tester);
    ignoreOverflowUnderTestFont(tester);
    await tester.pumpWidget(h.widget);
    await tester.pump(const Duration(milliseconds: 100));
    h.journal!.showFromNotebook(TipId.rename);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Tap the title to rename the tracker.'), findsOneWidget);
    await tester.tap(find.byType(MarqueeText).first);
    await tester.pump(const Duration(milliseconds: 300));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3); // the keyboard
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Tap the title to rename the tracker.'), findsNothing, reason: 'hidden while the person types');
    await tester.enterText(find.byType(TextField), 'Mood 2');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    tester.view.resetViewInsets();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text("THAT'S IT!"), findsOneWidget);
    expect(h.journal!.showing?.success, isTrue, reason: 'not ended unseen');
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(h.journal!.showing, isNull, reason: 'it ends after its 1.2 s');
  });

  testWidgets('the notebook\'s tip 1 on a full week: the latest empty day before it (« past days »)', (tester) async {
    final h = await open(tester, days: [for (var d = 2; d <= 9; d++) cell(12, d)], before: (h) => h.journal!.note(Usage.fillGrid));
    await tester.pump(const Duration(milliseconds: 100));
    h.journal!.showFromNotebook(TipId.otherDay);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Past days count too: tap a day to color it.'), findsOneWidget);
    expect(h.tipEvents, ['tip.shown.other_day.notebook']);
  });
}

