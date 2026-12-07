import '../models/legend_model.dart';

/// The legend a day's [color] belongs to: the first, in the legend's order
/// (then by id, as the server orders them), with that colour (case aside). Two identical colours, made before the
/// editor forbade them, count as the first one's (chantier 5; CONFIRMATION
/// 21) — the day editor names it, the stats count it. Null: no legend has it.
LegendModel? legendOfColor(List<LegendModel> legends, String color) {
  final wanted = color.toUpperCase();
  LegendModel? found;
  for (final l in legends) {
    if (l.color.toUpperCase() != wanted) continue;
    if (found == null || l.position < found.position || (l.position == found.position && l.id.compareTo(found.id) < 0)) found = l;
  }
  return found;
}
