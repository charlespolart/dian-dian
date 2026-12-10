import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/stats.dart';
import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/data/stats_phrases.dart';
import 'package:dian_dian/data/stats_summary.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/language_provider.dart';

import 'stats_test.dart' show d, five, of, run, tracker;

// « Mes stats » (Charles, 2026-12-10): one sentence per tracker, the one its
// own Stats page says first — never a figure of its own.

void main() {
  final fr = StatsWords(Language.fr);
  final march = [...run(d(2026, 3, 1), 6, '#A2'), ...run(d(2026, 3, 7), 4, '#A3')];

  test('free: a tracker says its figures, the first card of its free page', () {
    final t = of(tracker(), five, march, d(2026, 3, 20));
    expect(headline(t, year: 2026, premium: false, words: fr).text, fr.figures(t, figures(t, year: 2026)));
  });

  test('Premium: the first Premium card ready that speaks — the month\'s level for every day, from more to less', () {
    final t = of(tracker(), five, march, d(2026, 3, 20));
    expect(headline(t, year: 2026, premium: true, words: fr).text, fr.monthLevel(t, monthLevel(t, year: 2026)!));
  });

  test('Premium, no Premium card ready yet: its figures', () {
    final t = of(tracker(), five, [(d(2026, 3, 1), '#A2')], d(2026, 3, 20));
    expect(monthLevel(t, year: 2026)?.progress, isNotNull, reason: 'one day: the month\'s level waits');
    expect(headline(t, year: 2026, premium: true, words: fr).text, fr.figures(t, figures(t, year: 2026)));
  });

  test('Premium, different kinds every day: no Premium card speaks in a sentence, its figures', () {
    final t = of(tracker(scale: false), five, march, d(2026, 3, 20));
    expect(headline(t, year: 2026, premium: true, words: fr).text, fr.figures(t, figures(t, year: 2026)));
  });

  test('Premium, only when: its rhythm once ready, else its figures', () {
    final page = tracker(cadence: Cadence.occasional);
    // Created 19 days ago: how many waits too.
    final few = of(tracker(cadence: Cadence.occasional, createdAt: '2026-03-01T09:00:00.000Z'), five, [(d(2026, 3, 1), '#A2')], d(2026, 3, 20));
    expect(howMany(few, year: 2026)?.progress, isNotNull);
    expect(headline(few, year: 2026, premium: true, words: fr).text, fr.figures(few, figures(few, year: 2026)));
    final many = of(page, five, [for (var m = 1; m <= 12; m++) (d(2025, m, 3), '#A2'), (d(2026, 1, 3), '#A2'), (d(2026, 2, 3), '#A2'), (d(2026, 3, 3), '#A2')], d(2026, 3, 20));
    final r = rhythmCard(many, year: 2026);
    expect(r?.progress, isNull, reason: 'fifteen times, a month apart: the rhythm is ready');
    expect(headline(many, year: 2026, premium: true, words: fr).text, fr.rhythm(many, r!));
  });

  test('Premium, only when on a scale: the rhythm not ready yet, how many — its card says it under the progress', () {
    final t = of(tracker(cadence: Cadence.occasional), five, [(d(2026, 3, 1), '#A2'), (d(2026, 3, 10), '#A3')], d(2026, 3, 20));
    expect(rhythmCard(t, year: 2026)?.progress, isNotNull, reason: 'two times: the rhythm waits');
    final h = howMany(t, year: 2026);
    expect(h?.progress, isNull, reason: 'how many is ready');
    expect(headline(t, year: 2026, premium: true, words: fr).text, fr.howMany(t, h!));
  });

  test('Premium, the month and its trend not ready: the weekday note, the page\'s sentence above its chart', () {
    final t = of(tracker(), five, [(d(2026, 3, 1), '#A2'), (d(2026, 3, 2), '#A2')], d(2026, 3, 20));
    expect(monthLevel(t, year: 2026)?.progress, isNotNull);
    expect(trend(t: t, year: 2026)?.progress, isNotNull);
    const note = WeekdayNote(weekday: 1, said: 9, all: 11, days: {});
    final said = headline(t, year: 2026, premium: true, words: fr, extras: const StatsExtras(weekday: note));
    expect(said.text, fr.weekdayNote(t, note).first);
    expect(said.note, isNull);
  });

  test('a sentence with no note but the estimate\'s', () {
    final t = of(tracker(), five, march, d(2026, 3, 20));
    expect(headline(t, year: 2026, premium: true, words: fr).note, isNull);
    expect(headline(t, year: 2026, premium: false, words: fr).note, isNull);
  });
}
