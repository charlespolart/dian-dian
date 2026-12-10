import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/stats.dart';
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
    expect(headline(t, year: 2026, premium: false, words: fr), fr.figures(t, figures(t, year: 2026)));
  });

  test('Premium: the first Premium card ready that speaks — the month\'s level for every day, from more to less', () {
    final t = of(tracker(), five, march, d(2026, 3, 20));
    expect(headline(t, year: 2026, premium: true, words: fr), fr.monthLevel(t, monthLevel(t, year: 2026)!));
  });

  test('Premium, no Premium card ready yet: its figures', () {
    final t = of(tracker(), five, [(d(2026, 3, 1), '#A2')], d(2026, 3, 20));
    expect(monthLevel(t, year: 2026)?.progress, isNotNull, reason: 'one day: the month\'s level waits');
    expect(headline(t, year: 2026, premium: true, words: fr), fr.figures(t, figures(t, year: 2026)));
  });

  test('Premium, different kinds every day: no Premium card speaks in a sentence, its figures', () {
    final t = of(tracker(scale: false), five, march, d(2026, 3, 20));
    expect(headline(t, year: 2026, premium: true, words: fr), fr.figures(t, figures(t, year: 2026)));
  });

  test('Premium, only when: its rhythm once ready, else its figures', () {
    final page = tracker(cadence: Cadence.occasional);
    final few = of(page, five, [(d(2026, 3, 1), '#A2')], d(2026, 3, 20));
    expect(headline(few, year: 2026, premium: true, words: fr), fr.figures(few, figures(few, year: 2026)));
    final many = of(page, five, [for (var m = 1; m <= 12; m++) (d(2025, m, 3), '#A2'), (d(2026, 1, 3), '#A2'), (d(2026, 2, 3), '#A2'), (d(2026, 3, 3), '#A2')], d(2026, 3, 20));
    final r = rhythmCard(many, year: 2026);
    expect(r?.progress, isNull, reason: 'fifteen times, a month apart: the rhythm is ready');
    expect(headline(many, year: 2026, premium: true, words: fr), fr.rhythm(many, r!));
  });
}
