import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/data/window_days.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/tip_journal.dart';

import 'helpers.dart';

// Chantier 8, lot 1, task 2: the tips' journal on the phone.

class Rig {
  DateTime now = DateTime(2026, 12, 9, 20);
  bool full = true;
  bool gate = true;
  final events = <String>[];
  final cells = CellsProvider(audio: AudioService.silent());
  final pages = PagesProvider(audio: AudioService.silent());
  late final TipJournal journal = TipJournal(
    cells: cells,
    pages: pages,
    fullCopy: () => full,
    track: (e) async {
      events.add(e);
      return true;
    },
    clock: () => now,
  )..mayShow = () => gate;

  Rig({int trackers = 1, int cellCount = 1, bool comment = false}) {
    pages.applyBootstrap([for (var i = 0; i < trackers; i++) pageJson('p$i', title: 'T$i')]);
    cells.applyCopy({
      'p0': {
        2026: YearCells.fromList('p0', 2026, [
          for (var i = 0; i < cellCount; i++) CellModel(pageId: 'p0', year: 2026, month: 1 + i ~/ 28, day: 1 + i % 28, color: '#AAAAAA', comment: comment && i == 0 ? 'mot' : null, updatedAt: ''),
        ]),
      },
    });
  }
}

/// A daily tracker with yesterday empty: tip 1 qualifies.
TipFacts trackerFacts(Rig rig) => TipFacts(
      screen: TipScreen.tracker,
      recentEmpty: [DateTime(2026, 12, 8)],
      cellsTotal: rig.journal.cellsTotal,
      hasComment: rig.journal.hasComment,
      trackers: rig.pages.pages.length,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the record is per account, kept and read again', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.note(Usage.fillBrush);
    await rig.journal.sessionStarted('u2');
    expect(rig.journal.known(TipId.brush), isFalse, reason: 'another account');
    final again = Rig();
    await again.journal.sessionStarted('u1');
    expect(again.journal.known(TipId.brush), isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), containsAll(['features_used_u1', 'tips_u1', 'usage_days_u1']));
  });

  test('a tip shows once in an opening; a return after 30 minutes hidden is a new one, 29 is not', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    expect(rig.journal.propose(trackerFacts(rig)), TipId.otherDay);
    rig.journal.drawn();
    expect(rig.events, ['tip.shown.other_day']);
    rig.journal.ignored();
    rig.now = rig.now.add(const Duration(days: 2));
    expect(rig.journal.propose(trackerFacts(rig)), isNull, reason: 'the same opening');
    rig.journal.hidden();
    rig.now = rig.now.add(const Duration(minutes: 29));
    rig.journal.opened();
    expect(rig.journal.propose(trackerFacts(rig)), isNull);
    rig.journal.hidden();
    rig.now = rig.now.add(const Duration(minutes: 30));
    rig.journal.opened();
    expect(rig.journal.propose(trackerFacts(rig)), TipId.otherDay, reason: 'ignored once, two days later');
  });

  test('a usage while it shows: done, tip.done; a usage before it: never shown', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.propose(trackerFacts(rig));
    rig.journal.drawn();
    rig.journal.note(Usage.fillGrid);
    expect(rig.journal.showing!.success, isTrue);
    expect(rig.events, ['tip.shown.other_day', 'tip.done.other_day']);
    rig.journal.finished();
    expect(rig.journal.showing, isNull);
    final before = Rig();
    await before.journal.sessionStarted('u9');
    before.journal.note(Usage.fillGrid);
    expect(before.journal.propose(trackerFacts(before)), isNull);
  });

  test('« Compris »: tip.dismissed, never again; ignored: no event', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.propose(trackerFacts(rig));
    rig.journal.drawn();
    rig.journal.understood();
    expect(rig.events, ['tip.shown.other_day', 'tip.dismissed.other_day']);
    expect(rig.journal.record.state(TipId.otherDay).end, TipEnd.dismissed);
  });

  test('the notebook: .notebook events, no rhythm, no showing counted; its success ticks the line', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.gate = false;
    rig.journal.showFromNotebook(TipId.todayButton);
    expect(rig.journal.showing!.id, TipId.todayButton);
    rig.journal.drawn();
    rig.journal.note(Usage.fillToday);
    expect(rig.events, ['tip.shown.today_button.notebook', 'tip.done.today_button.notebook']);
    expect(rig.journal.record.state(TipId.todayButton).shows, 0);
    expect(rig.journal.known(TipId.todayButton), isTrue);
  });

  test('« Compris » from the notebook puts the path tip away too', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.showFromNotebook(TipId.brush);
    rig.journal.drawn();
    rig.journal.understood();
    expect(rig.events.last, 'tip.dismissed.brush.notebook');
    expect(rig.journal.record.state(TipId.brush).end, TipEnd.dismissed);
  });

  test('no full copy yet: nothing, and no old-account seed until it comes', () async {
    final rig = Rig(trackers: 2, cellCount: 31, comment: true)..full = false;
    await rig.journal.sessionStarted('u1');
    expect(rig.journal.propose(trackerFacts(rig)), isNull);
    expect(rig.journal.record.seeded, isFalse);
    rig.full = true;
    rig.cells.setContext(pageId: 'p0', year: 2026); // the copy arrives: the cells notify
    expect(rig.journal.record.seeded, isTrue);
    for (final t in [TipId.legend, TipId.otherDay, TipId.todayButton, TipId.brush, TipId.trackerSettings, TipId.comment, TipId.secondTracker]) {
      expect(rig.journal.known(t), isTrue, reason: t.wire);
    }
  });

  test('the gate closed (a landing window, the invitation, the prompt): nothing', () async {
    final rig = Rig()..gate = false;
    await rig.journal.sessionStarted('u1');
    expect(rig.journal.propose(trackerFacts(rig)), isNull);
  });

  test('interrupted by a window the app opens itself: gone without counting a showing', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.propose(trackerFacts(rig));
    rig.journal.interrupted();
    expect(rig.journal.showing, isNull);
    expect(rig.journal.record.state(TipId.otherDay).shows, 0);
    expect(rig.journal.propose(trackerFacts(rig)), TipId.otherDay, reason: 'the opening was not spent');
  });

  // Review of 2026-12-10 (C1): the journal held every tip once the opening
  // was taken, the legend step too.
  test('the legend step: past another tip\'s opening, once per opening, given back by a window; again at the next opening', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    const noLegend = TipFacts(screen: TipScreen.tracker, hasLegend: false, trackers: 1);
    expect(rig.journal.propose(trackerFacts(rig)), TipId.otherDay);
    rig.journal.ignored();
    expect(rig.journal.mayPropose, isTrue, reason: 'the step is still to come');
    expect(rig.journal.propose(noLegend), TipId.legend);
    rig.journal.interrupted();
    expect(rig.journal.propose(noLegend), TipId.legend, reason: 'a window interrupted it: not spent');
    rig.journal.ignored();
    expect(rig.journal.mayPropose, isFalse, reason: 'once per opening');
    expect(rig.journal.propose(noLegend), isNull);
    expect(rig.journal.propose(trackerFacts(rig)), isNull, reason: 'the opening is still taken');
    rig.journal.hidden();
    rig.now = rig.now.add(const Duration(minutes: 31));
    rig.journal.opened();
    expect(rig.journal.propose(noLegend), TipId.legend, reason: 'a new opening');
  });

  test('the app hidden: the tip leaves (ignored, no event), a success ends', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.propose(trackerFacts(rig));
    rig.journal.drawn();
    rig.journal.hidden();
    expect(rig.journal.showing, isNull);
    expect(rig.events, ['tip.shown.other_day']);
    expect(rig.journal.record.state(TipId.otherDay).shows, 1);
    rig.journal.showFromNotebook(TipId.otherDay);
    rig.journal.note(Usage.fillGrid);
    rig.journal.hidden();
    expect(rig.journal.showing, isNull);
  });

  test('a session that ends takes the tip away', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.propose(trackerFacts(rig));
    rig.journal.sessionEnded();
    expect(rig.journal.showing, isNull);
    expect(rig.journal.propose(trackerFacts(rig)), isNull);
  });

  test('usage days: once per calendar day, also across midnight without a new opening', () async {
    final rig = Rig()..now = DateTime(2026, 12, 9, 23, 58);
    await rig.journal.sessionStarted('u1');
    rig.now = DateTime(2026, 12, 10, 0, 2);
    rig.journal.note(Usage.fillGrid);
    rig.journal.note(Usage.fillGrid);
    expect(rig.journal.record.usageDays, 2);
  });

  test('another window today: no tip; the reminders prompt of the account\'s first day lets tip 1 alone through', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1', accountCreatedAt: DateTime(2026, 12, 9, 7));
    await WindowDays.note('reminders', at: DateTime(2026, 12, 9, 19));
    expect(rig.journal.propose(trackerFacts(rig)), TipId.otherDay);
    rig.journal.ignored();
    final later = Rig();
    await later.journal.sessionStarted('u2', accountCreatedAt: DateTime(2026, 12, 1));
    expect(later.journal.propose(trackerFacts(later)), isNull, reason: 'not the account\'s first day');
    final news = Rig();
    await WindowDays.note('whats_new', at: DateTime(2026, 12, 9, 8));
    await news.journal.sessionStarted('u3', accountCreatedAt: DateTime(2026, 12, 9, 7));
    expect(news.journal.propose(trackerFacts(news)), isNull, reason: 'what\'s new showed too');
  });

  test('busy while a tip shows or succeeds (the reminders prompt waits)', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    expect(rig.journal.busy, isFalse);
    rig.journal.propose(trackerFacts(rig));
    expect(rig.journal.busy, isTrue);
    rig.journal.note(Usage.fillGrid);
    expect(rig.journal.busy, isTrue, reason: 'its success is on screen');
    rig.journal.finished();
    expect(rig.journal.busy, isFalse);
  });

  test('the screen that proposes owns the tip; a tip it cannot show gives way; the notebook\'s is claimed by the screen it opens', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    final screen = Object();
    expect(rig.journal.propose(trackerFacts(rig), owner: screen, canShow: (id) => id != TipId.otherDay), isNull, reason: 'nothing else qualifies');
    expect(rig.journal.record.state(TipId.otherDay).shows, 0, reason: 'not shown, not counted');
    expect(rig.journal.propose(trackerFacts(rig), owner: screen), TipId.otherDay);
    expect(rig.journal.showing!.owner, same(screen));
    rig.journal.ignored();
    rig.journal.showFromNotebook(TipId.rename);
    expect(rig.journal.showing!.owner, isNull);
    final other = Object();
    expect(rig.journal.claim(other, {TipId.rename}), isTrue);
    expect(rig.journal.claim(screen, {TipId.rename}), isFalse, reason: 'already claimed');
    expect(rig.journal.showing!.owner, same(other));
  });

  // --- After the final review ---------------------------------------------

  test('I3: the old-accounts seed runs before any tip, whatever order the copy arrives in (the sync notifies first)', () async {
    final rig = Rig(trackers: 1, cellCount: 56)..full = false;
    await rig.journal.sessionStarted('u1');
    rig.cells.setContext(pageId: 'p0', year: 2026); // the copy notifies…
    rig.full = true; // …then the sync says it is full, without a notification
    expect(rig.journal.propose(trackerFacts(rig)), isNull, reason: 'more than 30 cells: tip 1 is known');
    expect(rig.journal.record.seeded, isTrue);
  });

  test('I4: a screen taking the notebook\'s tip does not notify (it may be building)', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.showFromNotebook(TipId.rename);
    var notified = 0;
    rig.journal.addListener(() => notified++);
    expect(rig.journal.claim(Object(), {TipId.rename}), isTrue);
    expect(notified, 0);
  });

  test('M6: a second tracker arriving after the seed (made on another phone): second_tracker is known', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    expect(rig.journal.known(TipId.secondTracker), isFalse);
    rig.pages.applyBootstrap([pageJson('p0'), pageJson('p1')]);
    expect(rig.journal.known(TipId.secondTracker), isTrue);
  });

  test('M7: a notebook tip takes the opening: no path tip right after it', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.showFromNotebook(TipId.rename);
    rig.journal.understood();
    expect(rig.journal.propose(trackerFacts(rig)), isNull);
  });

  test('M8: tip.shown when the tip is drawn, once; a tip interrupted or never drawn sends nothing', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.propose(trackerFacts(rig));
    rig.journal.interrupted();
    expect(rig.events, isEmpty);
    rig.journal.propose(trackerFacts(rig));
    rig.journal.drawn();
    rig.journal.drawn();
    expect(rig.events, ['tip.shown.other_day']);
    rig.journal.ignored();
    rig.journal.showFromNotebook(TipId.rename); // never claimed nor drawn
    rig.journal.ignored();
    expect(rig.events, ['tip.shown.other_day']);
  });

  test('M10: whether a tip could come at all, before the screen computes its facts', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    expect(rig.journal.mayPropose, isTrue);
    rig.journal.propose(trackerFacts(rig));
    rig.journal.ignored();
    expect(rig.journal.mayPropose, isTrue, reason: 'the legend step may still come (2026-12-10)');
    rig.journal.note(Usage.legendEditor);
    expect(rig.journal.mayPropose, isFalse, reason: 'the opening is taken, the step known: no facts to compute');
  });

  test('M11: interrupted undoes the showing only, not what was noted meanwhile', () async {
    final rig = Rig();
    await rig.journal.sessionStarted('u1');
    rig.journal.propose(trackerFacts(rig));
    rig.journal.note(Usage.reorder);
    rig.journal.interrupted();
    expect(rig.journal.record.count(Usage.reorder), 1);
    expect(rig.journal.record.state(TipId.otherDay).shows, 0);
  });

  test('the keys of an account, for its deletion', () {
    expect(tipKeys('u1'), ['features_used_u1', 'tips_u1', 'usage_days_u1', 'tips_last_tracker_u1']);
  });
}
