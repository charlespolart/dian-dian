import 'dart:convert';

import '../models/cell_model.dart';
import '../models/legend_model.dart';
import 'local_store.dart';

/// A gesture to write on the original's copy, as if made offline.
typedef CopyGesture = ({String kind, Map<String, dynamic> data});

/// What was done on an account made from a copy since that copy was taken
/// (chantier 9, lot 5, case 85), as gestures on the ORIGINAL's trackers: the
/// difference between the account's state ([provisional]) and the original's
/// copy as the phone holds it ([origin]), tracker by tracker.
///
/// When the account returns to its original (its key arrived, or an account
/// was created on the other device), these gestures are written on the
/// original's copy as changes that waited (LocalStore.record, offline): the
/// offline rule then decides each against what the original changed
/// meanwhile — the original wins, and it is told. Nothing is doubled.
///
/// [pages] and [legends]: the account's ids → the original's
/// (LocalStore.originIds). A tracker of the account without an original is
/// not replayed (the join brings it); one the original's copy no longer has
/// is left alone. The order of the trackers, the free choice and the
/// settings are the original's.
List<CopyGesture> copyDiff({
  required LocalCopy origin,
  required LocalCopy provisional,
  required Map<String, String> pages,
  required Map<String, String> legends,
}) {
  final gestures = <CopyGesture>[];
  final originPages = {for (final p in origin.pages) p.id: p};
  final copied = <String>{}; // the original's trackers the account still has

  for (final page in provisional.pages) {
    final o = pages[page.id];
    final was = o == null ? null : originPages[o];
    if (o == null || was == null) continue;
    copied.add(o);

    // The tracker itself.
    final palette = jsonEncode(page.palette) != jsonEncode(was.palette);
    if (page.title != was.title || palette) {
      gestures.add((kind: 'page.update', data: {'id': o, if (page.title != was.title) 'title': page.title, if (palette) 'palette': page.palette}));
    }
    // Its settings (chantier 5): those answered since, never back to « never
    // asked » (a null), never its template (set once, at its creation).
    final settings = <String, dynamic>{
      if (page.cadence != null && page.cadence != was.cadence) 'cadence': page.cadence!.name,
      if (page.scale != null && page.scale != was.scale) 'scale': page.scale,
      if (page.reminder != was.reminder) 'reminder': page.reminder.name,
      if (page.estimate != was.estimate) 'estimate': page.estimate,
      if (page.fillConfirmedAt != null && was.fillConfirmedAt == null) 'fillConfirmed': true,
    };
    if (settings.isNotEmpty) gestures.add((kind: 'page.settings', data: {'id': o, ...settings}));

    // Its legends: changed, made, removed, moved.
    final now = [...?provisional.legends[page.id]]..sort((a, b) => a.position.compareTo(b.position));
    final before = [...?origin.legends[o]]..sort((a, b) => a.position.compareTo(b.position));
    final beforeById = {for (final l in before) l.id: l};
    String idOf(LegendModel l) => legends[l.id] ?? l.id;
    for (final l in now) {
      final old = beforeById[idOf(l)];
      if (old == null) {
        gestures.add((kind: 'legend.create', data: {'id': l.id, 'pageId': o, 'color': l.color, 'label': l.label}));
        if (!l.inScale) gestures.add((kind: 'legend.settings', data: {'id': l.id, 'inScale': false}));
      } else {
        if (old.label != l.label || old.color != l.color) {
          gestures.add((kind: 'legend.update', data: {'id': old.id, if (old.label != l.label) 'label': l.label, if (old.color != l.color) 'color': l.color}));
        }
        if (old.inScale != l.inScale) gestures.add((kind: 'legend.settings', data: {'id': old.id, 'inScale': l.inScale}));
      }
    }
    final kept = {for (final l in now) idOf(l)};
    for (final old in before) {
      if (!kept.contains(old.id)) gestures.add((kind: 'legend.delete', data: {'id': old.id}));
    }
    // The order, when it is not the one these gestures leave by themselves:
    // the legends the original keeps, in its order, then those made since —
    // a creation goes to the end. So a legend made since and placed before
    // older ones keeps its place (review of lot 5, M8).
    final order = [for (final l in now) idOf(l)];
    final left = [
      for (final l in before) if (kept.contains(l.id)) l.id,
      for (final id in order) if (!beforeById.containsKey(id)) id,
    ];
    if (order.join(',') != left.join(',')) gestures.add((kind: 'legends.reorder', data: {'pageId': o, 'ids': order}));

    // The rhythm's subject (lot 2), on the original's legend — after the
    // legends, so that a legend made since exists when it is named.
    final subject = page.rhythmLegendId == null ? null : legends[page.rhythmLegendId] ?? page.rhythmLegendId;
    if (subject != was.rhythmLegendId) gestures.add((kind: 'page.settings', data: {'id': o, 'rhythmLegendId': subject}));

    // Its days.
    final cellsNow = {for (final year in (provisional.cells[page.id] ?? const {}).values) for (final c in year.values) _day(c): c};
    final cellsBefore = {for (final year in (origin.cells[o] ?? const {}).values) for (final c in year.values) _day(c): c};
    for (final c in cellsNow.values) {
      final old = cellsBefore[_day(c)];
      if (old == null || old.color != c.color || (old.comment ?? '') != (c.comment ?? '')) {
        gestures.add((kind: 'cell.set', data: {'pageId': o, 'year': c.year, 'month': c.month, 'day': c.day, 'color': c.color, 'comment': c.comment}));
      }
    }
    for (final old in cellsBefore.values) {
      if (!cellsNow.containsKey(_day(old))) {
        gestures.add((kind: 'cell.clear', data: {'pageId': o, 'year': old.year, 'month': old.month, 'day': old.day}));
      }
    }
  }

  // A tracker of the original the account no longer has was deleted since —
  // if the account ever had it (its ids say so).
  for (final o in pages.values.toSet()) {
    if (originPages.containsKey(o) && !copied.contains(o)) gestures.add((kind: 'page.delete', data: {'id': o}));
  }
  return gestures;
}

String _day(CellModel c) => '${c.year}-${c.month}-${c.day}';
