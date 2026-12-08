import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/stats.dart';
import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';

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

  test('every day · from most to least: Niveau du mois, Tendance, the template\'s card, Mois par mois, Jour de la semaine', () {
    expect(premiumCards(of(tracker(), five, const [], today), year: 2026), [CardId.monthLevel, CardId.trend, CardId.monthByMonth, CardId.weekday]);
    expect(premiumCards(of(tracker(template: 'sleep'), sleep, const [], today), year: 2026),
        [CardId.monthLevel, CardId.trend, CardId.special, CardId.monthByMonth, CardId.weekday]);
  });

  test('every day with a « rien » colour: Combien de fois, the rhythm of the days « avec », the template\'s card, then the level if a scale', () {
    expect(premiumCards(of(tracker(template: 'reading'), reading, const [], today), year: 2026),
        [CardId.howMany, CardId.rhythm, CardId.monthLevel, CardId.trend, CardId.monthByMonth, CardId.weekday, CardId.colours]);
    expect(premiumCards(of(tracker(template: 'exercise'), sport, const [], today), year: 2026),
        [CardId.howMany, CardId.rhythm, CardId.special, CardId.monthLevel, CardId.trend, CardId.monthByMonth, CardId.weekday, CardId.colours]);
    final kinds = [colour('#A', 0), colour('#N', 1, nothing: true)];
    expect(premiumCards(of(tracker(scale: false), kinds, const [], today), year: 2026),
        [CardId.howMany, CardId.rhythm, CardId.monthByMonth, CardId.weekday, CardId.colours]);
  });

  test('every day · kinds: each colour\'s count, Mois par mois, Jour de la semaine, each colour\'s rhythm', () {
    expect(premiumCards(of(tracker(scale: false), five, const [], today), year: 2026), [CardId.counts, CardId.monthByMonth, CardId.weekday, CardId.colours]);
  });

  test('only when: the rhythm first (from most to least), Combien de fois first (kinds); never a template\'s card', () {
    expect(premiumCards(of(tracker(cadence: Cadence.occasional), five, const [], today), year: 2026), [CardId.rhythm, CardId.monthByMonth, CardId.weekday]);
    expect(premiumCards(of(tracker(cadence: Cadence.occasional, scale: false), five, const [], today), year: 2026),
        [CardId.howMany, CardId.rhythm, CardId.monthByMonth, CardId.counts]);
    expect(premiumCards(of(tracker(cadence: Cadence.occasional, template: 'sleep'), sleep, const [], today), year: 2026), isNot(contains(CardId.special)));
  });

  test('a template that lost its shape: no card of its own', () {
    expect(premiumCards(of(tracker(template: 'sleep'), [...sleep, colour('#Z', 9)], const [], today), year: 2026), isNot(contains(CardId.special)));
  });

  test('the page: Premium — figures, the Premium cards, then the free ones left; free — figures and the free cards', () {
    final t = of(tracker(), five, const [], today);
    expect(pageCards(t, year: 2026, premium: true),
        [CardId.figures, CardId.monthLevel, CardId.trend, CardId.monthByMonth, CardId.weekday, CardId.sinceLast, CardId.monthVsLast, CardId.lastYear]);
    expect(pageCards(t, year: 2026, premium: false), [CardId.figures, CardId.sinceLast, CardId.monthVsLast, CardId.lastYear]);
    final occ = of(tracker(cadence: Cadence.occasional), five, const [], today);
    expect(pageCards(occ, year: 2026, premium: true), isNot(contains(CardId.sinceLast)), reason: 'the rhythm\'s header says it');
    expect(pageCards(occ, year: 2026, premium: false), contains(CardId.sinceLast));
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
    expect(firstPremiumReady(occ, year: 2026), CardId.howMany);
    final rhythm = of(tracker(cadence: Cadence.occasional, createdAt: '2026-03-01T09:00:00Z'), five,
        [for (final day in [1, 3, 5, 7, 9]) (d(2026, 3, day), '#A1')], today);
    expect(firstPremiumReady(rhythm, year: 2026), CardId.rhythm, reason: 'under 30 days old: Combien de fois not ready, the rhythm is');
    final both = of(tracker(template: 'reading'), reading, [for (var i = 0; i < 12; i++) (d(2026, 3, 1 + i), i.isEven ? '#R1' : '#R3')], today);
    expect(firstPremiumReady(both, year: 2026), CardId.monthLevel, reason: 'Niveau du mois and Combien de fois both ready: the level first');
    final occLevel = of(tracker(cadence: Cadence.occasional, createdAt: '2025-12-01T09:00:00Z'), five, [...run(d(2026, 3, 1), 8, '#A2')], today);
    expect(firstPremiumReady(occLevel, year: 2026), CardId.howMany, reason: 'only when: no Niveau du mois card, whatever the engine could say');
  });
}
