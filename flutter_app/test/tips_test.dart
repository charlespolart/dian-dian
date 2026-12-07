import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/providers/language_provider.dart';

// Chantier 8, lot 1: the tips, the record and the rules
// (docs/superpowers/specs/2026-11-25-feature-tips-design.md).

final now = DateTime(2026, 12, 9, 20);
DateTime day(int d, [int m = 12]) => DateTime(2026, m, d);

/// A daily tracker opened today, yesterday empty, nothing known.
TipFacts tracker({
  bool daily = true,
  bool hasLegend = true,
  List<DateTime>? recentEmpty,
  List<DateTime> brushDays = const [],
  int colouredDays = 1,
  bool todayEmpty = true,
  String? lastColour = 'l1',
  int cellsTotal = 1,
  bool hasComment = false,
  int trackers = 1,
}) =>
    TipFacts(
      screen: TipScreen.tracker,
      daily: daily,
      hasLegend: hasLegend,
      recentEmpty: recentEmpty ?? [day(8)],
      brushDays: brushDays,
      colouredDays: colouredDays,
      todayEmpty: todayEmpty,
      lastColour: lastColour,
      cellsTotal: cellsTotal,
      hasComment: hasComment,
      trackers: trackers,
    );

TipFacts window({int cellsTotal = 5, bool hasComment = false}) =>
    TipFacts(screen: TipScreen.dayWindow, cellsTotal: cellsTotal, hasComment: hasComment, trackers: 1);

TipFacts list({int cellsTotal = 5, int trackers = 1}) => TipFacts(screen: TipScreen.list, cellsTotal: cellsTotal, trackers: trackers);

TipId? next(TipFacts facts, {TipRecord? record, bool openingTaken = false, DateTime? otherWindowOn, bool firstDayException = false, DateTime? at}) =>
    nextTip(facts: facts, record: record ?? TipRecord(), now: at ?? now, openingTaken: openingTaken, otherWindowOn: otherWindowOn, firstDayException: firstDayException);

TipRecord used(Map<String, int> counts, {int usageDays = 1}) {
  var r = TipRecord();
  for (final e in counts.entries) {
    for (var i = 0; i < e.value; i++) {
      r = r.noteUsage(e.key);
    }
  }
  for (var i = 0; i < usageDays; i++) {
    r = r.noteDay(day(1 + i));
  }
  return r;
}

void main() {
  group('the path, in its order', () {
    test('wire names and the usages that end each tip', () {
      expect(TipId.path.map((t) => t.wire), ['other_day', 'today_button', 'brush', 'comment', 'tracker_settings', 'second_tracker']);
      expect(TipId.gestures.map((t) => t.wire), ['date_swipe', 'reorder', 'rename', 'back_edge']);
      expect(TipId.otherDay.finalUsages, [Usage.fillGrid, Usage.fillBrush]);
      expect(TipId.trackerSettings.finalUsages, [Usage.trackerSettings]);
      expect(TipId.secondTracker.finalUsages, [Usage.trackerCreate]);
      expect(TipId.backEdge.finalUsages, [Usage.backEdge]);
    });

    test('1 other_day: an empty day among the last seven, nothing coloured by a touch yet', () {
      expect(next(tracker()), TipId.otherDay);
      expect(next(tracker(recentEmpty: [])), isNot(TipId.otherDay));
      expect(next(tracker(), record: used({Usage.fillGrid: 1})), isNot(TipId.otherDay));
      expect(next(tracker(), record: used({Usage.fillBrush: 1})), isNot(TipId.otherDay));
    });

    test('2 today_button: from the second usage day, today empty, Aujourd\'hui never touched', () {
      final known1 = {Usage.fillGrid: 1};
      expect(next(tracker(), record: used(known1, usageDays: 1)), isNull);
      expect(next(tracker(), record: used(known1, usageDays: 2)), TipId.todayButton);
      expect(next(tracker(todayEmpty: false), record: used(known1, usageDays: 2)), isNull);
      expect(next(tracker(), record: used({...known1, Usage.fillToday: 1}, usageDays: 2)), isNull);
    });

    test('3 brush: two empty days of the last seven after the first point, or three touched days', () {
      final before = {Usage.fillGrid: 1, Usage.fillToday: 1};
      expect(next(tracker(brushDays: [day(8)]), record: used(before)), isNull);
      expect(next(tracker(brushDays: [day(8), day(6)]), record: used(before)), TipId.brush);
      expect(next(tracker(), record: used({...before, Usage.fillGrid: 3})), TipId.brush);
      expect(next(tracker(), record: used({...before, Usage.fillGrid: 2})), isNull, reason: 'two touched days are not three');
      expect(next(tracker(lastColour: null), record: used({...before, Usage.fillGrid: 3})), isNull, reason: 'no colour to frame');
    });

    test('8 tracker_settings: ten coloured days here and four usage days', () {
      final before = {Usage.fillGrid: 1, Usage.fillToday: 1, Usage.fillBrush: 1};
      expect(next(tracker(colouredDays: 10), record: used(before, usageDays: 4)), TipId.trackerSettings);
      expect(next(tracker(colouredDays: 9), record: used(before, usageDays: 4)), isNull);
      expect(next(tracker(colouredDays: 10), record: used(before, usageDays: 3)), isNull);
      expect(next(tracker(colouredDays: 10), record: used({...before, Usage.trackerSettings: 1}, usageDays: 4)), isNull);
    });

    test('4 comment: in a day\'s window, five cells and no comment in the account', () {
      expect(next(window()), TipId.comment);
      expect(next(window(cellsTotal: 4)), isNull);
      expect(next(window(hasComment: true)), isNull);
      expect(next(window(), record: used({Usage.commentAdd: 1})), isNull);
    });

    test('9 second_tracker: on the list, three usage days, five cells, one tracker', () {
      expect(next(list(), record: used({}, usageDays: 3)), TipId.secondTracker);
      expect(next(list(), record: used({}, usageDays: 2)), isNull);
      expect(next(list(cellsTotal: 4), record: used({}, usageDays: 3)), isNull);
      expect(next(list(trackers: 2), record: used({}, usageDays: 3)), isNull);
    });

    test('the first that qualifies, in the path\'s order', () {
      expect(next(tracker(brushDays: [day(8), day(7)], colouredDays: 10), record: used({}, usageDays: 4)), TipId.otherDay);
    });

    test('a tracker without a legend: neither 1 nor 2 (a touched day would ask for a legend first)', () {
      expect(next(tracker(hasLegend: false)), isNull);
      expect(next(tracker(hasLegend: false), record: used({Usage.fillGrid: 1}, usageDays: 2)), isNull);
    });

    test('trackers « seulement quand ça arrive »: none of 1, 2, 3; 8 still', () {
      expect(next(tracker(daily: false, brushDays: [day(8), day(7)]), record: used({}, usageDays: 2)), isNull);
      expect(next(tracker(daily: false, colouredDays: 12), record: used({}, usageDays: 4)), TipId.trackerSettings);
    });
  });

  test('a tip the screen cannot show now (its target out of sight) gives way to the next', () {
    expect(nextTip(facts: tracker(colouredDays: 10), record: used({}, usageDays: 4), now: now, openingTaken: false, skip: {TipId.otherDay}), TipId.todayButton);
  });

  group('the rhythm', () {
    test('at most one per opening', () {
      expect(next(tracker(), openingTaken: true), isNull);
    });

    test('never the day another window showed; tip 1 alone passes on the first day', () {
      expect(next(tracker(), otherWindowOn: DateTime(2026, 12, 9, 8)), isNull);
      expect(next(tracker(), otherWindowOn: DateTime(2026, 12, 8, 23)), TipId.otherDay);
      expect(next(tracker(), otherWindowOn: DateTime(2026, 12, 9, 8), firstDayException: true), TipId.otherDay);
      expect(next(window(), otherWindowOn: DateTime(2026, 12, 9, 8), firstDayException: true), isNull);
    });

    test('ignored: back once, two calendar days later at the earliest; never after two showings', () {
      final once = TipRecord().shown(TipId.otherDay, DateTime(2026, 12, 7, 22));
      expect(next(tracker(), record: once, at: DateTime(2026, 12, 8, 23)), isNull);
      expect(next(tracker(), record: once, at: DateTime(2026, 12, 9, 0, 1)), TipId.otherDay);
      final twice = once.shown(TipId.otherDay, DateTime(2026, 12, 9, 9));
      expect(next(tracker(), record: twice, at: DateTime(2026, 12, 20)), isNull);
    });

    test('done or « Compris »: never again', () {
      for (final end in TipEnd.values) {
        final r = TipRecord().shown(TipId.otherDay, day(1)).ended(TipId.otherDay, end);
        expect(next(tracker(), record: r), isNot(TipId.otherDay), reason: end.name);
      }
    });
  });

  group('the record', () {
    test('a usage day counts once per calendar day', () {
      final r = TipRecord().noteDay(DateTime(2026, 12, 9, 8)).noteDay(DateTime(2026, 12, 9, 23)).noteDay(DateTime(2026, 12, 10, 0, 5));
      expect(r.usageDays, 2);
    });

    test('usage counts stop at 99', () {
      var r = TipRecord();
      for (var i = 0; i < 120; i++) {
        r = r.noteUsage(Usage.fillGrid);
      }
      expect(r.count(Usage.fillGrid), 99);
    });

    test('it round-trips through JSON', () {
      final r = used({Usage.fillGrid: 3, Usage.commentAdd: 1}, usageDays: 2)
          .shown(TipId.brush, DateTime(2026, 12, 8, 10))
          .ended(TipId.brush, TipEnd.done)
          .shown(TipId.comment, DateTime(2026, 12, 9, 11))
          .seed(cellsTotal: 40, hasComment: false, trackers: 1);
      final back = TipRecord.fromJson(r.toJson());
      expect(back.toJson(), r.toJson());
      expect(back.count(Usage.fillGrid), 3);
      expect(back.state(TipId.brush).end, TipEnd.done);
      expect(back.state(TipId.comment).shows, 1);
      expect(back.seeded, isTrue);
    });

    test('a record from nothing, or from garbage, starts empty', () {
      expect(TipRecord.fromJson(null).usageDays, 0);
      expect(TipRecord.fromJson('not json').used, isEmpty);
    });
  });

  group('the old accounts', () {
    test('more than 30 cells: the first three and the settings are known; 30 is not more', () {
      final seeded = TipRecord().seed(cellsTotal: 31, hasComment: false, trackers: 1);
      for (final t in [TipId.otherDay, TipId.todayButton, TipId.brush, TipId.trackerSettings]) {
        expect(seeded.known(t), isTrue, reason: t.wire);
      }
      expect(seeded.known(TipId.comment), isFalse);
      expect(TipRecord().seed(cellsTotal: 30, hasComment: false, trackers: 1).known(TipId.otherDay), isFalse);
    });

    test('a comment: comment known; two trackers: second_tracker known', () {
      expect(TipRecord().seed(cellsTotal: 2, hasComment: true, trackers: 1).known(TipId.comment), isTrue);
      expect(TipRecord().seed(cellsTotal: 2, hasComment: false, trackers: 2).known(TipId.secondTracker), isTrue);
    });

    test('once only: a second seed changes nothing', () {
      final first = TipRecord().seed(cellsTotal: 2, hasComment: false, trackers: 1);
      expect(first.seed(cellsTotal: 99, hasComment: true, trackers: 3).toJson(), first.toJson());
    });

    test('a usage makes its tip known, wherever it came from', () {
      expect(TipRecord().noteUsage(Usage.fillBrush).known(TipId.brush), isTrue);
      expect(TipRecord().noteUsage(Usage.fillBrush).known(TipId.otherDay), isTrue);
      expect(TipRecord().noteUsage(Usage.trackerCreate).known(TipId.secondTracker), isTrue);
    });
  });

  test('every tip text exists in the four languages', () {
    final keys = LanguageProvider.keysOf(Language.fr).where((k) => k.startsWith('tip.')).toSet();
    expect(keys, hasLength(greaterThanOrEqualTo(17)));
    for (final l in Language.values) {
      expect(LanguageProvider.keysOf(l).where((k) => k.startsWith('tip.')).toSet(), keys, reason: l.name);
    }
  });

  group('the notebook\'s « Montrer »', () {
    test('where each tip plays', () {
      expect({for (final t in TipId.values) t.wire: placeOf(t).name}, {
        'other_day': 'tracker', 'today_button': 'tracker', 'brush': 'tracker', 'comment': 'todayWindow', 'tracker_settings': 'tracker',
        'second_tracker': 'list', 'date_swipe': 'todayWindow', 'reorder': 'list', 'rename': 'tracker', 'back_edge': 'tracker',
      });
    });

    test('the tracker it opens: the last one opened if still there and free, else the first free one, else none', () {
      const ids = ['a', 'b', 'c'];
      expect(notebookTracker(last: 'b', pageIds: ids, locked: const {}), 'b');
      expect(notebookTracker(last: 'gone', pageIds: ids, locked: const {}), 'a');
      expect(notebookTracker(last: 'b', pageIds: ids, locked: const {'a', 'b'}), 'c', reason: 'a locked tracker leads to the paywall');
      expect(notebookTracker(last: null, pageIds: const [], locked: const {}), isNull);
    });
  });
}

