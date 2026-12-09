import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dian_dian/data/change_sink.dart';
import 'package:dian_dian/data/copy_rekey.dart';
import 'package:dian_dian/data/local_store.dart';
import 'package:dian_dian/data/network_gate.dart';
import 'package:dian_dian/data/tracker_lock.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/sync_service.dart';
import 'package:dian_dian/services/widget_gestures.dart';

import 'helpers.dart';
import 'sync_fakes.dart';
import 'widget_gestures_test.dart' show MapBridge;

Map<String, dynamic> snapshot({String userId = 'u1', int year = 2026, bool? activated}) => {
      'v': 1,
      'userId': userId,
      'year': year,
      'savedAt': '',
      'data': {
        'year': year,
        'activated': ?activated,
        'pages': [pageJson('s', title: 'From 1.4.0')],
        'legends': {'s': [legendJson('ls', 's', '#AAAAAA', 0)]},
        'cells': {'s': [[1, 1, '#AAAAAA']]},
      },
    };

var ids0 = 0;

void main() {
  // No binding on purpose: SyncService is built with observeLifecycle: false.
  // (With the test binding, MockClient-backed futures never resolve under test().)
  setUpAll(sqfliteFfiInit);

  late Directory dir;
  late FakeSyncServer server;
  late FakeNetwork network;
  late FakeWs ws;
  late MemorySnapshots snapshots;
  late MapBridge widgets;
  late PagesProvider pages;
  late CellsProvider cells;
  late LegendsProvider legends;
  late WidgetGestures gestures;
  final services = <SyncService>[];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('dian_sync_');
    server = FakeSyncServer();
    network = FakeNetwork();
    ws = FakeWs();
    snapshots = MemorySnapshots();
    widgets = MapBridge();
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    for (final s in services) {
      await s.clear(keepCopy: true);
      s.dispose();
    }
    services.clear();
    SettingsSink.sink = null;
    dir.deleteSync(recursive: true);
  });

  /// A fresh app (new providers) over the same phone (same files).
  SyncService build() {
    pages = PagesProvider(audio: AudioService.silent());
    cells = CellsProvider(audio: AudioService.silent());
    legends = LegendsProvider(audio: AudioService.silent());
    final sync = SyncService(
      api: ApiService.custom(client: server.client, tokens: FakeTokens()),
      pages: pages,
      cells: cells,
      legends: legends,
      ws: ws,
      snapshots: snapshots,
      observeLifecycle: false,
      databaseFactory: databaseFactoryFfiNoIsolate,
      databaseDir: dir.path,
      network: network,
      gestures: gestures = WidgetGestures(bridge: widgets, track: (name, {DateTime? day}) async => true),
    );
    services.add(sync);
    return sync;
  }

  Future<SyncService> started({String userId = 'u1'}) async {
    final sync = build();
    await sync.start(userId: userId, year: 2026);
    await sync.firstSync;
    return sync;
  }

  /// Lets the engine's cycle and the reload it triggers finish.
  Future<void> settle(SyncService sync) async {
    await sync.engine.value!.idle;
    await Future<void>.delayed(Duration.zero);
    await sync.firstSync;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  test('the copy of an account as the server receives it: the open session\'s, a closed one\'s, none (chantier 9, lot 5)', () async {
    server
      ..addPage('a', title: 'Sport')
      ..addCell('a', 2026, 1, 1, '#AAAAAA');
    final sync = await started();
    final open = await sync.copyFor('u1');
    expect((open!.body['pages'] as List).map((p) => (p as Map)['title']), ['Sport']);
    expect(await sync.copyFor('never-here'), isNull, reason: 'no copy of that account on the phone');
    await sync.clear(keepCopy: true);
    final hidden = await sync.copyFor('u1');
    expect(((hidden!.body['pages'] as List).single as Map)['cells'], hasLength(1), reason: 'a closed session\'s copy is read from its file');
  });

  test('a copy that never held the whole account is not one to send back', () async {
    final sync = build();
    server.offline = true;
    await sync.start(userId: 'u1', year: 2026);
    await sync.firstSync;
    expect(await sync.copyFor('u1'), isNull, reason: 'nothing but what a first sync never brought');
  });

  test('once the server made the account again from the copy, the phone starts again from it: full copy asked, nothing lost on screen', () async {
    server
      ..addPage('a', title: 'Sport')
      ..addCell('a', 2026, 1, 1, '#AAAAAA');
    final sync = await started();
    final sent = await sync.copyFor('u1');
    final pullsBefore = server.pulls;
    await sync.copyReturned('u1', sent!.upTo, made: true);
    await settle(sync);
    expect(server.pulls, greaterThan(pullsBefore), reason: 'it reads the account as the server now has it');
    expect(pages.pages.map((p) => p.title), ['Sport']);
  });

  // Review of lot 5, C2: the account was already back on the server, made
  // of another copy than this one — the server took nothing of it.
  test('the account already came back from another copy: what this phone had queued, and what the account lacks, stay on the phone and are sent', () async {
    server
      ..addPage('a', title: 'Sport')
      ..addCell('a', 2026, 1, 1, '#AAAAAA')
      ..addCell('a', 2026, 1, 2, '#AAAAAA');
    final sync = await started();
    server.offline = true; // gestures made without the server
    cells.setContext(pageId: 'a', year: 2026);
    await cells.setCell(1, 3, '#BBBBBB');
    await cells.setCell(1, 4, '#BBBBBB');
    await cells.setCell(1, 5, '#BBBBBB');
    final sent = await sync.copyFor('u1');
    // The account as the other copy made it: the tracker, and its first day only.
    server.cells['a']!.removeWhere((c) => c[2] == 2);
    server.offline = false;
    await sync.copyReturned('u1', sent!.upTo, made: false);
    await settle(sync);
    await settle(sync);
    expect([for (final d in [1, 2, 3, 4, 5]) cells.cellsFor('a', 2026)!.get(1, d)?.color], ['#AAAAAA', '#AAAAAA', '#BBBBBB', '#BBBBBB', '#BBBBBB'],
        reason: 'nothing left the phone');
    final days = {for (final c in server.cells['a']!) c[2]};
    expect(days, {1, 2, 3, 4, 5}, reason: 'and the account has it all now');
  });

  test('an account made from a copy keeps its original\'s copy on the phone, hidden: never « another account\'s » to erase (lot 5)', () async {
    server
      ..addPage('a', title: 'Sport')
      ..addCell('a', 2026, 1, 1, '#AAAAAA');
    final sync = await started(userId: 'origin');
    final sent = await sync.copyFor('origin');
    await sync.clear(keepCopy: true);
    final ids = CopyIds.empty()..cover(sent!.body, () => 'new-${ids0++}');
    final at = await sync.cloneAs(source: 'origin', newUserId: 'provisional', ids: ids, upTo: sent.upTo, keepOrigin: true);
    expect(at, isNotNull, reason: 'when the copy last heard the server');
    // A stranger's copy is still one; the original's is not.
    final stranger = await started(userId: 'stranger');
    await stranger.clear(keepCopy: true);
    final again = build();
    expect((await again.copiesOfOtherAccounts('provisional')).keys, ['stranger']);
    expect((await again.copiesOfOtherAccounts('stranger')).keys, unorderedEquals(['origin', 'provisional']));
  });

  test('a copy read while its session is starting stays open for the session (review of lot 5, I4)', () async {
    server
      ..addPage('a', title: 'Sport')
      ..addCell('a', 2026, 1, 1, '#AAAAAA');
    final first = await started(userId: 'o');
    await first.clear(keepCopy: true); // the copy is on the phone
    final sync = build();
    // The session says whose it is before its copy is open: a reader then opens the same file.
    final starting = sync.start(userId: 'o', year: 2026);
    final read = sync.copyFor('o');
    final origin = sync.originOf('o');
    await Future.wait([starting, read, origin]);
    await sync.firstSync;
    cells.setContext(pageId: 'a', year: 2026);
    await cells.setCell(1, 2, '#BBBBBB');
    await settle(sync);
    expect(cells.cellsFor('a', 2026)!.get(1, 2)?.color, '#BBBBBB');
    expect(await sync.lastSyncAt(), isNotNull);
  });

  // Found on the simulator (lot 5, task 11): the app is open on the copy
  // while the server makes an account of it. Cloning that copy must not
  // close it under the session that shows it.
  test('an account is made of the copy the app is open on: the session goes on, then leaves it without an error; the original\'s copy stays, hidden', () async {
    server
      ..addPage('a', title: 'Sport')
      ..addCell('a', 2026, 1, 1, '#AAAAAA');
    final sync = await started(userId: 'origin');
    final sent = await sync.copyFor('origin');
    final ids = CopyIds.empty()..cover(sent!.body, () => 'new-${ids0++}');
    await sync.cloneAs(source: 'origin', newUserId: 'provisional', ids: ids, upTo: sent.upTo, keepOrigin: true);
    expect(await sync.lastSyncAt(), isNotNull, reason: 'the copy on screen is still open');
    expect(await sync.clear(keepCopy: true), 0, reason: 'the session changes account: nothing waits, nothing throws');
    expect(await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: dir.path), unorderedEquals(['origin', 'provisional']));
    expect(await build().originOf('provisional'), 'origin');
  });

  test('…and a copy that became the account itself (its original is gone) leaves the phone with the session that showed it', () async {
    server
      ..addPage('a', title: 'Sport')
      ..addCell('a', 2026, 1, 1, '#AAAAAA');
    final sync = await started(userId: 'origin');
    final sent = await sync.copyFor('origin');
    final ids = CopyIds.empty()..cover(sent!.body, () => 'new-${ids0++}');
    await sync.cloneAs(source: 'origin', newUserId: 'fresh', ids: ids, upTo: sent.upTo, keepOrigin: false);
    expect(await sync.lastSyncAt(), isNotNull, reason: 'the copy on screen is still open');
    expect(await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: dir.path), unorderedEquals(['origin', 'fresh']));
    await sync.clear(keepCopy: true);
    expect(await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: dir.path), ['fresh'], reason: 'the old copy became this account: gone');
    final again = build();
    await again.start(userId: 'fresh', year: 2026);
    expect(pages.pages.map((p) => p.title), ['Sport'], reason: 'the new copy shows at once');
  });

  test('deleting the data of an account made from a copy erases its original\'s copy too (case 65: « de cet appareil »)', () async {
    server.addPage('a', title: 'Sport');
    final first = await started(userId: 'origin');
    final sent = await first.copyFor('origin');
    await first.clear(keepCopy: true);
    final ids = CopyIds.empty()..cover(sent!.body, () => 'new-${ids0++}');
    await first.cloneAs(source: 'origin', newUserId: 'provisional', ids: ids, upTo: sent.upTo, keepOrigin: true);
    final sync = build();
    await sync.start(userId: 'provisional', year: 2026);
    await sync.clear(); // the account was deleted
    expect(await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: dir.path), isEmpty);
  });

  test('its original is gone: the account is no copy of anything any more, and that copy leaves the phone', () async {
    server.addPage('a', title: 'Sport');
    final first = await started(userId: 'origin');
    final sent = await first.copyFor('origin');
    await first.clear(keepCopy: true);
    final ids = CopyIds.empty()..cover(sent!.body, () => 'new-${ids0++}');
    await first.cloneAs(source: 'origin', newUserId: 'provisional', ids: ids, upTo: sent.upTo, keepOrigin: true);
    final sync = build();
    await sync.start(userId: 'provisional', year: 2026);
    expect(await sync.originOf('provisional'), 'origin');
    await sync.dropOrigin('provisional');
    expect([await sync.originOf('provisional'), await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: dir.path)], [null, ['provisional']]);
  });

  group('the return to the original (chantier 9, lot 5, cases 82 and 85)', () {
    /// A phone with the original's copy (one tracker `a`, one day) and the
    /// provisional account made of it, in session; the fake server now is
    /// that account's.
    Future<({SyncService sync, String page})> provisional() async {
      server
        ..addPage('a', title: 'Sport')
        ..addCell('a', 2026, 1, 1, '#AAAAAA');
      final first = await started(userId: 'origin');
      final sent = await first.copyFor('origin');
      await first.clear(keepCopy: true);
      final ids = CopyIds.empty()..cover(sent!.body, () => 'new-${ids0++}');
      await first.cloneAs(source: 'origin', newUserId: 'provisional', ids: ids, upTo: sent.upTo, keepOrigin: true);
      final page = ids.pages['a']!;
      server.pages.clear();
      server.cells.clear();
      server
        ..addPage(page, title: 'Sport')
        ..addCell(page, 2026, 1, 1, '#AAAAAA');
      return (sync: await started(userId: 'provisional'), page: page);
    }

    Future<List<List<Object?>>> queueOf(String userId) async {
      final store = await LocalStore.open(userId, factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      try {
        return [for (final m in await store.pending()) [m.kind, m.data['pageId'], m.data['day'], m.waited]];
      } finally {
        await store.close();
      }
    }

    // Review of lot 5, I6: « nothing to write » is not « cannot write ».
    test('the original\'s copy is not on the phone any more: nothing can be replayed, and it says so', () async {
      final (:sync, :page) = await provisional();
      cells.setContext(pageId: page, year: 2026);
      await cells.setCell(1, 2, '#BBBBBB');
      await settle(sync);
      await LocalStore.deleteFor('origin', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      expect(await sync.replayOntoOrigin(), isNull);
    });

    test('what was done since the copy is written on the original\'s copy, as gestures that waited — once', () async {
      final (:sync, :page) = await provisional();
      cells.setContext(pageId: page, year: 2026);
      await cells.setCell(1, 2, '#BBBBBB');
      await settle(sync);
      expect(await sync.replayOntoOrigin(), 1);
      expect(await queueOf('origin'), [
        ['cell.set', 'a', 2, true],
      ], reason: 'under the original\'s ids, to be judged by the offline rule');
      expect(await sync.replayOntoOrigin(), 0, reason: 'an app killed there starts again and writes nothing more');
      expect(await queueOf('origin'), hasLength(1));
    });

    test('what the original\'s copy already had queued is never merged with: the old phone may have sent it since', () async {
      final (:sync, :page) = await provisional();
      // The backup carried a change of that very day, not sent yet when it was made.
      final origin = await LocalStore.open('origin', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      final carried = await origin.record('cell.set', {'pageId': 'a', 'year': 2026, 'month': 1, 'day': 2, 'color': '#CCCCCC', 'comment': null}, offline: true);
      await origin.close();
      cells.setContext(pageId: page, year: 2026);
      await cells.setCell(1, 2, '#BBBBBB');
      await settle(sync);
      expect(await sync.replayOntoOrigin(), 1);
      final after = await LocalStore.open('origin', factory: databaseFactoryFfiNoIsolate, dir: dir.path);
      final queued = await after.pending();
      await after.close();
      expect(queued.map((m) => [m.id == carried.id, m.data['color']]), [[true, '#CCCCCC'], [false, '#BBBBBB']],
          reason: 'two changes, the second with a number of its own: the answer the server kept for the first is not taken for it');
    });

    test('what the provisional account still had queued on a tracker that has an original leaves its queue: it is in the difference', () async {
      final (:sync, :page) = await provisional();
      server.offline = true;
      cells.setContext(pageId: page, year: 2026);
      await cells.setCell(1, 3, '#BBBBBB');
      await settle(sync);
      expect(sync.engine.value!.pendingCount, 1);
      expect(await sync.replayOntoOrigin(), 1);
      await sync.clear(keepCopy: true); // the join ends its session; its copy stays for a moment
      expect(await queueOf('provisional'), isEmpty);
      expect(await queueOf('origin'), [['cell.set', 'a', 3, true]]);
    });

    test('another phone of the provisional account comes back late: what it had queued is written under the original\'s ids — never the tracker made again', () async {
      final (:sync, :page) = await provisional();
      server.offline = true;
      cells.setContext(pageId: page, year: 2026);
      await cells.setCell(1, 4, '#BBBBBB');
      await settle(sync);
      await sync.clear(keepCopy: true); // its session ended: the account went back to its original from another phone
      server.offline = false;
      server.sentMutations.clear();
      server.pages.clear();
      server.cells.clear();
      server
        ..addPage('a', title: 'Sport')
        ..addCell('a', 2026, 1, 1, '#AAAAAA');
      final back = await started(userId: 'origin');
      final told = await back.sendAbsorbed('provisional');
      await settle(back);
      expect(told, isEmpty);
      expect([for (final m in server.sentMutations) [m['kind'], (m['data'] as Map)['pageId'] ?? (m['data'] as Map)['id']]], [
        ['cell.set', 'a'],
      ], reason: 'no tracker created: its day goes to the original\'s tracker');
      expect(pages.pages.map((p) => p.id), ['a']);
    });

    // Review of lot 5, M9: the original itself was absorbed by the account
    // the phone lands on (the other device joined an account that existed).
    // Its trackers are that account's now, under the same ids: the copy's
    // late queue is theirs all the same — never the tracker made again.
    test('…and when the original went into the account landed on: the same, by the accounts absorbed into it', () async {
      final (:sync, :page) = await provisional();
      server.offline = true;
      cells.setContext(pageId: page, year: 2026);
      await cells.setCell(1, 4, '#BBBBBB');
      await settle(sync);
      await sync.clear(keepCopy: true);
      server.offline = false;
      server.sentMutations.clear();
      server.pages.clear();
      server.cells.clear();
      server
        ..addPage('a', title: 'Sport')
        ..addCell('a', 2026, 1, 1, '#AAAAAA');
      final landed = await started(userId: 'account'); // the account that absorbed the original
      final told = await landed.sendAbsorbed('provisional', absorbed: {'origin', 'provisional'});
      await settle(landed);
      expect(told, isEmpty);
      expect([for (final m in server.sentMutations) [m['kind'], (m['data'] as Map)['pageId'] ?? (m['data'] as Map)['id']]], [
        ['cell.set', 'a'],
      ], reason: 'no tracker created: its day goes to the tracker it copies');
    });
  });

  test('a fresh phone shows the full copy after the first sync: every year, legends, activated', () async {
    server
      ..addPage('a', title: 'Sport')
      ..addCell('a', 2024, 3, 3, '#AAAAAA')
      ..addCell('a', 2026, 1, 1, '#AAAAAA');
    server.legends['l1'] = {'id': 'l1', 'pageId': 'a', 'color': '#AAAAAA', 'label': 'Yes', 'position': 0, 'rev': 9, 'editRev': 9};
    final sync = build();
    expect(await sync.start(userId: 'u1', year: 2026), isFalse, reason: 'nothing on the phone yet');
    await sync.firstSync;
    expect(pages.pages.map((p) => p.title), ['Sport']);
    expect(legends.legendsFor('a').single.label, 'Yes');
    expect(cells.cellsFor('a', 2024)!.get(3, 3)?.color, '#AAAAAA');
    expect(cells.cellsFor('a', 2026)!.get(1, 1)?.color, '#AAAAAA');
    expect(sync.activated, isTrue);
  });

  test('the copy stays on the phone between launches and shows offline, before any network', () async {
    server
      ..addPage('a', title: 'Sport')
      ..addCell('a', 2026, 1, 1, '#AAAAAA');
    final first = await started();
    await first.clear(keepCopy: true);
    server.offline = true;
    final sync = build();
    expect(await sync.start(userId: 'u1', year: 2026), isTrue);
    expect(pages.pages.map((p) => p.title), ['Sport']);
    expect(cells.cellsFor('a', 2026)!.get(1, 1)?.color, '#AAAAAA');
    expect(sync.snapshotActivated, isTrue);
  });

  test('signing out erases the copy; a session the server closed keeps it with its queue (H25)', () async {
    server.addPage('a');
    final first = await started();
    server.offline = true;
    cells.setContext(pageId: 'a', year: 2026);
    await cells.setCell(1, 1, '#AAAAAA');
    await settle(first);
    await first.clear(keepCopy: true);

    final again = build();
    expect(await again.start(userId: 'u1', year: 2026), isTrue);
    expect(again.engine.value!.pendingCount, 1, reason: 'the change made before the session closed is still queued');
    await again.clear();

    final afterSignOut = build();
    expect(await afterSignOut.start(userId: 'u1', year: 2026), isFalse, reason: 'nothing left on the phone');
  });

  // --- chantier 9, lot 3: joining an account -----------------------------------

  test('before « Ce compte existe déjà »: a deletion in its 8 seconds and the queue leave first; offline, not ready', () async {
    server..addPage('a')..addPage('b');
    final sync = await started();
    cells.setContext(pageId: 'a', year: 2026);
    server.offline = true;
    await cells.setCell(1, 1, '#AAAAAA');
    pages.softDeletePage(pages.pages.firstWhere((p) => p.id == 'b'));
    expect(await sync.readyForAccountChange(), isFalse, reason: 'what waits cannot leave: « Connexion impossible, réessayez »');
    server.offline = false;
    expect(await sync.readyForAccountChange(), isTrue);
    expect(server.sentKinds, containsAll(['cell.set', 'page.delete']));
  });

  test('an absorbed account\'s late queue goes under the account that stays; a tracker it did not keep comes back first (H25, lot 3)', () async {
    // The absorbed account's phone: two trackers, a day queued in each, offline.
    server..addPage('kept', title: 'Gardé')..addPage('gone', title: 'Parti')..addCell('gone', 2026, 1, 1, '#AAAAAA');
    final absorbed = await started(userId: 'b');
    server.offline = true;
    cells.setContext(pageId: 'kept', year: 2026);
    await cells.setCell(2, 2, '#BBBBBB');
    cells.setContext(pageId: 'gone', year: 2026);
    await cells.setCell(3, 3, '#BBBBBB');
    await settle(absorbed);
    await absorbed.clear(keepCopy: true); // its session ended: `joined`
    // The join kept one tracker, not the other (it looked empty, or identical).
    server.offline = false;
    server.pages.remove('gone');
    server.cells.remove('gone');
    final staying = await started(userId: 'a');
    server.batches.clear();
    server.sentMutations.clear();

    final outcomes = await staying.sendAbsorbed('b');
    expect(outcomes, isEmpty);
    expect(server.batches.take(2), [['page.create'], ['cell.set', 'cell.set']], reason: 'the tracker not kept, then every day of the copy');
    expect(server.sentMutations.first['data'], {'id': 'gone', 'title': 'Parti', 'legends': []});
    expect(server.sentMutations.where((m) => m['kind'] == 'cell.set').every((m) => m['waited'] == true), isTrue);
    expect(server.batches.last, ['cell.set'], reason: 'then the rest of the queue: the day of the kept tracker');
    expect(server.pages.keys, containsAll(['kept', 'gone']));
    expect(await staying.copiesOfOtherAccounts('a'), isEmpty, reason: 'the copy goes once sent');
  });

  // Open points, 2026-12-08 (choices review, I2): brought back, a tracker keeps
  // what it was made with — its template, settings, colours' settings, its
  // rhythm's subject, its confirmed filling, and a Cycle's consent.
  test('an absorbed account\'s tracker not kept comes back with its settings and its consent (H25)', () async {
    server..addPage('kept', title: 'Gardé')..addPage('gone', title: 'Cycle');
    server.pages['gone']!.addAll({
      'cadence': 'occasional', 'scale': true, 'reminder': 'none', 'template': 'cycle', 'templateForm': 'new', 'estimate': true,
      'fillConfirmedAt': '2026-11-30T09:00:00.000Z', 'rhythmLegendId': 'lh', 'healthConsentAt': '2026-11-30T08:15:00.000Z',
    });
    server.legends['lh'] = {'id': 'lh', 'pageId': 'gone', 'color': '#A61E4D', 'label': 'Abondantes', 'position': 0, 'rev': 9, 'editRev': 9,
      'inScale': true, 'nothing': false, 'templateSlot': 0};
    server.legends['ls'] = {'id': 'ls', 'pageId': 'gone', 'color': '#AAAAAA', 'label': 'Spotting', 'position': 1, 'rev': 9, 'editRev': 9,
      'inScale': false, 'nothing': false, 'templateSlot': null};
    final absorbed = await started(userId: 'b');
    server.offline = true;
    cells.setContext(pageId: 'gone', year: 2026);
    await cells.setCell(3, 3, '#A61E4D');
    await settle(absorbed);
    await absorbed.clear(keepCopy: true);
    server.offline = false;
    server.pages.remove('gone');
    server.legends..remove('lh')..remove('ls');
    final staying = await started(userId: 'a');
    server.batches.clear();
    server.sentMutations.clear();

    expect(await staying.sendAbsorbed('b'), isEmpty);
    expect(server.batches.first, ['page.create', 'page.settings'], reason: 'its confirmed filling right after it, which a creation cannot carry');
    expect(server.sentMutations.first['data'], {
      'id': 'gone', 'title': 'Cycle',
      'legends': [
        {'id': 'lh', 'color': '#A61E4D', 'label': 'Abondantes', 'templateSlot': 0},
        {'id': 'ls', 'color': '#AAAAAA', 'label': 'Spotting', 'inScale': false},
      ],
      'cadence': 'occasional', 'scale': true, 'reminder': 'none', 'template': 'cycle', 'templateForm': 'new', 'estimate': true,
      'rhythmLegendId': 'lh', 'healthConsent': true, 'healthConsentAt': '2026-11-30T08:15:00.000Z',
    });
    expect(server.sentMutations[1]['data'], {'id': 'gone', 'fillConfirmed': true});
  });

  test('a tracker the account has, missing from a stale copy: not brought back — its queue goes as it is, nothing dropped (review, I3)', () async {
    // The account that stays has a full copy from before the join; the join then moved a tracker in.
    final staleStart = await started(userId: 'a');
    await staleStart.clear(keepCopy: true);
    server.addPage('moved', title: 'Déplacé');
    final absorbed = await started(userId: 'b');
    server.offline = true;
    cells.setContext(pageId: 'moved', year: 2026);
    await cells.setCell(4, 4, '#BBBBBB');
    await settle(absorbed);
    await absorbed.clear(keepCopy: true);
    // The first read of this session fails: the copy does not know the tracker moved in.
    final staying = build();
    await staying.start(userId: 'a', year: 2026);
    await staying.firstSync;
    server.offline = false;
    server.batches.clear();
    final outcomes = await staying.sendAbsorbed('b');
    expect(outcomes, isEmpty);
    expect(server.batches, [['page.create'], ['cell.set']], reason: 'already there: no days sent twice, the queued day sent as it is');
  });

  test('a late queue waits for the full copy of the account that stays: nothing sent before', () async {
    server.addPage('kept');
    final absorbed = await started(userId: 'b');
    server.offline = true;
    cells.setContext(pageId: 'kept', year: 2026);
    await cells.setCell(2, 2, '#BBBBBB');
    await settle(absorbed);
    await absorbed.clear(keepCopy: true);
    final staying = build();
    await staying.start(userId: 'a', year: 2026); // offline: no copy yet
    expect(await staying.sendAbsorbed('b'), isNull);
    expect(await staying.copiesOfOtherAccounts('a'), {'b': 1}, reason: 'kept for later');
  });

  test('what happened from another device is told once, at an incremental read (lot 3)', () async {
    server.addPage('a');
    final sync = await started();
    final told = <Map<String, dynamic>>[];
    sync.onNotice = told.add;
    server.notices.add({'kind': 'trackers_added', 'count': 2});
    await sync.revalidate();
    expect(told, [{'kind': 'trackers_added', 'count': 2}]);
  });

  test('signing out while a sync is on its way waits for it before closing the copy', () async {
    server.addPage('a');
    final sync = await started();
    server.hold = Completer<void>();
    cells.setContext(pageId: 'a', year: 2026);
    await cells.setCell(1, 1, '#AAAAAA');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final cleared = sync.clear();
    server.hold!.complete();
    await cleared;
    expect(server.sentKinds, ['cell.set'], reason: 'the send in flight finished');
    expect(pages.pages, isEmpty);
  });

  test('clear tells how many changes were waiting', () async {
    server.addPage('a');
    final sync = await started();
    server.offline = true;
    cells.setContext(pageId: 'a', year: 2026);
    await cells.setCell(1, 1, '#AAAAAA');
    await cells.setCell(1, 2, '#AAAAAA');
    await settle(sync);
    expect(await sync.clear(keepCopy: true), 2);
    expect(await build().clear(), 0, reason: 'no session');
  });

  test('H25: the copy another account left is found with its queue; forgetting it erases it', () async {
    server.addPage('a');
    final closed = await started(userId: 'u1');
    server.offline = true;
    cells.setContext(pageId: 'a', year: 2026);
    await cells.setCell(1, 1, '#AAAAAA');
    await settle(closed);
    await closed.clear(keepCopy: true);

    final other = build();
    expect(await other.copiesOfOtherAccounts('u2'), {'u1': 1});
    expect(await other.copiesOfOtherAccounts('u1'), isEmpty, reason: 'its own copy is not another account\'s');
    await other.forgetCopies(['u1']);
    expect(await other.copiesOfOtherAccounts('u2'), isEmpty);
  });

  test('a gesture that needs the server asks it cheaply: one health check, no sync (minor 5)', () async {
    await started();
    final pulls = server.pulls;
    expect(await NetworkGate.serverReachable!(), isTrue);
    expect(server.healthChecks, 1);
    expect(server.pulls, pulls, reason: 'no sync cycle for that');
    server.offline = true;
    expect(await NetworkGate.serverReachable!(), isFalse);
  });

  test('a change asked to be judged leaves as having waited, even online (minor 12)', () async {
    server.addPage('a');
    final sync = await started();
    await sync.record('page.delete', {'id': 'a'}, judged: true);
    await settle(sync);
    expect(server.waitedKinds, ['page.delete']);
  });

  test('a change made offline stays shown, counts one change, and leaves when the network returns (H1)', () async {
    server.addPage('a');
    final sync = await started();
    server.offline = true;
    cells.setContext(pageId: 'a', year: 2026);
    await cells.setCell(1, 1, '#AAAAAA');
    await settle(sync);
    expect(sync.engine.value!.isOffline, isTrue);
    expect(sync.engine.value!.pendingCount, 1);
    expect(cells.getCell(1, 1)?.color, '#AAAAAA', reason: 'never undone');

    server.offline = false;
    network.comeBack();
    await Future<void>.delayed(Duration.zero);
    await settle(sync);
    expect(server.sentKinds, ['cell.set']);
    expect(sync.engine.value!.pendingCount, 0);
    expect(cells.getCell(1, 1)?.color, '#AAAAAA');
  });

  test('a tracker created offline then one of its days: two changes, sent in that order (H2)', () async {
    final sync = await started();
    server.offline = true;
    final page = await pages.createPage('Sport');
    cells.setContext(pageId: page!.id, year: 2026);
    await cells.setCell(1, 1, '#AAAAAA');
    await settle(sync);
    expect(sync.engine.value!.pendingCount, 2);
    expect(pages.pages.map((p) => p.title), ['Sport']);

    server.offline = false;
    network.comeBack();
    await Future<void>.delayed(Duration.zero);
    await settle(sync);
    expect(server.sentKinds, ['page.create', 'cell.set']);
    expect(server.pages.keys, [page.id], reason: 'the id made by the phone is the server\'s');
  });

  test('an account born on this phone, offline (case 5): its copy is whole and empty at once, a tracker is kept and leaves at the first network', () async {
    server.offline = true;
    final sync = build();
    expect(await sync.start(userId: 'u1', year: 2026, newAccount: true), isFalse);
    await sync.firstSync;
    expect(sync.canWrite, isTrue, reason: 'nothing to wait for: the server has nothing of this account');
    expect(sync.activated, isFalse, reason: 'the first-tracker flow shows');
    final page = await pages.createPage('Sport');
    expect(page, isNotNull);
    await settle(sync);
    expect(sync.engine.value!.pendingCount, 1);

    await sync.clear(keepCopy: true);
    final again = build();
    await again.start(userId: 'u1', year: 2026);
    expect(again.canWrite, isTrue, reason: 'killed before any network: the copy is still whole at the next launch');
    expect(pages.pages.map((p) => p.title), ['Sport']);

    server.offline = false;
    network.comeBack();
    await Future<void>.delayed(Duration.zero);
    await settle(again);
    expect(server.sentKinds, ['page.create']);
  });

  test('a sync message from the server starts a sync', () async {
    final sync = await started();
    final before = server.pulls;
    server.addPage('a', title: 'From the other phone');
    ws.receive('sync', {'rev': server.rev});
    await Future<void>.delayed(Duration.zero);
    await settle(sync);
    expect(server.pulls, before + 1);
    expect(pages.pages.map((p) => p.title), ['From the other phone']);
  });

  test('the old live messages change nothing any more', () async {
    final sync = await started();
    final before = server.pulls;
    ws.receive('cell:updated', {'pageId': 'a', 'year': 2026, 'month': 1, 'day': 1, 'color': '#AAAAAA'});
    await settle(sync);
    expect(server.pulls, before);
    expect(cells.cellsFor('a', 2026), isNull);
  });

  test('H9: Premium lost while away keeps what was made offline (a 4th tracker), and the phone learns it', () async {
    for (final id in ['a', 'b', 'c']) {
      server.addPage(id, position: server.pages.length);
    }
    server.premium = true;
    final told = <bool>[];
    final sync = build()..onPremium = told.add;
    await sync.start(userId: 'u1', year: 2026);
    await sync.firstSync;
    expect(told.last, isTrue);

    server.offline = true;
    await pages.createPage('Fourth');
    await settle(sync);
    server
      ..premium = false
      ..offline = false;
    network.comeBack();
    await Future<void>.delayed(Duration.zero);
    await settle(sync);
    expect(pages.pages.length, 4, reason: 'nothing made offline is lost');
    expect(told.last, isFalse);
    expect(!hasKeepChoice(pages.pages) && pages.pages.length > 3, isTrue, reason: 'the list opens the keep screen');
  });

  test('settings: the copy\'s reach the app, a change goes through the queue', () async {
    server.rev++;
    server.settings['theme'] = {'rev': server.rev, 'value': 'sakura'};
    final applied = <Map<String, Object?>>[];
    final sync = build()..onSettings = applied.add;
    await sync.start(userId: 'u1', year: 2026);
    await sync.firstSync;
    expect(applied.last['theme'], 'sakura');

    await SettingsSink.record('theme', 'night');
    await settle(sync);
    expect(server.sentKinds, ['setting.set']);
    expect(server.settings['theme']!['value'], 'night');
  });

  group('the 1.4.0 snapshot (until the first full copy)', () {
    test('shows pages, legends and the year\'s days of the same account, offline', () async {
      snapshots.data = jsonEncode(snapshot(activated: true));
      server.offline = true;
      final sync = build();
      expect(await sync.start(userId: 'u1', year: 2026), isTrue);
      expect(pages.pages.single.title, 'From 1.4.0');
      expect(legends.legendsFor('s').single.id, 'ls');
      expect(cells.cellsFor('s', 2026)!.get(1, 1)?.color, '#AAAAAA');
      expect(sync.snapshotActivated, isTrue);
      expect(sync.activated, isNull, reason: 'no full copy yet');
    });

    test('of another year: pages only', () async {
      snapshots.data = jsonEncode(snapshot(year: 2025));
      server.offline = true;
      await build().start(userId: 'u1', year: 2026);
      expect(pages.pages.single.id, 's');
      expect(cells.cellsFor('s', 2025), isNull);
    });

    test('of another account, or corrupt: ignored', () async {
      snapshots.data = jsonEncode(snapshot(userId: 'someone-else'));
      server.offline = true;
      final first = build();
      expect(await first.start(userId: 'u1', year: 2026), isFalse);
      await first.clear(keepCopy: true);
      snapshots.data = '{not json';
      expect(await build().start(userId: 'u1', year: 2026), isFalse);
      expect(pages.pages, isEmpty);
    });

    test('without activated but with days (app 1.3.0) counts as activated', () async {
      snapshots.data = jsonEncode(snapshot());
      server.offline = true;
      final sync = build();
      await sync.start(userId: 'u1', year: 2026);
      expect(sync.snapshotActivated, isTrue);
    });

    test('gives way to the full copy, and is deleted then', () async {
      snapshots.data = jsonEncode(snapshot(activated: true));
      server.addPage('a', title: 'Server');
      await started();
      expect(pages.pages.map((p) => p.title), ['Server']);
      await Future<void>.delayed(Duration.zero);
      expect(snapshots.data, isNull);
    });
  });

  // Chantier 12, lot 2: the gestures made on widget 5.
  group('the widgets\' gestures', () {
    /// A gesture on tracker `a`, Jan 2, as widget 5 writes it.
    String gesture({String account = 'u1', String color = '#BBBBBB', String? before}) {
      final id = 'g${ids0++}';
      widgets.store['dd_widget_gesture.$id'] = jsonEncode({
        'id': id, 'account': account, 'tracker': 'a', 'day': '2026-01-02', 'c': color, 'l': null,
        'before': before, 'noted': false, 't': DateTime.now().millisecondsSinceEpoch,
      });
      return id;
    }

    /// What the publisher does once a summary holds the taken gestures:
    /// lets their entries go — only the ones the app has shown.
    Future<void> letGo([String account = 'u1']) => gestures.removeWritten(gestures.shownFor(account));

    /// A first session brought the full copy, then the server closed it.
    Future<void> copyOnPhone() async {
      server.addPage('a');
      final first = await started();
      await first.clear(keepCopy: true);
    }

    test('a session start takes the gestures before its first sync', () async {
      await copyOnPhone();
      gesture();
      final sends = server.sentMutations.length;
      final sync = build();
      await sync.start(userId: 'u1', year: 2026);
      expect(cells.yearsOf('a')[2026]?.get(1, 2)?.color, '#BBBBBB', reason: 'shown with the copy');
      await sync.firstSync;
      final sent = server.sentMutations.skip(sends).toList();
      expect(sent.map((m) => m['kind']), ['cell.set']);
      expect(sent.single['waited'], isTrue);
      await letGo();
      expect(widgets.store, isEmpty);
      expect(sync.engine.value!.returnedSent, 0, reason: 'never counted in « N modifications envoyées »');
    });

    test('a return takes the gestures and shows them', () async {
      await copyOnPhone();
      final sync = await started();
      gesture();
      final sends = server.sentMutations.length;
      sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await sync.gesturesTaken;
      await settle(sync);
      expect(cells.yearsOf('a')[2026]?.get(1, 2)?.color, '#BBBBBB');
      expect(server.sentMutations.skip(sends).map((m) => m['kind']), ['cell.set']);
      await letGo();
      expect(widgets.store, isEmpty);
    });

    test('a taken gesture\'s entry waits for a summary that shows it (final review, I1)', () async {
      await copyOnPhone();
      final sync = await started();
      final id = gesture();
      sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await sync.gesturesTaken;
      await settle(sync);
      expect(cells.yearsOf('a')[2026]?.get(1, 2)?.color, '#BBBBBB');
      expect(widgets.store.keys, ['dd_widget_gesture.$id'], reason: 'the widgets decide a tap from their summary and the entries: it stays');
      expect(gestures.shownFor('u1'), {'dd_widget_gesture.$id'}, reason: 'the copy holding it is shown: the next summary may let it go');
    });

    test('a failure after the drain still shows what it took (final review, M5)', () async {
      await copyOnPhone();
      final sync = await started();
      gesture();
      server.offline = true;
      // The drain reads the entries; the housekeeping after it cannot.
      widgets.entriesFailAt = widgets.entriesCalls + 2;
      sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await sync.gesturesTaken;
      await settle(sync);
      expect(cells.yearsOf('a')[2026]?.get(1, 2)?.color, '#BBBBBB', reason: 'taken into the copy: shown');
    });

    test('a gesture heard while the app runs is taken (Android)', () async {
      await copyOnPhone();
      final sync = await started();
      gesture();
      widgets.arrive();
      await Future<void>.delayed(Duration.zero);
      await sync.gesturesTaken;
      await settle(sync);
      expect(cells.yearsOf('a')[2026]?.get(1, 2)?.color, '#BBBBBB');
      await letGo();
      expect(widgets.store, isEmpty);
    });

    test('a day changed since the widget showed it is told, not sent', () async {
      await copyOnPhone();
      gesture(before: '#123456');
      final sends = server.sentMutations.length;
      final sync = build();
      await sync.start(userId: 'u1', year: 2026);
      await sync.firstSync;
      expect(server.sentMutations.skip(sends), isEmpty);
      expect(sync.engine.value!.hasOutcomes, isTrue);
      await letGo();
      expect(widgets.store, isEmpty);
    });

    test('without a full copy the gestures wait', () async {
      server.offline = true;
      gesture();
      final sync = build();
      await sync.start(userId: 'u1', year: 2026);
      await sync.firstSync;
      sync.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await sync.gesturesTaken;
      expect(widgets.store, hasLength(1));
    });

    test('once the whole copy arrives, the gestures that waited are taken', () async {
      server.offline = true;
      gesture();
      final sync = build();
      await sync.start(userId: 'u1', year: 2026);
      await sync.firstSync;
      server
        ..offline = false
        ..addPage('a');
      await sync.revalidate();
      await settle(sync);
      await sync.gesturesTaken;
      await settle(sync);
      expect(cells.yearsOf('a')[2026]?.get(1, 2)?.color, '#BBBBBB');
      await letGo();
      expect(widgets.store, isEmpty);
      expect(server.sentMutations.map((m) => m['kind']), ['cell.set']);
    });

    test('a drain drops the gestures of an account with no copy on the phone', () async {
      await copyOnPhone();
      gesture(account: 'gone');
      final kept = gesture(account: 'u2');
      final other = build();
      await other.start(userId: 'u2', year: 2026, newAccount: true);
      await other.firstSync;
      await letGo('u2');
      expect(widgets.store.keys, isNot(contains('dd_widget_gesture.$kept')), reason: 'u2\'s own, taken (its tracker is gone: told)');
      expect(widgets.store, isEmpty, reason: '« gone » has no copy here');
    });

    test('copies of other accounts count their gestures', () async {
      await copyOnPhone();
      gesture();
      gesture();
      final other = build();
      expect(await other.copiesOfOtherAccounts('u2'), {'u1': 2});
    });

    test('forgetting a copy forgets its gestures', () async {
      await copyOnPhone();
      gesture();
      final u3 = gesture(account: 'u3');
      final other = build();
      await other.forgetCopies(['u1']);
      expect(widgets.store.keys, ['dd_widget_gesture.$u3'], reason: 'u1\'s go with its copy, the others stay');
    });

    test('a sign-out forgets the account\'s gestures', () async {
      await copyOnPhone();
      final sync = await started();
      gesture();
      await sync.clear();
      expect(widgets.store, isEmpty);
    });
  });
}
