import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/stats.dart';
import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/data/stats_links.dart';
import 'package:dian_dian/data/upsell.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';

import 'stats_links_test.dart' as links;
import 'stats_test.dart' show d, five, of, run;

// Chantier 6, task 2: which Premium pop-up is due (pure), the plan's « Après
// la relecture des choix » prevailing — the Cycle tracker is invisible to it.

PageModel page(String id, {String? template, Cadence cadence = Cadence.daily, bool? scale = true, String? rhythmLegendId,
        String createdAt = '2025-01-01T09:00:00.000Z', int position = 0}) =>
    PageModel(
      id: id, userId: 'u', title: id, year: 2026, position: position, createdAt: createdAt, cadence: cadence, scale: scale,
      template: template, templateForm: template == null ? null : TemplateForm.fresh, rhythmLegendId: rhythmLegendId,
    );

UpsellState state({Set<String> shown = const {}, Set<String>? triggers, bool on = true, String from = '2025-06-01T00:00:00.000Z'}) => UpsellState.fromJson({
      'on': on,
      'from': from,
      'shown': [...shown],
      'triggers': [...(triggers ?? {'trackers', 'stats_ready', 'link_found', 'year_end'})],
      'trackers': {'days': 5, 'window': 14},
      'yearEnd': {'days': 30, 'from': 2027},
    })!;

void main() {
  final today = d(2026, 6, 30);
  final now = DateTime(2026, 6, 30, 10);

  // S × H: a link over January to March (lot 3's Sommeil × Humeur); C: 14
  // days of June, its Niveau du mois ready, coloured today.
  final s = links.scale('S', links.range(0, 70), (i) => i < 37);
  final h = links.scale('H', links.range(0, 70), (i) => i < 29 || (i >= 37 && i < 46), position: 1);
  final c = of(page('C'), five, run(d(2026, 6, 17), 14, '#A2'), today);
  UpsellDue? due(UpsellState st, {List<TrackerDays>? trackers, String coloured = 'C', Set<String> locked = const {}, DateTime? at}) =>
      dueUpsell(s: st, now: at ?? now, trackers: trackers ?? [s, h, c], locked: locked, colouredPageId: coloured);

  group('the order', () {
    test('off season: the card just made ready first, then the link, then the limit, then nothing', () {
      expect(firstPremiumReady(c, year: 2026), CardId.monthLevel, reason: 'the fixture');
      final ready = due(state());
      expect(ready, isA<UpsellStatsReady>());
      expect((ready! as UpsellStatsReady).t.page.id, 'C');
      expect(ready.trigger, 'stats_ready');
      final link = due(state(shown: {'stats_ready'}));
      expect(link, isA<UpsellLink>());
      expect(link!.trigger, 'link_found');
      expect({(link as UpsellLink).link.condition.t.page.id, link.link.outcome.t.page.id}, {'S', 'H'});
      final limit = due(state(shown: {'stats_ready', 'link_found'}));
      expect(limit, isA<UpsellTrackers>());
      expect([(limit! as UpsellTrackers).count, (limit as UpsellTrackers).locked], [3, 0]);
      expect(due(state(shown: {'stats_ready', 'link_found', 'trackers'})), isNull);
    });

  });

  group('the year end', () {
    // 28 dates in December and 5 in November, on two trackers: 33 coloured dates in 2027.
    List<TrackerDays> year(DateTime today) => [
          of(page('A'), five, run(d(2027, 12, 1), 28, '#A2'), today),
          of(page('B', position: 1), five, run(d(2027, 11, 1), 5, '#A2'), today),
          of(page('N', position: 2), five, [...run(d(2028, 1, 1), 3, '#A2')], today),
        ];
    final only = state(triggers: {'year_end'});

    test('26 December to 7 January: the year that ends, its coloured dates over every tracker', () {
      final end = due(state(), trackers: year(d(2027, 12, 28)), coloured: 'A', at: DateTime(2027, 12, 28, 9));
      expect(end, isA<UpsellYearEnd>(), reason: 'before any other reason');
      final y = end! as UpsellYearEnd;
      expect([y.year, y.days, y.trigger], [2027, 33, 'year_end_2027']);
      final january = due(only, trackers: year(d(2028, 1, 3)), coloured: 'N', at: DateTime(2028, 1, 3, 9));
      final j = january! as UpsellYearEnd;
      expect([j.year, j.days], [2027, 33], reason: '3 January counts 2027, not the days of 2028');
      expect(due(only, trackers: year(d(2028, 1, 7)), coloured: 'N', at: DateTime(2028, 1, 7, 23)), isA<UpsellYearEnd>());
    });

    test('outside its season, before 2027, under 30 dates, or shown: nothing', () {
      expect(due(only, trackers: year(d(2027, 12, 25)), coloured: 'A', at: DateTime(2027, 12, 25, 22)), isNull);
      expect(due(only, trackers: year(d(2028, 1, 8)), coloured: 'N', at: DateTime(2028, 1, 8, 1)), isNull);
      final y2026 = [of(page('A'), five, run(d(2026, 11, 1), 58, '#A2'), d(2026, 12, 28))];
      expect(due(only, trackers: y2026, coloured: 'A', at: DateTime(2026, 12, 28, 9)), isNull, reason: 'from the end of 2027 only');
      final jan2027 = [of(page('A'), five, run(d(2026, 11, 1), 58, '#A2'), d(2027, 1, 3))];
      expect(due(only, trackers: jan2027, coloured: 'A', at: DateTime(2027, 1, 3, 9)), isNull, reason: '3 January 2027 ends 2026: nothing');
      final few = [of(page('A'), five, run(d(2027, 12, 1), 28, '#A2'), d(2027, 12, 28)), of(page('B'), five, [...run(d(2027, 11, 1), 1, '#A2')], d(2027, 12, 28))];
      expect(due(only, trackers: few, coloured: 'A', at: DateTime(2027, 12, 28, 9)), isNull, reason: '29 dates');
      expect(due(state(triggers: {'year_end'}, shown: {'year_end_2027'}), trackers: year(d(2027, 12, 28)), coloured: 'A', at: DateTime(2027, 12, 28, 9)), isNull);
    });

    test('a Cycle tracker\'s days never count', () {
      final withCycle = [
        of(page('A'), five, run(d(2027, 12, 1), 28, '#A2'), d(2027, 12, 28)),
        of(page('Z', template: 'cycle'), five, run(d(2027, 11, 1), 5, '#A2'), d(2027, 12, 28)),
      ];
      expect(due(only, trackers: withCycle, coloured: 'A', at: DateTime(2027, 12, 28, 9)), isNull);
    });

    test('a day coloured in a Cycle tracker starts nothing, whatever is due (its consent: never for advertising)', () {
      TrackerDays on(String id, Iterable<DateTime> days, {String? template, int position = 0}) =>
          of(page(id, template: template, position: position), five, [for (final x in days) (x, '#A2')], today);
      final busy = on('A', [for (var i = 0; i < 10; i++) d(2026, 6, 30 - i)]);
      final cycle = on('Z', [d(2026, 6, 30)], template: 'cycle', position: 3);
      final all = [busy, on('B', const [], position: 1), on('C', const [], position: 2), cycle];
      expect(due(state(triggers: {'trackers'}), trackers: all, coloured: 'A'), isA<UpsellTrackers>(), reason: 'the fixture: the limit is due');
      expect(due(state(triggers: {'trackers'}), trackers: all, coloured: 'Z'), isNull);
      expect(due(state(), trackers: all, coloured: 'Z'), isNull, reason: 'nor any other reason');
      final end = [...year(d(2027, 12, 28)), of(page('Z', template: 'cycle', position: 9), five, run(d(2027, 12, 20), 9, '#A2'), d(2027, 12, 28))];
      expect(due(state(), trackers: end, coloured: 'A', at: DateTime(2027, 12, 28, 9)), isA<UpsellYearEnd>(), reason: 'the fixture');
      expect(due(state(), trackers: end, coloured: 'Z', at: DateTime(2027, 12, 28, 9)), isNull);
    });
  });

  group('trackers', () {
    final only = state(triggers: {'trackers'});
    TrackerDays on(String id, Iterable<DateTime> days, {String? template, int position = 0}) =>
        of(page(id, template: template, position: position), five, [for (final x in days) (x, '#A2')], today);
    final quietB = on('B', const [], position: 1), quietC = on('C', const [], position: 2);

    test('5 coloured dates among the last 14 days, today included, over every tracker: due; 4, or the 15th day back: not', () {
      final five = on('A', [d(2026, 6, 30), d(2026, 6, 25), d(2026, 6, 20)]);
      final more = on('B', [d(2026, 6, 20), d(2026, 6, 18), d(2026, 6, 17)], position: 1);
      expect(due(only, trackers: [five, more, quietC], coloured: 'A'), isA<UpsellTrackers>(), reason: '5 distinct dates');
      final four = on('B', [d(2026, 6, 20), d(2026, 6, 18)], position: 1);
      expect(due(only, trackers: [five, four, quietC], coloured: 'A'), isNull, reason: '4 distinct dates');
      final old = on('B', [d(2026, 6, 18), d(2026, 6, 16)], position: 1);
      expect(due(only, trackers: [five, old, quietC], coloured: 'A'), isNull, reason: '16 June is the 15th day back');
    });

    test('2 trackers: nothing; a Cycle tracker is not one of the 3, nor are its days', () {
      final busy = on('A', [for (var i = 0; i < 10; i++) d(2026, 6, 30 - i)]);
      expect(due(only, trackers: [busy, quietB], coloured: 'A'), isNull);
      final cycle = on('Z', [d(2026, 6, 29)], template: 'cycle', position: 3);
      expect(due(only, trackers: [busy, quietB, cycle], coloured: 'A'), isNull, reason: 'Cycle is not the third');
      final fourDays = on('A', [d(2026, 6, 30), d(2026, 6, 28), d(2026, 6, 26), d(2026, 6, 24)]);
      expect(due(only, trackers: [fourDays, quietB, quietC, cycle], coloured: 'A'), isNull, reason: 'its day is not the fifth');
    });

    test('over the limit: how many, how many locked (the words say it)', () {
      final busy = on('A', [for (var i = 0; i < 10; i++) d(2026, 6, 30 - i)]);
      final over = due(only, trackers: [busy, quietB, quietC, on('D', const [], position: 3)], coloured: 'A', locked: {'D'});
      final o = over! as UpsellTrackers;
      expect([o.count, o.locked], [4, 1]);
    });
  });

  group('stats ready', () {
    final only = state(triggers: {'stats_ready'});

    test('only for the tracker just coloured', () {
      expect(due(only, coloured: 'S'), isNull, reason: 'C is ready, S is the one coloured');
    });

    test('never on a Cycle tracker, nor a locked one', () {
      final cycle = of(page('C', template: 'cycle'), five, run(d(2026, 6, 17), 14, '#A2'), today);
      expect(firstPremiumReady(cycle, year: 2026), isNotNull, reason: 'the fixture');
      expect(due(only, trackers: [s, h, cycle]), isNull);
      expect(due(only, locked: {'C'}), isNull);
    });

    test('never a card that would draw a progress line: the rhythm read with the page\'s own subject, only when · a scale\'s rhythm itself', () {
      // Lot 2's fixture: « seulement quand », under 30 days old, its rhythm ready.
      final days = [for (final x in [1, 3, 5, 7, 9]) (d(2026, 6, x), '#A1')];
      final ready = of(page('R', cadence: Cadence.occasional, createdAt: '2026-06-01T09:00:00Z'), five, days, today);
      expect(firstPremiumReady(ready, year: 2026), CardId.rhythm, reason: 'the fixture');
      expect(due(only, trackers: [ready], coloured: 'R'), isA<UpsellStatsReady>());
      final other = of(page('R', cadence: Cadence.occasional, createdAt: '2026-06-01T09:00:00Z', rhythmLegendId: 'l2'), five, days, today);
      expect(firstPremiumReady(other, year: 2026), CardId.rhythm);
      expect(due(only, trackers: [other], coloured: 'R'), isNull, reason: 'the card shows the rhythm of L3, not ready');
      // Only when · a scale: Combien de fois ready, its rhythm not (two times).
      final occ = of(page('O', cadence: Cadence.occasional, createdAt: '2025-12-01T09:00:00Z'), five.take(3).toList(),
          [(d(2026, 6, 2), '#A3'), (d(2026, 6, 9), '#A2')], today);
      expect(firstPremiumReady(occ, year: 2026), CardId.rhythm, reason: 'the fixture: Combien de fois is a line of the rhythm card');
      expect(due(only, trackers: [occ], coloured: 'O'), isNull);
    });
  });

  group('link found', () {
    final only = state(triggers: {'link_found'});

    test('a link with a locked tracker: never; unlocked: yes, oriented for the tracker just coloured', () {
      expect(due(only, locked: {'H'}), isNull);
      final l = due(only, coloured: 'H');
      expect((l! as UpsellLink).link.condition.t.page.id, 'H');
    });

    test('never a link with a Cycle tracker, nor counted with one', () {
      final cycle = links.tracker(page('H', template: 'cycle', position: 1), links.legends('H', 5),
          {for (final i in links.range(0, 70)) i: i < 29 || (i >= 37 && i < 46) ? 0 : 3});
      expect(due(only, trackers: [s, cycle, c], coloured: 'S'), isNull);
    });

    test('a link with the tracker just coloured first', () {
      final x = links.scale('X', links.range(0, 70), (i) => i.isEven, position: 2);
      // A weaker link than S × H (a larger p): second in the account's list.
      final y = links.scale('Y', links.range(0, 70), (i) => i.isEven ? i % 10 != 0 : i % 6 == 1, position: 3);
      expect([for (final l in accountLinks([s, h, x, y], year: 2026, pageId: 'Y')) l.condition.t.page.id], ['S', 'Y'], reason: 'the fixture');
      final l = (due(only, trackers: [s, h, x, y], coloured: 'Y')! as UpsellLink).link;
      expect([l.condition.t.page.id, l.outcome.t.page.id], ['Y', 'X']);
    });
  });

  group('the gates', () {
    test('off, or before from: nothing; a reason off or shown is skipped', () {
      expect(due(state(on: false)), isNull);
      expect(due(state(from: '2026-06-30T12:00:00.000Z'), at: DateTime.utc(2026, 6, 30, 11, 59)), isNull);
      expect(due(state(from: '2026-06-30T12:00:00.000Z'), at: DateTime.utc(2026, 6, 30, 12)), isA<UpsellStatsReady>());
      expect(due(state(triggers: {'link_found', 'trackers'})), isA<UpsellLink>());
    });

    test('the block: read from the profile, null when missing or malformed', () {
      final st = state(shown: {'trackers'});
      expect([st.on, st.from, st.shown, st.triggers.length, st.trackersDays, st.trackersWindow, st.yearEndDays, st.yearEndFrom],
          [true, DateTime.utc(2025, 6, 1), {'trackers'}, 4, 5, 14, 30, 2027]);
      expect(UpsellState.fromJson(null), isNull);
      expect(UpsellState.fromJson('on'), isNull);
      expect(UpsellState.fromJson({'on': true}), isNull);
      expect(UpsellState.fromJson({...st.toJson(), 'from': 'soon'}), isNull);
      expect(UpsellState.fromJson({...st.toJson(), 'shown': 'trackers'}), isNull);
      expect(UpsellState.fromJson(st.toJson())!.toJson(), st.toJson());
    });
  });
}
