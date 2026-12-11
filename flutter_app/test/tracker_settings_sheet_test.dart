import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/widgets/tracker_setting_choices.dart';
import 'package:dian_dian/widgets/dashed_border.dart';
import 'package:dian_dian/widgets/legend_editor_dialog.dart';
import 'package:dian_dian/widgets/press_scale.dart';
import 'package:dian_dian/widgets/tracker_settings_sheet.dart';

import 'helpers.dart';

// Chantier 5, lot 1, task 8: the tracker settings panel (spec « Les réglages
// du tracker »).

class SettingsHarness {
  final sink = RecordingSink();
  final events = <String>[];
  late final PagesProvider pages;
  late final LegendsProvider legends;
  late final Widget widget;

  SettingsHarness({Map<String, dynamic> page = const {}, List<Map<String, dynamic>>? legends, bool days = true, bool highlight = false, Reminder? reminderBefore, Language? language}) {
    pages = PagesProvider(audio: AudioService.silent(), sink: sink)..applyBootstrap([{...pageJson('p', title: 'Reading'), ...page}]);
    this.legends = LegendsProvider(audio: AudioService.silent(), sink: sink)
      ..applyBootstrap({'p': legends ?? [legendJson('l1', 'p', '#FA5252', 0, label: '1 h'), legendJson('l2', 'p', '#FFC9C9', 1, label: 'None')]})
      ..setPageId('p');
    final cells = CellsProvider(audio: AudioService.silent(), sink: sink)
      ..applyBootstrap(2026, {'p': [if (days) [3, 1, '#FA5252']]})
      ..setContext(pageId: 'p', year: 2026);
    widget = MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) {
          final lang = LanguageProvider();
          if (language != null) lang.setLang(language);
          return lang;
        }),
        ChangeNotifierProvider.value(value: pages),
        ChangeNotifierProvider.value(value: this.legends),
        ChangeNotifierProvider.value(value: cells),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => TrackerSettingsSheet.show(context, pageId: 'p', track: events.add, highlight: highlight, reminderBefore: reminderBefore),
            child: const Text('open'),
          ),
        ),
      ),
    );
  }

  Map<String, dynamic> get settings => sink.log.where((e) => e[0] == 'page.settings').last[1] as Map<String, dynamic>;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<SettingsHarness> open(WidgetTester tester, {Map<String, dynamic> page = const {}, List<Map<String, dynamic>>? legends, bool days = true, bool highlight = false, Reminder? reminderBefore}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final h = SettingsHarness(page: page, legends: legends, days: days, highlight: highlight, reminderBefore: reminderBefore);
    await tester.pumpWidget(h.widget);
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  bool selected(WidgetTester tester, String title) => tester.widget<ChoiceSegment>(find.widgetWithText(ChoiceSegment, title)).selected;
  double top(WidgetTester tester, String text) => tester.getTopLeft(find.text(text).first).dy;
  double segmentTop(WidgetTester tester, String title) => tester.getTopLeft(find.widgetWithText(ChoiceSegment, title)).dy;

  // --- The mockups of 2026-11-24 (histoires 2 and 6): parity pass ---

  group('as the mockups draw it', () {
    final reading = {'cadence': 'daily', 'scale': true, 'template': 'reading', 'templateForm': 'new'};
    final readingLegends = [
      for (final (i, l) in ['1 h or more', '30 min', '15 min', 'None'].indexed)
        {...legendJson('l$i', 'p', ['#FA5252', '#FF8787', '#FFA8A8', '#FFC9C9'][i], i, label: l), 'templateSlot': i, if (i == 3) 'nothing': true},
    ];

    testWidgets('« Réglages · Lecture », the badge a pill on the left, « Nom » and « Légende » over their rows', (tester) async {
      await open(tester, page: reading, legends: readingLegends);
      expect(find.text('Settings · Reading'), findsOneWidget);
      final badge = find.text('Template Reading · its sentences stay');
      final pill = tester.widget<Container>(find.ancestor(of: badge, matching: find.byKey(const Key('settings.badge'))));
      expect((pill.decoration! as BoxDecoration).border, isNotNull, reason: 'a template\'s pill: a plain frame');
      expect(find.ancestor(of: badge, matching: find.byType(DashedBorder)), findsNothing);
      expect(tester.getTopLeft(badge).dx, lessThan(tester.getCenter(find.byType(TextField)).dx - 60), reason: 'on the left, not centred');
      final order = ['Name', 'Legend', 'Edit the legend ›'];
      final ys = [for (final t in order) top(tester, t)];
      expect(ys, [...ys]..sort());
      expect(tester.getTopLeft(find.byType(TextField)).dy, greaterThan(top(tester, 'Name')));
      expect(tester.getTopLeft(find.byType(TextField)).dy, lessThan(top(tester, 'Legend')));
      final row = find.byKey(const Key('settings.legendRow'));
      expect(find.descendant(of: row, matching: find.text('Edit the legend ›')), findsOneWidget);
      expect((tester.widget<Container>(row).decoration! as BoxDecoration).border, isNotNull, reason: 'a framed row');
    });

    testWidgets('a finger\'s target (44 points): each answer\'s button and the legend\'s row (review of the parity pass)', (tester) async {
      await open(tester, page: reading, legends: readingLegends);
      tester.view.physicalSize = const Size(1600, 2400); // a tablet: every answer on one line, nothing taller than its words
      await tester.pumpAndSettle();
      for (final a in ['Every day', 'Only when it happens', 'From more to less', 'Different kinds', 'No', 'Morning', 'Evening']) {
        expect(tester.getSize(find.widgetWithText(ChoiceSegment, a)).height, greaterThanOrEqualTo(44), reason: a);
      }
      expect(tester.getSize(find.byKey(const Key('settings.legendRow'))).height, greaterThanOrEqualTo(44));
    });

    testWidgets('one\'s own tracker: its pill has a dashed frame', (tester) async {
      await open(tester);
      expect(find.ancestor(of: find.text('Your own tracker'), matching: find.byType(DashedBorder)), findsOneWidget);
    });

    testWidgets('the cadence and the order as two buttons side by side; under the cadence, what an empty day means', (tester) async {
      await open(tester, page: reading, legends: readingLegends);
      expect(segmentTop(tester, 'Every day'), segmentTop(tester, 'Only when it happens'));
      expect(segmentTop(tester, 'From more to less'), segmentTop(tester, 'Different kinds'));
      expect(find.text('Empty day = not noted yet'), findsOneWidget);
      expect(find.text('Empty day = nothing that day'), findsNothing);
      // What each order means for the stats stays in its button (Charles, 2026-12-10).
      expect(find.descendant(of: find.widgetWithText(ChoiceSegment, 'From more to less'), matching: find.text('Stats: level and trend')), findsOneWidget);
      expect(find.descendant(of: find.widgetWithText(ChoiceSegment, 'Different kinds'), matching: find.text('Stats: how often each')), findsOneWidget);
    });

    testWidgets('opened after the safety net: the rows in highlight are framed in green, as the mockup draws them', (tester) async {
      await open(tester, page: {'cadence': 'occasional', 'reminder': 'none'}, highlight: true, reminderBefore: Reminder.evening);
      final box = tester.widget<Container>(find.byKey(const Key('settings.highlight.fill')));
      expect(((box.decoration! as BoxDecoration).border! as Border).top.color, AppColors.okBorder);
    });
  });

  testWidgets('in order: the badge, the name, the legend, the cadence, the order, the reminder, the closing line', (tester) async {
    await open(tester, page: {'cadence': 'daily', 'scale': true, 'template': 'reading', 'templateForm': 'new'}, legends: [
      for (final (i, l) in ['1 h or more', '30 min', '15 min', 'None'].indexed)
        {...legendJson('l$i', 'p', ['#FA5252', '#FF8787', '#FFA8A8', '#FFC9C9'][i], i, label: l), 'templateSlot': i, if (i == 3) 'nothing': true},
    ]);
    final order = [
      'Settings · Reading', 'Template Reading · its sentences stay', 'Edit the legend ›', 'You color it…', 'Its colors go…', 'Reminder',
      'Everything can be changed anytime; the stats are recalculated at once.',
    ];
    final ys = [for (final t in order) tester.getTopLeft(find.text(t)).dy];
    expect(ys, [...ys]..sort(), reason: 'top to bottom: $order');
    // « Close » stays at the bottom of the sheet; the closing line scrolls above it.
    await tester.ensureVisible(find.text(order.last));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text(order.last)).dy, lessThan(tester.getTopLeft(find.text('Close')).dy));
    // « Close »: a finger's target, not the height of its words (simulator pass).
    expect(tester.getSize(find.ancestor(of: find.text('Close'), matching: find.byType(PressScale)).first).height, greaterThanOrEqualTo(44));
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Reading');
    expect(selected(tester, 'Every day'), isTrue);
    expect(selected(tester, 'From more to less'), isTrue);
    expect(find.textContaining('Estimate'), findsNothing, reason: 'every day: nothing to estimate');
  });

  testWidgets('the badge: one\'s own, or left from a template', (tester) async {
    await open(tester);
    expect(find.text('Your own tracker'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await open(tester, page: {'cadence': 'occasional', 'scale': true, 'template': 'cycle', 'templateForm': 'new'});
    expect(find.text('Your own tracker, from the template Cycle'), findsOneWidget);
  });

  testWidgets('never asked: neither the cadence nor the order is chosen', (tester) async {
    await open(tester);
    for (final t in ['Every day', 'Only when it happens', 'From more to less', 'Different kinds']) {
      expect(selected(tester, t), isFalse, reason: t);
    }
  });

  testWidgets('« Only when it happens » puts the reminder to No, says it, and one gesture undoes it', (tester) async {
    final h = await open(tester, page: {'cadence': 'daily', 'reminder': 'evening'});
    await tapText(tester, 'Only when it happens');
    expect(h.settings, {'id': 'p', 'cadence': 'occasional', 'reminder': 'none', 'fillConfirmed': true});
    expect(find.text('Reminder set to No: it would ring on the days without.'), findsOneWidget);
    // A finger's target (Apple: 44 pt), not the height of its words.
    expect(tester.getSize(find.ancestor(of: find.text('UNDO'), matching: find.byType(PressScale)).first).height, greaterThanOrEqualTo(44));
    await tapText(tester, 'UNDO');
    expect(h.settings, {'id': 'p', 'reminder': 'evening'});
    expect(h.pages.pages.single.reminder, Reminder.evening);
    expect(find.textContaining('Reminder set to No'), findsNothing);
  });

  testWidgets('back to « Every day » right after « Only when it happens » brings the reminder back (Charles, 2026-12-10)', (tester) async {
    final h = await open(tester, page: {'cadence': 'daily', 'reminder': 'evening'});
    await tapText(tester, 'Only when it happens');
    await tapText(tester, 'Every day');
    expect(h.settings, {'id': 'p', 'cadence': 'daily', 'reminder': 'evening', 'fillConfirmed': true});
    expect(h.pages.pages.single.reminder, Reminder.evening);
    expect(find.textContaining('Reminder set to No'), findsNothing);
  });

  testWidgets('back to « Every day » brings no reminder back', (tester) async {
    final h = await open(tester, page: {'cadence': 'occasional', 'reminder': 'none'});
    await tapText(tester, 'Every day');
    expect(h.settings, {'id': 'p', 'cadence': 'daily', 'fillConfirmed': true});
    expect(h.pages.pages.single.reminder, Reminder.none);
  });

  testWidgets('a reminder changed is not a cadence confirmed', (tester) async {
    final h = await open(tester, page: {'cadence': 'daily'});
    await tapText(tester, 'Morning');
    expect(h.settings, {'id': 'p', 'reminder': 'morning'});
    await tapText(tester, 'Morning'); // the one it has: nothing to send (final review, M8)
    await tapText(tester, 'Every day');
    expect(h.sink.log.where((e) => e[0] == 'page.settings'), hasLength(1), reason: 'the cadence it has: nothing to change');
  });

  testWidgets('« From more to less » on a tracker with days opens the legend to check its order', (tester) async {
    final h = await open(tester);
    await tapText(tester, 'From more to less');
    expect(h.settings, {'id': 'p', 'scale': true});
    expect(h.events, ['tracker.order_answered.scale']);
    expect(find.text('Check the order: the highest level at the top. Closing the legend means it\'s right.'), findsOneWidget);
  });

  testWidgets('« From more to less » without days, or « Different kinds »: no check', (tester) async {
    final h = await open(tester, days: false);
    await tapText(tester, 'From more to less');
    expect(find.textContaining('Check the order'), findsNothing);
    await tapText(tester, 'Different kinds');
    expect(h.settings, {'id': 'p', 'scale': false});
    expect(h.events, ['tracker.order_answered.scale'], reason: 'answered once; a later change is a change');
  });

  testWidgets('one colour: the order is not asked', (tester) async {
    await open(tester, legends: [legendJson('l1', 'p', '#FA5252', 0, label: 'Read')]);
    expect(find.text('Its colors go…'), findsNothing);
  });

  testWidgets('the estimate: only for a tracker « only when »; a Cycle keeping its shape says the periods', (tester) async {
    final h = await open(tester, page: {'cadence': 'occasional'});
    expect(find.text('Estimate the next time'), findsOneWidget);
    await tester.ensureVisible(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(h.settings, {'id': 'p', 'estimate': true});
    await tester.pumpWidget(const SizedBox());
    final cycle = [
      for (final (i, (color, label)) in [('#A61E4D', 'Heavy'), ('#E64980', 'Medium'), ('#FAA2C1', 'Light')].indexed) {...legendJson('c$i', 'p', color, i, label: label), 'inScale': true, 'templateSlot': i},
    ];
    await open(tester, page: {'cadence': 'occasional', 'scale': true, 'template': 'cycle', 'templateForm': 'new', 'estimate': true}, legends: cycle);
    expect(find.text('Estimate the next periods'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    // A Cycle whose legend left its template says it as its Stats card does (chantier 5, lot 3).
    await tester.pumpWidget(const SizedBox());
    await open(tester, page: {'cadence': 'occasional', 'scale': true, 'template': 'cycle', 'templateForm': 'new', 'estimate': true}, legends: [...cycle, legendJson('c9', 'p', '#123456', 3, label: 'Spotting')]);
    expect(find.text('Estimate the next time'), findsOneWidget);
  });

  testWidgets('the name is changed from the panel too', (tester) async {
    final h = await open(tester);
    await tester.enterText(find.byType(TextField), 'Books');
    await tapText(tester, 'Close');
    expect(h.sink.log.single, ['page.update', {'id': 'p', 'title': 'Books'}]);
  });

  testWidgets('a name typed is kept however the panel closes: outside it, or by back (final review, M1)', (tester) async {
    final h = await open(tester);
    await tester.enterText(find.byType(TextField), 'Books');
    await tester.tapAt(const Offset(4, 4)); // the barrier
    await tester.pumpAndSettle();
    expect(find.byType(TrackerSettingsSheet), findsNothing, reason: 'closed');
    expect(h.sink.log.single, ['page.update', {'id': 'p', 'title': 'Books'}]);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Novels');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TrackerSettingsSheet), findsNothing, reason: 'closed');
    expect(h.sink.log.last, ['page.update', {'id': 'p', 'title': 'Novels'}]);
  });

  testWidgets('« Close » stays in view, under the body that scrolls', (tester) async {
    await open(tester);
    expect(find.ancestor(of: find.text('Close'), matching: find.byType(SingleChildScrollView)), findsNothing);
  });

  testWidgets('« Edit the legend › » opens the legend', (tester) async {
    await open(tester);
    await tapText(tester, 'Edit the legend ›');
    expect(find.byType(LegendEditorDialog), findsOneWidget);
  });

  testWidgets('opened after the safety net\'s « Nothing that day » (chantier 5, lot 2): the filling and the reminder in highlight, the reminder before one gesture away', (tester) async {
    final h = await open(tester, page: {'cadence': 'occasional', 'reminder': 'none'}, highlight: true, reminderBefore: Reminder.evening);
    for (final row in ['settings.highlight.fill', 'settings.highlight.reminder']) {
      final box = tester.widget<Container>(find.byKey(Key(row)));
      expect((box.decoration! as BoxDecoration).color, isNot(AppColors.shell), reason: row);
    }
    expect(find.descendant(of: find.byKey(const Key('settings.highlight.fill')), matching: find.text('Only when it happens')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('settings.highlight.reminder')), matching: find.text('Reminder set to No: it would ring on the days without.')), findsOneWidget);
    await tapText(tester, 'UNDO');
    expect(h.settings, {'id': 'p', 'reminder': 'evening'});
  });

  testWidgets('opened as usual: nothing in highlight', (tester) async {
    await open(tester, page: {'cadence': 'daily'});
    expect(find.byKey(const Key('settings.highlight.fill')), findsNothing);
    expect(find.byKey(const Key('settings.highlight.reminder')), findsNothing);
  });
}
