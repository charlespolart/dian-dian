import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/tracker_settings.dart';
import 'tracker_catalogue.dart';

/// What a tracker is, for its words (chantier 5, « Un modèle qu'on modifie »):
/// a template with its shape, a tracker left from a template, or its own.
enum ShapeBadge { template, left, custom }

class TrackerShape {
  final ShapeBadge badge;

  /// The template it was made from (kept when its shape is lost); null for
  /// its own, or a template this app does not know.
  final TrackerTemplate? template;
  const TrackerShape(this.badge, this.template);
}

/// Whether [legends] still have the shape of [page]'s template: exactly the
/// places of its form (`template_slot`), in that order, with the same colours
/// apart, and the same order setting (CONFIRMATION 17). A name, a colour, the
/// cadence or the reminder changed keep it; it comes back as soon as the
/// legend has that shape again.
TrackerShape shapeOf(PageModel page, List<LegendModel> legends) {
  final template = templateById(page.template);
  if (template == null) return const TrackerShape(ShapeBadge.custom, null);
  final form = template.form(page.templateForm ?? TemplateForm.fresh);
  final ordered = [...legends]..sort((a, b) => a.position.compareTo(b.position));
  var same = page.scale == template.scale && ordered.length == form.length;
  for (var i = 0; same && i < ordered.length; i++) {
    same = ordered[i].templateSlot == i && ordered[i].inScale == form[i].inScale;
  }
  return TrackerShape(same ? ShapeBadge.template : ShapeBadge.left, template);
}
