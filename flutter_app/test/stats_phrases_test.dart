import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/rhythm.dart';
import 'package:dian_dian/data/stats.dart';
import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/data/stats_links.dart';
import 'package:dian_dian/data/stats_phrases.dart';
import 'package:dian_dian/data/stats_questions.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/language_provider.dart';

import 'stats_test.dart' show colour, d, five, of, run, tracker;

// Chantier 5, lot 2, task 5: the sentences of the Stats page, four languages.

void main() {
  final sleep = [for (var i = 0; i < 5; i++) LegendModel(id: 's$i', pageId: 'p', color: '#S$i', label: ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'][i], position: i, createdAt: '', templateSlot: i)];

  test('a rate once rounded: « 6 par semaine », never « 6,0 »', () {
    expect(StatsWords(Language.fr).number(5.98), '6');
    expect(StatsWords(Language.fr).number(4.24), '4,2');
    expect(StatsWords(Language.en).number(2.96), '3');
  });

  test('the badge under the title: a template with its shape, one\'s own, one that left its template', () {
    final fr = StatsWords(Language.fr);
    expect(fr.badge(of(tracker(template: 'sleep'), sleep, const [], d(2026, 3, 1))), 'Modèle Sommeil · phrases écrites pour lui');
    expect(fr.badge(of(tracker(), five, const [], d(2026, 3, 1))), 'Tracker perso · phrases avec ses libellés');
    expect(fr.badge(of(tracker(template: 'sleep'), [...sleep, colour('#Z', 9)], const [], d(2026, 3, 1))), 'Tracker perso, depuis le modèle Sommeil');
  });

  test('a label stays as written, never agreed: « L1 ou L2\u00A0: 8 jours sur 8 en mars »', () {
    final t = of(tracker(), five, [...run(d(2026, 3, 1), 8, '#A2')], d(2026, 3, 20));
    final c = monthVsLast(t, year: 2026)!;
    expect(StatsWords(Language.fr).monthVsLast(t, c), 'L1 ou L2\u00A0: 8 jours sur 8 en mars');
    expect(StatsWords(Language.en).monthVsLast(t, c), 'L1 or L2: 8 days of 8 in March');
  });

  test('a link\'s side in minutes (template Sommeil): « Sommeil 8 h ou plus », its other days « Sommeil 7 h ou moins »', () {
    final t = of(tracker(template: 'sleep'), sleep, const [], d(2026, 3, 9));
    final s = LinkSide(t, SideKind.scale, null, const {}, const {});
    final fr = StatsWords(Language.fr);
    expect([fr.linkSide(s), fr.linkSide(s, on: false)], ['T 8 h ou plus', 'T 7 h ou moins']);
  });

  test('… against the month before, and a template\'s nights', () {
    final t = of(tracker(template: 'sleep'), sleep, [...run(d(2026, 2, 1), 10, '#S0'), ...run(d(2026, 2, 11), 4, '#S3'), ...run(d(2026, 3, 1), 8, '#S1')], d(2026, 3, 9));
    final c = monthVsLast(t, year: 2026)!;
    expect(StatsWords(Language.fr).monthVsLast(t, c), '8 h ou plus\u00A0: 8 nuits sur 8 en mars, contre 10 sur 14 en février');
  });

  test('one and other: « 1 jour noté », « 2 jours notés »', () {
    final fr = StatsWords(Language.fr);
    final one = of(tracker(), five, [(d(2026, 3, 1), '#A1')], d(2026, 3, 1));
    expect(fr.figures(one, figures(one, year: 2026)), startsWith('1 jour noté · '));
    final two = of(tracker(), five, [(d(2026, 3, 1), '#A1'), (d(2026, 3, 2), '#A1')], d(2026, 3, 2));
    expect(fr.figures(two, figures(two, year: 2026)), startsWith('2 jours notés · '));
  });

  test('a duration in each language; a decimal in each language', () {
    expect(StatsWords(Language.fr).duration(490), '8 h 10');
    expect(StatsWords(Language.fr).duration(45), '45 min');
    expect(StatsWords(Language.en).duration(490), '8h 10m');
    expect(StatsWords(Language.zhCN).duration(490), '8小时10分');
    expect(StatsWords(Language.zhTW).duration(490), '8小時10分');
    expect(StatsWords(Language.fr).decimal(2.6), '2,6');
    expect(StatsWords(Language.en).decimal(2.6), '2.6');
  });

  test('Niveau du mois: between two labels; Sommeil in hours, « environ » when a bound counts', () {
    final t = of(tracker(), five, [...run(d(2026, 3, 1), 6, '#A2'), ...run(d(2026, 3, 7), 4, '#A3')], d(2026, 3, 20));
    expect(StatsWords(Language.fr).monthLevel(t, monthLevel(t, year: 2026)!), 'Mars\u00A0: entre L2 et L3 (plus près\u00A0: L2) · sur 10 jours');
    final s = of(tracker(template: 'sleep'), sleep, [...run(d(2026, 3, 1), 6, '#S1'), (d(2026, 3, 7), '#S0')], d(2026, 3, 20));
    expect(StatsWords(Language.fr).monthLevel(s, monthLevel(s, year: 2026)!), 'Mars\u00A0: environ 8 h 10 par nuit en moyenne · sur 7 nuits');
    final on = of(tracker(), five, [...run(d(2026, 3, 1), 10, '#A2')], d(2026, 3, 20));
    expect(StatsWords(Language.fr).monthLevel(on, monthLevel(on, year: 2026)!), 'Mars\u00A0: L2 · sur 10 jours');
  });

  test('Ce jour-là, l\'an dernier: its label, « pas noté » or « rien » that day, the wait', () {
    final fr = StatsWords(Language.fr);
    final t = of(tracker(), five, [(d(2025, 3, 9), '#A2')], d(2026, 3, 9));
    expect(fr.lastYear(t, lastYear(t)!), '9 mars l\'an dernier\u00A0: L2');
    final empty = of(tracker(), five, [(d(2025, 3, 1), '#A1')], d(2026, 3, 9));
    expect(fr.lastYear(empty, lastYear(empty)!), '9 mars l\'an dernier\u00A0: pas noté ce jour-là');
    final occ = of(tracker(cadence: Cadence.occasional), five, [(d(2025, 3, 1), '#A1')], d(2026, 3, 9));
    expect(fr.lastYear(occ, lastYear(occ)!), '9 mars l\'an dernier\u00A0: rien ce jour-là');
    final young = of(tracker(createdAt: '2026-03-01T00:00:00Z'), five, [(d(2026, 3, 2), '#A1')], d(2026, 3, 9));
    expect(fr.lastYear(young, lastYear(young)!), 'Dans 357 jours');
  });

  test('the rhythm: usually every N days, its range and gaps', () {
    final t = of(tracker(cadence: Cadence.occasional, createdAt: '2025-01-01T00:00:00Z'), five,
        [for (final day in [1, 3, 6, 8, 12, 14, 20, 23, 25]) (d(2026, 1, day), '#A1')], d(2026, 2, 20));
    expect(StatsWords(Language.fr).rhythm(t, rhythmCard(t, year: 2026)!), 'En général tous les 2,5 jours (de 2 à 6 jours, 8 écarts)');
  });

  test('Depuis la dernière fois: not yet, today, one day, days', () {
    final t = of(tracker(), five.take(4).toList(), [(d(2026, 3, 1), '#A1'), (d(2026, 3, 9), '#A2'), (d(2026, 3, 10), '#A3')], d(2026, 3, 10));
    expect([for (final s in sinceLast(t)) StatsWords(Language.fr).sinceLast(s)], ['L1\u00A0: il y a 9 jours', 'L2\u00A0: il y a 1 jour', "L3\u00A0: aujourd'hui", 'L4\u00A0: pas encore']);
    expect(StatsWords(Language.en).sinceLast(sinceLast(t)[1]), 'L2: 1 day ago');
  });

  test('… kinds: each colour\'s count, month against month; only when: the month so far against the month before', () {
    final fr = StatsWords(Language.fr);
    final kinds = of(tracker(scale: false), five.take(2).toList(), [...run(d(2026, 2, 1), 7, '#A1'), ...run(d(2026, 3, 1), 4, '#A1'), ...run(d(2026, 3, 5), 3, '#A2')], d(2026, 3, 9));
    expect(fr.monthVsLast(kinds, monthVsLast(kinds, year: 2026)!), 'En mars\u00A0: L1 4, L2 3. En février\u00A0: L1 7, L2 0');
    final occ = of(tracker(cadence: Cadence.occasional), five, [(d(2026, 2, 3), '#A1'), (d(2026, 3, 2), '#A1'), (d(2026, 3, 6), '#A1')], d(2026, 3, 9));
    // Both months with their unit, and a full stop (review).
    expect(fr.monthVsLast(occ, monthVsLast(occ, year: 2026)!), "Mars (jusqu'au 9)\u00A0: 2 jours. Février\u00A0: 1 jour.");
    expect(StatsWords(Language.en).monthVsLast(occ, monthVsLast(occ, year: 2026)!), 'March (to the 9th): 2 days. February: 1 day.');
    expect(StatsWords(Language.en).monthVsLast(occ, monthVsLast(occ, year: 2026)!), 'March (to the 9th): 2 days. February: 1 day.');
    final first = of(tracker(cadence: Cadence.occasional), five, [(d(2026, 2, 3), '#A1'), (d(2026, 3, 1), '#A1')], d(2026, 3, 1));
    expect(StatsWords(Language.en).monthVsLast(first, monthVsLast(first, year: 2026)!), startsWith('March (to the 1st)'));
    expect(fr.figures(occ, figures(occ, year: 2026)), '3 jours · depuis 3 j');
  });

  test('English days of the month: 1st, 2nd, 3rd, 4th, 11th to 13th, 21st, 22nd, 23rd', () {
    final en = StatsWords(Language.en);
    expect([for (final n in [1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 31]) en.dayOfMonth(n)], ['1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd', '23rd', '31st']);
    expect(StatsWords(Language.fr).dayOfMonth(1), '1er');
    expect(StatsWords(Language.fr).dayOfMonth(2), '2');
  });

  test('Ce jour-là on the 1st of a month: « 1er mars »; one day left: « Dans 1 jour »', () {
    final fr = StatsWords(Language.fr);
    final t = of(tracker(), five, [(d(2025, 3, 1), '#A1')], d(2026, 3, 1));
    expect(fr.lastYear(t, lastYear(t)!), "1er mars l'an dernier\u00A0: L1");
    final young = of(tracker(createdAt: '2025-03-10T00:00:00Z'), five, [(d(2025, 3, 10), '#A1')], d(2026, 3, 9));
    expect(fr.lastYear(young, lastYear(young)!), 'Dans 1 jour');
    expect(StatsWords(Language.en).lastYear(young, lastYear(young)!), 'In 1 day');
  });

  test('Tendance: from one label to another, steady, both ends; Sommeil in hours gained or lost', () {
    final fr = StatsWords(Language.fr);
    final up = of(tracker(), five, [...run(d(2026, 1, 1), 10, '#A4'), ...run(d(2026, 3, 1), 10, '#A2')], d(2026, 3, 20));
    expect(fr.trend(up, trend(t: up, year: 2026)!), 'Janvier\u00A0: L4\u00A0; mars\u00A0: L2');
    final flat = of(tracker(), five, [...run(d(2026, 1, 1), 10, '#A2'), ...run(d(2026, 2, 1), 10, '#A2'), ...run(d(2026, 3, 1), 10, '#A2')], d(2026, 3, 20));
    expect(fr.trend(flat, trend(t: flat, year: 2026)!), 'Depuis janvier\u00A0: stable (L2)');
    final dip = of(tracker(), five, [...run(d(2026, 1, 1), 10, '#A2'), ...run(d(2026, 2, 1), 10, '#A5'), ...run(d(2026, 3, 1), 10, '#A2')], d(2026, 3, 20));
    expect(fr.trend(dip, trend(t: dip, year: 2026)!), 'Janvier\u00A0: L2 (10 jours)\u00A0; mars\u00A0: L2 (10 jours)');
    final gained = of(tracker(template: 'sleep'), sleep, [...run(d(2026, 1, 1), 10, '#S3'), ...run(d(2026, 3, 1), 10, '#S1')], d(2026, 3, 20));
    expect(fr.trend(gained, trend(t: gained, year: 2026)!), 'Depuis janvier, vos nuits ont pris 2 h');
    final lost = of(tracker(template: 'sleep'), sleep, [...run(d(2026, 1, 1), 10, '#S1'), ...run(d(2026, 3, 1), 10, '#S3')], d(2026, 3, 20));
    expect(StatsWords(Language.en).trend(lost, trend(t: lost, year: 2026)!), 'Since January, your nights have lost 2h');
    expect(StatsWords(Language.zhCN).duration(480), '8小时');
  });

  final sport = [
    for (final (i, label) in [(0, 'Séance'), (1, 'Un peu'), (2, 'Repos'), (3, 'Malade')])
      LegendModel(id: 'e$i', pageId: 'p', color: '#E$i', label: label, position: i, createdAt: '', inScale: i < 2, nothing: i == 2, templateSlot: i),
  ];

  test('Combien de fois: the count in its unit, the most frequent levels, the usual intensity; Sport per week, a whole number bare', () {
    final fr = StatsWords(Language.fr);
    final t = of(tracker(cadence: Cadence.occasional, createdAt: '2026-01-01T09:00:00Z'), five.take(3).toList(),
        [(d(2026, 3, 2), '#A3'), (d(2026, 3, 4), '#A3'), (d(2026, 3, 9), '#A2'), (d(2026, 2, 1), '#A1')], d(2026, 3, 20));
    final h = howMany(t, year: 2026)!;
    expect(fr.howMany(t, h), '3 jours en mars, sur 20 jours · le plus souvent L3 (2 fois), puis L2 (1 fois)');
    expect(fr.usual(t, h), 'Intensité habituelle\u00A0: L3 (L1 1, L2 1, L3 2)');
    final unused = of(tracker(cadence: Cadence.occasional, createdAt: '2026-01-01T09:00:00Z'), five,
        [(d(2026, 3, 2), '#A3'), (d(2026, 3, 4), '#A3'), (d(2026, 3, 9), '#A1')], d(2026, 3, 20));
    expect(fr.usual(unused, howMany(unused, year: 2026)!), 'Intensité habituelle\u00A0: L3 (L1 1, L3 2)', reason: 'a level never used is not listed');
    final s = of(tracker(template: 'exercise'), sport, [for (var i = 0; i < 28; i++) (d(2026, 2, 1 + i), i % 7 < 3 ? '#E0' : '#E2')], d(2026, 3, 1));
    expect(fr.howMany(s, howMany(s, year: 2026)!), 'Jours de sport\u00A0: 12 sur 28 notés en février · 3 par semaine');
    final own = of(tracker(), [colour('#O', 0, label: 'Oui'), colour('#N', 1, inScale: false, nothing: true, label: 'Non')],
        [for (var i = 0; i < 28; i++) (d(2026, 2, 1 + i), i % 7 < 3 ? '#O' : '#N')], d(2026, 3, 1));
    expect(fr.howMany(own, howMany(own, year: 2026)!), 'Jours sans «\u00A0Non\u00A0»\u00A0: 12 sur 28 notés en février · 3 par semaine');
  });

  test('the every-day hero: its rate is the month\'s, as its count — never the 12 months\' beside the month (review)', () {
    final fr = StatsWords(Language.fr);
    // January: sport every day; March: 4 days of sport out of 10 noted.
    final s = of(tracker(template: 'exercise'), sport, [
      for (var i = 0; i < 31; i++) (d(2026, 1, 1 + i), '#E0'),
      for (var i = 0; i < 10; i++) (d(2026, 3, 1 + i), i < 4 ? '#E0' : '#E2'),
    ], d(2026, 3, 10));
    final h = howMany(s, year: 2026)!;
    expect(fr.heroWith(s, h).side, contains('2,8 par semaine'));
    expect(fr.howMany(s, h), endsWith('· 2,8 par semaine'));
  });

  test('gaps all equal: « tous de 28 jours », never « de 28 à 28 jours » (review)', () {
    final fr = StatsWords(Language.fr), en = StatsWords(Language.en);
    final t = of(tracker(cadence: Cadence.occasional), five, const [], d(2026, 3, 20));
    const r = RhythmCard(subject: [], unit: RhythmUnit.times, habitual: 28, shortest: 28, longest: 28, gaps: 4);
    expect(fr.heroNote(t, rhythm: r), 'Écart habituel\u00A0: vos 4 écarts font tous 28 jours.');
    expect(en.heroNote(t, rhythm: r), 'Usual gap: your 4 gaps are all 28 days.');
  });

  test('one short night: said in the singular (review)', () {
    final fr = StatsWords(Language.fr), en = StatsWords(Language.en);
    final t = of(tracker(template: 'sleep'), sleep, const [], d(2026, 3, 20));
    final one = Special(SpecialKind.shortNights, count: 1, of: 30, allIn: DateTime.utc(2026, 3), last: DateTime.utc(2026, 3, 12));
    expect(fr.specialEntry(t, one).headline, startsWith('1 nuit de '));
    expect(fr.specialEntry(t, one).headline, endsWith(', en mars.'));
    expect(fr.specialEntry(t, one).counts, 'Le 12 mars. Une moyenne la cacherait\u00A0: la voici à part.');
    expect(en.specialEntry(t, one).counts, 'On Mar 12. An average would hide it: here it is apart.');
    final two = Special(SpecialKind.shortNights, count: 2, of: 30, allIn: DateTime.utc(2026, 3), last: DateTime.utc(2026, 3, 12));
    expect(fr.specialEntry(t, two).headline, endsWith(', toutes en mars.'));
  });

  test('gaps set aside: one sentence for them all (review)', () {
    final fr = StatsWords(Language.fr), en = StatsWords(Language.en), zh = StatsWords(Language.zhCN);
    expect(fr.ignoredWhy([59]), 'Écart de 59\u00A0j ignoré\u00A0: sans doute un mois non noté. «\u00A0Le compter\u00A0» le réintègre.');
    expect(fr.ignoredWhy([52, 74, 110]), 'Écarts de 52, 74 et 110\u00A0j ignorés\u00A0: sans doute des mois non notés. «\u00A0Le compter\u00A0» les réintègre.');
    expect(en.ignoredWhy([52, 74]), 'Gaps of 52 and 74 days set aside: probably months not noted. “Count it” brings them back.');
    expect(zh.ignoredWhy([52, 74]), '52、74 天的间隔已忽略：可能有几个月没有记录。点“算上”即可重新计入。');
  });

  test('a rate that rounds to 2 says « jours », never « 2 jour » (review)', () {
    final fr = StatsWords(Language.fr);
    // Only when · kinds · in days: 28 days over 99 days is 1,98 a week.
    final t = of(tracker(cadence: Cadence.occasional, scale: false, createdAt: '2026-01-01T09:00:00Z'), five,
        [for (var i = 0; i < 28; i++) (d(2026, 1, 1 + i * 3), '#A1')], d(2026, 4, 9));
    final w = perWeekOf(t, year: 2026)!;
    expect(fr.number(w.perWeek), '2');
    expect(fr.heroPerWeek(t, w).value, '2 jours');
  });

  test('a template\'s own card: its words, one or other; Dépenses in the month shown', () {
    final fr = StatsWords(Language.fr);
    final s = of(tracker(template: 'sleep'), sleep, [...run(d(2026, 3, 1), 6, '#S1'), ...run(d(2026, 3, 7), 2, '#S4')], d(2026, 3, 20));
    expect(fr.special(s, special(s, year: 2026)!), '«\u00A05 h et −\u00A0»\u00A0: 2 nuits sur 8 en 12 mois');
    final one = of(tracker(template: 'sleep'), sleep, [...run(d(2026, 3, 1), 7, '#S1'), (d(2026, 3, 8), '#S4')], d(2026, 3, 20));
    expect(fr.special(one, special(one, year: 2026)!), '«\u00A05 h et −\u00A0»\u00A0: 1 nuit sur 8 en 12 mois');
    final r = of(tracker(template: 'exercise'), sport,
        [...run(d(2026, 3, 1), 5, '#E0'), (d(2026, 3, 6), '#E2'), ...run(d(2026, 3, 7), 6, '#E1'), (d(2026, 3, 13), '#E2'), ...run(d(2026, 3, 14), 2, '#E0')], d(2026, 3, 20));
    expect(fr.special(r, special(r, year: 2026)!), 'Plus longue suite sans «\u00A0Repos\u00A0»\u00A0: 6 jours');
    final spend = [
      for (var i = 0; i < 5; i++)
        LegendModel(id: 'm$i', pageId: 'p', color: '#M$i', label: ['100 € et +', '30–99 €', '10–29 €', '1–9 €', '0 €'][i], position: i, createdAt: '', nothing: i == 4, templateSlot: i),
    ];
    final m = of(tracker(template: 'spending'), spend, [...run(d(2025, 12, 1), 5, '#M2'), ...run(d(2025, 12, 6), 3, '#M4')], d(2026, 3, 20));
    expect(fr.special(m, special(m, year: 2025)!), '«\u00A00 €\u00A0»\u00A0: 3 jours sur 8 en décembre');
  });

  test('a gap set aside (« sans doute un mois non noté ») is out of the range and out of its count', () {
    // Starts 28, 29, 30 days apart, one 69-day gap, then 27 and 28: the 69 is set aside.
    final starts = [d(2026, 3, 18), d(2026, 4, 15), d(2026, 5, 14), d(2026, 6, 13), d(2026, 8, 21), d(2026, 9, 17), d(2026, 10, 15)];
    final t = of(tracker(cadence: Cadence.occasional, createdAt: '2026-01-01T00:00:00Z'), five,
        [for (final s in starts) ...run(s, 5, '#A1')], d(2026, 12, 10));
    final card = rhythmCard(t, year: 2026)!;
    expect(card.recent.where((e) => e.ignored).length, 1);
    expect(StatsWords(Language.fr).rhythm(t, card), 'En général tous les 28 jours (de 27 à 30 jours, 5 écarts)');
  });

  test('the rhythm\'s range collapses when every gap is the same; a progress says where it stands', () {
    final t = of(tracker(cadence: Cadence.occasional, createdAt: '2025-01-01T00:00:00Z'), five,
        [for (final day in [1, 8, 15, 22, 29]) (d(2026, 1, day), '#A1')], d(2026, 2, 20));
    expect(StatsWords(Language.fr).rhythm(t, rhythmCard(t, year: 2026)!), 'En général tous les 7 jours (4 écarts)');
    final few = of(tracker(cadence: Cadence.occasional, createdAt: '2025-01-01T00:00:00Z'), five, [(d(2026, 1, 1), '#A1'), (d(2026, 1, 8), '#A1')], d(2026, 2, 20));
    expect(StatsWords(Language.fr).rhythm(few, rhythmCard(few, year: 2026)!), '1 / 3 écarts');
  });

  test('each card\'s title in the tracker\'s words; a progress in the card\'s unit', () {
    final fr = StatsWords(Language.fr);
    final s = of(tracker(template: 'sleep'), sleep, const [], d(2026, 3, 20));
    expect(fr.cardTitle(s, CardId.special), 'Les nuits courtes');
    expect(fr.progressLine(s, CardId.monthLevel, const Progress(4, 7)), '4 / 7 nuits');
    expect(fr.progressLine(s, CardId.special, const Progress(1, 7)), '1 / 7 nuits');
    final own = of(tracker(), five, const [], d(2026, 3, 20));
    expect(fr.progressLine(own, CardId.monthLevel, const Progress(4, 7)), '4 / 7 jours');
    expect(fr.progressLine(own, CardId.trend, const Progress(1, 2)), '1 / 2 mois récents');
    expect(StatsWords(Language.en).progressLine(own, CardId.trend, const Progress(1, 2)), '1 / 2 recent months');
    expect(fr.progressLine(own, CardId.rhythm, const Progress(1, 3)), '1 / 3 écarts');
    expect(fr.cardTitle(own, CardId.howMany), 'Combien de fois, et à quel niveau');
    final kinds = of(tracker(scale: false, cadence: Cadence.occasional), five, const [], d(2026, 3, 20));
    expect(fr.cardTitle(kinds, CardId.howMany), 'Combien de fois');
    expect(fr.cardTitle(kinds, CardId.rhythm), 'Rythme');
    final chosen = of(tracker(scale: false, cadence: Cadence.occasional).withRhythmSubject('l1'), five, const [], d(2026, 3, 20));
    expect(fr.cardTitle(chosen, CardId.rhythm), 'Rythme\u00A0: L2');
    expect(fr.cardTitle(own, CardId.counts), 'Combien de fois chaque couleur');
    final sport = of(tracker(template: 'exercise'), [
      for (final (i, label) in [(0, 'Séance'), (1, 'Un peu'), (2, 'Repos'), (3, 'Malade')])
        LegendModel(id: 'e$i', pageId: 'p', color: '#E$i', label: label, position: i, createdAt: '', inScale: i < 2, nothing: i == 2, templateSlot: i),
    ], const [], d(2026, 3, 20));
    expect(fr.cardTitle(sport, CardId.special), 'La plus longue suite');
    expect(fr.progressLine(sport, CardId.special, const Progress(3, 14)), '3 / 14 jours');
  });

  test('every « statsPage. » text exists in the four languages', () {
    final keys = LanguageProvider.keysOf(Language.fr).where((k) => k.startsWith('statsPage.')).toSet();
    expect(keys.length, greaterThan(40));
    for (final l in Language.values) {
      expect(LanguageProvider.keysOf(l).where((k) => k.startsWith('statsPage.')).toSet(), keys, reason: l.name);
    }
  });

  test('English spells « color », in every text of the app (review)', () {
    for (final k in LanguageProvider.keysOf(Language.en)) {
      expect(LanguageProvider.textOf(Language.en, k)!.toLowerCase().contains('colour'), isFalse, reason: k);
    }
  });

  test('the free list: what Premium adds on one\'s own days — its progress, or since when it counts them (spec: « …, depuis le 24 août »)', () {
    final fr = StatsWords(Language.fr), en = StatsWords(Language.en), zh = StatsWords(Language.zhCN);
    final young = of(tracker(createdAt: '2025-08-24T09:00:00.000Z'), five, [...run(d(2026, 3, 1), 4, '#A2')], d(2026, 3, 20));
    expect(fr.freeItem(young, CardId.trend, year: 2026), (title: 'Tendance', sub: '0 / 2 mois récents'));
    expect(fr.freeItem(young, CardId.monthByMonth, year: 2026), (title: 'Jours notés par mois, par niveau', sub: 'depuis le 1er janvier'), reason: 'the year shown; the chart\'s title, as on the page');
    expect(fr.freeItem(young, CardId.weekday, year: 2026), (title: 'Jour de la semaine', sub: 'depuis le 24 août 2025'), reason: 'the 12 months, from its start');
    expect(en.freeItem(young, CardId.weekday, year: 2026), (title: 'Day of the week', sub: 'since August 24, 2025'));
    expect(zh.freeItem(young, CardId.weekday, year: 2026).sub, endsWith('自2025年8月24日起'));
    final old = of(tracker(createdAt: '2023-01-01T09:00:00.000Z'), five, [...run(d(2026, 3, 1), 4, '#A2')], d(2026, 3, 20));
    expect(fr.freeItem(old, CardId.weekday, year: 2026).sub, 'depuis le 21 mars 2025', reason: 'the 12 months');
    final ready = of(tracker(), five, [...run(d(2026, 3, 1), 10, '#A2')], d(2026, 3, 20));
    expect(fr.freeItem(ready, CardId.monthLevel, year: 2026), (title: 'Niveau du mois', sub: 'le niveau du mois, et comment il se répartit'), reason: 'ready: what it tells');
    final nights = of(tracker(template: 'sleep', createdAt: '2026-03-01T09:00:00.000Z'), sleep, [...run(d(2026, 3, 1), 8, '#S1')], d(2026, 3, 20));
    // As the mockup: « Votre nuit moyenne, mois par mois » is the month's average (its 7 nights in the month).
    expect(fr.freeItem(nights, CardId.monthLevel, year: 2026), (title: 'Votre nuit moyenne, mois par mois', sub: 'en heures, depuis le 1er mars'));
    expect(fr.freeItem(nights, CardId.monthByMonth, year: 2026), (title: 'Nuits notées par mois, par durée', sub: 'depuis le 1er mars'));
    // A tracker from last year: month by month, the year shown — never « depuis le 12 décembre 2025 » (own finding).
    final older = of(tracker(template: 'sleep', createdAt: '2025-06-01T09:00:00.000Z'), sleep, [...run(d(2026, 12, 1), 10, '#S1')], d(2026, 12, 11));
    expect(fr.freeItem(older, CardId.monthLevel, year: 2026), (title: 'Votre nuit moyenne, mois par mois', sub: 'en heures, depuis le 1er janvier'));
    final fewNights = of(tracker(template: 'sleep', createdAt: '2026-03-01T09:00:00.000Z'), sleep, [...run(d(2026, 3, 1), 4, '#S1')], d(2026, 3, 20));
    expect(fr.freeItem(fewNights, CardId.monthLevel, year: 2026), (title: 'Votre nuit moyenne, mois par mois', sub: '4 / 7 nuits'));
    final reading = [for (var i = 0; i < 4; i++) LegendModel(id: 'r$i', pageId: 'p', color: '#R$i', label: ['1 h et +', '30 min', '15 min', 'Rien'][i], position: i, createdAt: '', templateSlot: i, nothing: i == 3)];
    final read = of(tracker(template: 'reading', createdAt: '2026-03-01T09:00:00.000Z'), reading, [...run(d(2026, 3, 1), 8, '#R1')], d(2026, 3, 20));
    expect(fr.freeItem(read, CardId.monthByMonth, year: 2026), (title: 'Jours notés par mois, par niveau', sub: 'depuis le 1er mars'), reason: 'minutes, not nights');
    final unknown = of(tracker(createdAt: ''), five, const [], d(2026, 3, 20));
    expect(fr.freeItem(unknown, CardId.weekday, year: 2026), (title: 'Jour de la semaine', sub: 'et le jour qui se détache'), reason: 'no start known, no date made up');
  });

  test('French puts 0 in the singular, as 1 (« 0 jour », CLDR); English does not (simulator pass)', () {
    expect(StatsWords(Language.fr).count(0, 'day'), '0 jour');
    expect(StatsWords(Language.fr).count(0, 'night'), '0 nuit');
    expect(StatsWords(Language.fr).count(2, 'day'), '2 jours');
    expect(StatsWords(Language.en).count(0, 'day'), '0 days');
    expect(StatsWords(Language.en).count(1, 'day'), '1 day');
  });

  test('the grid\'s banner (task 7): the card, its days in the year shown, then in the other years', () {
    final fr = StatsWords(Language.fr);
    final h = GridHighlight(days: {DateTime.utc(2025, 12, 30), DateTime.utc(2025, 12, 31), DateTime.utc(2026, 1, 2)}, title: 'Ce mois-ci comparé au mois dernier');
    expect(fr.gridBanner(h, year: 2026), 'Ce mois-ci comparé au mois dernier\u00A0: 1 jour en 2026 · 2 jours en 2025');
    expect(fr.gridBanner(h, year: 2025), 'Ce mois-ci comparé au mois dernier\u00A0: 2 jours en 2025 · 1 jour en 2026');
    expect(fr.gridBanner(h, year: 2024), 'Ce mois-ci comparé au mois dernier\u00A0: 0 jour en 2024 · 2 jours en 2025 · 1 jour en 2026');
    expect(StatsWords(Language.en).gridBanner(h, year: 2026), 'Ce mois-ci comparé au mois dernier: 1 day in 2026 · 2 days in 2025');
    final spread = GridHighlight(days: {DateTime.utc(2025, 5, 1), DateTime.utc(2024, 5, 1)}, title: 'T');
    expect(fr.gridBanner(spread, year: 2026), 'T\u00A0: 0 jour en 2026 · 1 jour en 2024 · 1 jour en 2025', reason: 'the other years in order');
    expect(StatsWords(Language.zhTW).gridBanner(h, year: 2026), startsWith('Ce mois-ci comparé au mois dernier：2026年'));
    final nights = of(tracker(template: 'sleep'), sleep, [...run(d(2026, 3, 1), 6, '#S1'), ...run(d(2026, 3, 7), 2, '#S4')], d(2026, 3, 20));
    final n = fr.highlightOf(nights, CardId.special, daysOf(nights, CardId.special, year: 2026)!);
    expect(fr.gridBanner(n, year: 2026), 'Les nuits courtes\u00A0: 2 nuits en 2026');
  });

  test('the questions at the top (task 8): the safety net\'s sentence and its « rien » in the template\'s words; the existing trackers\' question', () {
    final fr = StatsWords(Language.fr), en = StatsWords(Language.en);
    final reading = [for (var i = 0; i < 4; i++) LegendModel(id: 'r$i', pageId: 'p', color: '#R$i', label: ['1 h et +', '30 min', '15 min', 'Rien'][i], position: i, createdAt: '', templateSlot: i, nothing: i == 3)];
    final lecture = tracker(template: 'reading').copyWith(title: 'Lecture');
    final humeur = tracker().copyWith(title: 'Humeur');
    expect(fr.netQuestion(lecture, SafetyNet(humeur, 9)), 'Lecture reste vide certains jours où vous coloriez Humeur (9 jours en 3 semaines). Une case vide sur Lecture, ça veut dire…');
    expect(en.netQuestion(lecture, SafetyNet(humeur, 9)), 'Lecture stays empty on some days you color Humeur (9 days in 3 weeks). An empty day on Lecture means…');
    expect(fr.netNothing(lecture, reading), 'Pas lu ce jour-là');
    expect(en.netNothing(lecture, reading), 'No reading that day');
    expect(fr.netNothing(lecture, [...reading, colour('#Z', 9)]), 'Rien ce jour-là', reason: 'its shape left: the general words');
    expect(fr.netNothing(humeur, five), 'Rien ce jour-là');
    expect(fr.formQuestion(tracker(cadence: null).copyWith(title: 'Pilule')), 'Comment coloriez-vous Pilule\u00A0?');
    expect(en.formQuestion(tracker(cadence: null).copyWith(title: 'Pilule')), 'How do you color Pilule?');
  });

  group('after the final review', () {
    final fr = StatsWords(Language.fr), en = StatsWords(Language.en);
    final ouiNon = [colour('#O', 0, label: 'Oui'), colour('#U', 1, label: 'Un peu'), colour('#N', 2, label: 'Non')];

    test('I2: no sentence needs an elision — a legend\'s own words and the months that start with a vowel', () {
      final t = of(tracker(), ouiNon, [...run(d(2026, 4, 1), 10, '#N'), ...run(d(2026, 6, 1), 6, '#O'), ...run(d(2026, 6, 7), 5, '#U')], d(2026, 6, 30));
      expect(fr.monthLevel(t, monthLevel(t, year: 2026)!), 'Juin\u00A0: entre Oui et Un peu (plus près\u00A0: Oui) · sur 11 jours');
      expect(fr.trend(t, trend(t: t, year: 2026)!), 'Avril\u00A0: Non\u00A0; juin\u00A0: Oui');
      final stable = of(tracker(), ouiNon, [...run(d(2026, 4, 1), 10, '#U'), ...run(d(2026, 6, 1), 10, '#U')], d(2026, 6, 30));
      expect(fr.trend(stable, trend(t: stable, year: 2026)!), 'Depuis avril\u00A0: stable (Un peu)');
      expect(en.trend(stable, trend(t: stable, year: 2026)!), 'Since April: steady (Un peu)');
      final cycle = of(PageModel.fromJson({...tracker(cadence: Cadence.occasional, scale: false).toJson(), 'rhythmLegendId': 'l0'}), [colour('#A', 0, label: 'Abondantes'), colour('#L', 1, label: 'Légères')], const [], d(2026, 6, 30));
      expect(fr.cardTitle(cycle, CardId.rhythm), 'Rythme\u00A0: Abondantes');
    });

    test('I4: « Tendance » says « environ » when a level « et + » or « et − » is in it', () {
      final up = of(tracker(template: 'sleep'), sleep, [...run(d(2026, 1, 1), 10, '#S3'), ...run(d(2026, 3, 1), 10, '#S0')], d(2026, 3, 20));
      expect(fr.trend(up, trend(t: up, year: 2026)!), 'Depuis janvier, vos nuits ont pris environ 3 h');
      final level = of(tracker(template: 'sleep'), sleep, [...run(d(2026, 1, 1), 10, '#S0'), ...run(d(2026, 3, 1), 10, '#S0')], d(2026, 3, 20));
      expect(fr.trend(level, trend(t: level, year: 2026)!), 'Depuis janvier\u00A0: stable (environ 9 h)');
    });

    test('M9: labels that change with the same value say it is stable, never « perdu 0 min »', () {
      final s = of(tracker(template: 'sleep'), sleep, const [], d(2026, 3, 20));
      final tr = Trend(kind: TrendKind.changed, from: DateTime.utc(2026, 1), to: DateTime.utc(2026, 3), fromNearest: sleep[2], toNearest: sleep[3], fromMinutes: 390, toMinutes: 390);
      expect(fr.trend(s, tr), 'Depuis janvier\u00A0: stable (6 h 30)');
    });

    test('M3: the trend under its threshold counts recent months', () {
      final t = of(tracker(), five, [...run(d(2026, 1, 1), 8, '#A1')], d(2026, 7, 15));
      expect(fr.progressLine(t, CardId.trend, trend(t: t, year: 2026)!.progress!), '0 / 2 mois récents');
      expect(en.progressLine(t, CardId.trend, trend(t: t, year: 2026)!.progress!), '0 / 2 recent months');
    });

    test('M7: a Sommeil that lost its shape counts days, as every other line', () {
      expect(fr.unitOf(of(tracker(template: 'sleep'), [...sleep, colour('#Z', 9)], const [], d(2026, 3, 1))), 'day');
      expect(fr.unitOf(of(tracker(template: 'sleep'), sleep, const [], d(2026, 3, 1))), 'night');
    });

    test('M14: the English says color', () {
      expect(en.t('statsPage.title.colours'), 'Each color');
    });
  });

  group('lot 3', () {
    final cycle = [
      for (var i = 0; i < 3; i++)
        LegendModel(id: 'c$i', pageId: 'p', color: ['#A61E4D', '#E64980', '#FAA2C1'][i], label: ['Abondantes', 'Moyennes', 'Légères'][i], position: i, createdAt: '', templateSlot: i),
    ];
    PageModel occ({String? template}) => PageModel(
          id: 'p', userId: 'u', title: 'Cycle', year: 2026, position: 0, createdAt: '2025-01-01T00:00:00Z',
          cadence: Cadence.occasional, scale: true, estimate: true, template: template, templateForm: template == null ? null : TemplateForm.fresh,
        );
    final today = d(2026, 10, 10);
    final cyc = of(occ(template: 'cycle'), cycle, const [], today);
    final mine = of(occ(), five, const [], today);
    final window = Estimate(on: true, lastStart: DateTime.utc(2026, 9, 22), from: DateTime.utc(2026, 10, 18), to: DateTime.utc(2026, 10, 23), shortest: 26, longest: 31);

    test('the estimate: the window, how far, the last start; inside it, its last day; a day of its own; another year', () {
      final fr = StatsWords(Language.fr);
      expect(fr.estimate(cyc, window), ['Entre le 18 octobre et le 23 octobre', 'Dans 8 à 13 jours. Dernier début\u00A0: le 22 septembre.']);
      final inside = of(occ(template: 'cycle'), cycle, const [], d(2026, 10, 20));
      expect(fr.estimate(inside, window)[1], "D'ici 3 jours. Dernier début\u00A0: le 22 septembre.");
      final last = of(occ(template: 'cycle'), cycle, const [], d(2026, 10, 23));
      expect(fr.estimate(last, window)[1], "Aujourd'hui, au plus tard. Dernier début\u00A0: le 22 septembre.");
      final one = Estimate(on: true, lastStart: DateTime.utc(2026, 8, 24), from: DateTime.utc(2026, 9, 21), to: DateTime.utc(2026, 9, 21), shortest: 28, longest: 28);
      expect(fr.estimate(of(occ(), five, const [], d(2026, 8, 30)), one), ['Le 21 septembre', 'Dans 22 jours. Dernier début\u00A0: le 24 août.']);
      final across = Estimate(on: true, lastStart: DateTime.utc(2026, 12, 20), from: DateTime.utc(2027, 1, 17), to: DateTime.utc(2027, 1, 19), shortest: 28, longest: 30);
      expect(fr.estimate(of(occ(), five, const [], d(2026, 12, 28)), across)[0], 'Entre le 17 janvier 2027 et le 19 janvier 2027');
      expect(StatsWords(Language.en).estimate(cyc, window), ['Between October 18 and October 23', 'In 8 to 13 days. Last start: September 22.']);
    });

    test('the estimate: irregular, passed (never « late »), off — and off but irregular says it would say nothing', () {
      final fr = StatsWords(Language.fr);
      const irregular = Estimate(on: true, shortest: 9, longest: 22, irregular: true);
      expect(fr.estimate(mine, irregular), ["Pas d'estimation\u00A0: le rythme est trop irrégulier ces derniers temps (de 9 à 22 jours entre deux fois)."]);
      final passed = Estimate(on: true, lastStart: DateTime.utc(2026, 9, 22), from: DateTime.utc(2026, 10, 18), to: DateTime.utc(2026, 10, 23), passed: true);
      expect(fr.estimate(mine, passed), ['Pas de fenêtre en ce moment. Dernier début\u00A0: le 22 septembre.']);
      expect(fr.estimate(mine, const Estimate(on: false)), ['Estimation désactivée.']);
      expect(fr.estimate(mine, const Estimate(on: false, shortest: 9, longest: 22, irregular: true)),
          ['Estimation désactivée.', 'Activée, elle ne dirait rien ici\u00A0: le rythme est trop irrégulier ces derniers temps (de 9 à 22 jours entre deux fois).']);
      expect(fr.estimate(mine, Estimate(on: true, progress: const Progress(2, 3))), isEmpty, reason: 'the card shows its progress');
    });

    // Seen on the simulator (2026-12-10): Ragles read « En général tous les
    // 6 jours (de 3 à 9 jours, 6 écarts) » in its rhythm, then « trop
    // irrégulier (de 3 à 7 jours entre deux fois) » under it. Both right: the
    // rhythm spans the year, the estimate the last six gaps — said so.
    test('the irregular estimate says its range is recent, in four languages', () {
      const irregular = Estimate(on: true, shortest: 3, longest: 7, irregular: true);
      const off = Estimate(on: false, shortest: 3, longest: 7, irregular: true);
      expect(StatsWords(Language.en).estimate(mine, irregular), ['No estimate: the rhythm has been too irregular lately (3 to 7 days from one time to the next).']);
      expect(StatsWords(Language.en).estimate(mine, off)[1], 'Turned on, it would say nothing here: the rhythm has been too irregular lately (3 to 7 days from one time to the next).');
      expect(StatsWords(Language.zhCN).estimate(mine, irregular).single, startsWith('无法预估：最近节奏太不规律'));
      expect(StatsWords(Language.zhCN).estimate(mine, off)[1], startsWith('即使开启，这里也不会显示：最近节奏太不规律'));
      expect(StatsWords(Language.zhTW).estimate(mine, irregular).single, startsWith('無法預估：最近節奏太不規律'));
      expect(StatsWords(Language.zhTW).estimate(mine, off)[1], startsWith('即使開啟，這裡也不會顯示：最近節奏太不規律'));
    });

    test('« de juin », « d\'avril », « d\'août », « d\'octobre »; the month alone in English', () {
      final fr = StatsWords(Language.fr);
      expect([for (final m in [6, 4, 8, 10]) fr.ofMonth(d(2026, m, 1))], ['de juin', "d'avril", "d'août", "d'octobre"]);
      expect(StatsWords(Language.en).ofMonth(d(2026, 4, 1)), 'April');
    });

    test('the estimate\'s title and switch follow the shape; the mention, in four languages', () {
      final fr = StatsWords(Language.fr);
      expect([fr.cardTitle(cyc, CardId.estimate), fr.estimateSwitch(cyc)], ['Prochaines règles, probablement', 'Estimer les prochaines règles']);
      final left = of(occ(template: 'cycle'), [...cycle, colour('#ZZ', 9, inScale: false)], const [], today);
      expect([fr.cardTitle(left, CardId.estimate), fr.estimateSwitch(left)], ['Prochaine fois, probablement', 'Estimer la prochaine fois']);
      // The contraception mention is a Cycle's, its shape kept or left (its mockup);
      // any other tracker's says only where it comes from.
      expect(fr.mentionOf(cyc), 'Calculé à partir de vos cases. Ni avis médical, ni méthode de contraception.');
      expect(fr.mentionOf(left), 'Calculé à partir de vos cases. Ni avis médical, ni méthode de contraception.');
      expect(fr.mentionOf(mine), 'Calculé à partir de vos cases. Pas un avis médical.');
      expect(StatsWords(Language.en).mentionOf(mine), 'Computed from your days. Not medical advice.');
      for (final l in Language.values) {
        expect([StatsWords(l).mentionOf(cyc), StatsWords(l).mentionOf(mine)], everyElement(isNot(startsWith('statsPage.'))), reason: l.name);
      }
      expect(fr.progressLine(mine, CardId.estimate, const Progress(2, 3)), '2 / 3 écarts');
    });

    test('the band: its title with and without what follows, its key', () {
      final fr = StatsWords(Language.fr);
      expect([fr.bandTitle(false), fr.bandTitle(true)], ['Les 60 derniers jours', 'Les 60 derniers jours et la suite']);
      expect(fr.t('statsPage.band.window'), 'fenêtre probable');
    });

    LegendModel lab(String page, int i, String label) => LegendModel(id: '$page$i', pageId: page, color: '#$page$i', label: label, position: i, createdAt: '');
    PageModel p(String id, String title, {Cadence cadence = Cadence.daily}) => PageModel(id: id, userId: 'u', title: title, year: 2026, position: 0, createdAt: '2025-01-01T00:00:00Z', cadence: cadence, scale: true);
    final sommeil = TrackerDays.of(page: p('S', 'Sommeil'), legends: [for (final (i, l) in ['9 h et +', '8 h', '7 h', '6 h', '5 h et −'].indexed) lab('S', i, l)], cellsByYear: const {}, today: today);
    final humeur = TrackerDays.of(page: p('H', 'Humeur'), legends: [for (final (i, l) in ['Génial', 'Super', 'Bien', 'Bof', 'Mou'].indexed) lab('H', i, l)], cellsByYear: const {}, today: today);
    final migraine = TrackerDays.of(page: p('M', 'Migraine', cadence: Cadence.occasional), legends: [lab('M', 0, 'Forte'), lab('M', 1, 'Légère')], cellsByYear: const {}, today: today);
    LinkSide side(TrackerDays t) => LinkSide(t, t.occasional ? SideKind.colour : SideKind.scale, null, const {}, const {});

    test('a link: no verb agreeing with a tracker\'s name, both counts, « Ce n\'est pas une preuve de cause »', () {
      final l = TrackerLink(side(sommeil), side(humeur), 29, 37, 9, 33, 0.001, 0.5, const {});
      expect(StatsWords(Language.fr).link(l), [
        'Les jours avec Sommeil 9 h et + ou 8 h\u00A0: Humeur Génial ou Super, 29 fois sur 37.',
        "Les autres jours\u00A0: 9 fois sur 33. Sur 70 jours notés dans les deux. Ce n'est pas une preuve de cause.",
      ]);
      expect(StatsWords(Language.en).link(l), [
        'On days with Sommeil 9 h et + or 8 h: Humeur Génial or Super, 29 times out of 37.',
        'Other days: 9 times out of 33. Over 70 days noted in both. This is not proof of cause.',
      ]);
      final m = TrackerLink(side(migraine), side(sommeil), 5, 12, 40, 60, 0.001, -0.3, const {});
      expect(StatsWords(Language.fr).link(m)[0], 'Les jours avec Migraine\u00A0: Sommeil 9 h et + ou 8 h, 5 fois sur 12.');
      // A colour of a « tous les jours » tracker without scale: named with its tracker.
      final alcool = TrackerDays.of(page: p('A', 'Alcool'), legends: [lab('A', 0, 'Oui'), lab('A', 1, 'Non')], cellsByYear: const {}, today: today);
      final oui = LinkSide(alcool, SideKind.colour, alcool.legends.first, const {}, const {});
      final drinks = TrackerLink(oui, side(humeur), 8, 40, 30, 40, 0.01, -0.4, const {});
      expect(StatsWords(Language.fr).link(drinks)[0], 'Les jours avec Alcool Oui\u00A0: Humeur Génial ou Super, 8 fois sur 40.');
      expect(StatsWords(Language.fr).linkHighlight(drinks).title, 'Alcool Oui');
      expect(StatsWords(Language.fr).linkSide(oui, on: false), 'Alcool Non', reason: 'two colours: the other one');
      final emotions = TrackerDays.of(page: p('E', 'Émotions'), legends: [for (final (i, l) in ['Joie', 'Calme', 'Colère'].indexed) lab('E', i, l)], cellsByYear: const {}, today: today);
      final joie = LinkSide(emotions, SideKind.colour, emotions.legends.first, const {}, const {});
      expect(StatsWords(Language.fr).linkSide(joie), 'Émotions Joie');
      expect(StatsWords(Language.fr).linkSide(joie, on: false), 'Sans Émotions Joie');
    });

    test('a link under its thresholds, a pair without a link, the free announcement', () {
      final fr = StatsWords(Language.fr);
      expect(fr.linkProgress(PairProgress(humeur, const Progress(3, 30)), sommeil), 'Humeur\u00A0: 3 / 30 jours notés dans les deux');
      expect(fr.linkProgress(PairProgress(sommeil, const Progress(5, 10), group: side(migraine), onGroup: true), migraine), 'Migraine\u00A0: 5 / 10 jours, notés aussi dans Sommeil');
      expect(fr.linkProgress(PairProgress(humeur, const Progress(7, 10), group: side(sommeil)), sommeil), 'Sommeil 7 h, 6 h ou 5 h et −\u00A0: 7 / 10 jours, notés aussi dans Humeur');
      expect(fr.linkProgress(PairProgress(sommeil, const Progress(7, 10), group: side(migraine)), migraine), 'Sans Migraine\u00A0: 7 / 10 jours, notés aussi dans Sommeil');
      expect(fr.linkWithout(humeur, 70), 'Pas de lien net avec Humeur, sur 70 jours notés dans les deux');
      // On the page, as the Migraine mockup draws it: a title, the count at the right, a line under.
      expect(fr.linkOnItsWay(PairProgress(humeur, const Progress(3, 30)), sommeil),
          (title: 'Lien avec Humeur', label: '3 / 30 jours', sub: 'Jours notés dans les deux. Il en faut 30.'));
      expect(fr.linkOnItsWay(PairProgress(sommeil, const Progress(5, 10), group: side(migraine), onGroup: true), migraine),
          (title: 'Lien avec Sommeil', label: 'Migraine\u00A0: 5 / 10 jours', sub: 'Migraine\u00A0: jours notés aussi dans Sommeil. Il en faut 10.'));
      // A name starting with a vowel reads right too, no « de Alcool » (review, I7).
      final alcool = TrackerDays.of(page: p('A', 'Alcool', cadence: Cadence.occasional), legends: [lab('A', 0, 'Oui')], cellsByYear: const {}, today: today);
      expect(fr.linkOnItsWay(PairProgress(sommeil, const Progress(5, 10), group: side(alcool), onGroup: true), alcool).sub,
          'Alcool\u00A0: jours notés aussi dans Sommeil. Il en faut 10.');
      expect(fr.linkOnItsWay(PairProgress(sommeil, const Progress(7, 10), group: side(migraine)), migraine),
          (title: 'Lien avec Sommeil', label: '7 / 10 jours', sub: 'Sans Migraine\u00A0: jours notés aussi dans Sommeil. Il en faut 10.'));
      // The trackers without a link, in one line.
      expect(fr.linkWithoutAll([(other: humeur, common: 70)]), 'Pas de lien net avec Humeur, sur 70 jours notés dans les deux');
      expect(fr.linkWithoutAll([(other: humeur, common: 340), (other: migraine, common: 355), (other: sommeil, common: 348)]),
          'Pas de lien net avec Humeur, Migraine et Sommeil, sur 340 à 355 jours notés en commun.');
      expect(fr.linkWithoutAll([(other: humeur, common: 70), (other: migraine, common: 70)]), 'Pas de lien net avec Humeur et Migraine, sur 70 jours notés en commun.');
      expect(StatsWords(Language.en).linkWithoutAll([(other: humeur, common: 340), (other: migraine, common: 355)]),
          'No clear link with Humeur and Migraine, over 340 to 355 days noted in common.');
      expect(fr.linkNews(sommeil, [humeur]), ['Un lien apparaît entre Sommeil et Humeur.', 'Avec Premium\u00A0: lequel, et sur combien de jours.']);
      expect(fr.linkNews(sommeil, [humeur, migraine])[0], 'Des liens apparaissent entre Sommeil et Humeur, et entre Sommeil et Migraine.');
      expect(fr.freeLink(humeur), (title: 'Le lien avec Humeur, en détail', sub: 'avec ses comptes'));
    });

    test('the free list: the estimate only when on (its progress, or ready and regular); each link by its tracker, or where the pairs stand', () {
      final fr = StatsWords(Language.fr);
      List<FreeLine> est(Estimate e) => fr.freeItems(mine, CardId.estimate, year: 2026, extras: StatsExtras(estimate: e));
      expect(est(const Estimate(on: false)), isEmpty);
      expect(est(const Estimate(on: true, shortest: 9, longest: 22, irregular: true)), isEmpty);
      expect(est(Estimate(on: true, progress: const Progress(2, 3))), [(title: 'Prochaine fois, probablement', sub: '2 / 3 écarts')]);
      expect(est(window), [(title: 'Prochaine fois, probablement', sub: 'une fenêtre de dates, à partir de vos écarts')]);
      final l = TrackerLink(side(sommeil), side(humeur), 29, 37, 9, 33, 0.001, 0.5, const {});
      expect(fr.freeItems(sommeil, CardId.links, year: 2026, extras: StatsExtras(links: PageLinks(links: [l]))), [(title: 'Le lien avec Humeur, en détail', sub: 'avec ses comptes')]);
      expect(fr.freeItems(humeur, CardId.links, year: 2026, extras: StatsExtras(links: PageLinks(links: [l]))), [(title: 'Le lien avec Sommeil, en détail', sub: 'avec ses comptes')]);
      expect(fr.freeItems(sommeil, CardId.links, year: 2026, extras: StatsExtras(links: PageLinks(nearest: PairProgress(humeur, const Progress(3, 30))))),
          [(title: 'Avec vos autres trackers', sub: 'Humeur\u00A0: 3 / 30 jours notés dans les deux')]);
      expect(fr.freeItems(sommeil, CardId.links, year: 2026, extras: StatsExtras(links: PageLinks(without: [(other: humeur, common: 70)]))), [(title: 'Avec vos autres trackers', sub: 'les liens nets, avec leurs comptes')]);
      expect(fr.linkHighlight(l).title, 'Sommeil 9 h et + ou 8 h');
    });

    test('the free list counts the gaps counted back (« Le compter »), as the page does', () {
      final starts = [d(2026, 1, 1), d(2026, 1, 29), d(2026, 2, 26), d(2026, 5, 20)];
      final t = of(PageModel.fromJson({...tracker(cadence: Cadence.occasional).toJson(), 'createdAt': '2025-12-01T09:00:00.000Z'}), five.take(3).toList(), [for (final s in starts) ...run(s, 3, '#A1')], d(2026, 6, 1));
      final fr = StatsWords(Language.fr);
      expect(fr.freeItems(t, CardId.rhythm, year: 2026).single.sub, endsWith(' / 3 écarts'));
      expect(fr.freeItems(t, CardId.rhythm, year: 2026, counted: {DateTime.utc(2026, 5, 20)}).single.sub, isNot(contains('écarts')));
    });

    test('the weekday note: the day found and the lowest, « 11 dimanches sur 12 »; a colour\'s « jour préféré »', () {
      final n = WeekdayNote(weekday: 7, said: 11, all: 12, lowDay: 5, lowSaid: 1, lowAll: 11, days: const {});
      final energie = of(tracker(), [colour('#E1', 0, label: 'Haute'), colour('#E2', 1, label: 'Bonne'), colour('#E3', 2, label: 'Moyenne'), colour('#E4', 3, label: 'Faible'), colour('#E5', 4, label: 'À plat')], const [], today);
      final named = TrackerDays.of(page: PageModel(id: 'p', userId: 'u', title: 'Énergie', year: 2026, position: 0, createdAt: '2025-01-01T00:00:00Z', cadence: Cadence.daily, scale: true), legends: energie.legends, cellsByYear: const {}, today: today);
      expect(StatsWords(Language.fr).weekdayNote(named, n), ['Énergie, le dimanche\u00A0: Haute ou Bonne, 11 dimanches sur 12.', 'Le vendredi\u00A0: 1 vendredi sur 11.']);
      expect(StatsWords(Language.en).weekdayNote(named, n), ['Énergie, on Sundays: Haute or Bonne, 11 Sundays out of 12.', 'On Fridays: 1 Friday out of 11.']);
      final reading = TrackerDays.of(page: p('R', 'Lecture', cadence: Cadence.occasional), legends: [lab('R', 0, '1 h')], cellsByYear: const {}, today: today);
      expect(StatsWords(Language.fr).weekdayNote(reading, WeekdayNote(weekday: 6, said: 10, all: 12, days: const {})), ['Lecture, le samedi\u00A0: 10 samedis sur 12.']);
      expect(StatsWords(Language.fr).favourite(WeekdayNote(weekday: 7, said: 7, all: 11, days: const {})), 'surtout le dimanche (7 dimanches sur 11)');
      expect(StatsWords(Language.zhCN).favourite(WeekdayNote(weekday: 7, said: 7, all: 11, days: const {})), '多在星期日（11 个星期日中有 7 个）');
    });

    test('the app\'s own new words never say late, ovulation or fertile, in any language (the mention aside)', () {
      final forbidden = RegExp(r'retard|late\b|overdue|ovulation|fertile|推迟|推遲|迟到|遲到|排卵|易孕', caseSensitive: false);
      for (final l in Language.values) {
        for (final k in LanguageProvider.keysOf(l).where((k) => RegExp(r'^statsPage\.(estimate|band|link|weekday|title\.(estimate|links|linkNews))').hasMatch(k))) {
          if (k.startsWith('statsPage.estimate.mention')) continue;
          expect(forbidden.hasMatch(LanguageProvider.textOf(l, k)!), isFalse, reason: '${l.name} $k');
        }
      }
      expect(LanguageProvider.keysOf(Language.fr).where((k) => k.startsWith('statsPage.estimate')).length, greaterThan(8));
    });

    test('lot 3\'s words: traditional characters in zh-TW, 追踪器 / 追蹤器 for a tracker, « between two times » never said', () {
      final lot3 = RegExp(r'^statsPage\.(estimate|band|link|weekday|title\.(estimate|links|linkNews))');
      final simplified = RegExp('[内与关计这个时们发现后开间预经规节没过还]');
      for (final k in LanguageProvider.keysOf(Language.zhTW).where(lot3.hasMatch)) {
        expect(simplified.hasMatch(LanguageProvider.textOf(Language.zhTW, k)!), isFalse, reason: k);
      }
      expect(LanguageProvider.textOf(Language.zhCN, 'statsPage.title.links'), contains('追踪器'));
      expect(LanguageProvider.textOf(Language.zhTW, 'statsPage.title.links'), contains('追蹤器'));
      for (final k in ['statsPage.estimate.irregular', 'statsPage.estimate.offIrregular']) {
        expect(LanguageProvider.textOf(Language.en, k), isNot(contains('between two times')), reason: k);
      }
    });
  });
}
