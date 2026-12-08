import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/copy_rekey.dart';

const p1 = 'p-old-1';
const p2 = 'p-old-2';
const l1 = 'l-old-1';
const l2 = 'l-old-2';

Map<String, dynamic> body() => {
      'pages': [
        {'id': p1, 'title': 'Sport', 'palette': null, 'keepFree': true, 'legends': [{'id': l1, 'color': '#AAAAAA', 'label': 'Oui'}], 'cells': [[2026, 3, 1, '#AAAAAA', null, 5]]},
        {'id': p2, 'title': 'Lecture', 'palette': null, 'keepFree': false, 'legends': [{'id': l2, 'color': '#BBBBBB', 'label': 'Non'}], 'cells': <Object>[]},
      ],
      'settings': {'theme': 'ocean'},
    };

void main() {
  test('every tracker and legend of a copy gets a new id, once: asked again, the same ones (a lost answer is replayed as it was)', () {
    var n = 0;
    String next() => 'new-${++n}';
    final ids = CopyIds.empty();
    ids.cover(body(), next);
    expect(ids.pages, {p1: 'new-1', p2: 'new-3'});
    expect(ids.legends, {l1: 'new-2', l2: 'new-4'});
    // A tracker made since is added; what was given stays.
    final later = body()..['pages'] = [...(body()['pages'] as List), {'id': 'p-old-3', 'title': 'Depuis', 'legends': <Object>[], 'cells': <Object>[]}];
    ids.cover(later, next);
    expect(ids.pages, {p1: 'new-1', p2: 'new-3', 'p-old-3': 'new-5'});
    expect(CopyIds.fromJson(ids.toJson()).pages, ids.pages, reason: 'kept on the phone between tries');
  });

  test('the copy as it leaves for a new account: new ids, each tracker saying the one it copies', () {
    final ids = CopyIds(pages: {p1: 'P1', p2: 'P2'}, legends: {l1: 'L1', l2: 'L2'});
    final sent = ids.rekeyBody(body());
    final pages = sent['pages'] as List;
    expect(pages.map((p) => [(p as Map)['id'], p['origin'], p['title']]), [['P1', p1, 'Sport'], ['P2', p2, 'Lecture']]);
    expect((pages.first as Map)['legends'], [{'id': 'L1', 'color': '#AAAAAA', 'label': 'Oui'}]);
    expect((pages.first as Map)['cells'], [[2026, 3, 1, '#AAAAAA', null, 5]]);
    expect(sent['settings'], {'theme': 'ocean'});
    expect((body()['pages'] as List).first['id'], p1, reason: 'the copy itself is not touched');
  });

  test('a gesture queued under the old ids is the same gesture under the new ones, whatever its kind', () {
    final ids = CopyIds(pages: {p1: 'P1', p2: 'P2'}, legends: {l1: 'L1', l2: 'L2'});
    Map<String, dynamic> r(String kind, Map<String, dynamic> data) => ids.rekey(kind, data);
    expect(r('cell.set', {'pageId': p1, 'year': 2026, 'month': 3, 'day': 1, 'color': '#AAAAAA'}), {'pageId': 'P1', 'year': 2026, 'month': 3, 'day': 1, 'color': '#AAAAAA'});
    expect(r('cell.clear', {'pageId': p2, 'year': 2026, 'month': 3, 'day': 1})['pageId'], 'P2');
    expect(r('page.update', {'id': p1, 'title': 'X'}), {'id': 'P1', 'title': 'X'});
    expect(r('page.delete', {'id': p2}), {'id': 'P2'});
    expect(r('page.create', {'id': 'made-since', 'title': 'N', 'legends': [{'id': 'its-legend', 'color': '#AAAAAA', 'label': 'a'}]}),
        {'id': 'made-since', 'title': 'N', 'legends': [{'id': 'its-legend', 'color': '#AAAAAA', 'label': 'a'}]}, reason: 'ids no server ever had stay');
    expect(r('pages.reorder', {'ids': [p2, 'made-since', p1]}), {'ids': ['P2', 'made-since', 'P1']});
    expect(r('pages.keep', {'ids': [p1]}), {'ids': ['P1']});
    expect(r('legend.create', {'id': 'new-legend', 'pageId': p1, 'color': '#AAAAAA', 'label': 'a'})['pageId'], 'P1');
    expect(r('legend.update', {'id': l1, 'label': 'b'}), {'id': 'L1', 'label': 'b'});
    expect(r('legend.delete', {'id': l2}), {'id': 'L2'});
    expect(r('legends.reorder', {'pageId': p1, 'ids': [l1, 'new-legend']}), {'pageId': 'P1', 'ids': ['L1', 'new-legend']});
    expect(r('setting.set', {'key': 'theme', 'value': 'ocean'}), {'key': 'theme', 'value': 'ocean'});
  });

  test('what the copy of the new account remembers: each new id and the one it copies', () {
    final ids = CopyIds(pages: {p1: 'P1'}, legends: {l1: 'L1'});
    expect(ids.origins(), {'pages': {'P1': p1}, 'legends': {'L1': l1}});
  });

  test('lot 2: the rhythm\'s subject takes its legend\'s new id, in the copy and in a queued change', () {
    final ids = CopyIds(pages: {p1: 'P1', p2: 'P2'}, legends: {l1: 'L1', l2: 'L2'});
    final withSubject = body();
    ((withSubject['pages'] as List).first as Map)['rhythmLegendId'] = l1;
    expect(((ids.rekeyBody(withSubject)['pages'] as List).first as Map)['rhythmLegendId'], 'L1');
    expect(ids.rekey('page.settings', {'id': p1, 'rhythmLegendId': l2}), {'id': 'P1', 'rhythmLegendId': 'L2'});
    expect(ids.rekey('page.settings', {'id': p1, 'rhythmLegendId': null}), {'id': 'P1', 'rhythmLegendId': null});
    expect(ids.rekey('page.create', {'id': 'made', 'title': 'N', 'rhythmLegendId': l1})['rhythmLegendId'], 'L1');
  });
}
