import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/copy_diff.dart';
import 'package:dian_dian/data/local_store.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/legend_model.dart';
import 'package:dian_dian/models/page_model.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/models/year_cells.dart';

// The original's copy holds tracker O with legends LA, LB and two days; the
// provisional account's copy holds the same under ids of its own (P, la, lb).
const o = 'O';
const p = 'P';
const origins = (pages: {p: o}, legends: {'la': 'LA', 'lb': 'LB'});

PageModel page(String id, {String title = 'Sport', List<List<String>>? palette}) =>
    PageModel(id: id, userId: 'u', title: title, year: 2026, position: 0, palette: palette, createdAt: '');
LegendModel legend(String id, String pageId, String label, int position, {String color = '#AAAAAA'}) =>
    LegendModel(id: id, pageId: pageId, color: color, label: label, position: position, createdAt: '');
CellModel cell(String pageId, int day, {String color = '#AAAAAA', String? comment}) =>
    CellModel(pageId: pageId, year: 2026, month: 3, day: day, color: color, comment: comment, updatedAt: '');

LocalCopy copy(List<PageModel> pages, {Map<String, List<LegendModel>> legends = const {}, List<CellModel> cells = const []}) {
  final byPage = <String, Map<int, List<CellModel>>>{};
  for (final c in cells) {
    ((byPage[c.pageId] ??= {})[c.year] ??= []).add(c);
  }
  return LocalCopy(
    pages: pages,
    legends: legends,
    cells: {for (final e in byPage.entries) e.key: {for (final y in e.value.entries) y.key: YearCells.fromList(e.key, y.key, y.value)}},
    settings: const {},
    premium: false,
    vip: false,
  );
}

LocalCopy original() => copy([page(o)], legends: {
      o: [legend('LA', o, 'Oui', 0), legend('LB', o, 'Non', 1)],
    }, cells: [cell(o, 1), cell(o, 2, comment: 'vu')]);

/// The provisional account as made from the copy, then changed by [change].
LocalCopy provisional({List<PageModel>? pages, List<LegendModel>? legends, List<CellModel>? cells}) => copy(
      pages ?? [page(p)],
      legends: {p: legends ?? [legend('la', p, 'Oui', 0), legend('lb', p, 'Non', 1)]},
      cells: cells ?? [cell(p, 1), cell(p, 2, comment: 'vu')],
    );

List<String> said(LocalCopy since) =>
    [for (final g in copyDiff(origin: original(), provisional: since, pages: origins.pages, legends: origins.legends)) '${g.kind} ${g.data}'];

void main() {
  test('nothing was done since the copy: nothing to replay', () {
    expect(said(provisional()), isEmpty);
  });

  test('a day coloured, a day changed, a day cleared: each a gesture on the original\'s tracker', () {
    expect(said(provisional(cells: [cell(p, 1, color: '#BBBBBB'), cell(p, 3, comment: 'nouveau')])), unorderedEquals([
      'cell.set {pageId: O, year: 2026, month: 3, day: 1, color: #BBBBBB, comment: null}',
      'cell.set {pageId: O, year: 2026, month: 3, day: 3, color: #AAAAAA, comment: nouveau}',
      'cell.clear {pageId: O, year: 2026, month: 3, day: 2}',
    ]));
    expect(said(provisional(cells: [cell(p, 1), cell(p, 2)])), ['cell.set {pageId: O, year: 2026, month: 3, day: 2, color: #AAAAAA, comment: null}'],
        reason: 'a comment removed is a change of the day');
  });

  test('the tracker renamed, its palette changed: one gesture, with what changed only', () {
    expect(said(provisional(pages: [page(p, title: 'Course')])), ['page.update {id: O, title: Course}']);
    final palette = [List.filled(6, '#111111')];
    expect(said(provisional(pages: [page(p, palette: palette)])), ['page.update {id: O, palette: $palette}']);
  });

  test('a legend changed, added, removed, moved', () {
    expect(said(provisional(legends: [legend('la', p, 'Oui !', 0, color: '#CCCCCC'), legend('lb', p, 'Non', 1)])),
        ['legend.update {id: LA, label: Oui !, color: #CCCCCC}']);
    expect(said(provisional(legends: [legend('la', p, 'Oui', 0), legend('lb', p, 'Non', 1), legend('lc', p, 'Bof', 2)])), [
      'legend.create {id: lc, pageId: O, color: #AAAAAA, label: Bof}',
    ], reason: 'a legend made since keeps its id: no server will have it once the copy has returned');
    expect(said(provisional(legends: [legend('lb', p, 'Non', 0)])), ['legend.delete {id: LA}']);
    expect(said(provisional(legends: [legend('lb', p, 'Non', 0), legend('la', p, 'Oui', 1)])), ['legends.reorder {pageId: O, ids: [LB, LA]}']);
  });

  // Review of lot 5, M8: a legend made since is created at the end on the
  // original; placed before older ones, it kept that last place.
  test('a legend made since and placed before older ones keeps its place', () {
    expect(said(provisional(legends: [legend('lc', p, 'Bof', 0), legend('la', p, 'Oui', 1), legend('lb', p, 'Non', 2)])), [
      'legend.create {id: lc, pageId: O, color: #AAAAAA, label: Bof}',
      'legends.reorder {pageId: O, ids: [lc, LA, LB]}',
    ]);
    expect(said(provisional(legends: [legend('la', p, 'Oui', 0), legend('lc', p, 'Bof', 1), legend('lb', p, 'Non', 2)])).last, 'legends.reorder {pageId: O, ids: [LA, lc, LB]}');
    expect(said(provisional(legends: [legend('la', p, 'Oui', 0), legend('lb', p, 'Non', 1), legend('lc', p, 'Bof', 2), legend('ld', p, 'Si', 3)])).where((g) => g.startsWith('legends.reorder')), isEmpty,
        reason: 'made at the end, in their order: no order to send');
  });

  test('the tracker deleted since: deleted on the original too, if it has not changed there (the offline rule decides)', () {
    expect(said(copy([])), ['page.delete {id: O}']);
  });

  test('a tracker made on the provisional account is not replayed: the join brings it', () {
    final since = copy([page(p), page('N', title: 'Nouveau')], legends: {
      p: [legend('la', p, 'Oui', 0), legend('lb', p, 'Non', 1)],
    }, cells: [cell(p, 1), cell(p, 2, comment: 'vu'), cell('N', 5)]);
    expect(said(since), isEmpty);
  });

  test('a tracker the original\'s copy no longer has (deleted there before the backup left) is left alone', () {
    final gone = copyDiff(origin: copy([]), provisional: provisional(cells: [cell(p, 9)]), pages: origins.pages, legends: origins.legends);
    expect(gone, isEmpty);
  });

  test('gestures come in an order that can be applied: the tracker, its legends, then its days', () {
    final kinds = [
      for (final g in copyDiff(
        origin: original(),
        provisional: provisional(pages: [page(p, title: 'Course')], legends: [legend('la', p, 'Oui', 0), legend('lb', p, 'Non', 1), legend('lc', p, 'Bof', 2)], cells: [cell(p, 1), cell(p, 2, comment: 'vu'), cell(p, 4)]),
        pages: origins.pages,
        legends: origins.legends,
      ))
        g.kind,
    ];
    expect(kinds, ['page.update', 'legend.create', 'cell.set']);
  });

  test('settings changed on the account (chantier 5): the tracker\'s and each colour\'s, as gestures on the original', () {
    final gestures = copyDiff(
      origin: original(),
      provisional: provisional(
        pages: [page(p).copyWith(cadence: Cadence.occasional, reminder: Reminder.none, fillConfirmedAt: '2026-03-01T00:00:00Z')],
        legends: [legend('la', p, 'Oui', 0), legend('lb', p, 'Non', 1).copyWith(inScale: false), legend('lc', p, 'Malade', 2).copyWith(inScale: false)],
      ),
      pages: origins.pages,
      legends: origins.legends,
    );
    expect(gestures.where((g) => g.kind.endsWith('.settings') || g.kind == 'legend.create').map((g) => [g.kind, g.data]), [
      ['page.settings', {'id': o, 'cadence': 'occasional', 'reminder': 'none', 'fillConfirmed': true}],
      ['legend.settings', {'id': 'LB', 'inScale': false}],
      ['legend.create', {'id': 'lc', 'pageId': o, 'color': '#AAAAAA', 'label': 'Malade'}],
      ['legend.settings', {'id': 'lc', 'inScale': false}],
    ]);
  });

  test('settings as they were: no gesture', () {
    expect(copyDiff(origin: original(), provisional: provisional(), pages: origins.pages, legends: origins.legends).where((g) => g.kind.endsWith('.settings')), isEmpty);
  });

  test('lot 2: the rhythm\'s subject changed on the account: on the original\'s legend, after the legends it may need', () {
    final gestures = copyDiff(
      origin: original(),
      provisional: provisional(
        pages: [page(p).copyWith().withRhythmSubject('lc')],
        legends: [legend('la', p, 'Oui', 0), legend('lb', p, 'Non', 1), legend('lc', p, 'Malade', 2)],
      ),
      pages: origins.pages,
      legends: origins.legends,
    );
    final kinds = [for (final g in gestures) g.kind];
    expect(kinds.indexOf('page.settings'), greaterThan(kinds.indexOf('legend.create')), reason: 'its legend made first');
    expect(gestures.firstWhere((g) => g.kind == 'page.settings').data, {'id': o, 'rhythmLegendId': 'lc'});
    final mapped = copyDiff(
      origin: original(),
      provisional: provisional(pages: [page(p).withRhythmSubject('la')], legends: [legend('la', p, 'Oui', 0), legend('lb', p, 'Non', 1)]),
      pages: origins.pages,
      legends: origins.legends,
    );
    expect(mapped.firstWhere((g) => g.kind == 'page.settings').data['rhythmLegendId'], origins.legends['la'], reason: 'the original\'s id');
  });
}
