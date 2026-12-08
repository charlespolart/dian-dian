import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/stats.dart';
import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/data/stats_examples.dart';
import 'package:dian_dian/data/stats_links.dart';
import 'package:dian_dian/data/tracker_catalogue.dart';
import 'package:dian_dian/data/tracker_shape.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/language_provider.dart';

import 'stats_test.dart' show colour, five, pageId, tracker;

// Chantier 5, lot 2, task 6b: the example cards — fictive days built on the
// tracker's own shape, where every Premium card is ready.

/// Whether [id] says something on [t] past its threshold.
bool ready(TrackerDays t, CardId id, [StatsExtras extras = StatsExtras.none]) {
  final year = t.today.year;
  return switch (id) {
    CardId.monthLevel => monthLevel(t, year: year)?.progress == null && monthLevel(t, year: year) != null,
    CardId.trend => trend(t: t, year: year) != null && trend(t: t, year: year)!.progress == null,
    CardId.howMany => howMany(t, year: year) != null && howMany(t, year: year)!.progress == null,
    CardId.special => special(t, year: year) != null && special(t, year: year)!.progress == null && special(t, year: year)!.count > 0,
    CardId.rhythm => rhythmCard(t, year: year) != null && rhythmCard(t, year: year)!.progress == null,
    CardId.monthByMonth => monthByMonth(t, year: year).length >= 6,
    CardId.weekday => weekday(t, year: year).values.every((m) => m.isNotEmpty),
    CardId.counts => colourCounts(t, year: year).every((e) => e.$2 > 0 || e.$1.nothing || !e.$1.inScale),
    CardId.colours => [
        for (final l in t.legends)
          if (!l.nothing) rhythmCard(t, year: year, legendId: l.id),
      ].every((r) => r != null && r.progress == null),
    // Lot 3: on, a regular window; off, the card says so.
    CardId.estimate => switch (extras.estimate) {
        final e? => !e.on || (e.progress == null && !e.irregular && e.from != null),
        null => false,
      },
    CardId.links => extras.links.links.isNotEmpty,
    _ => true,
  };
}

List<LegendModel> legendsOf(TrackerTemplate t, TemplateForm form) => [
      for (final (i, l) in t.form(form).indexed)
        LegendModel(id: 'x$i', pageId: 'p', color: l.color, label: l.label(Language.fr), position: i, createdAt: '', inScale: l.inScale, nothing: l.nothing, templateSlot: i),
    ];

void main() {
  final own = <String, (PageModel, List<LegendModel>)>{
    'every day · scale': (tracker(), five),
    'every day · kinds': (tracker(scale: false), five),
    'every day · scale with « rien »': (tracker(), [...five.take(3), colour('#N', 3, nothing: true, label: 'Non')]),
    'every day · kinds with « rien »': (tracker(scale: false), [...five.take(3), colour('#N', 3, nothing: true, label: 'Non')]),
    'every day · a colour apart': (tracker(), [...five.take(3), colour('#P', 3, inScale: false, label: 'Malade')]),
    'every day · two colours': (tracker(), five.take(2).toList()),
    'only when · scale': (tracker(cadence: Cadence.occasional), five.take(3).toList()),
    'only when · kinds': (tracker(cadence: Cadence.occasional, scale: false), five.take(3).toList()),
    'only when · a colour apart': (tracker(cadence: Cadence.occasional), [...five.take(3), colour('#P', 3, inScale: false, label: 'Traces')]),
    // Final review, I3: the legend editor lets every colour be set apart.
    'every day · scale, every colour apart': (tracker(), [for (var i = 0; i < 3; i++) colour('#P$i', i, inScale: false, label: 'P$i')]),
    'every day · kinds, every colour apart': (tracker(scale: false), [for (var i = 0; i < 3; i++) colour('#P$i', i, inScale: false, label: 'P$i')]),
  };

  test('one\'s own tracker, each combination: every Premium card of the example is ready — its estimate and its link too (lot 3)', () {
    for (final MapEntry(key: name, value: (page, legends)) in {
      ...own,
      'only when · scale · estimate': (tracker(cadence: Cadence.occasional).copyWith(estimate: true), five.take(3).toList()),
      'only when · kinds · estimate': (tracker(cadence: Cadence.occasional, scale: false).copyWith(estimate: true), five.take(3).toList()),
    }.entries) {
      final t = exampleOf(page, legends)!;
      final extras = exampleExtrasOf(page, legends, Language.fr);
      final cards = premiumCards(t, year: t.today.year, extras: extras);
      // A tracker with a side to pair (not every colour apart) has its link.
      if (sidesOf(t, window: windowOf(t, year: t.today.year)).isNotEmpty) expect(cards, contains(CardId.links), reason: name);
      if (page.cadence == Cadence.occasional) expect(cards, contains(CardId.estimate), reason: name);
      for (final id in cards) {
        expect(ready(t, id, extras), isTrue, reason: '$name: $id');
      }
    }
  });

  test('the link\'s example: a fictive Humeur in the language asked (Sommeil for a mood tracker), the example\'s tracker as the condition', () {
    final fr = exampleExtrasOf(tracker(), five, Language.fr).links.links.single;
    expect(fr.condition.t.page.id, pageId);
    expect([fr.outcome.t.page.title, fr.outcome.t.levels.first.label], ['Humeur', 'Génial']);
    expect(exampleExtrasOf(tracker(), five, Language.en).links.links.single.outcome.t.page.title, 'Mood');
    final mood = templateById('mood')!;
    final moodPage = PageModel.fromJson({...tracker(template: 'mood').toJson(), 'templateForm': 'new'});
    expect(exampleExtrasOf(moodPage, legendsOf(mood, TemplateForm.fresh), Language.fr).links.links.single.outcome.t.page.title, 'Sommeil');
    expect(identical(exampleExtrasOf(tracker(), five, Language.fr), exampleExtrasOf(tracker(), five, Language.fr)), isTrue, reason: 'kept');
  });

  test('the estimate setting enters the example\'s key: on, a regular window; off, the card says so', () {
    final off = exampleExtrasOf(tracker(cadence: Cadence.occasional), five.take(3).toList(), Language.fr).estimate!;
    final on = exampleExtrasOf(tracker(cadence: Cadence.occasional).copyWith(estimate: true), five.take(3).toList(), Language.fr).estimate!;
    expect([off.on, on.on, on.irregular, on.progress], [false, true, false, null]);
  });

  test('each template, each of its forms: every Premium card of the example is ready, its shape kept', () {
    for (final tpl in trackerTemplates) {
      for (final form in tpl.forms) {
        final page = PageModel.fromJson({
          ...tracker(cadence: tpl.cadence, scale: tpl.scale, template: tpl.id).toJson(),
          'templateForm': form.wire,
          'year': 2026,
          'estimate': tpl.estimate,
        });
        final legends = legendsOf(tpl, form);
        final t = exampleOf(page, legends)!;
        final extras = exampleExtrasOf(page, legends, Language.fr);
        expect(shapeOf(t.page, t.legends).badge, ShapeBadge.template, reason: '${tpl.id} ${form.wire}');
        for (final id in premiumCards(t, year: t.today.year, extras: extras)) {
          expect(ready(t, id, extras), isTrue, reason: '${tpl.id} ${form.wire}: $id');
        }
      }
    }
  });

  test('a fixed fictive today in the past; the same example each time (kept); the tracker\'s own legends and words', () {
    final t = exampleOf(tracker(), five)!;
    expect(t.today, exampleToday);
    expect(exampleToday.isBefore(DateTime.utc(2026)), isTrue);
    expect(identical(exampleOf(tracker(), five)!, t), isTrue);
    expect([for (final l in t.legends) l.label], ['L1', 'L2', 'L3', 'L4', 'L5']);
    final renamed = exampleOf(tracker(), [for (final l in five) LegendModel(id: l.id, pageId: l.pageId, color: l.color, label: '${l.label}!', position: l.position, createdAt: '')]);
    expect(renamed!.legends.first.label, 'L1!');
  });

  test('a tracker without a colour has no example', () {
    expect(exampleOf(tracker(), const []), isNull);
  });
}
