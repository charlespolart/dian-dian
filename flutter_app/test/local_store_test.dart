import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dian_dian/data/copy_rekey.dart';
import 'package:dian_dian/data/local_store.dart';
import 'package:dian_dian/data/mutation.dart';

const p1 = '11111111-1111-4111-8111-111111111111';
const l1 = '22222222-2222-4222-8222-222222222222';

Future<LocalStore> memory() => LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);

/// A copy the server sent: one tracker, one legend, one coloured day.
SyncDelta seed({int rev = 10}) => SyncDelta.fromJson(seedJson(rev: rev));

Map<String, dynamic> seedJson({int rev = 10}) => {
      'rev': rev,
      'full': true,
      'pages': [
        {'id': p1, 'title': 'Mood', 'position': 0, 'keepFree': false, 'createdAt': '2026-01-01T00:00:00Z', 'palette': null, 'rev': 5, 'editRev': 5, 'contentRev': 8, 'legendsOrderRev': 0},
      ],
      'legends': [
        {'id': l1, 'pageId': p1, 'color': '#AAAAAA', 'label': 'Good', 'position': 0, 'rev': 6, 'editRev': 6},
      ],
      'cells': {
        p1: [
          [2026, 3, 1, '#AAAAAA', null, 8, 8, DateTime.now().millisecondsSinceEpoch],
        ],
      },
      'deletions': <dynamic>[],
      'pagesOrder': {'rev': 2, 'ids': [p1]},
      'keepFree': {'rev': 0, 'ids': <String>[]},
      'legendsOrder': <String, dynamic>{},
      'settings': {'theme': {'rev': 3, 'value': 'defaultTheme'}},
      'premium': false,
      'vip': false,
    };

Map<String, dynamic> day(int d, {String color = '#BBBBBB', String? comment}) =>
    {'pageId': p1, 'year': 2026, 'month': 3, 'day': d, 'color': color, 'comment': comment};

void main() {
  setUpAll(sqfliteFfiInit);

  test('the copy the server sent is what the screens read, with the activity of each tracker', () async {
    final s = await memory();
    await s.applyServer(seed());
    final copy = await s.load();
    expect(copy.pages.single.title, 'Mood');
    expect(copy.pages.single.recentCells, 0, reason: 'its one day, 1 March 2026, is not among the last 90, though written just now');
    expect(copy.legends[p1]!.single.label, 'Good');
    expect(copy.cells[p1]![2026]!.get(3, 1)!.color, '#AAAAAA');
    expect(await s.lastRev(), 10);
    expect(await s.hasFullCopy(), isTrue);
  });

  test('a tracker\'s activity: its days filled among the last 90, by their own date, never when they were written — so never more than 90 '
      '(« 125 jours remplis sur les 90 derniers », simulator pass 2026-12-10)', () async {
    final s = await memory();
    final now = DateTime.now();
    final utc = now.toUtc();
    DateTime ago(int n) => DateTime(utc.year, utc.month, utc.day - n);
    // Every one of these days was written just now.
    List<dynamic> cell(DateTime d) => [d.year, d.month, d.day, '#AAAAAA', null, 8, 8, now.millisecondsSinceEpoch];
    final json = seedJson();
    json['cells'] = {
      p1: [
        cell(ago(0)), // today
        cell(ago(89)), // the oldest of the 90
        cell(ago(90)), // the day before them
        cell(ago(400)), // a day of last year, coloured today
        cell(ago(-3)), // a day ahead
      ],
    };
    await s.applyServer(SyncDelta.fromJson(json));
    expect((await s.load()).pages.single.recentCells, 2);
  });

  test('the activity\'s 90 days end on today\'s UTC date, as the server counts them: the same trackers locked on both sides, whatever the '
      'phone\'s time zone (review)', () async {
    final s = await memory();
    final now = DateTime.now();
    final utc = DateTime.now().toUtc();
    DateTime ago(int n) => DateTime(utc.year, utc.month, utc.day - n);
    List<dynamic> cell(DateTime d) => [d.year, d.month, d.day, '#AAAAAA', null, 8, 8, now.millisecondsSinceEpoch];
    final json = seedJson();
    json['cells'] = {p1: [cell(ago(0)), cell(ago(89))]};
    await s.applyServer(SyncDelta.fromJson(json));
    expect((await s.load()).pages.single.recentCells, 2, reason: 'UTC today and the 89 days before it');
  });

  test('the copy knows when it last heard the server (« Mes données », case 79; « à jour au 12 mars », case 85)', () async {
    final s = await memory();
    expect(await s.lastSyncAt(), isNull, reason: 'never synchronized');
    await s.applyServer(seed());
    final at = await s.lastSyncAt();
    expect(DateTime.now().difference(at!).inSeconds, lessThan(5));
  });

  test('the copy as the server receives it (lot 5): trackers in order with legends and days, what waits included', () async {
    final s = await memory();
    await s.applyServer(seed());
    await s.record('cell.set', day(2, comment: 'not sent yet'), offline: true);
    await s.record('page.create', {'id': '33333333-3333-4333-8333-333333333333', 'title': 'Offline', 'legends': []}, offline: true);
    await s.record('setting.set', {'key': 'language', 'value': 'fr'}, offline: true);
    final sent = await s.exportCopy();
    final pages = sent.body['pages'] as List;
    expect(pages.map((p) => (p as Map)['title']), ['Mood', 'Offline']);
    final mood = pages.first as Map;
    expect(mood.keys.toSet(), {'id', 'title', 'palette', 'keepFree', 'legends', 'cells'});
    expect(mood['legends'], [{'id': l1, 'color': '#AAAAAA', 'label': 'Good'}]);
    expect((mood['cells'] as List).map((c) => (c as List).sublist(0, 5)), [
      [2026, 3, 1, '#AAAAAA', null],
      [2026, 3, 2, '#BBBBBB', 'not sent yet'],
    ]);
    expect(((mood['cells'] as List).first as List)[5], isA<int>(), reason: 'when the day was last changed');
    expect(sent.body['settings'], {'theme': 'defaultTheme', 'language': 'fr'});
    expect(sent.upTo, greaterThan(0), reason: 'the last change the body holds');
  });

  test('a day cleared on the phone is not in the copy sent', () async {
    final s = await memory();
    await s.applyServer(seed());
    await s.record('cell.clear', {'pageId': p1, 'year': 2026, 'month': 3, 'day': 1}, offline: true);
    expect(((await s.exportCopy()).body['pages'] as List).single['cells'], isEmpty);
  });

  test('once the server took the copy, the phone starts again from it: what the body held leaves the queue, the full copy is asked', () async {
    final s = await memory();
    await s.applyServer(seed());
    await s.record('cell.set', day(2), offline: true);
    final sent = await s.exportCopy();
    await s.record('cell.set', day(3), offline: true); // while the copy was on its way
    await s.restart(sent.upTo);
    final left = await s.pending();
    expect(left.map((m) => [m.data['day'], m.base, m.waited]), [
      [3, null, false],
    ], reason: 'a gesture made meanwhile is applied as it is: the numbers it knew are of another life');
    expect(await s.lastRev(), 0);
    expect(await s.needsFullCopy(), isTrue);
    expect((await s.load()).cells[p1]![2026]!.get(3, 2)!.color, '#BBBBBB', reason: 'nothing leaves the screen');
  });

  // Review of lot 5, C2: the account an erasure took is back on the server
  // already — made of another phone's copy, or of an earlier try of this
  // one whose answer never came. The server took nothing of THIS copy: it
  // must lose nothing of it.
  test('the account already came back from elsewhere: the queue stays whole, and what this copy holds that the account lacks is sent to it', () async {
    final s = await memory();
    const p2 = '33333333-3333-4333-8333-333333333333';
    const l2 = '44444444-4444-4444-8444-444444444444';
    const l3 = '55555555-5555-4555-8555-555555555555';
    // What the phone had from the account's former life: a second tracker with a day, a second legend, a day more.
    final before = seedJson();
    (before['pages'] as List).add({'id': p2, 'title': 'Sport', 'position': 1, 'keepFree': false, 'createdAt': '2026-01-02T00:00:00Z', 'palette': null, 'rev': 9, 'editRev': 9, 'contentRev': 9, 'legendsOrderRev': 0});
    (before['legends'] as List)
      ..add({'id': l2, 'pageId': p2, 'color': '#00FF00', 'label': 'Oui', 'position': 0, 'rev': 9, 'editRev': 9})
      ..add({'id': l3, 'pageId': p1, 'color': '#CCCCCC', 'label': 'Bad', 'position': 1, 'rev': 9, 'editRev': 9});
    (before['cells'] as Map)[p1] = [
      [2026, 3, 1, '#CCCCCC', 'mine', 8, 8, 0],
      [2026, 3, 7, '#AAAAAA', null, 9, 9, 0],
    ];
    (before['cells'] as Map)[p2] = [
      [2026, 1, 5, '#00FF00', null, 9, 9, 0],
    ];
    await s.applyServer(SyncDelta.fromJson(before));
    await s.record('cell.set', day(2), offline: true); // never sent
    await s.exportCopy();

    await s.rejoin();
    expect((await s.pending()).map((m) => [m.data['day'], m.base, m.waited]), [[2, null, false]], reason: 'kept, as a plain gesture: its number is of another life');
    expect([await s.lastRev(), await s.needsFullCopy()], [0, true]);

    // The account as the other copy made it: one tracker, one legend, the 1st of March in its own colour.
    await s.applyServer(seed());
    final copy = await s.load();
    expect(copy.pages.map((p) => p.title), ['Mood', 'Sport'], reason: 'the tracker the account lacks stays on the phone');
    expect(copy.legends[p1]!.map((l) => l.label), ['Good', 'Bad']);
    expect(copy.cells[p1]![2026]!.get(3, 1)!.color, '#AAAAAA', reason: 'a day both have: the account\'s — nothing done here waits on it');
    expect([copy.cells[p1]![2026]!.get(3, 7)?.color, copy.cells[p1]![2026]!.get(3, 2)?.color, copy.cells[p2]![2026]!.get(1, 5)?.color], ['#AAAAAA', '#BBBBBB', '#00FF00']);

    final queued = await s.pending(limit: 100);
    expect(queued.map((m) => '${m.kind} ${m.data['id'] ?? '${m.data['pageId']}:${m.data['month']}-${m.data['day']}'} ${m.waited} ${m.base}'), [
      'cell.set $p1:3-2 false null',
      'page.create $p2 true null',
      'cell.set $p2:1-5 true null',
      'legend.create $l3 true null',
      'cell.set $p1:3-7 true null',
    ], reason: 'creations, and days sent as « waited » without a number: added where the account has nothing, never over what it has');
    expect((queued[1].data['legends'] as List).single, {'id': l2, 'color': '#00FF00', 'label': 'Oui'});

    // Only once: a later full copy is the ordinary one again.
    await s.markSent(queued.map((m) => m.id));
    await s.applyServer(seed());
    expect((await s.load()).pages.map((p) => p.title), ['Mood', 'Sport'], reason: 'still being created');
  });

  // Review of lot 5, I4: sqflite hands back the same database for the same
  // file. Whoever opens a copy a second time and closes it must not close it
  // under the first.
  test('a copy opened twice is closed only when both have closed it', () async {
    final dir = Directory.systemTemp.createTempSync('dian_twice_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = databaseFactoryFfiNoIsolate;
    final session = await LocalStore.open('u1', factory: f, dir: dir.path);
    await session.applyServer(seed());
    final helper = await LocalStore.open('u1', factory: f, dir: dir.path);
    expect(await helper.hasFullCopy(), isTrue);
    await helper.close();
    await helper.close(); // closing twice counts once
    await session.record('cell.set', day(2), offline: true);
    expect((await session.load()).cells[p1]![2026]!.get(3, 2)!.color, '#BBBBBB', reason: 'still open for the session');
    await session.close();
    final again = await LocalStore.open('u1', factory: f, dir: dir.path);
    expect((await again.pending()).length, 1, reason: 'closed for good, then opened anew');
    await again.close();
  });

  test('stats lot 2, after the review: a copy that becomes another account keeps the rhythm\'s subject on the new legend', () async {
    final dir = Directory.systemTemp.createTempSync('dian_clone_subject_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = databaseFactoryFfiNoIsolate;
    final origin = await LocalStore.open('origin', factory: f, dir: dir.path);
    await origin.applyServer(seed());
    await origin.record('page.settings', {'id': p1, 'rhythmLegendId': l1}, offline: false);
    final sent = await origin.exportCopy();
    await origin.close();
    var n = 0;
    final ids = CopyIds.empty()..cover(sent.body, () => 'new-${++n}');
    await LocalStore.cloneAs(source: 'origin', newUserId: 'provisional', ids: ids, upTo: sent.upTo, keepOrigin: true, factory: f, dir: dir.path);
    final clone = await LocalStore.open('provisional', factory: f, dir: dir.path);
    expect((await clone.load()).pages.single.rhythmLegendId, ids.legends[l1]);
    await clone.close();
  });

  test('a copy becomes another account\'s on the phone: the same trackers under new ids, what each copies remembered, gestures made meanwhile kept (lot 5)', () async {
    final dir = Directory.systemTemp.createTempSync('dian_clone_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = databaseFactoryFfiNoIsolate;
    final origin = await LocalStore.open('origin', factory: f, dir: dir.path);
    await origin.applyServer(seed());
    await origin.record('cell.set', day(2), offline: true); // in the copy sent
    final sent = await origin.exportCopy();
    await origin.record('cell.set', day(3), offline: true); // made while the copy was on its way
    await origin.close();
    var n = 0;
    final ids = CopyIds.empty()..cover(sent.body, () => 'new-${++n}');

    final at = await LocalStore.cloneAs(source: 'origin', newUserId: 'provisional', ids: ids, upTo: sent.upTo, keepOrigin: true, factory: f, dir: dir.path);
    expect(DateTime.now().difference(at!).inSeconds, lessThan(5), reason: 'when the copy last heard the server: « à jour au … »');
    final clone = await LocalStore.open('provisional', factory: f, dir: dir.path);
    final copy = await clone.load();
    final page = ids.pages[p1]!;
    expect(copy.pages.map((p) => [p.id, p.title]), [[page, 'Mood']]);
    expect(copy.legends[page]!.map((l) => [l.id, l.label]), [[ids.legends[l1], 'Good']]);
    expect([1, 2, 3].map((d) => copy.cells[page]![2026]!.get(3, d)?.color), ['#AAAAAA', '#BBBBBB', '#BBBBBB'], reason: 'nothing leaves the screen');
    expect([await clone.hasFullCopy(), await clone.needsFullCopy(), await clone.lastRev()], [true, true, 0], reason: 'it then reads the account as the server has it');
    expect((await clone.pending()).map((m) => [m.kind, m.data['pageId'], m.data['day'], m.base, m.waited]), [
      ['cell.set', page, 3, null, false],
    ], reason: 'what the copy sent held is in the account; a gesture made meanwhile goes as it is');
    expect(await clone.originAccount(), 'origin');
    final origins = await clone.originIds();
    expect([origins!.pages, origins.legends], [{page: p1}, {ids.legends[l1]: l1}]);
    await clone.close();
    expect(await LocalStore.accountsOnPhone(factory: f, dir: dir.path), unorderedEquals(['origin', 'provisional']), reason: 'the original\'s copy stays, hidden, for the return');
    final kept = await LocalStore.open('origin', factory: f, dir: dir.path);
    expect(await kept.pendingCount(), 2, reason: '…with its queue, untouched');
    await kept.close();

    // A copy whose original is gone becomes the new account: nothing of the old one stays.
    await LocalStore.cloneAs(source: 'origin', newUserId: 'fresh', ids: ids, upTo: sent.upTo, keepOrigin: false, factory: f, dir: dir.path);
    expect(await LocalStore.accountsOnPhone(factory: f, dir: dir.path), unorderedEquals(['provisional', 'fresh']));
    final fresh = await LocalStore.open('fresh', factory: f, dir: dir.path);
    expect([await fresh.originAccount(), await fresh.originIds()], [null, null]);
    await fresh.close();
  });

  test('a change and its entry in the queue are written together, or not at all', () async {
    final s = await memory();
    await s.applyServer(seed());
    await expectLater(s.record('cell.set', {'pageId': p1, 'year': 2026, 'month': 3}, offline: true), throwsA(anything));
    expect(await s.pendingCount(), 0);
    expect((await s.load()).cells[p1]![2026]!.get(3, 2), isNull);

    final m = await s.record('cell.set', day(2), offline: true);
    expect(await s.pendingCount(), 1);
    expect(m.waited, isTrue, reason: 'made offline');
    expect(m.base, isNull, reason: 'the day did not exist for the phone: no number (I2)');
    expect((await s.load()).cells[p1]![2026]!.get(3, 2)!.color, '#BBBBBB', reason: 'shown at once (H1)');
  });

  test('a change carries the number its element had on the phone', () async {
    final s = await memory();
    await s.applyServer(seed());
    expect((await s.record('cell.set', day(1), offline: true)).base, 8);
    expect((await s.record('page.update', {'id': p1, 'title': 'Humeur'}, offline: true)).base, 5);
    expect((await s.record('page.delete', {'id': p1}, offline: true)).base, 8, reason: 'a deletion compares the whole tracker (H21)');
    expect((await s.record('setting.set', {'key': 'theme', 'value': 'night'}, offline: false)).base, 3);
  });

  test('two changes of the same day not yet sent become one: the last state, with the first base (H28)', () async {
    final s = await memory();
    await s.applyServer(seed());
    final first = await s.record('cell.set', day(1, color: '#111111'), offline: true);
    await s.record('cell.set', day(1, color: '#222222', comment: 'x'), offline: true);
    final queue = await s.pending();
    expect(queue, hasLength(1));
    expect(queue.single.id, first.id);
    expect(queue.single.base, 8);
    expect(queue.single.data['color'], '#222222');

    await s.markSent([first.id]);
    await s.record('cell.set', day(1, color: '#333333'), offline: true);
    expect(await s.pending(), hasLength(2), reason: 'a change already sent is never merged with a later one');
  });

  test('an acknowledged change makes the next ones of its element start from its number (H28)', () async {
    final s = await memory();
    await s.applyServer(seed());
    final a = await s.record('cell.set', day(1, color: '#111111'), offline: true);
    await s.markSent([a.id]);
    final b = await s.record('cell.set', day(1, color: '#222222'), offline: true);
    final del = await s.record('page.delete', {'id': p1}, offline: true);
    final outcomes = await s.settle([MutationResult.fromJson({'id': a.id, 'status': 'applied', 'revs': {'element': 12, 'content': 12, 'account': 12}})]);
    expect(outcomes, isEmpty);
    final queue = await s.pending();
    expect(queue.map((m) => m.id), [b.id, del.id]);
    expect(queue.first.base, 12, reason: 'my own change never counts as one made elsewhere');
    expect(queue.last.base, 12, reason: 'nor for the deletion of its tracker');
  });

  test('a change set aside leaves the queue, is told, and asks for the full copy back (H17)', () async {
    final s = await memory();
    await s.applyServer(seed());
    final a = await s.record('cell.set', day(1, color: '#111111'), offline: true);
    final outcomes = await s.settle([MutationResult.fromJson({'id': a.id, 'status': 'changed', 'current': {'color': '#AAAAAA', 'comment': null}})]);
    expect(await s.pendingCount(), 0);
    expect(outcomes.single.status, 'changed');
    expect(outcomes.single.kind, 'cell.set');
    expect(outcomes.single.data['color'], '#111111', reason: 'what was not kept, for the message');
    expect(await s.needsFullCopy(), isTrue);
  });

  test('a tracker deleted elsewhere takes with it everything queued inside it (H20)', () async {
    final s = await memory();
    await s.applyServer(seed());
    final a = await s.record('cell.set', day(1), offline: true);
    await s.record('cell.set', day(2), offline: true);
    await s.record('legend.update', {'id': l1, 'label': 'Fine'}, offline: true);
    final outcomes = await s.settle([MutationResult.fromJson({'id': a.id, 'status': 'deleted'})]);
    expect(await s.pendingCount(), 0);
    expect(outcomes, hasLength(3), reason: 'counted in the same message');
  });

  test('what the server sends updates the copy, except an element with a change waiting', () async {
    final s = await memory();
    await s.applyServer(seed());
    await s.record('cell.set', day(1, color: '#111111'), offline: true);
    await s.applyServer(SyncDelta.fromJson({
      'rev': 14, 'full': false, 'pages': <dynamic>[], 'legends': <dynamic>[],
      'cells': {
        p1: [
          [2026, 3, 1, '#999999', null, 13, 13, 0],
          [2026, 3, 5, '#999999', null, 14, 14, 0],
        ],
      },
      'deletions': <dynamic>[], 'legendsOrder': <String, dynamic>{}, 'settings': <String, dynamic>{}, 'premium': false, 'vip': false,
    }));
    final cells = (await s.load()).cells[p1]![2026]!;
    expect(cells.get(3, 1)!.color, '#111111', reason: 'my waiting change stays shown until the server decides');
    expect(cells.get(3, 5)!.color, '#999999');
    expect(await s.lastRev(), 14);
  });

  test('a deletion trace removes the element; a cleared day keeps its number for the next change', () async {
    final s = await memory();
    await s.applyServer(seed());
    await s.applyServer(SyncDelta.fromJson({
      'rev': 20, 'full': false, 'pages': <dynamic>[], 'legends': <dynamic>[], 'cells': <String, dynamic>{},
      'deletions': [
        {'kind': 'cell', 'key': '$p1:2026-03-01', 'pageId': p1, 'rev': 19},
        {'kind': 'legend', 'key': l1, 'pageId': p1, 'rev': 20},
      ],
      'legendsOrder': <String, dynamic>{}, 'settings': <String, dynamic>{}, 'premium': false, 'vip': false,
    }));
    final copy = await s.load();
    expect(copy.cells[p1]?[2026]?.get(3, 1), isNull);
    expect(copy.legends[p1] ?? const [], isEmpty);
    expect((await s.record('cell.set', day(1), offline: true)).base, 19, reason: 'compared with the cleared day, not with nothing');
  });

  test('local effects: a legend recolour recolours its days; deleting a tracker removes it with its content', () async {
    final s = await memory();
    await s.applyServer(seed());
    await s.record('legend.update', {'id': l1, 'color': '#CCCCCC'}, offline: false);
    expect((await s.load()).cells[p1]![2026]!.get(3, 1)!.color, '#CCCCCC');
    await s.record('page.delete', {'id': p1}, offline: false);
    final copy = await s.load();
    expect(copy.pages, isEmpty);
    expect(copy.cells[p1], isNull);
  });

  test('local effects: a legend deleted takes its days, every year; a colour another legend has keeps them', () async {
    final s = await memory();
    await s.applyServer(seed());
    await s.record('cell.set', {...day(2, color: '#AAAAAA', comment: 'la nuit'), 'year': 2025}, offline: false);
    await s.record('cell.set', day(3), offline: false);
    await s.record('legend.delete', {'id': l1}, offline: false);
    var copy = await s.load();
    expect(copy.cells[p1]?[2026]?.get(3, 1), isNull);
    expect(copy.cells[p1]?[2025]?.get(3, 2), isNull);
    expect(copy.cells[p1]![2026]!.get(3, 3)!.color, '#BBBBBB', reason: 'another colour');
    const l2 = '33333333-3333-4333-8333-333333333333', l3 = '44444444-4444-4444-8444-444444444444';
    await s.record('legend.create', {'id': l2, 'pageId': p1, 'color': '#CCCCCC', 'label': 'A'}, offline: false);
    await s.record('legend.create', {'id': l3, 'pageId': p1, 'color': '#cccccc', 'label': 'B'}, offline: false);
    await s.record('cell.set', day(4, color: '#CCCCCC'), offline: false);
    await s.record('legend.delete', {'id': l2}, offline: false);
    copy = await s.load();
    expect(copy.cells[p1]![2026]!.get(3, 4)!.color, '#CCCCCC', reason: "two identical colours: the days are the other one's too");
  });

  test('the queue survives closing the app (H4); signing out erases the file', () async {
    final dir = await Directory.systemTemp.createTemp('local_store');
    final path = '${dir.path}/dian_u1.db';
    var s = await LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, path: path);
    await s.applyServer(seed());
    await s.record('cell.set', day(2), offline: true);
    await s.close();
    s = await LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, path: path);
    expect(await s.pendingCount(), 1);
    await s.close();
    await LocalStore.deleteFor('u1', factory: databaseFactoryFfiNoIsolate, path: path);
    expect(File(path).existsSync(), isFalse);
    await dir.delete(recursive: true);
  });

  test('a tracker deletion still undoable is held on the phone; releasing it or writing the delete lets it go (H14)', () async {
    final store = await memory();
    await store.applyServer(seed());
    await store.holdDelete(p1);
    expect(await store.heldDeletes(), [p1]);
    await store.releaseDelete(p1);
    expect(await store.heldDeletes(), isEmpty);
    expect(await store.pendingCount(), 0, reason: 'an undo writes nothing');

    await store.holdDelete(p1);
    await store.record('page.delete', {'id': p1}, offline: false);
    expect(await store.heldDeletes(), isEmpty, reason: 'in the same transaction as the delete');
    expect(await store.pendingCount(), 1);
    await store.close();
  });

  test('a change set aside names its tracker and legend as the phone knew them, even deleted on the phone (H21)', () async {
    final store = await memory();
    await store.applyServer(seed());
    final rename = await store.record('legend.update', {'id': l1, 'color': '#000000'}, offline: true);
    final delete = await store.record('page.delete', {'id': p1}, offline: true);
    final told = await store.settle([
      MutationResult(id: rename.id, status: 'changed', current: {'label': 'Bien', 'color': '#AAAAAA'}),
      MutationResult(id: delete.id, status: 'changed'),
    ]);
    expect(told.map((o) => (o.kind, o.pageTitle, o.legendLabel)), [
      ('legend.update', 'Mood', 'Good'),
      ('page.delete', 'Mood', null),
    ]);
    expect(SyncOutcome.fromJson(told.first.toJson()).legendLabel, 'Good', reason: 'kept until told, across a restart');
    await store.close();
  });

  test('a legend recoloured elsewhere recolours what waits on the phone: its days and its queued changes (H29)', () async {
    final store = await memory();
    await store.applyServer(seed());
    await store.record('cell.set', day(5, color: '#AAAAAA'), offline: true);
    await store.record('cell.set', day(1, color: '#AAAAAA', comment: 'note'), offline: true);
    await store.applyServer(SyncDelta.fromJson({
      'rev': 11, 'full': false,
      'pages': <dynamic>[],
      'legends': [
        {'id': l1, 'pageId': p1, 'color': '#CCCCCC', 'label': 'Good', 'position': 0, 'rev': 11, 'editRev': 11},
      ],
      'cells': {
        p1: [[2026, 3, 1, '#CCCCCC', null, 11, 8, 0]],
      },
      'deletions': <dynamic>[], 'legendsOrder': <String, dynamic>{}, 'settings': <String, dynamic>{}, 'premium': false, 'vip': false,
    }));
    expect([for (final m in await store.pending()) m.data['color']], ['#CCCCCC', '#CCCCCC'], reason: 'they leave in the new colour');
    expect((await store.pending()).last.data['comment'], 'note', reason: 'my comment is kept');
    final copy = await store.load();
    expect(copy.cells[p1]![2026]!.get(3, 5)!.color, '#CCCCCC');
    expect(copy.cells[p1]![2026]!.get(3, 1)!.color, '#CCCCCC');
    await store.close();
  });

  test('a refused change asks for the full copy back: the phone then drops what the server does not have (H12)', () async {
    final store = await memory();
    await store.applyServer(seed());
    const extra = '44444444-4444-4444-8444-444444444444';
    final create = await store.record('page.create', {'id': extra, 'title': 'Over the limit'}, offline: false);
    final told = await store.settle([MutationResult(id: create.id, status: 'rejected', reason: 'tracker_limit')]);
    expect(told.single.reason, 'tracker_limit');
    expect(await store.needsFullCopy(), isTrue);
    await store.applyServer(seed(rev: 12));
    expect((await store.load()).pages.map((p) => p.id), [p1], reason: 'the refused tracker is gone from the phone');
    await store.close();
  });

  SyncDelta delta({List<dynamic> cells = const [], List<dynamic> deletions = const [], List<dynamic> legends = const [], List<dynamic> pages = const []}) =>
      SyncDelta.fromJson({
        'rev': 20, 'full': false, 'pages': pages, 'legends': legends,
        'cells': {if (cells.isNotEmpty) p1: cells},
        'deletions': deletions, 'legendsOrder': <String, dynamic>{}, 'settings': <String, dynamic>{}, 'premium': false, 'vip': false,
      });

  test('a day cleared then coloured again elsewhere arrives coloured, whatever the order of the delta (C2)', () async {
    final store = await memory();
    await store.applyServer(seed());
    await store.applyServer(delta(
      cells: [[2026, 3, 2, '#DDDDDD', null, 12, 12, 0]],
      deletions: [{'kind': 'cell', 'key': '$p1:2026-03-02', 'pageId': p1, 'rev': 11}],
    ));
    expect((await store.load()).cells[p1]![2026]!.get(3, 2)?.color, '#DDDDDD');
    // A trace newer than the day the phone has does clear it.
    await store.applyServer(delta(deletions: [{'kind': 'cell', 'key': '$p1:2026-03-01', 'pageId': p1, 'rev': 13}]));
    expect((await store.load()).cells[p1]![2026]!.get(3, 1), isNull);
    await store.close();
  });

  test('deleting a tracker whose creation never left: nothing of it is sent (C1)', () async {
    final store = await memory();
    const id = '33333333-3333-4333-8333-333333333333';
    await store.record('page.create', {'id': id, 'title': 'New'}, offline: true);
    await store.record('cell.set', {'pageId': id, 'year': 2026, 'month': 1, 'day': 1, 'color': '#AAAAAA'}, offline: true);
    await store.record('page.delete', {'id': id}, offline: true);
    expect(await store.pendingCount(), 0, reason: 'the server never knew it');
    expect((await store.load()).pages, isEmpty);
    await store.close();
  });

  test('a tracker created with its legends: its legends take its number when it is applied (C1)', () async {
    final store = await memory();
    const id = '33333333-3333-4333-8333-333333333333';
    const legend = '55555555-5555-4555-8555-555555555555';
    final create = await store.record('page.create', {'id': id, 'title': 'New', 'legends': [{'id': legend, 'color': '#AAAAAA', 'label': 'A'}]}, offline: true);
    await store.markSent([create.id]);
    final recolour = await store.record('legend.update', {'id': legend, 'color': '#BBBBBB'}, offline: true);
    expect(recolour.base, 0);
    await store.settle([MutationResult(id: create.id, status: 'applied', revs: const {'element': 7, 'content': 7})]);
    expect((await store.pending()).single.base, 7, reason: 'rebased on the legend\'s number');
    await store.close();
  });

  test('a day the phone never saw leaves with no number; a day it saw, coloured or cleared, with its own (I2)', () async {
    final store = await memory();
    await store.applyServer(seed());
    expect((await store.record('cell.set', day(10), offline: true)).base, isNull, reason: 'never seen');
    expect((await store.record('cell.set', day(1), offline: true)).base, 8, reason: 'seen coloured');
    await store.applyServer(delta(deletions: [{'kind': 'cell', 'key': '$p1:2026-03-04', 'pageId': p1, 'rev': 15}]));
    expect((await store.record('cell.set', day(4), offline: true)).base, 15, reason: 'seen cleared: its trace');
    await store.close();
  });

  test('a deletion held when the app was killed is written at launch as having waited (I3)', () async {
    final store = await memory();
    await store.applyServer(seed());
    await store.holdDelete(p1);
    await store.commitHeldDeletes(offline: true);
    final queued = (await store.pending()).single;
    expect((queued.kind, queued.waited, queued.base), ('page.delete', true, 8), reason: 'judged against the tracker as the phone knew it (H21)');
    await store.close();
  });

  test('what is set aside is kept to tell in the same step as it leaves the queue: a kill right after loses nothing (I4)', () async {
    final store = await memory();
    await store.applyServer(seed());
    final m = await store.record('cell.set', day(1), offline: true);
    await store.settle([MutationResult(id: m.id, status: 'changed', current: {'color': '#000000', 'comment': null})]);
    expect((await store.storedOutcomes()).single.status, 'changed');
    await store.close();
  });

  test('a legend recoloured twice offline, a day coloured in between: the day leaves in the last colour (I5)', () async {
    final store = await memory();
    await store.applyServer(seed());
    await store.record('legend.update', {'id': l1, 'color': '#BBBBBB'}, offline: true);
    await store.record('cell.set', day(5, color: '#BBBBBB'), offline: true);
    await store.record('legend.update', {'id': l1, 'color': '#CCCCCC'}, offline: true);
    final queued = await store.pending();
    expect(queued.map((m) => m.kind), ['legend.update', 'cell.set']);
    expect(queued.last.data['color'], '#CCCCCC', reason: 'not a colour no legend has');
    await store.close();
  });

  test('an order changed again after a tracker created offline leaves after that creation (I5)', () async {
    final store = await memory();
    await store.applyServer(seed());
    const id = '33333333-3333-4333-8333-333333333333';
    final first = await store.record('pages.reorder', {'ids': [p1]}, offline: true);
    await store.record('page.create', {'id': id, 'title': 'New'}, offline: true);
    await store.record('pages.reorder', {'ids': [id, p1]}, offline: true);
    final queued = await store.pending();
    expect(queued.map((m) => m.kind), ['page.create', 'pages.reorder'], reason: 'the server must know the tracker the order names');
    expect(queued.last.data['ids'], [id, p1]);
    expect(queued.last.base, first.base, reason: 'the first one\'s base');
    await store.close();
  });

  test('a change sent but unanswered also waits: read first, recoloured like the others (minor 11)', () async {
    final store = await memory();
    await store.applyServer(seed());
    final m = await store.record('cell.set', day(5, color: '#AAAAAA'), offline: false);
    await store.markSent([m.id]);
    await store.markWaited();
    expect(await store.hasWaited(), isTrue);
    await store.applyServer(delta(legends: [
      {'id': l1, 'pageId': p1, 'color': '#CCCCCC', 'label': 'Good', 'position': 0, 'rev': 21, 'editRev': 21},
    ]));
    expect((await store.pending()).single.data['color'], '#CCCCCC');
    await store.close();
  });

  test('a full copy keeps the legends of a tracker whose creation is still queued (minor 6)', () async {
    final store = await memory();
    const id = '33333333-3333-4333-8333-333333333333';
    const legend = '55555555-5555-4555-8555-555555555555';
    await store.record('page.create', {'id': id, 'title': 'New', 'legends': [{'id': legend, 'color': '#AAAAAA', 'label': 'A'}]}, offline: true);
    await store.applyServer(seed());
    expect((await store.load()).legends[id]?.map((l) => l.id), [legend]);
    await store.close();
  });

  test('a tracker the server refused takes its queued changes with it, under the same reason (minor 2)', () async {
    final store = await memory();
    const id = '33333333-3333-4333-8333-333333333333';
    final create = await store.record('page.create', {'id': id, 'title': 'Cinq'}, offline: false);
    await store.record('cell.set', {'pageId': id, 'year': 2026, 'month': 1, 'day': 1, 'color': '#AAAAAA'}, offline: false);
    final told = await store.settle([MutationResult(id: create.id, status: 'rejected', reason: 'tracker_limit')]);
    expect(told.map((o) => (o.kind, o.status, o.reason)), [('page.create', 'rejected', 'tracker_limit'), ('cell.set', 'rejected', 'tracker_limit')]);
    expect(await store.pendingCount(), 0);
    await store.close();
  });

  // Open points, 2026-12-08: a Cycle tracker's consent goes wherever the tracker goes.
  group('the consent of a Cycle tracker', () {
    const cycle = '66666666-6666-4666-8666-666666666666';
    Map<String, dynamic> cycleRow({String? at = '2026-11-30T08:15:00.000Z'}) => {
          'id': cycle, 'title': 'Cycle', 'position': 1, 'keepFree': false, 'createdAt': '2026-11-30T08:00:00Z', 'palette': null,
          'rev': 9, 'editRev': 9, 'contentRev': 9, 'legendsOrderRev': 0,
          'cadence': 'occasional', 'scale': true, 'reminder': 'none', 'template': 'cycle', 'templateForm': 'new', 'estimate': true,
          'healthConsentAt': at,
        };

    test('a creation with its consent keeps a date on the phone; the server\'s date takes its place, a change waiting or not', () async {
      final s = await memory();
      await s.record('page.create', {'id': cycle, 'title': 'Cycle', 'template': 'cycle', 'templateForm': 'new', 'healthConsent': true, 'legends': []}, offline: true);
      final mine = (await s.load()).pages.single;
      expect(DateTime.parse(mine.healthConsentAt!).difference(DateTime.now()).inMinutes.abs(), lessThan(2));
      await s.record('page.update', {'id': cycle, 'title': 'Règles'}, offline: true);
      final json = seedJson();
      (json['pages'] as List).add(cycleRow());
      await s.applyServer(SyncDelta.fromJson(json));
      expect((await s.load()).pages.firstWhere((p) => p.id == cycle).healthConsentAt, '2026-11-30T08:15:00.000Z');
      (json['pages'] as List).last['healthConsentAt'] = null;
      await s.applyServer(SyncDelta.fromJson(json));
      expect((await s.load()).pages.firstWhere((p) => p.id == cycle).healthConsentAt, '2026-11-30T08:15:00.000Z', reason: 'never forgotten by a row that says nothing');
      await s.close();
    });

    test('a tracker without it has none, and says nothing of it', () async {
      final s = await memory();
      await s.applyServer(seed());
      expect((await s.load()).pages.single.healthConsentAt, isNull);
      expect(((await s.exportCopy()).body['pages'] as List).single, isNot(contains('healthConsent')));
      await s.close();
    });

    test('the copy and a tracker sent again to an account that lacks it carry the consent and its date', () async {
      final s = await memory();
      final before = seedJson();
      (before['pages'] as List).add(cycleRow());
      await s.applyServer(SyncDelta.fromJson(before));
      final page = ((await s.exportCopy()).body['pages'] as List).firstWhere((p) => (p as Map)['id'] == cycle) as Map;
      expect([page['template'], page['healthConsent'], page['healthConsentAt']], ['cycle', true, '2026-11-30T08:15:00.000Z']);

      await s.rejoin();
      await s.applyServer(seed()); // the account lacks it
      final create = (await s.pending(limit: 100)).firstWhere((m) => m.kind == 'page.create');
      expect([create.data['id'], create.data['template'], create.data['healthConsent'], create.data['healthConsentAt']],
          [cycle, 'cycle', true, '2026-11-30T08:15:00.000Z']);
      await s.close();
    });

    test('a phone\'s file of before (schema 3) gains the column', () async {
      final dir = Directory.systemTemp.createTempSync('dian_consent_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final first = await LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      final at = await LocalStore.pathFor('u1', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      await first.close();
      final raw = await databaseFactoryFfiNoIsolate.openDatabase(at);
      await raw.execute('ALTER TABLE pages DROP COLUMN health_consent_at');
      await raw.setVersion(3);
      await raw.close();
      final again = await LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      await again.record('page.create', {'id': cycle, 'title': 'Cycle', 'template': 'cycle', 'templateForm': 'new', 'healthConsent': true, 'legends': []}, offline: true);
      expect((await again.load()).pages.single.healthConsentAt, isNotNull);
      await again.close();
    });
  });

  // Chantier 12, lot 2: a gesture made on a home-screen widget, taken into
  // the copy at the app's next opening.
  group('a widget\'s gesture', () {
    Future<({GestureFate fate, SyncOutcome? outcome})> take(LocalStore s, String id, int d,
            {String? color = '#BBBBBB', String? legendId, String? before, bool noted = false, String pageId = p1}) =>
        s.takeGesture(id: id, pageId: pageId, year: 2026, month: 3, day: d, color: color, legendId: legendId, before: before, noted: noted);

    Future<List<Map<String, Object?>>> rows(LocalStore s) async => [
          for (final m in await s.pending()) {'kind': m.kind, 'data': m.data, 'waited': m.waited, 'quiet': m.quiet},
        ];

    test('a gesture is written as a quiet waited change', () async {
      final s = await memory();
      await s.applyServer(seed());
      final r = await take(s, 'g1', 2, color: '#8CE99A');
      expect(r.fate, GestureFate.taken);
      expect((await s.load()).cells[p1]![2026]!.get(3, 2)!.color, '#8CE99A');
      final q = await rows(s);
      expect(q, hasLength(1));
      expect(q.single['kind'], 'cell.set');
      expect(q.single['waited'], isTrue);
      expect(q.single['quiet'], isTrue);
    });

    test('a gesture taken twice is kept once', () async {
      final s = await memory();
      await s.applyServer(seed());
      expect((await take(s, 'g1', 2, color: '#8CE99A')).fate, GestureFate.taken);
      expect((await take(s, 'g1', 2, color: '#8CE99A', before: '#8CE99A')).fate, GestureFate.already);
      expect(await rows(s), hasLength(1));
      expect((await s.load()).cells[p1]![2026]!.get(3, 2)!.color, '#8CE99A');
    });

    test('a cleared day leaves as cell.clear', () async {
      final s = await memory();
      await s.applyServer(seed());
      final r = await take(s, 'g1', 1, color: null, before: '#aaaaaa');
      expect(r.fate, GestureFate.taken);
      expect((await s.load()).cells[p1]?[2026]?.get(3, 1), isNull);
      expect((await rows(s)).single['kind'], 'cell.clear');
    });

    test('a new colour keeps the comment', () async {
      final s = await memory();
      await s.applyServer(seed());
      await s.record('cell.set', day(2, color: '#FFD43B', comment: 'ok'), offline: false);
      final r = await take(s, 'g1', 2, color: '#8CE99A', before: '#FFD43B', noted: true);
      expect(r.fate, GestureFate.taken);
      final cell = (await s.load()).cells[p1]![2026]!.get(3, 2)!;
      expect([cell.color, cell.comment], ['#8CE99A', 'ok']);
      expect((await rows(s)).single['data'], containsPair('comment', 'ok'));
    });

    test('a day changed since the widget showed it is set aside', () async {
      final s = await memory();
      await s.applyServer(seed());
      await s.record('cell.set', day(2, color: '#74C0FC'), offline: false);
      final before = await s.pendingCount();
      final r = await take(s, 'g1', 2, color: '#8CE99A', before: '#FFD43B');
      expect(r.fate, GestureFate.setAside);
      expect(r.outcome!.status, 'changed');
      expect(r.outcome!.kind, 'cell.set');
      expect(r.outcome!.pageTitle, 'Mood');
      expect((r.outcome!.current as Map)['color'], '#74C0FC');
      expect(await s.pendingCount(), before, reason: 'nothing queued');
      expect((await s.storedOutcomes()).single.status, 'changed');
      expect((await s.load()).cells[p1]![2026]!.get(3, 2)!.color, '#74C0FC');
      // A comment written meanwhile is a change too.
      await s.record('cell.set', day(3, color: '#FFD43B', comment: 'new'), offline: false);
      expect((await take(s, 'g2', 3, color: '#8CE99A', before: '#FFD43B')).fate, GestureFate.setAside);
    });

    test('a gesture in a deleted tracker is gone', () async {
      final s = await memory();
      await s.applyServer(seed());
      final r = await take(s, 'g1', 2, pageId: '33333333-3333-4333-8333-333333333333');
      expect(r.fate, GestureFate.gone);
      expect(r.outcome!.status, 'deleted');
      expect(await s.pendingCount(), 0);
      expect((await take(s, 'g1', 2, pageId: '33333333-3333-4333-8333-333333333333')).fate, GestureFate.already);
    });

    test('the legend\'s colour now wins', () async {
      final s = await memory();
      await s.applyServer(seed());
      await s.record('legend.update', {'id': l1, 'color': '#000000'}, offline: false);
      await take(s, 'g1', 2, color: '#AAAAAA', legendId: l1);
      expect((await s.load()).cells[p1]![2026]!.get(3, 2)!.color, '#000000');
    });

    test('a quiet change merged with a loud one is loud', () async {
      final s = await memory();
      await s.applyServer(seed());
      await take(s, 'g1', 2, color: '#8CE99A');
      await s.record('cell.set', day(2, color: '#FFD43B'), offline: true);
      final q = await rows(s);
      expect(q.where((r) => (r['kind'] as String).startsWith('cell.')), hasLength(1));
      expect(q.firstWhere((r) => (r['kind'] as String).startsWith('cell.'))['quiet'], isFalse);
      // …and a loud one then a quiet one stays loud.
      await s.record('cell.set', day(4, color: '#FFD43B'), offline: true);
      await take(s, 'g2', 4, color: '#8CE99A', before: '#FFD43B');
      expect((await rows(s)).where((r) => (r['data'] as Map)['day'] == 4).single['quiet'], isFalse);
    });

    test('old gesture ids are forgotten', () async {
      final s = await memory();
      await s.applyServer(seed());
      await take(s, 'g1', 2);
      await s.forgetGestureIdsBefore(DateTime.now().add(const Duration(minutes: 1)));
      expect((await take(s, 'g1', 2, before: '#BBBBBB', color: '#CCCCCC')).fate, GestureFate.taken);
    });

    test('a phone\'s file of before (schema 4) gains the column and the table', () async {
      final dir = Directory.systemTemp.createTempSync('dian_gestures_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final first = await LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      final at = await LocalStore.pathFor('u1', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      await first.close();
      final raw = await databaseFactoryFfiNoIsolate.openDatabase(at);
      await raw.execute('ALTER TABLE queue DROP COLUMN quiet');
      await raw.execute('DROP TABLE widget_gestures');
      await raw.setVersion(4);
      await raw.close();
      final again = await LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      await again.applyServer(seed());
      expect((await take(again, 'g1', 2)).fate, GestureFate.taken);
      expect((await again.pending()).single.quiet, isTrue);
      await again.close();
    });
  });

  // Review of the simulator pass: a legend deleted offline (important 1, minor 3).
  group('a legend deleted offline', () {
    const l2 = '33333333-3333-4333-8333-333333333333';
    Future<LocalStore> twoColours() async {
      final s = await memory();
      final json = seedJson();
      (json['legends'] as List).add({'id': l2, 'pageId': p1, 'color': '#BBBBBB', 'label': 'Bad', 'position': 1, 'rev': 7, 'editRev': 7});
      await s.applyServer(SyncDelta.fromJson(json));
      return s;
    }

    test('it is judged against its tracker\'s content, as a tracker\'s deletion (H21): its base is the content\'s number', () async {
      final s = await twoColours();
      // A change inside the tracker before it, answered first: the deletion takes the content it left.
      final colour = await s.record('cell.set', day(5), offline: true);
      final m = await s.record('legend.delete', {'id': l1}, offline: true);
      expect(m.base, 8, reason: 'the tracker\'s content_rev, not the legend\'s own number (6)');
      await s.settle([MutationResult(id: colour.id, status: 'applied', revs: const {'element': 30, 'content': 30})]);
      expect((await s.pending()).firstWhere((q) => q.kind == 'legend.delete').base, 30);
    });

    test('a day it emptied, coloured again: once the deletion is applied, the change leaves with its number — never « changed elsewhere »', () async {
      final s = await twoColours();
      final delete = await s.record('legend.delete', {'id': l1}, offline: true);
      final again = await s.record('cell.set', day(1, color: '#BBBBBB'), offline: true);
      expect(again.base, 8, reason: 'the day\'s own number until then');
      await s.settle([MutationResult(id: delete.id, status: 'applied', revs: const {'element': 20, 'content': 20})]);
      expect((await s.pending()).single.base, 20, reason: 'the number the deletion left on the day (the server traced it under 20)');
    });

    test('…set aside instead: the change keeps the day\'s own number', () async {
      final s = await twoColours();
      final delete = await s.record('legend.delete', {'id': l1}, offline: true);
      await s.record('cell.set', day(1, color: '#BBBBBB'), offline: true);
      await s.settle([MutationResult(id: delete.id, status: 'changed')]);
      expect((await s.pending()).single.base, 8);
      // And the day is no longer the deletion's: a later answer of the same number touches nothing.
      final more = await s.record('cell.set', day(1, color: '#AAAAAA'), offline: true);
      expect(more.base, 8);
    });

    test('a day changed elsewhere before the deletion was answered is the server\'s again: it keeps the server\'s number', () async {
      final s = await twoColours();
      final delete = await s.record('legend.delete', {'id': l1}, offline: true);
      await s.applyServer(SyncDelta.fromJson({
        ...seedJson(rev: 15), 'full': false, 'pages': <dynamic>[], 'legends': <dynamic>[],
        'cells': {p1: [[2026, 3, 1, '#BBBBBB', null, 15, 15, DateTime.now().millisecondsSinceEpoch]]},
      }));
      await s.settle([MutationResult(id: delete.id, status: 'applied', revs: const {'element': 20, 'content': 20})]);
      final m = await s.record('cell.set', day(1, color: '#AAAAAA'), offline: true);
      expect(m.base, 15, reason: 'the server never emptied it: not the deletion\'s number');
    });

    test('a day coloured before it, then again after it: two changes, never one leaving before the deletion (a colour made again)', () async {
      final s = await memory();
      await s.applyServer(seed());
      await s.record('cell.set', day(15, color: '#AAAAAA'), offline: true);
      await s.record('legend.delete', {'id': l1}, offline: true);
      await s.record('legend.create', {'id': l2, 'pageId': p1, 'color': '#AAAAAA', 'label': 'Again'}, offline: true);
      await s.record('cell.set', day(15, color: '#AAAAAA', comment: 'again'), offline: true);
      expect((await s.pending()).map((q) => q.kind), ['cell.set', 'legend.delete', 'legend.create', 'cell.set']);
      expect((await s.load()).cells[p1]![2026]!.get(3, 15)!.comment, 'again');
    });

    test('a legend deleted elsewhere: the days coloured in it offline are not sent; they are told, and emptied', () async {
      final s = await memory();
      await s.applyServer(seed());
      final m = await s.record('cell.set', day(5, color: '#AAAAAA'), offline: true);
      await s.record('cell.set', day(6), offline: true); // another colour: it leaves
      await s.applyServer(SyncDelta.fromJson({
        ...seedJson(rev: 20), 'full': false, 'pages': <dynamic>[], 'legends': <dynamic>[], 'cells': <String, dynamic>{},
        'deletions': [{'kind': 'legend', 'key': l1, 'pageId': p1, 'rev': 20}],
      }));
      expect((await s.pending()).map((q) => q.data['day']), [6]);
      final told = s.takePulledOutcomes();
      expect(told.map((o) => [o.kind, o.status, o.reason, o.data['day'], o.pageTitle]), [['cell.set', 'rejected', 'color_gone', 5, 'Mood']]);
      expect(s.takePulledOutcomes(), isEmpty, reason: 'taken once');
      expect((await s.storedOutcomes()).map((o) => o.reason), contains('color_gone'), reason: 'kept until told (I4)');
      final copy = await s.load();
      expect(copy.cells[p1]![2026]!.get(3, 5), isNull);
      expect(copy.cells[p1]![2026]!.get(3, 6)!.color, '#BBBBBB');
      expect(m.id, isNotEmpty);
    });

    test('a phone\'s file of before (schema 5) gains the column', () async {
      final dir = Directory.systemTemp.createTempSync('dian_cleared_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final first = await LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      final at = await LocalStore.pathFor('u1', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      await first.close();
      final raw = await databaseFactoryFfiNoIsolate.openDatabase(at);
      await raw.execute('ALTER TABLE cells DROP COLUMN cleared_by');
      await raw.setVersion(5);
      await raw.close();
      final again = await LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      await again.applyServer(seed());
      final delete = await again.record('legend.delete', {'id': l1}, offline: true);
      await again.record('cell.set', day(1, color: '#BBBBBB'), offline: true);
      await again.settle([MutationResult(id: delete.id, status: 'applied', revs: const {'element': 20, 'content': 20})]);
      expect((await again.pending()).single.base, 20);
      await again.close();
    });
  });
}
