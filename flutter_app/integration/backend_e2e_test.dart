// End-to-end: the REAL Flutter data layer (ApiService + providers +
// SyncService, the copy on the phone and its queue) against a RUNNING local
// backend on http://localhost:3001.
//
// Not under test/ on purpose — `flutter test` must stay hermetic. Run with:
//   cd flutter_app && flutter test integration/backend_e2e_test.dart
//
// Creates a throwaway invisible account the way the app does (« Continuer
// sans compte », chantier 9; no account is created by address and password
// since lot 2), drives two phones (two copies) through real HTTP, and
// deletes the account at the end.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import 'package:dian_dian/data/connectivity.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/snapshot_store.dart';
import 'package:dian_dian/services/sync_service.dart';
import 'package:dian_dian/services/key_store.dart';
import 'package:dian_dian/services/keychain_keys.dart';
import 'package:dian_dian/services/token_store.dart';
import 'package:dian_dian/services/ws_service.dart';

/// The phone's key store, in memory: one invisible account.
class MemoryKeys implements KeyStore {
  final keys = <String, String>{};
  final created = <String>{};
  @override
  Future<List<KeyEntry>> keysOnPhone() async => [for (final e in keys.entries) KeyEntry(userId: e.key, key: e.value, device: true, synced: false)];
  @override
  Future<void> writeSynced(String userId, String key) async {}
  @override
  Future<void> dropSynced(String userId) async {}
  @override
  Future<String?> invisibleKey(String userId) async => keys[userId];
  @override
  Future<void> setInvisibleKey(String userId, String key) async => keys[userId] = key;
  @override
  Future<void> forgetAccount(String userId) async {
    keys.remove(userId);
    created.remove(userId);
  }

  @override
  Future<bool> invisibleCreated(String userId) async => created.contains(userId);
  @override
  Future<void> markInvisibleCreated(String userId) async => created.add(userId);
  @override
  Future<bool> deletionAsked(String userId) async => false;
  @override
  Future<void> markDeletionAsked(String userId) async {}
}

class MemoryTokens implements TokenStore {
  String? refresh;
  String? userId;
  @override
  Future<String?> getRefreshToken() async => refresh;
  @override
  Future<void> setRefreshToken(String token) async => refresh = token;
  @override
  Future<void> deleteRefreshToken() async => refresh = null;
  @override
  Future<String?> getUserId() async => userId;
  @override
  Future<void> setUserId(String id) async => userId = id;
  @override
  Future<void> deleteUserId() async => userId = null;
}

class MemorySnapshots implements SnapshotStore {
  String? data;
  @override
  Future<String?> read() async => data;
  @override
  Future<void> delete() async => data = null;
}

class QuietNetwork implements NetworkWatcher {
  @override
  Stream<void> get onChange => const Stream.empty();
}

/// One phone: its providers and its copy.
class Phone {
  Phone(ApiService api, String dir)
      : pages = PagesProvider(audio: AudioService.silent()),
        cells = CellsProvider(audio: AudioService.silent()),
        legends = LegendsProvider(audio: AudioService.silent()) {
    sync = SyncService(
      api: api,
      pages: pages,
      cells: cells,
      legends: legends,
      ws: WsService(),
      snapshots: MemorySnapshots(),
      observeLifecycle: false,
      databaseFactory: databaseFactoryFfiNoIsolate,
      databaseDir: dir,
      network: QuietNetwork(),
    );
  }

  final PagesProvider pages;
  final CellsProvider cells;
  final LegendsProvider legends;
  late final SyncService sync;

  /// Sends the queue, brings back what changed, and waits for the screens.
  Future<void> settle() async {
    await sync.revalidate();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  // Plain test() without the widgets binding: real sockets are allowed.
  setUpAll(sqfliteFfiInit);

  test('real backend: an account → write on the phone → sent → a second phone sees it → and back', () async {
    final dir = Directory.systemTemp.createTempSync('dian_e2e_');
    final userId = const Uuid().v4();
    final random = Random.secure();
    final keys = MemoryKeys()..keys[userId] = base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
    final tokens = MemoryTokens()..userId = userId;
    final api = ApiService.custom(client: _FromItsOwnNetwork(), tokens: tokens, keys: keys);
    final created = await api.tryRestoreSession(); // born at the first network, under the phone's id
    expect(created.outcome, RefreshOutcome.ok);
    expect(tokens.userId, userId);
    final year = DateTime.now().year;

    // A fresh phone: nothing to show, the first sync brings the (empty) account.
    final one = Phone(api, (Directory('${dir.path}/one')..createSync()).path);
    expect(await one.sync.start(userId: userId, year: year), isFalse);
    await one.sync.firstSync;
    expect(one.pages.pages, isEmpty, reason: 'no default tracker since backend 1.2.0');
    expect(one.sync.activated, isFalse);

    // Changes are written on the phone at once, then sent with the queue.
    final first = await one.pages.createPage('First');
    final pageId = first!.id;
    one.cells.setContext(pageId: pageId, year: year);
    one.legends.setPageId(pageId);
    await one.legends.createLegend('#FF0000', 'Red');
    await one.cells.setCell(12, 31, '#FF0000', comment: 'nye');
    await one.cells.setCell(1, 1, '#FF0000');
    final second = await one.pages.createPage('Second');
    await one.pages.reorderPages([second!.id, pageId]);
    expect(one.cells.filledDays, 2);
    await one.settle();
    expect(one.sync.engine.value!.pendingCount, 0, reason: 'everything was accepted');
    expect(one.sync.activated, isTrue);

    // The old routes agree (old clients keep working).
    final legacy = await api.apiFetch('/api/cells/$pageId?year=$year');
    expect(legacy.statusCode, 200);
    expect((jsonDecode(legacy.body) as List).length, 2);

    // A second phone on the same account gets the whole copy.
    final two = Phone(api, (Directory('${dir.path}/two')..createSync()).path);
    await two.sync.start(userId: userId, year: year);
    await two.sync.firstSync;
    expect(two.pages.pages.map((p) => p.id), [second.id, pageId]);
    expect(two.cells.cellsFor(pageId, year)!.get(12, 31)!.comment, 'nye');
    expect(two.legends.legendsFor(pageId).single.label, 'Red');

    // Its change reaches the first phone.
    two.cells.setContext(pageId: pageId, year: year);
    await two.cells.setCell(6, 15, '#FF0000');
    await two.settle();
    await one.settle();
    expect(one.cells.cellsFor(pageId, year)!.get(6, 15)?.color, '#FF0000');

    // A legend's new colour is one change, and recolours its days everywhere.
    two.legends.setPageId(pageId);
    await two.legends.updateLegend(two.legends.legends.single.id, color: '#00FF00');
    await two.settle();
    await one.settle();
    expect(one.legends.legendsFor(pageId).single.color, '#00FF00');
    expect(one.cells.cellsFor(pageId, year)!.get(1, 1)!.color, '#00FF00');

    // Cleanup.
    await one.sync.clear();
    await two.sync.clear();
    final del = await api.apiFetch('/api/auth/account', method: 'DELETE');
    expect(del.statusCode, 200);
    dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 60)));

  // Chantier 9, lot 3. Needs the server's test tokens (OAUTH_TEST_TOKENS=on):
  // Apple stands for itself with `test:apple:<subject>:<email>:<verified>`.
  test('real backend: an invisible account joins an account; its other phone hears it once', () async {
    final dir = Directory.systemTemp.createTempSync('dian_e2e_join_');
    final year = DateTime.now().year;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final appleToken = 'test:apple:e2e-$stamp:e2e-$stamp@example.com:true';

    // The account, on a phone of its own, with a tracker.
    final accountTokens = MemoryTokens();
    final accountApi = ApiService.custom(client: _FromItsOwnNetwork(), tokens: accountTokens, keys: MemoryKeys());
    final signedIn = await accountApi.oauthSignIn(provider: 'apple', identityToken: appleToken);
    final accountId = signedIn['userId'] as String;
    final other = Phone(accountApi, (Directory('${dir.path}/other')..createSync()).path);
    await other.sync.start(userId: accountId, year: year);
    await other.sync.firstSync;
    final sport = await other.pages.createPage('Sport');
    other.cells.setContext(pageId: sport!.id, year: year);
    await other.cells.setCell(1, 1, '#FF0000');
    await other.settle();
    final told = <Map<String, dynamic>>[];
    other.sync.onNotice = told.add;

    // The phone without account, with a tracker of its own.
    final invisibleId = const Uuid().v4();
    final random = Random.secure();
    final keys = MemoryKeys()..keys[invisibleId] = base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
    final tokens = MemoryTokens()..userId = invisibleId;
    final api = ApiService.custom(client: _FromItsOwnNetwork(), tokens: tokens, keys: keys);
    expect((await api.tryRestoreSession()).outcome, RefreshOutcome.ok);
    final phone = Phone(api, (Directory('${dir.path}/phone')..createSync()).path);
    await phone.sync.start(userId: invisibleId, year: year);
    await phone.sync.firstSync;
    final reading = await phone.pages.createPage('Lecture');
    phone.cells.setContext(pageId: reading!.id, year: year);
    await phone.cells.setCell(2, 2, '#00FF00', comment: 'roman');

    // « J'ai déjà un compte » with Apple: the account exists.
    final proof = await api.proveIdentity(provider: 'apple', identityToken: appleToken, requestId: const Uuid().v4());
    expect(proof['exists'], isTrue);
    expect(await phone.sync.readyForAccountChange(), isTrue, reason: 'the queue left first');
    final preview = await api.joinPreview(proof['token'] as String);
    expect([preview['added'], (preview['phone'] as Map)['points'], (preview['account'] as Map)['trackers']], [1, 1, 1]);

    // « Continuer »: the phone lands on the account, from a full read.
    final joined = await api.join(token: proof['token'] as String, requestId: const Uuid().v4());
    expect([joined['userId'], joined['added'], tokens.userId], [accountId, 1, accountId]);
    expect(await api.absorbedAmong([invisibleId]), [invisibleId]);
    await phone.sync.clear(keepCopy: true);
    expect(await phone.sync.copiesOfOtherAccounts(accountId), {invisibleId: 0}, reason: 'nothing left to send');
    await phone.sync.forgetCopies([invisibleId]);
    await phone.sync.start(userId: accountId, year: year);
    await phone.sync.firstSync;
    expect(phone.pages.pages.map((p) => p.title).toSet(), {'Sport', 'Lecture'});
    expect(phone.cells.cellsFor(reading.id, year)!.get(2, 2)!.comment, 'roman');

    // The account's other phone: the tracker, its day, and the notice once.
    await other.settle();
    expect(other.pages.pages.map((p) => p.title).toSet(), {'Sport', 'Lecture'});
    expect(other.cells.cellsFor(reading.id, year)!.get(2, 2)!.color, '#00FF00');
    expect(told, [{'kind': 'trackers_added', 'count': 1}]);
    await other.settle();
    expect(told, hasLength(1), reason: 'said once');

    await phone.sync.clear();
    await other.sync.clear();
    expect((await accountApi.apiFetch('/api/auth/account', method: 'DELETE')).statusCode, 200);
    dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 60)));
}

/// Each run from an address of its own: the server caps invisible accounts
/// per network, and reruns of this test from one machine must not meet it.
class _FromItsOwnNetwork extends http.BaseClient {
  final _inner = http.Client();
  final _net = '10.${Random().nextInt(250)}.${Random().nextInt(250)}.${Random().nextInt(250)}';
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['X-Forwarded-For'] = _net;
    return _inner.send(request);
  }
}
