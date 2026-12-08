import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dian_dian/data/copy_rekey.dart';
import 'package:dian_dian/data/local_store.dart';
import 'package:dian_dian/data/mutation.dart';
import 'package:dian_dian/models/tracker_settings.dart';

// Chantier 5, lot 1, task 4: the phone keeps each tracker's settings and its
// colours', receives them, sends them, and changes them offline.

const p1 = '11111111-1111-4111-8111-111111111111';
const l1 = '22222222-2222-4222-8222-222222222222';
const l2 = '33333333-3333-4333-8333-333333333333';

Future<LocalStore> memory() => LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);

/// The server's copy: a Cycle made from its template, a colour put apart.
Map<String, dynamic> cycleJson({Map<String, dynamic> page = const {}, Map<String, dynamic> legend = const {}}) => {
      'rev': 10,
      'full': true,
      'pages': [
        {
          'id': p1, 'title': 'Cycle', 'position': 0, 'keepFree': false, 'createdAt': '2026-01-01T00:00:00Z', 'palette': null,
          'rev': 5, 'editRev': 5, 'contentRev': 8, 'legendsOrderRev': 0,
          'cadence': 'occasional', 'scale': true, 'reminder': 'none', 'template': 'cycle', 'templateForm': 'new', 'estimate': true,
          'fillConfirmedAt': '2026-02-01T10:00:00.000Z',
          ...page,
        },
      ],
      'legends': [
        {'id': l1, 'pageId': p1, 'color': '#A61E4D', 'label': 'Abondantes', 'position': 0, 'rev': 6, 'editRev': 6, 'inScale': true, 'nothing': false, 'templateSlot': 0},
        {'id': l2, 'pageId': p1, 'color': '#AAAAAA', 'label': 'Spotting', 'position': 1, 'rev': 6, 'editRev': 6, 'inScale': false, 'nothing': false, 'templateSlot': null, ...legend},
      ],
      'cells': <String, dynamic>{},
      'deletions': <dynamic>[],
      'pagesOrder': {'rev': 2, 'ids': [p1]},
      'keepFree': {'rev': 0, 'ids': <String>[]},
      'legendsOrder': <String, dynamic>{},
      'settings': <String, dynamic>{},
      'premium': false,
    };

void main() {
  setUpAll(sqfliteFfiInit);

  test('a copy of schema 1 opens with the settings at their defaults, everything kept; an older build setting it back to 1 breaks nothing', () async {
    final dir = await Directory.systemTemp.createTemp('dian_schema');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/dian_u1.db';
    final f = databaseFactoryFfiNoIsolate;
    final v1 = await f.openDatabase(path, options: OpenDatabaseOptions(version: 1, onCreate: (db, _) async {
      await db.execute('CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
      await db.execute('''CREATE TABLE pages (
          id TEXT PRIMARY KEY, title TEXT NOT NULL, position INTEGER NOT NULL, palette TEXT,
          keep_free INTEGER NOT NULL DEFAULT 0, year INTEGER NOT NULL, created_at TEXT NOT NULL,
          rev INTEGER NOT NULL DEFAULT 0, edit_rev INTEGER NOT NULL DEFAULT 0,
          content_rev INTEGER NOT NULL DEFAULT 0, legends_order_rev INTEGER NOT NULL DEFAULT 0)''');
      await db.execute('''CREATE TABLE legends (
          id TEXT PRIMARY KEY, page_id TEXT NOT NULL, color TEXT NOT NULL, label TEXT NOT NULL,
          position INTEGER NOT NULL, created_at TEXT NOT NULL,
          rev INTEGER NOT NULL DEFAULT 0, edit_rev INTEGER NOT NULL DEFAULT 0)''');
      await db.execute('''CREATE TABLE cells (
          page_id TEXT NOT NULL, year INTEGER NOT NULL, month INTEGER NOT NULL, day INTEGER NOT NULL,
          color TEXT, comment TEXT, updated_at INTEGER NOT NULL DEFAULT 0,
          rev INTEGER NOT NULL DEFAULT 0, edit_rev INTEGER NOT NULL DEFAULT 0,
          PRIMARY KEY (page_id, year, month, day))''');
      await db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT, rev INTEGER NOT NULL DEFAULT 0)');
      await db.execute('''CREATE TABLE queue (
          seq INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT NOT NULL UNIQUE, kind TEXT NOT NULL,
          element TEXT NOT NULL, page_id TEXT, base INTEGER, data TEXT NOT NULL,
          waited INTEGER NOT NULL DEFAULT 0, sent INTEGER NOT NULL DEFAULT 0,
          page_title TEXT, legend_label TEXT)''');
      await db.execute('CREATE TABLE pending_delete (page_id TEXT PRIMARY KEY, until_ms INTEGER NOT NULL)');
      await db.execute('CREATE TABLE outcomes (seq INTEGER PRIMARY KEY AUTOINCREMENT, json TEXT NOT NULL)');
    }));
    await v1.insert('pages', {'id': p1, 'title': 'Humeur', 'position': 0, 'year': 2026, 'created_at': '2026-01-01', 'edit_rev': 4});
    await v1.insert('legends', {'id': l1, 'page_id': p1, 'color': '#FFEC99', 'label': 'Bien', 'position': 0, 'created_at': ''});
    await v1.insert('queue', {'id': 'q1', 'kind': 'page.update', 'element': 'page:$p1', 'page_id': p1, 'base': 4, 'data': '{"id":"$p1","title":"Humeur"}'});
    await v1.close();

    var s = await LocalStore.open('u1', factory: f, path: path);
    var copy = await s.load();
    expect(copy.pages.single.title, 'Humeur');
    expect([copy.pages.single.cadence, copy.pages.single.scale, copy.pages.single.reminder, copy.pages.single.template, copy.pages.single.estimate],
        [null, null, Reminder.evening, null, false], reason: 'never asked');
    expect([copy.legends[p1]!.single.inScale, copy.legends[p1]!.single.nothing, copy.legends[p1]!.single.templateSlot], [true, false, null]);
    expect(await s.pendingCount(), 1, reason: 'the queue kept');
    await s.close();

    // An older build opens it: sqflite sets the version back to 1, the columns stay.
    final older = await f.openDatabase(path, options: OpenDatabaseOptions(version: 1));
    await older.close();
    s = await LocalStore.open('u1', factory: f, path: path);
    copy = await s.load();
    expect(copy.pages.single.title, 'Humeur', reason: 'the upgrade runs again without failing on the columns already there');
    await s.close();
  });

  test('the server\'s settings land in the copy: the tracker\'s and its colours\'', () async {
    final s = await memory();
    await s.applyServer(SyncDelta.fromJson(cycleJson()));
    final copy = await s.load();
    final page = copy.pages.single;
    expect([page.cadence, page.scale, page.reminder, page.template, page.templateForm, page.estimate, page.fillConfirmedAt],
        [Cadence.occasional, true, Reminder.none, 'cycle', TemplateForm.fresh, true, '2026-02-01T10:00:00.000Z']);
    expect(copy.legends[p1]!.map((l) => [l.inScale, l.nothing, l.templateSlot]), [[true, false, 0], [false, false, null]]);

    // A later change elsewhere: the colour back in the scale, the reminder in the evening.
    await s.applyServer(SyncDelta.fromJson(cycleJson(page: {'reminder': 'evening'}, legend: {'inScale': true})..['full'] = false));
    final again = await s.load();
    expect(again.pages.single.reminder, Reminder.evening);
    expect(again.legends[p1]![1].inScale, isTrue);
  });

  test('a row without the settings keys (an older answer) leaves them as they are', () async {
    final s = await memory();
    await s.applyServer(SyncDelta.fromJson(cycleJson()));
    final bare = cycleJson();
    for (final k in ['cadence', 'scale', 'reminder', 'template', 'templateForm', 'estimate', 'fillConfirmedAt']) {
      (bare['pages'] as List).first.remove(k);
    }
    for (final l in bare['legends'] as List) {
      for (final k in ['inScale', 'nothing', 'templateSlot']) {
        (l as Map).remove(k);
      }
    }
    bare['full'] = false;
    await s.applyServer(SyncDelta.fromJson(bare));
    final copy = await s.load();
    expect([copy.pages.single.cadence, copy.pages.single.template, copy.legends[p1]![1].inScale], [Cadence.occasional, 'cycle', false]);
  });

  test('a settings change applies at once, leaves with its number, and two of them not sent become one, field by field', () async {
    final s = await memory();
    await s.applyServer(SyncDelta.fromJson(cycleJson(page: {'cadence': null, 'scale': null, 'template': null, 'templateForm': null})));
    await s.record('page.settings', {'id': p1, 'cadence': 'daily'}, offline: true);
    await s.record('page.settings', {'id': p1, 'reminder': 'morning', 'fillConfirmed': true}, offline: false);
    final page = (await s.load()).pages.single;
    expect([page.cadence, page.reminder], [Cadence.daily, Reminder.morning]);
    expect(page.fillConfirmedAt, isNotNull, reason: 'confirmed on the phone too');
    final queued = await s.pending();
    expect(queued.single.kind, 'page.settings');
    expect(queued.single.data, {'id': p1, 'cadence': 'daily', 'reminder': 'morning', 'fillConfirmed': true});
    expect([queued.single.base, queued.single.waited], [5, true]);

    // Waiting, it is kept against the server's older row.
    await s.applyServer(SyncDelta.fromJson(cycleJson(page: {'cadence': 'occasional', 'reminder': 'none'})..['full'] = false));
    expect((await s.load()).pages.single.cadence, Cadence.daily);

    // Applied: the next one starts from its number.
    await s.settle([MutationResult.fromJson({'id': queued.single.id, 'status': 'applied', 'revs': {'element': 14, 'account': 14}})]);
    final next = await s.record('page.settings', {'id': p1, 'estimate': false}, offline: false);
    expect(next.base, 14);
  });

  test('a colour put apart: at once, queued with its number, and merged with the next one', () async {
    final s = await memory();
    await s.applyServer(SyncDelta.fromJson(cycleJson()));
    final m = await s.record('legend.settings', {'id': l1, 'inScale': false}, offline: false);
    expect([m.base, m.pageId], [6, p1]);
    expect((await s.load()).legends[p1]!.first.inScale, isFalse);
    await s.record('legend.settings', {'id': l1, 'inScale': true}, offline: false);
    expect((await s.pending()).single.data, {'id': l1, 'inScale': true});
    await s.settle([MutationResult.fromJson({'id': m.id, 'status': 'applied', 'revs': {'element': 15, 'account': 15}})]);
    expect((await s.record('legend.update', {'id': l1, 'label': 'Fortes'}, offline: false)).base, 15, reason: 'one element: the legend');
  });

  test('a tracker created with its settings keeps them, and its colours theirs', () async {
    final s = await memory();
    await s.record('page.create', {
      'id': p1, 'title': 'Cycle', 'cadence': 'occasional', 'scale': true, 'reminder': 'none', 'template': 'cycle', 'templateForm': 'new', 'estimate': true,
      'legends': [
        {'id': l1, 'color': '#A61E4D', 'label': 'Abondantes', 'inScale': true, 'nothing': false, 'templateSlot': 0},
        {'id': l2, 'color': '#FAA2C1', 'label': 'Légères', 'templateSlot': 2},
      ],
    }, offline: false);
    final copy = await s.load();
    expect([copy.pages.single.cadence, copy.pages.single.reminder, copy.pages.single.template, copy.pages.single.templateForm, copy.pages.single.estimate],
        [Cadence.occasional, Reminder.none, 'cycle', TemplateForm.fresh, true]);
    expect(copy.legends[p1]!.map((l) => [l.inScale, l.nothing, l.templateSlot]), [[true, false, 0], [true, false, 2]]);
  });

  test('the copy sent to make an account carries the settings that are set, never a null', () async {
    final s = await memory();
    await s.applyServer(SyncDelta.fromJson(cycleJson()));
    const p2 = '44444444-4444-4444-8444-444444444444';
    await s.record('page.create', {'id': p2, 'title': 'Lecture'}, offline: true);
    final pages = ((await s.exportCopy()).body['pages'] as List).cast<Map<String, dynamic>>();
    final cycle = pages.firstWhere((p) => p['id'] == p1);
    expect([cycle['cadence'], cycle['scale'], cycle['reminder'], cycle['template'], cycle['templateForm'], cycle['estimate'], cycle['fillConfirmed']],
        ['occasional', true, 'none', 'cycle', 'new', true, true]);
    expect((cycle['legends'] as List).map((l) => (l as Map)..remove('id')), [
      {'color': '#A61E4D', 'label': 'Abondantes', 'templateSlot': 0},
      {'color': '#AAAAAA', 'label': 'Spotting', 'inScale': false},
    ]);
    final lecture = pages.firstWhere((p) => p['id'] == p2);
    for (final k in ['cadence', 'scale', 'reminder', 'template', 'templateForm', 'estimate', 'fillConfirmed']) {
      expect(lecture.containsKey(k), isFalse, reason: '$k: never asked, nothing said');
    }
  });

  test('rejoining: a tracker the account lacks is made with its settings; a colour put apart, added to a tracker it has, follows its creation', () async {
    final s = await memory();
    const p2 = '44444444-4444-4444-8444-444444444444';
    const l3 = '55555555-5555-4555-8555-555555555555';
    final before = cycleJson();
    (before['pages'] as List).add({
      'id': p2, 'title': 'Sommeil', 'position': 1, 'keepFree': false, 'createdAt': '2026-01-02T00:00:00Z', 'palette': null,
      'rev': 9, 'editRev': 9, 'contentRev': 9, 'legendsOrderRev': 0, 'cadence': 'daily', 'scale': true, 'reminder': 'morning', 'template': 'sleep', 'templateForm': 'old', 'estimate': false,
      'fillConfirmedAt': '2026-02-01T10:00:00.000Z',
    });
    (before['legends'] as List).add({'id': l3, 'pageId': p1, 'color': '#CCCCCC', 'label': 'Douleur', 'position': 2, 'rev': 9, 'editRev': 9, 'inScale': false, 'nothing': false, 'templateSlot': null});
    await s.applyServer(SyncDelta.fromJson(before));
    await s.rejoin();
    await s.applyServer(SyncDelta.fromJson(cycleJson()));
    final queued = await s.pending(limit: 100);
    expect(queued.map((m) => '${m.kind} ${m.data['id']}'), ['page.create $p2', 'page.settings $p2', 'legend.create $l3', 'legend.settings $l3']);
    expect(queued[1].data, {'id': p2, 'fillConfirmed': true}, reason: 'its cadence confirmed, which a creation cannot carry (final review, M7)');
    expect(queued[0].data, {'id': p2, 'title': 'Sommeil', 'legends': <dynamic>[], 'cadence': 'daily', 'scale': true, 'reminder': 'morning', 'template': 'sleep', 'templateForm': 'old'});
    expect(queued[3].data, {'id': l3, 'inScale': false});
  });

  test('a colour\'s settings change whose legend is gone elsewhere takes nothing else of its tracker with it', () async {
    final s = await memory();
    await s.applyServer(SyncDelta.fromJson(cycleJson()));
    final m = await s.record('legend.settings', {'id': l2, 'inScale': true}, offline: true);
    await s.record('cell.set', {'pageId': p1, 'year': 2026, 'month': 3, 'day': 1, 'color': '#A61E4D', 'comment': null}, offline: true);
    await s.record('page.settings', {'id': p1, 'reminder': 'evening'}, offline: true);
    final outcomes = await s.settle([MutationResult.fromJson({'id': m.id, 'status': 'deleted'})]);
    expect(outcomes, hasLength(1));
    expect(await s.pendingCount(), 2, reason: 'the day and the tracker\'s settings stay');
  });

  test('a copy that becomes another account: its settings gestures take the new ids', () {
    final ids = CopyIds(pages: {p1: 'new-page'}, legends: {l1: 'new-legend'});
    expect(ids.rekey('page.settings', {'id': p1, 'cadence': 'daily'}), {'id': 'new-page', 'cadence': 'daily'});
    expect(ids.rekey('legend.settings', {'id': l1, 'inScale': false}), {'id': 'new-legend', 'inScale': false});
  });

  test('a colour two legends share: its days are the first legend\'s — recolouring a later one moves none, recolouring the first carries them (final review, M4)', () async {
    Map<String, dynamic> shared({String first = '#AAAAAA', String second = '#AAAAAA'}) {
      final j = cycleJson();
      (j['legends'] as List)
        ..clear()
        ..add({'id': l1, 'pageId': p1, 'color': first, 'label': 'Run', 'position': 0, 'rev': 6, 'editRev': 6})
        ..add({'id': l2, 'pageId': p1, 'color': second, 'label': 'Gym', 'position': 1, 'rev': 7, 'editRev': 7});
      j['cells'] = {
        p1: [[2026, 3, 1, '#AAAAAA', null, 8, 8, 0]],
      };
      return j;
    }
    Map<String, dynamic> day2() => {'pageId': p1, 'year': 2026, 'month': 3, 'day': 2, 'color': '#AAAAAA', 'comment': null};

    // On the phone: the second recoloured, nothing moves; the first, its days follow.
    final s = await memory();
    await s.applyServer(SyncDelta.fromJson(shared()));
    await s.record('cell.set', day2(), offline: true); // never sent
    await s.record('legend.update', {'id': l2, 'color': '#BBBBBB'}, offline: true);
    var copy = await s.load();
    expect([copy.cells[p1]![2026]!.get(3, 1)!.color, copy.cells[p1]![2026]!.get(3, 2)!.color], ['#AAAAAA', '#AAAAAA'], reason: 'the days are Run\'s');
    expect((await s.pending()).first.data['color'], '#AAAAAA', reason: 'the queued day too');

    final t = await memory();
    await t.applyServer(SyncDelta.fromJson(shared()));
    await t.record('cell.set', day2(), offline: true);
    await t.record('legend.update', {'id': l1, 'color': '#CCCCCC'}, offline: true);
    copy = await t.load();
    expect([copy.cells[p1]![2026]!.get(3, 1)!.color, copy.cells[p1]![2026]!.get(3, 2)!.color], ['#CCCCCC', '#CCCCCC'], reason: 'Gym still shares the old colour: the days are Run\'s, they follow it');
    expect((await t.pending()).first.data['color'], '#CCCCCC');

    // From the server: the same rule.
    final other = await memory();
    await other.applyServer(SyncDelta.fromJson(shared()));
    await other.applyServer(SyncDelta.fromJson(shared(second: '#BBBBBB')..['full'] = false));
    expect((await other.load()).cells[p1]![2026]!.get(3, 1)!.color, '#AAAAAA', reason: 'the second recoloured elsewhere: no day moves');
    final again = await memory();
    await again.applyServer(SyncDelta.fromJson(shared()));
    await again.record('cell.set', day2(), offline: true);
    await again.applyServer(SyncDelta.fromJson(shared(first: '#CCCCCC')..['full'] = false));
    expect((await again.load()).cells[p1]![2026]!.get(3, 2)!.color, '#CCCCCC', reason: 'the first recoloured elsewhere: the day waiting here follows it');
  });

  test('lot 2: the rhythm\'s subject lands, changes, goes out in the copy, and is emptied with its legend, here or elsewhere', () async {
    final s = await memory();
    await s.applyServer(SyncDelta.fromJson(cycleJson(page: {'rhythmLegendId': l2})));
    expect((await s.load()).pages.single.rhythmLegendId, l2);
    await s.record('page.settings', {'id': p1, 'rhythmLegendId': l1}, offline: false);
    expect((await s.load()).pages.single.rhythmLegendId, l1);
    await s.record('page.settings', {'id': p1, 'rhythmLegendId': null}, offline: false);
    expect((await s.load()).pages.single.rhythmLegendId, isNull);
    expect((await s.pending()).single.data, {'id': p1, 'rhythmLegendId': null}, reason: 'two not sent become one, a null kept');
    await s.record('page.settings', {'id': p1, 'rhythmLegendId': l2}, offline: false);
    expect(((await s.exportCopy()).body['pages'] as List).single['rhythmLegendId'], l2, reason: 'in the copy');
    await s.record('legend.delete', {'id': l2}, offline: false);
    expect((await s.load()).pages.single.rhythmLegendId, isNull, reason: 'its legend gone here');

    final other = await memory();
    await other.applyServer(SyncDelta.fromJson(cycleJson(page: {'rhythmLegendId': l2})));
    await other.applyServer(SyncDelta.fromJson(cycleJson(page: {'rhythmLegendId': l2})
      ..['full'] = false
      ..['legends'] = [(cycleJson()['legends'] as List).first]
      ..['deletions'] = [{'kind': 'legend', 'key': l2, 'rev': 20, 'pageId': p1}]));
    expect((await other.load()).pages.single.rhythmLegendId, isNull, reason: 'its legend deleted elsewhere');
  });

  test('lot 2, after the review: a subject queued is never sent before the legend it names (it moves to the end of the queue)', () async {
    final s = await memory();
    await s.applyServer(SyncDelta.fromJson(cycleJson()));
    await s.record('page.settings', {'id': p1, 'reminder': 'morning'}, offline: true);
    await s.record('legend.create', {'id': 'l-new', 'pageId': p1, 'color': '#123456', 'label': 'Traces'}, offline: true);
    await s.record('page.settings', {'id': p1, 'rhythmLegendId': 'l-new'}, offline: true);
    final queued = await s.pending();
    expect(queued.map((m) => m.kind), ['legend.create', 'page.settings']);
    expect(queued.last.data, {'id': p1, 'reminder': 'morning', 'rhythmLegendId': 'l-new'});
  });
}
