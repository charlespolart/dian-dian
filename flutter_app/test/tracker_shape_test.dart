import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/tracker_shape.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';

// Chantier 5, lot 1, task 5b: does a tracker's legend still have its
// template's shape (spec « Un modèle qu'on modifie », CONFIRMATION 17)?

PageModel page({String? template = 'cycle', TemplateForm? form = TemplateForm.fresh, bool? scale = true, Cadence? cadence = Cadence.occasional}) =>
    PageModel(id: 'p', userId: 'u', title: 'Cycle', year: 2026, position: 0, createdAt: '', template: template, templateForm: form, scale: scale, cadence: cadence);

LegendModel slot(int? slot, int position, {bool inScale = true, String color = '#A61E4D', String? label}) =>
    LegendModel(id: 'l$position', pageId: 'p', color: color, label: label ?? 'c$position', position: position, createdAt: '', inScale: inScale, templateSlot: slot);

List<LegendModel> cycle() => [slot(0, 0), slot(1, 1), slot(2, 2)];

void main() {
  test('a tracker without a template is a custom one', () {
    expect(shapeOf(page(template: null, form: null), cycle()).badge, ShapeBadge.custom);
    expect(shapeOf(page(template: null, form: null), cycle()).template, isNull);
  });

  test('made from a template, as made: the template\'s shape; renamed, recoloured, its cadence changed: still', () {
    expect(shapeOf(page(), cycle()).badge, ShapeBadge.template);
    expect(shapeOf(page(), cycle()).template!.id, 'cycle');
    final renamed = [slot(0, 0, label: 'Fortes', color: '#000000'), slot(1, 1), slot(2, 2)];
    expect(shapeOf(page(cadence: Cadence.daily), renamed).badge, ShapeBadge.template);
  });

  test('its shape is lost by a new order, a colour added or removed, a colour put apart, or another order setting', () {
    expect(shapeOf(page(), [slot(1, 0), slot(0, 1), slot(2, 2)]).badge, ShapeBadge.left, reason: 'reordered');
    expect(shapeOf(page(), [...cycle(), slot(null, 3, inScale: false)]).badge, ShapeBadge.left, reason: '« Traces » added');
    expect(shapeOf(page(), [slot(0, 0), slot(1, 1)]).badge, ShapeBadge.left, reason: 'one removed');
    expect(shapeOf(page(), [slot(0, 0), slot(1, 1, inScale: false), slot(2, 2)]).badge, ShapeBadge.left, reason: 'put apart');
    expect(shapeOf(page(scale: false), cycle()).badge, ShapeBadge.left, reason: '« Des sortes différentes »');
    expect(shapeOf(page(), [slot(0, 0), slot(1, 1), slot(null, 2)]).badge, ShapeBadge.left, reason: 'deleted and made again: no place any more');
    expect(shapeOf(page(), [slot(1, 0), slot(0, 1), slot(2, 2)]).template!.id, 'cycle', reason: 'its template is never forgotten');
  });

  test('reversible: « Traces » removed, the template\'s shape is back', () {
    expect(shapeOf(page(), cycle()).badge, ShapeBadge.template);
  });

  test('the old form (app 1.4.0) has its own places: Sport with Fait, Presque, Un peu, Repos and Malade apart', () {
    final sport = page(template: 'exercise', form: TemplateForm.old, cadence: Cadence.daily);
    final legends = [slot(0, 0), slot(1, 1), slot(2, 2), slot(3, 3, inScale: false), slot(4, 4, inScale: false)];
    expect(shapeOf(sport, legends).badge, ShapeBadge.template);
    expect(shapeOf(page(template: 'exercise', form: TemplateForm.fresh, cadence: Cadence.daily), legends).badge, ShapeBadge.left, reason: 'not today\'s places');
  });

  test('an unknown template (a newer app\'s) is a tracker left from it, never an error', () {
    final s = shapeOf(page(template: 'astrology'), cycle());
    expect([s.badge, s.template], [ShapeBadge.custom, null]);
  });
}
