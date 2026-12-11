import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/rhythm.dart';
import 'package:dian_dian/data/stats.dart';
import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/data/stats_links.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';

import 'stats_links_test.dart' as links;
import 'stats_test.dart' show colour, d, five, of, run, tracker;

// Chantier 5, lot 2, task 6a: the cards of the page, in the order of the
// stories' « 3 mois plus tard » steps, per combination.

void main() {
  final sleep = [for (var i = 0; i < 5; i++) LegendModel(id: 's$i', pageId: 'p', color: '#S$i', label: ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'][i], position: i, createdAt: '', templateSlot: i)];
  final reading = [
    for (var i = 0; i < 4; i++)
      LegendModel(id: 'r$i', pageId: 'p', color: '#R$i', label: ['1 h et +', '30 min', '15 min', 'Rien'][i], position: i, createdAt: '', nothing: i == 3, templateSlot: i),
  ];
  final sport = [
    for (final (i, label) in [(0, 'Séance'), (1, 'Un peu'), (2, 'Repos'), (3, 'Malade')])
      LegendModel(id: 'e$i', pageId: 'p', color: '#E$i', label: label, position: i, createdAt: '', inScale: i < 2, nothing: i == 2, templateSlot: i),
  ];
  final today = d(2026, 3, 20);

  test('every day · from most to least: Niveau du mois, Tendance, Jour de la semaine (lot 3: its sentence and chart), the template\'s card, Mois par mois', () {
    expect(premiumCards(of(tracker(), five, const [], today), year: 2026), [CardId.monthLevel, CardId.sentences, CardId.trend, CardId.monthByMonth, CardId.weekday]);
    expect(premiumCards(of(tracker(template: 'sleep'), sleep, const [], today), year: 2026),
        [CardId.monthLevel, CardId.sentences, CardId.trend, CardId.special, CardId.monthByMonth, CardId.weekday]);
  });

  test('every day with a « rien » colour: Combien de fois, the rhythm of the days « avec », the template\'s card, then the level if a scale', () {
    expect(premiumCards(of(tracker(template: 'reading'), reading, const [], today), year: 2026),
        [CardId.howMany, CardId.monthLevel, CardId.sentences, CardId.rhythm, CardId.trend, CardId.monthByMonth, CardId.weekday, CardId.colours]);
    expect(premiumCards(of(tracker(template: 'exercise'), sport, const [], today), year: 2026),
        [CardId.howMany, CardId.monthLevel, CardId.sentences, CardId.rhythm, CardId.special, CardId.trend, CardId.monthByMonth, CardId.weekday, CardId.colours]);
    final kinds = [colour('#A', 0), colour('#N', 1, nothing: true)];
    expect(premiumCards(of(tracker(scale: false), kinds, const [], today), year: 2026),
        [CardId.howMany, CardId.sentences, CardId.rhythm, CardId.monthByMonth, CardId.weekday, CardId.colours]);
  });

  test('every day · kinds: each colour\'s count, Mois par mois, Jour de la semaine, each colour\'s rhythm', () {
    expect(premiumCards(of(tracker(scale: false), five, const [], today), year: 2026), [CardId.hero, CardId.sentences, CardId.counts, CardId.monthByMonth, CardId.weekday, CardId.colours]);
  });

  test('only when, as the mockups: in days the hero, « Quand vous lisez » (levels), the sentences; in times the hero, the sentences, « Les dernières fois »; never a template\'s card', () {
    expect(premiumCards(of(tracker(cadence: Cadence.occasional), five, const [], today), year: 2026), [CardId.hero, CardId.howMany, CardId.sentences, CardId.monthByMonth, CardId.weekday]);
    expect(premiumCards(of(tracker(cadence: Cadence.occasional, scale: false), five, const [], today), year: 2026),
        [CardId.hero, CardId.sentences, CardId.monthByMonth, CardId.colours]);
    // Every 14 days: counted in times.
    final times = of(tracker(cadence: Cadence.occasional), five, [for (var i = 0; i < 8; i++) (d(2025, 12, 1 + 14 * i), '#A1')], today);
    expect(premiumCards(times, year: 2026), [CardId.hero, CardId.sentences, CardId.rhythm, CardId.monthByMonth, CardId.weekday]);
    expect(premiumCards(of(times.page.copyWith(scale: false), five, [for (var i = 0; i < 8; i++) (d(2025, 12, 1 + 14 * i), '#A1')], today), year: 2026),
        [CardId.hero, CardId.sentences, CardId.howMany, CardId.rhythm, CardId.monthByMonth, CardId.counts]);
    expect(premiumCards(of(tracker(cadence: Cadence.occasional, template: 'sleep'), sleep, const [], today), year: 2026), isNot(contains(CardId.special)));
  });

  test('a template that lost its shape: no card of its own', () {
    expect(premiumCards(of(tracker(template: 'sleep'), [...sleep, colour('#Z', 9)], const [], today), year: 2026), isNot(contains(CardId.special)));
  });

  test('the page: Premium — figures, the Premium cards, then the free ones left; free — figures and the free cards', () {
    final t = of(tracker(), five, const [], today);
    expect(pageCards(t, year: 2026, premium: true),
        [CardId.figures, CardId.monthLevel, CardId.sentences, CardId.trend, CardId.monthByMonth, CardId.weekday, CardId.sinceLast, CardId.monthVsLast, CardId.lastYear]);
    expect(pageCards(t, year: 2026, premium: false), [CardId.figures, CardId.sinceLast, CardId.monthVsLast, CardId.lastYear]);
    final occ = of(tracker(cadence: Cadence.occasional), five, const [], today);
    expect(pageCards(occ, year: 2026, premium: true), isNot(contains(CardId.sinceLast)), reason: 'the rhythm\'s header says it');
    expect(pageCards(occ, year: 2026, premium: false), contains(CardId.sinceLast));
    // Only when · kinds, in times (Sorties, every 7 days): the hero says it, once.
    final times = of(tracker(cadence: Cadence.occasional, scale: false), five, [for (var i = 0; i < 8; i++) (d(2025, 12, 1 + 7 * i), '#A${1 + i % 3}')], today);
    expect(rhythmUnitOf(times), RhythmUnit.times, reason: 'the fixture');
    expect(pageCards(times, year: 2026, premium: true), isNot(contains(CardId.sinceLast)), reason: 'the hero says it');
    // In days (Sport, every 2 days): no hero « Depuis la dernière fois », the card stays.
    final inDays = of(tracker(cadence: Cadence.occasional, scale: false), five, [for (var i = 0; i < 20; i++) (d(2026, 2, 1 + 2 * i), '#A${1 + i % 3}')], today);
    expect(pageCards(inDays, year: 2026, premium: true), contains(CardId.sinceLast));
  });

  test('where a card stands: its progress under its threshold, none once ready or without threshold', () {
    final young = of(tracker(), five, [...run(d(2026, 3, 1), 4, '#A2')], today);
    expect([readiness(young, CardId.monthLevel, year: 2026)!.have, readiness(young, CardId.monthLevel, year: 2026)!.need], [4, 7]);
    expect(readiness(young, CardId.monthByMonth, year: 2026), isNull);
    final ready = of(tracker(), five, [...run(d(2026, 3, 1), 9, '#A2')], today);
    expect(readiness(ready, CardId.monthLevel, year: 2026), isNull);
  });

  test('each colour\'s count over the 12 months, every legend in its order', () {
    final t = of(tracker(scale: false), five.take(3).toList(), [...run(d(2025, 3, 1), 5, '#A1'), ...run(d(2026, 1, 1), 3, '#A1'), ...run(d(2026, 2, 1), 2, '#A3')], today);
    expect([for (final (l, n) in colourCounts(t, year: 2026)) [l.id, n]], [['l0', 3], ['l1', 0], ['l2', 2]]);
  });

  test('firstPremiumReady: Niveau du mois, then Combien de fois et à quel niveau, then the rhythm of a colour; null before', () {
    final level = of(tracker(), five, [...run(d(2026, 3, 1), 9, '#A2')], today);
    expect(firstPremiumReady(level, year: 2026), CardId.monthLevel);
    expect(firstPremiumReady(of(tracker(), five, [...run(d(2026, 3, 1), 4, '#A2')], today), year: 2026), isNull);
    final occ = of(tracker(cadence: Cadence.occasional, createdAt: '2025-12-01T09:00:00Z'), five.take(3).toList(), [(d(2026, 3, 2), '#A3'), (d(2026, 3, 9), '#A2')], today);
    expect(firstPremiumReady(occ, year: 2026), isNull, reason: 'two days: « Quand vous lisez » speaks from 3, the rhythm under its threshold');
    final occ3 = of(occ.page, occ.legends, [(d(2026, 3, 2), '#A3'), (d(2026, 3, 9), '#A2'), (d(2026, 3, 16), '#A2')], today);
    expect(firstPremiumReady(occ3, year: 2026), CardId.howMany, reason: 'only when · levels in days: « Quand vous lisez »');
    final rhythm = of(tracker(cadence: Cadence.occasional, createdAt: '2026-03-01T09:00:00Z'), five,
        [for (final day in [1, 3, 5, 7, 9]) (d(2026, 3, day), '#A1')], today);
    expect(firstPremiumReady(rhythm, year: 2026), CardId.rhythm, reason: 'under 30 days old: Combien de fois not ready, the rhythm is');
    final both = of(tracker(template: 'reading'), reading, [for (var i = 0; i < 12; i++) (d(2026, 3, 1 + i), i.isEven ? '#R1' : '#R3')], today);
    expect(firstPremiumReady(both, year: 2026), CardId.monthLevel, reason: 'Niveau du mois and Combien de fois both ready: the level first');
    final occLevel = of(tracker(cadence: Cadence.occasional, createdAt: '2025-12-01T09:00:00Z'), five, [...run(d(2026, 3, 1), 8, '#A2')], today);
    expect(firstPremiumReady(occLevel, year: 2026), CardId.howMany, reason: 'only when: no Niveau du mois card, whatever the engine could say; « Quand vous lisez » instead');
  });

  group('the days a ready card speaks of, put forward in the grid (task 7)', () {
    Set<DateTime> utc(int y, int m, int day, int n) => {for (var i = 0; i < n; i++) DateTime.utc(y, m, day + i)};

    test('Chiffres: the year shown\'s days; Depuis la dernière fois: each colour\'s last day; Ce jour-là: its day, when noted', () {
      final t = of(tracker(), five, [...run(d(2025, 12, 1), 10, '#A1'), ...run(d(2026, 3, 1), 8, '#A2')], today);
      expect(daysOf(t, CardId.figures, year: 2026), utc(2026, 3, 1, 8));
      expect(daysOf(t, CardId.figures, year: 2025), utc(2025, 12, 1, 10));
      expect(daysOf(t, CardId.sinceLast, year: 2026), {DateTime.utc(2025, 12, 10), DateTime.utc(2026, 3, 8)});
      expect(daysOf(of(tracker(), five, [(d(2025, 3, 20), '#A3')], today), CardId.lastYear, year: 2026), {DateTime.utc(2025, 3, 20)});
      expect(daysOf(of(tracker(), five, [(d(2025, 3, 19), '#A3')], today), CardId.lastYear, year: 2026), isNull, reason: 'not noted that day');
    });

    test('Ce mois-ci comparé au mois dernier: the top days of both months, across the New Year', () {
      final t = of(tracker(), five, [...run(d(2025, 12, 1), 10, '#A1'), ...run(d(2025, 12, 11), 5, '#A4'), ...run(d(2026, 1, 1), 8, '#A2')], d(2026, 1, 20));
      expect(daysOf(t, CardId.monthVsLast, year: 2026), {...utc(2025, 12, 1, 10), ...utc(2026, 1, 1, 8)});
    });

    test('Niveau du mois: its month\'s days in the scale; Tendance: its months from the first to the last', () {
      final t = of(tracker(), five, [...run(d(2025, 12, 1), 10, '#A4'), ...run(d(2026, 1, 1), 10, '#A3'), ...run(d(2026, 3, 1), 10, '#A2'), (d(2026, 3, 15), '#A9')], today);
      expect(daysOf(t, CardId.monthLevel, year: 2026), utc(2026, 3, 1, 10), reason: 'a colour no legend has is not a level');
      expect(daysOf(t, CardId.trend, year: 2026), {...utc(2025, 12, 1, 10), ...utc(2026, 1, 1, 10), ...utc(2026, 3, 1, 10)});
    });

    test('Combien de fois: the month\'s days « avec »; the rhythm: its subject\'s days over the 12 months', () {
      final withNothing = [colour('#A1', 0), colour('#A2', 1), colour('#A0', 2, nothing: true), colour('#A7', 3, inScale: false)];
      final t = of(tracker(), withNothing, [...run(d(2026, 3, 1), 8, '#A1'), ...run(d(2026, 3, 9), 4, '#A0'), (d(2026, 3, 13), '#A7')], today);
      expect(daysOf(t, CardId.howMany, year: 2026), utc(2026, 3, 1, 8), reason: 'neither « rien » nor a colour apart');
      final weekly = [for (var i = 0; i < 6; i++) (d(2026, 1, 1 + 7 * i), i.isEven ? '#A1' : '#A2'), (d(2025, 1, 5), '#A1')];
      final o = of(tracker(cadence: Cadence.occasional), five, weekly, d(2026, 2, 20));
      expect(daysOf(o, CardId.rhythm, year: 2026), {for (var i = 0; i < 6; i++) DateTime.utc(2026, 1, 1 + 7 * i)}, reason: 'the 12 months only');
    });

    test('the template\'s card: Sommeil\'s short nights, Sport\'s longest run without rest, Dépenses\' days at 0 €', () {
      final nights = of(tracker(template: 'sleep'), sleep, [(d(2025, 1, 10), '#S4'), ...run(d(2026, 3, 1), 6, '#S1'), ...run(d(2026, 3, 7), 2, '#S4')], today);
      expect(daysOf(nights, CardId.special, year: 2026), utc(2026, 3, 7, 2), reason: 'the 12 months only');
      final runs = of(tracker(template: 'exercise'), sport, [...run(d(2026, 3, 1), 5, '#E0'), (d(2026, 3, 6), '#E2'), ...run(d(2026, 3, 7), 9, '#E1')], today);
      expect(daysOf(runs, CardId.special, year: 2026), utc(2026, 3, 7, 9));
      final tied = of(tracker(template: 'exercise'), sport, [...run(d(2026, 3, 1), 7, '#E0'), (d(2026, 3, 8), '#E2'), ...run(d(2026, 3, 9), 7, '#E1')], today);
      expect(daysOf(tied, CardId.special, year: 2026), utc(2026, 3, 9, 7), reason: 'two runs as long: the latest');
      final spend = [for (var i = 0; i < 5; i++) LegendModel(id: 'm$i', pageId: 'p', color: '#M$i', label: 'M$i', position: i, createdAt: '', nothing: i == 4, templateSlot: i)];
      final zero = of(tracker(template: 'spending'), spend, [(d(2026, 2, 27), '#M4'), ...run(d(2026, 3, 1), 5, '#M2'), ...run(d(2026, 3, 6), 3, '#M4')], today);
      expect(daysOf(zero, CardId.special, year: 2026), utc(2026, 3, 6, 3), reason: 'its month only');
    });

    test('no link: a chart, a card under its threshold, a tracker without a day', () {
      final t = of(tracker(), five, [...run(d(2026, 3, 1), 4, '#A2')], today);
      expect(daysOf(t, CardId.monthLevel, year: 2026), isNull, reason: 'under its threshold');
      for (final chart in [CardId.monthByMonth, CardId.weekday, CardId.counts, CardId.colours]) {
        expect(daysOf(t, chart, year: 2026), isNull, reason: chart.name);
      }
      expect(daysOf(of(tracker(), five, const [], today), CardId.figures, year: 2026), isNull);
    });
  });

  group('after the final review', () {
    test('I3: a scale whose colours are all apart has no Niveau du mois nor Tendance', () {
      final apart = [for (var i = 0; i < 3; i++) colour('#P$i', i, inScale: false, label: 'P$i')];
      final cards = premiumCards(of(tracker(), apart, const [], d(2026, 3, 1)), year: 2026);
      expect(cards, isNot(contains(CardId.monthLevel)));
      expect(cards, isNot(contains(CardId.trend)));
      final rien = [...apart, colour('#N', 3, nothing: true)];
      expect(premiumCards(of(tracker(), rien, const [], d(2026, 3, 1)), year: 2026), isNot(contains(CardId.trend)));
    });

    test('M8: « Le compter » makes the rhythm ready, and its days shown', () {
      final starts = [d(2026, 1, 1), d(2026, 1, 29), d(2026, 2, 26), d(2026, 5, 20)];
      final t = of(tracker(cadence: Cadence.occasional, createdAt: '2025-12-01T09:00:00.000Z'), five.take(3).toList(), [for (final s in starts) ...run(s, 3, '#A1')], d(2026, 6, 1));
      expect(readiness(t, CardId.rhythm, year: 2026), isNotNull, reason: 'the 83 days are set aside');
      final counted = {DateTime.utc(2026, 5, 20)};
      expect(readiness(t, CardId.rhythm, year: 2026, counted: counted), isNull);
      expect(daysOf(t, CardId.rhythm, year: 2026, counted: counted), isNotNull);
    });

    test('M11: the first Premium card ready is always one of the page\'s cards', () {
      final t = of(tracker(), five, [for (final s in [d(2026, 1, 1), d(2026, 1, 10), d(2026, 1, 20), d(2026, 2, 1), d(2026, 3, 1)]) (s, '#A1')], d(2026, 3, 3));
      expect(firstPremiumReady(t, year: 2026), isNull, reason: 'Chaque couleur is not on a scale without « rien »');
    });

    test('M6: Chiffres\' days include a colour no legend has', () {
      final t = of(tracker(), five, [...run(d(2026, 3, 1), 2, '#A1'), (d(2026, 3, 3), '#ZZZZZZ')], d(2026, 3, 10));
      expect(daysOf(t, CardId.figures, year: 2026), {DateTime.utc(2026, 3, 1), DateTime.utc(2026, 3, 2), DateTime.utc(2026, 3, 3)});
    });
  });

  group('lot 3: the estimate, the links, the weekday note in their places', () {
    final occ = of(tracker(cadence: Cadence.occasional), five.take(3).toList(), const [], today);
    final occOn = of(occ.page.copyWith(estimate: true), occ.legends, const [], today);
    final occKinds = of(tracker(cadence: Cadence.occasional, scale: false), five.take(3).toList(), const [], today);
    final pair = linksOf(links.scale('S', links.range(0, 70), (i) => i < 37), [links.scale('H', links.range(0, 70), (i) => i < 29 || (i >= 37 && i < 46), position: 1)], year: 2026);
    final linked = StatsExtras(links: pair);

    test('only when: the estimate first when on; off, in times right before « Les dernières fois », in days not on the page; the links right before Mois par mois', () {
      expect(premiumCards(occOn, year: 2026, extras: extrasOf(occOn, year: 2026)), [CardId.estimate, CardId.hero, CardId.howMany, CardId.sentences, CardId.monthByMonth, CardId.weekday]);
      expect(premiumCards(occ, year: 2026, extras: extrasOf(occ, year: 2026)), [CardId.hero, CardId.howMany, CardId.sentences, CardId.monthByMonth, CardId.weekday]);
      expect(premiumCards(occ, year: 2026, extras: StatsExtras(estimate: extrasOf(occ, year: 2026).estimate, links: pair)),
          [CardId.hero, CardId.howMany, CardId.sentences, CardId.links, CardId.monthByMonth, CardId.weekday]);
      final times = of(occ.page, occ.legends, [for (var i = 0; i < 8; i++) (d(2025, 12, 1 + 14 * i), '#A1')], today);
      expect(premiumCards(times, year: 2026, extras: StatsExtras(estimate: extrasOf(times, year: 2026).estimate, links: pair)),
          [CardId.hero, CardId.sentences, CardId.estimate, CardId.rhythm, CardId.links, CardId.monthByMonth, CardId.weekday]);
      // On, but saying nothing (an irregular rhythm): where it goes off, never
      // a « Pas d'estimation » at the top of the page (Migraine's mockup).
      final starts = [d(2025, 12, 1), d(2025, 12, 4), d(2025, 12, 20), d(2025, 12, 25), d(2026, 1, 14), d(2026, 1, 17), d(2026, 2, 6)];
      final irregular = of(occOn.page, occ.legends, [for (final s in starts) (s, '#A1')], d(2026, 2, 10));
      expect(extrasOf(irregular, year: 2026).estimate!.irregular, isTrue, reason: 'the fixture');
      expect(premiumCards(irregular, year: 2026, extras: extrasOf(irregular, year: 2026)),
          [CardId.hero, CardId.sentences, CardId.estimate, CardId.rhythm, CardId.monthByMonth, CardId.weekday]);
      final kindsOn = of(occKinds.page.copyWith(estimate: true), occKinds.legends, const [], today);
      expect(premiumCards(kindsOn, year: 2026, extras: StatsExtras(estimate: extrasOf(kindsOn, year: 2026).estimate, links: pair)),
          [CardId.estimate, CardId.hero, CardId.sentences, CardId.links, CardId.monthByMonth, CardId.colours]);
    });

    test('every day: the links right before Mois par mois in each combination', () {
      expect(premiumCards(of(tracker(template: 'sleep'), sleep, const [], today), year: 2026, extras: linked),
          [CardId.monthLevel, CardId.sentences, CardId.trend, CardId.special, CardId.links, CardId.monthByMonth, CardId.weekday]);
      expect(premiumCards(of(tracker(template: 'reading'), reading, const [], today), year: 2026, extras: linked),
          [CardId.howMany, CardId.monthLevel, CardId.sentences, CardId.rhythm, CardId.trend, CardId.links, CardId.monthByMonth, CardId.weekday, CardId.colours]);
      expect(premiumCards(of(tracker(scale: false), five, const [], today), year: 2026, extras: linked),
          [CardId.hero, CardId.sentences, CardId.counts, CardId.links, CardId.monthByMonth, CardId.weekday, CardId.colours]);
    });

    test('a past year shown: no estimate card, no band; the year shown\'s links', () {
      final days = [for (final s in [d(2025, 9, 1), d(2025, 9, 29), d(2025, 10, 27), d(2025, 11, 24), d(2025, 12, 22), d(2026, 1, 19)]) ...run(s, 3, '#A1')];
      final t = of(tracker(cadence: Cadence.occasional, createdAt: '2025-08-01T09:00:00Z').copyWith(estimate: true), five.take(3).toList(), days, d(2026, 1, 30));
      final now = extrasOf(t, year: 2026);
      expect(now.estimate, isNotNull);
      expect(now.band, isNotEmpty);
      final past = extrasOf(t, year: 2025);
      expect([past.estimate, past.band], [null, isEmpty]);
      expect(premiumCards(t, year: 2025, extras: past), isNot(contains(CardId.estimate)));
    });

    test('free: the announcement after « Ce mois-ci comparé au mois dernier », never among the free cards of the Premium view', () {
      final s = pair.links.single.condition.t;
      expect(pageCards(s, year: 2026, premium: false, extras: linked), [CardId.figures, CardId.sinceLast, CardId.monthVsLast, CardId.linkNews, CardId.lastYear]);
      expect(pageCards(s, year: 2026, premium: false), [CardId.figures, CardId.sinceLast, CardId.monthVsLast, CardId.lastYear]);
      expect(pageCards(s, year: 2026, premium: true, extras: linked), isNot(contains(CardId.linkNews)));
      expect(pageCards(s, year: 2026, premium: true, extras: linked), contains(CardId.links));
    });

    test('no other tracker to pair with: no links card', () {
      final alone = linksOf(links.occasional('A', links.range(0, 40)), [links.occasional('B', links.range(0, 40), position: 1)], year: 2026);
      expect(alone.none, isTrue);
      expect(premiumCards(occ, year: 2026, extras: StatsExtras(links: alone)), isNot(contains(CardId.links)));
    });

    test('where they stand: the estimate only when on; the links only under every threshold', () {
      final young = of(occ.page.copyWith(estimate: true), occ.legends, [...run(d(2026, 1, 5), 2, '#A1'), ...run(d(2026, 2, 2), 2, '#A1')], today);
      final e = extrasOf(young, year: 2026);
      expect([readiness(young, CardId.estimate, year: 2026, extras: e)!.have, readiness(young, CardId.estimate, year: 2026, extras: e)!.need], [1, 3]);
      final off = of(occ.page, occ.legends, young.days.map((x) => (x, '#A1')).toList(), today);
      expect(readiness(off, CardId.estimate, year: 2026, extras: extrasOf(off, year: 2026)), isNull, reason: 'never an example under « Estimation désactivée »');
      final near = linksOf(links.scale('A', links.range(0, 29), (i) => i < 15), [links.scale('B', links.range(0, 29), (i) => i < 15)], year: 2026);
      expect(readiness(occ, CardId.links, year: 2026, extras: StatsExtras(links: near))!.need, 30);
      expect(readiness(occ, CardId.links, year: 2026, extras: linked), isNull);
    });

    test('the weekday card\'s days: the day its sentence names; each colour\'s « jour préféré » (kinds)', () {
      final weeks = [
        for (var i = 0; i < 84; i++)
          if (DateTime.utc(2026, 1, 5 + i) case final day) (day, (day.weekday == DateTime.sunday || i ~/ 7 < 3) ? '#A1' : '#A4'),
      ];
      final t = of(tracker(), five, weeks, d(2026, 3, 29));
      final e = extrasOf(t, year: 2026);
      expect(e.weekday!.weekday, DateTime.sunday);
      expect(daysOf(t, CardId.weekday, year: 2026, extras: e), e.weekday!.days);
      expect(daysOf(t, CardId.weekday, year: 2026), isNull, reason: 'no sentence, a chart');
      final kinds = of(tracker(scale: false), five.take(2).toList(), [for (final (day, c) in weeks) (day, c == '#A1' ? '#A1' : '#A2')], d(2026, 3, 29));
      final k = extrasOf(kinds, year: 2026);
      expect(k.weekday, isNull);
      expect(k.favourites.keys, ['l0']);
      expect(k.favourites['l0']!.weekday, DateTime.sunday);
    });

    test('each colour\'s « jour préféré » is corrected over every colour\'s seven days, not each colour alone', () {
      // L1 on 7 of the 12 Sundays and 11 other days, the four others drawn at random (fixed seed): L1's Sunday has
      // p ≈ 0.0028 — under 0.05 / 7, kept alone; over 0.05 / 35, not among the five colours.
      var seed = 1;
      final cells = <(DateTime, String)>[];
      var placed = 0;
      for (var i = 0; i < 84; i++) {
        final day = DateTime.utc(2026, 1, 5 + i);
        final String c;
        if (day.weekday == DateTime.sunday) {
          c = i ~/ 7 < 7 ? '#A1' : ['#A2', '#A3', '#A4', '#A5'][(i ~/ 7) % 4];
        } else if (placed < 11 && (i * 7) % 11 < 4) {
          c = '#A1';
          placed++;
        } else {
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          c = ['#A2', '#A3', '#A4', '#A5'][(seed >> 16) % 4];
        }
        cells.add((day, c));
      }
      final t = of(tracker(scale: false), five, cells, d(2026, 3, 29));
      expect(weekdayNote(t, year: 2026, colour: t.legends.first)?.weekday, DateTime.sunday, reason: 'alone, it passes');
      expect(extrasOf(t, year: 2026).favourites, isEmpty);
    });

    test('a tracker « seulement quand » of several kinds has no weekday card: no weekday note computed', () {
      final weeks = [for (var i = 0; i < 84; i++) if (DateTime.utc(2026, 1, 5 + i) case final day when day.weekday == DateTime.sunday || i % 5 == 0) (day, '#A1')];
      final kinds = of(tracker(cadence: Cadence.occasional, scale: false, createdAt: '2025-12-01T09:00:00Z'), five.take(2).toList(), weeks, d(2026, 3, 29));
      final scale = of(tracker(cadence: Cadence.occasional, createdAt: '2025-12-01T09:00:00Z'), five.take(2).toList(), weeks, d(2026, 3, 29));
      expect(premiumCards(scale, year: 2026), contains(CardId.weekday));
      expect(extrasOf(scale, year: 2026).weekday, isNotNull, reason: 'the same days make a note where the card is');
      expect(premiumCards(kinds, year: 2026), isNot(contains(CardId.weekday)));
      expect(extrasOf(kinds, year: 2026).weekday, isNull);
    });
  });

  test('the hero and « Quand vous lisez » say where they stand under their threshold, never vanish (review, I2)', () {
    // Every day · kinds: 4 days in the month, the month's top colour needs 7.
    final kinds = of(tracker(scale: false), five, run(d(2026, 3, 1), 4, '#A1'), today);
    expect(readiness(kinds, CardId.hero, year: 2026), isA<Progress>().having((p) => [p.have, p.need], 'have/need', [4, 7]));
    // Only when · kinds · in days: 9 days counted, the days a week need 14.
    final young = of(tracker(cadence: Cadence.occasional, scale: false, createdAt: '2026-03-12T09:00:00.000Z'), five, run(d(2026, 3, 12), 2, '#A1'), today);
    expect(readiness(young, CardId.hero, year: 2026), isA<Progress>().having((p) => [p.have, p.need], 'have/need', [9, 14]));
    // Only when · a scale · in days, past its 30 days: 2 days at a level, « Quand vous lisez » needs 3.
    final two = of(tracker(cadence: Cadence.occasional), five, [(d(2026, 3, 1), '#A1'), (d(2026, 3, 5), '#A2')], today);
    expect(readiness(two, CardId.howMany, year: 2026), isA<Progress>().having((p) => [p.have, p.need], 'have/need', [2, 3]));
    // Ready: nothing to stand for.
    expect(readiness(of(tracker(scale: false), five, run(d(2026, 3, 1), 10, '#A1'), today), CardId.hero, year: 2026), isNull);
  });
}
