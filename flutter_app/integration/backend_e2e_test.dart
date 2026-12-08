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
// A test outside test/ (it needs a running backend): the preferences' test
// double is used on purpose.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/connectivity.dart';
import 'package:dian_dian/data/local_store.dart';
import 'package:dian_dian/data/new_tracker.dart';
import 'package:dian_dian/data/tracker_catalogue.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/snapshot_store.dart';
import 'package:dian_dian/services/sync_service.dart';
import 'package:dian_dian/services/key_store.dart';
import 'package:dian_dian/services/restore_key.dart';

import '../test/auth_fakes.dart';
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

  final notes = <String, String>{};
  @override
  Future<String?> restoreNote(String name) async => notes[name];
  @override
  Future<void> setRestoreNote(String name, String? value) async => value == null ? notes.remove(name) : notes[name] = value;
}

/// A phone's restore key, held by a process of the backend's software key
/// (`backend/scripts/restore-key-device.ts`): answers the server verifies.
/// The key is the [state] file — copied, it has followed to the next phone.
class ProcessRestoreKey implements RestoreKeyDevice {
  ProcessRestoreKey(this.state);
  final File state;

  @override
  bool get supported => true;

  Future<String> _run(String verb, [String? request]) async {
    final process = await Process.start('npx', ['tsx', 'scripts/restore-key-device.ts', verb, state.path], workingDirectory: '../backend');
    if (request != null) process.stdin.write(request);
    await process.stdin.close();
    final out = await process.stdout.transform(utf8.decoder).join();
    final err = await process.stderr.transform(utf8.decoder).join();
    if (await process.exitCode != 0) throw RestoreKeyFailure(err.split('\n').first);
    return out;
  }

  @override
  Future<({String response, bool cloud})> create(String requestJson) async => (response: await _run('create', requestJson), cloud: true);

  @override
  Future<String?> get(String requestJson) async {
    final answer = await _run('get', requestJson);
    return answer.isEmpty ? null : answer;
  }

  @override
  Future<void> clear() => _run('clear');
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
    final second = await one.pages.createPage('Second', settings: NewTrackerSettings.custom(Cadence.occasional));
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

    // Its settings (chantier 5): changed on one phone, accepted, read on the other.
    await one.pages.updateSettings(pageId, cadence: Cadence.occasional, reminder: Reminder.none, confirmFill: true);
    await one.legends.updateLegendSettings(one.legends.legendsFor(pageId).single.id, inScale: false);
    await one.settle();
    expect(one.sync.engine.value!.pendingCount, 0, reason: 'the server took both');
    await two.settle();
    final there = two.pages.pages.firstWhere((p) => p.id == pageId);
    expect([there.cadence, there.reminder, there.fillConfirmedAt != null], [Cadence.occasional, Reminder.none, true]);
    expect(two.legends.legendsFor(pageId).single.inScale, isFalse);

    // Made from a template, and one's own: the server takes them whole (chantier 5).
    final cycle = templateById('cycle')!;
    final made = await one.pages.createFirstTracker(
      title: 'Cycle',
      legends: [for (final l in cycle.form(TemplateForm.fresh)) (color: l.color, label: l.label(Language.en))],
      settings: NewTrackerSettings.template(cycle, healthConsent: true), // never without it (open points)
    );
    await one.settle();
    expect(one.sync.engine.value!.pendingCount, 0);
    expect(one.sync.engine.value!.takeOutcomes(), isEmpty, reason: 'nothing refused: the third tracker of a free account');
    await two.settle();
    final cycleThere = two.pages.pages.firstWhere((p) => p.id == made!.page.id);
    expect([cycleThere.template, cycleThere.templateForm, cycleThere.cadence, cycleThere.estimate], ['cycle', TemplateForm.fresh, Cadence.occasional, true]);
    expect(two.legends.legendsFor(cycleThere.id).map((l) => l.templateSlot), [0, 1, 2]);
    // The consent's date is the server's, the same on both phones (open points).
    final consentAt = DateTime.parse(cycleThere.healthConsentAt!);
    expect(DateTime.now().difference(consentAt).inMinutes.abs(), lessThan(5));
    await one.settle();
    expect(one.pages.pages.firstWhere((p) => p.id == made!.page.id).healthConsentAt, cycleThere.healthConsentAt);
    final secondThere = two.pages.pages.firstWhere((p) => p.id == second.id);
    expect([secondThere.cadence, secondThere.reminder], [Cadence.occasional, Reminder.none], reason: 'one\'s own, made with its cadence');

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

  // Chantier 9, lot 5, case 85: a phone restored from a backup has the copy
  // of an invisible account and not its key. The server says that account
  // still exists: a provisional account is made of the copy — the original
  // is never touched, and each goes on apart.
  test('real backend: a copy restored without its key becomes a provisional account, apart from its original', () async {
    SharedPreferences.setMockInitialValues({});
    final dir = Directory.systemTemp.createTempSync('dian_e2e_copy_');
    final year = DateTime.now().year;
    final random = Random.secure();

    // The old phone: an invisible account with a tracker and two days.
    final origin = const Uuid().v4();
    final oldKeys = MemoryKeys()..keys[origin] = base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
    final oldApi = ApiService.custom(client: _FromItsOwnNetwork(), tokens: MemoryTokens()..userId = origin, keys: oldKeys);
    expect((await oldApi.tryRestoreSession()).outcome, RefreshOutcome.ok);
    final oldDir = (Directory('${dir.path}/old')..createSync()).path;
    final old = Phone(oldApi, oldDir);
    await old.sync.start(userId: origin, year: year);
    await old.sync.firstSync;
    final sport = await old.pages.createPage('Sport');
    old.cells.setContext(pageId: sport!.id, year: year);
    old.legends.setPageId(sport.id);
    await old.legends.createLegend('#FF0000', 'Oui');
    await old.cells.setCell(1, 1, '#FF0000');
    await old.cells.setCell(1, 2, '#FF0000', comment: 'avant la sauvegarde');
    await old.settle();

    // The new phone: the backup brought the copy and the mark of its account — not the secure storage.
    final newDir = (Directory('${dir.path}/new')..createSync()).path;
    File('$oldDir/dian_$origin.db').copySync('$newDir/dian_$origin.db');
    SharedPreferences.setMockInitialValues({'current_account': origin});
    final storage = FakeStorage();
    final api = ApiService.custom(client: _FromItsOwnNetwork(), tokens: storage, keys: storage);
    final phone = Phone(api, newDir); // the copies are its own: it gives the one to send, and makes the new one
    final auth = AuthProvider.custom(api: api, ws: WsService(), storage: storage, copiesOnPhone: () async => (await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: newDir)).toSet());
    for (var i = 0; i < 100 && (auth.isLoading || auth.copyOnly); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect([auth.isAuthenticated, auth.copyOnly, auth.userId != origin, auth.isInvisible], [true, false, true, true]);
    final provisional = auth.userId!;
    expect(auth.takeCopyNotice()?.at, isNotNull, reason: '« à jour au … », said once');
    expect(await phone.sync.originOf(provisional), origin, reason: 'it remembers the account its copy came from');
    expect(await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: newDir), unorderedEquals([origin, provisional]));

    // The provisional account holds the same trackers, under ids of its own; the server says what it is.
    await phone.sync.start(userId: provisional, year: year);
    await phone.sync.firstSync;
    expect(phone.pages.pages.map((p) => p.title), ['Sport']);
    final copied = phone.pages.pages.single.id;
    expect(copied, isNot(sport.id));
    expect(phone.cells.cellsFor(copied, year)!.get(1, 2)!.comment, 'avant la sauvegarde');
    expect(phone.legends.legendsFor(copied).single.label, 'Oui');
    final me = jsonDecode((await api.apiFetch('/api/auth/me')).body) as Map<String, dynamic>;
    expect([me['kind'], me['copyOf']], ['invisible', origin]);
    expect(phone.sync.engine.value!.pendingCount, 0);

    // Each goes on apart: what the new phone colours is not on the old one, and the reverse.
    phone.cells.setContext(pageId: copied, year: year);
    await phone.cells.setCell(1, 3, '#FF0000');
    await phone.settle();
    await old.cells.setCell(1, 4, '#FF0000');
    await old.settle();
    await phone.settle();
    expect([old.cells.cellsFor(sport.id, year)!.get(1, 3), phone.cells.cellsFor(copied, year)!.get(1, 4)], [null, null]);
    expect(phone.cells.cellsFor(copied, year)!.get(1, 3)?.color, '#FF0000');

    // Cleanup: both accounts.
    await old.sync.clear();
    await phone.sync.clear();
    expect((await api.apiFetch('/api/auth/account', method: 'DELETE')).statusCode, 200);
    expect((await oldApi.apiFetch('/api/auth/account', method: 'DELETE')).statusCode, 200);
    dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 60)));

  // Chantier 9, lot 5, cases 82 and 85: the key of the original arrives
  // after all (the keychain finished copying it). The provisional account
  // returns to its original: what was done on it since the backup is
  // replayed there as changes that waited — the original wins where it
  // changed meanwhile, and it is told — and no tracker is doubled.
  test('real backend: a provisional account, changed on both sides, returns to its original by the key — no double, the conflict told', () async {
    SharedPreferences.setMockInitialValues({});
    final dir = Directory.systemTemp.createTempSync('dian_e2e_return_');
    final year = DateTime.now().year;
    final random = Random.secure();

    // The old phone: the original, a tracker with two days.
    final origin = const Uuid().v4();
    final originKey = base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
    final oldApi = ApiService.custom(client: _FromItsOwnNetwork(), tokens: MemoryTokens()..userId = origin, keys: MemoryKeys()..keys[origin] = originKey);
    expect((await oldApi.tryRestoreSession()).outcome, RefreshOutcome.ok);
    final oldDir = (Directory('${dir.path}/old')..createSync()).path;
    final old = Phone(oldApi, oldDir);
    await old.sync.start(userId: origin, year: year);
    await old.sync.firstSync;
    final sport = (await old.pages.createPage('Sport'))!.id;
    old.cells.setContext(pageId: sport, year: year);
    await old.cells.setCell(1, 1, '#FF0000');
    await old.cells.setCell(1, 2, '#FF0000', comment: 'avant la sauvegarde');
    await old.settle();

    // The new phone, restored without the key: a provisional account.
    final newDir = (Directory('${dir.path}/new')..createSync()).path;
    File('$oldDir/dian_$origin.db').copySync('$newDir/dian_$origin.db');
    SharedPreferences.setMockInitialValues({'current_account': origin});
    final storage = FakeStorage();
    final api = ApiService.custom(client: _FromItsOwnNetwork(), tokens: storage, keys: storage);
    final phone = Phone(api, newDir);
    Future<Set<String>> copies() async => (await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: newDir)).toSet();
    final auth = AuthProvider.custom(api: api, ws: WsService(), storage: storage, copiesOnPhone: copies);
    for (var i = 0; i < 100 && (auth.isLoading || auth.copyOnly); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    final provisional = auth.userId!;
    expect(provisional, isNot(origin));
    await phone.sync.start(userId: provisional, year: year);
    await phone.sync.firstSync;
    final copied = phone.pages.pages.single.id;

    // Both go on apart. The new phone: a day changed, a day added, a tracker of its own.
    phone.cells.setContext(pageId: copied, year: year);
    await phone.cells.setCell(1, 2, '#00FF00', comment: 'changé sur le nouveau');
    await phone.cells.setCell(1, 3, '#FF0000');
    final fresh = (await phone.pages.createPage('Nouveau'))!.id;
    phone.cells.setContext(pageId: fresh, year: year);
    await phone.cells.setCell(2, 1, '#FF0000');
    await phone.settle();
    // The old phone: the same day changed too, and another one added.
    await old.cells.setCell(1, 2, '#0000FF', comment: "changé sur l'ancien");
    await old.cells.setCell(1, 4, '#FF0000');
    await old.settle();

    // The key arrives (the keychain copied it): offered once, never entered.
    storage.values['synced:$origin'] = originKey;
    await auth.onForeground();
    final found = await auth.newlyFound();
    expect([found?.accountId, found?.trackers, auth.userId], [origin, 1, provisional]);
    final preview = await auth.keysPreview(found!, copy: true);
    expect([preview['replayed'], preview['added'], preview['identical']], [1, 1, 0], reason: 'its copy of Sport is replayed, its own tracker added');

    // « Continuer »: the queue leaves, what was done since is written on the original's copy, then the join.
    expect(await phone.sync.readyForAccountChange(), isTrue);
    expect(await phone.sync.replayOntoOrigin(), 2, reason: 'the day changed and the day added');
    final landing = await auth.keysJoin(found, requestId: const Uuid().v4(), copy: true);
    expect([landing.added, auth.userId, auth.isInvisible], [1, origin, true]);

    // The app lands on the original with its copy (what the shell does on a change of account).
    await phone.sync.clear(keepCopy: true);
    final others = await phone.sync.copiesOfOtherAccounts(origin);
    expect([others.keys.toList(), await auth.absorbedAmong(others.keys)], [[provisional], [provisional]]);
    await phone.sync.forgetCopies([provisional]);
    await phone.sync.start(userId: origin, year: year);
    await phone.sync.firstSync;
    await phone.settle();

    // No tracker doubled; the day added came through; the day both changed is the original's, and it is told.
    expect(phone.pages.pages.map((p) => p.title), ['Sport', 'Nouveau']);
    expect(phone.pages.pages.first.id, sport, reason: 'the original\'s tracker, not a second one');
    final days = phone.cells.cellsFor(sport, year)!;
    expect([days.get(1, 1)?.color, days.get(1, 3)?.color, days.get(1, 4)?.color], ['#FF0000', '#FF0000', '#FF0000']);
    expect([days.get(1, 2)?.color, days.get(1, 2)?.comment], ['#0000FF', "changé sur l'ancien"], reason: 'changed on the original meanwhile: the original wins');
    final told = phone.sync.engine.value!.takeOutcomes();
    expect(told.map((o) => [o.kind, o.status, o.data['day'], o.pageTitle]), [['cell.set', 'changed', 2, 'Sport']]);
    expect(phone.cells.cellsFor(fresh, year)!.get(2, 1)?.color, '#FF0000', reason: 'its own tracker joined the account with its days');
    expect(phone.sync.engine.value!.pendingCount, 0);

    // The old phone sees it all, and the key of the account that went now opens the one that stays.
    await old.settle();
    expect(old.pages.pages.map((p) => p.title), ['Sport', 'Nouveau']);
    expect(old.cells.cellsFor(sport, year)!.get(1, 3)?.color, '#FF0000');
    expect(await copies(), {origin}, reason: 'one account, one copy');
    expect([storage.values['user'], storage.values['key:$origin'], storage.values['key:$provisional']], [origin, originKey, null]);

    await old.sync.clear();
    await phone.sync.clear();
    expect((await api.apiFetch('/api/auth/account', method: 'DELETE')).statusCode, 200);
    dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 90)));

  // Review of lot 5, C4: the answer to the copy sent is lost — the account
  // was made — and before the copy goes again a tracker is created on the
  // phone. That tracker reaches the account by its queue, never by a body
  // the server took: it must have one id on every side, or the return to
  // the original would bring it twice.
  test('real backend: the copy\'s answer lost, a tracker made before it goes again, then the return by the key — that tracker once', () async {
    SharedPreferences.setMockInitialValues({});
    final dir = Directory.systemTemp.createTempSync('dian_e2e_lost_');
    final year = DateTime.now().year;
    final random = Random.secure();

    final origin = const Uuid().v4();
    final originKey = base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
    final oldApi = ApiService.custom(client: _FromItsOwnNetwork(), tokens: MemoryTokens()..userId = origin, keys: MemoryKeys()..keys[origin] = originKey);
    expect((await oldApi.tryRestoreSession()).outcome, RefreshOutcome.ok);
    final oldDir = (Directory('${dir.path}/old')..createSync()).path;
    final old = Phone(oldApi, oldDir);
    await old.sync.start(userId: origin, year: year);
    await old.sync.firstSync;
    final sport = (await old.pages.createPage('Sport'))!.id;
    old.cells.setContext(pageId: sport, year: year);
    await old.cells.setCell(1, 1, '#FF0000');
    await old.settle();

    // The new phone, restored without the key. Its copy leaves; the answer never comes.
    final newDir = (Directory('${dir.path}/new')..createSync()).path;
    File('$oldDir/dian_$origin.db').copySync('$newDir/dian_$origin.db');
    SharedPreferences.setMockInitialValues({'current_account': origin});
    final storage = FakeStorage();
    final network = _LosesTheFirstCopyAnswer();
    final api = ApiService.custom(client: network, tokens: storage, keys: storage);
    final phone = Phone(api, newDir);
    Future<Set<String>> copies() async => (await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: newDir)).toSet();
    final auth = AuthProvider.custom(api: api, ws: WsService(), storage: storage, copiesOnPhone: copies);
    for (var i = 0; i < 100 && !network.lost; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect([network.lost, auth.copyOnly, auth.userId], [true, true, origin], reason: 'still on the copy: nothing was heard');

    // Meanwhile, on the copy: a tracker, and a day in it.
    await phone.sync.start(userId: origin, year: year);
    await phone.sync.firstSync;
    final between = (await phone.pages.createPage('Entre deux'))!.id;
    phone.cells.setContext(pageId: between, year: year);
    await phone.cells.setCell(5, 5, '#00FF00');

    // The copy goes again: the account was there already.
    await auth.settleCopy();
    expect([auth.copyOnly, auth.userId != origin], [false, true]);
    final provisional = auth.userId!;
    await phone.sync.clear(keepCopy: true);
    await phone.sync.start(userId: provisional, year: year);
    await phone.sync.firstSync;
    await phone.settle();
    expect(phone.pages.pages.map((p) => p.title), unorderedEquals(['Sport', 'Entre deux']));

    // The key arrives: the account returns to its original.
    storage.values['synced:$origin'] = originKey;
    await auth.onForeground();
    final found = await auth.newlyFound();
    final preview = await auth.keysPreview(found!, copy: true);
    expect(await phone.sync.readyForAccountChange(), isTrue);
    if ((preview['replayed'] as num) > 0) await phone.sync.replayOntoOrigin();
    await auth.keysJoin(found, requestId: const Uuid().v4(), copy: (preview['replayed'] as num) > 0);
    await phone.sync.clear(keepCopy: true);
    await phone.sync.forgetCopies([provisional]);
    await phone.sync.start(userId: origin, year: year);
    await phone.sync.firstSync;
    await phone.settle();
    await phone.settle();

    expect(phone.pages.pages.map((p) => p.title), unorderedEquals(['Sport', 'Entre deux']), reason: 'the tracker made meanwhile is there once');
    final made = phone.pages.pages.firstWhere((p) => p.title == 'Entre deux').id;
    expect(phone.cells.cellsFor(made, year)!.get(5, 5)?.color, '#00FF00');
    expect(phone.sync.engine.value!.takeOutcomes().map((o) => [o.kind, o.status, o.pageTitle]), isEmpty, reason: 'nothing was set aside: nothing to tell');
    expect(phone.sync.engine.value!.pendingCount, 0);
    await old.settle();
    expect(old.pages.pages.map((p) => p.title), unorderedEquals(['Sport', 'Entre deux']), reason: 'on the other phone too');

    await old.sync.clear();
    await phone.sync.clear();
    expect((await api.apiFetch('/api/auth/account', method: 'DELETE')).statusCode, 200);
    dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 90)));

  // Chantier 9, lot 6, case 89: the Android restore key, with a phone's key
  // held by the backend's software key — the app's own code, the real
  // server, real signatures.
  test('real backend: a new Android opens in the account by the restore key; the old phone signs out, and its key opens nothing', () async {
    SharedPreferences.setMockInitialValues({});
    ApiService.device = 'android';
    addTearDown(() => ApiService.device = null);
    final dir = Directory.systemTemp.createTempSync('dian_e2e_restore_');
    final stamp = DateTime.now().microsecondsSinceEpoch;
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 200 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    // The name the app looks for a key under is the one the server makes them with.
    final asked = await http.post(Uri.parse('${ApiService.baseUrl}/api/auth/restore/options'), headers: {'Content-Type': 'application/json'}, body: '{}');
    expect(((jsonDecode(asked.body) as Map)['options'] as Map)['rpId'], RestoreKey.rpId);

    // The old phone signs in; the server says its session has no key; the app makes one.
    final oldKey = File('${dir.path}/old-key.json');
    final oldStorage = FakeStorage();
    final oldApi = ApiService.custom(client: _FromItsOwnNetwork(), tokens: oldStorage, keys: oldStorage, restoreKey: ProcessRestoreKey(oldKey));
    final signedIn = await oldApi.oauthSignIn(provider: 'apple', identityToken: 'test:apple:e2e-restore-$stamp:e2e-restore-$stamp@example.com:true');
    final accountId = signedIn['userId'] as String;
    expect(signedIn['restoreKey'], false);
    await oldApi.keepRestoreKey(signedIn);
    expect(oldKey.existsSync(), isTrue);
    expect((await oldApi.tryRestoreSession()).profile?['restoreKey'], true, reason: 'the server kept its public half');

    // The new phone: Google carried the key, and nothing else is on it.
    final newKey = File('${dir.path}/new-key.json')..writeAsStringSync(oldKey.readAsStringSync());
    final storage = FakeStorage();
    final api = ApiService.custom(client: _FromItsOwnNetwork(), tokens: storage, keys: storage, restoreKey: ProcessRestoreKey(newKey));
    final auth = AuthProvider.custom(api: api, ws: WsService(), storage: storage, copiesOnPhone: () async => {}, restoreBudget: const Duration(seconds: 20));
    await until(() => !auth.isLoading);
    expect([auth.isAuthenticated, auth.userId, auth.kind, auth.email], [true, accountId, 'attached', 'e2e-restore-$stamp@example.com'], reason: 'already in, nothing asked');
    // …and it makes a key of its own, in place of the one that came.
    await until(() => newKey.readAsStringSync() != oldKey.readAsStringSync());
    expect(newKey.readAsStringSync(), isNot(oldKey.readAsStringSync()));
    await until(() => false == (api.accessToken == null)); // the session is there
    await Future<void>.delayed(const Duration(milliseconds: 500)); // the key's public half reaches the server
    expect((await api.tryRestoreSession()).profile?['restoreKey'], true);
    final devices = (jsonDecode((await api.apiFetch('/api/auth/devices')).body) as Map)['devices'] as List;
    expect(devices.map((d) => (d as Map)['device']), ['android', 'android'], reason: 'two sessions: the old phone stays in');
    expect((await oldApi.apiFetch('/api/auth/me')).statusCode, 200);

    // The old phone's key was carried to a third phone too; then the old phone signs out.
    final thirdKey = File('${dir.path}/third-key.json')..writeAsStringSync(oldKey.readAsStringSync());
    await oldApi.logout();
    expect(oldKey.existsSync(), isFalse, reason: 'erased from the phone that signs out');
    final thirdStorage = FakeStorage();
    final thirdApi = ApiService.custom(client: _FromItsOwnNetwork(), tokens: thirdStorage, keys: thirdStorage, restoreKey: ProcessRestoreKey(thirdKey));
    final third = AuthProvider.custom(api: thirdApi, ws: WsService(), storage: thirdStorage, copiesOnPhone: () async => {}, restoreBudget: const Duration(seconds: 20));
    await until(() => !third.isLoading);
    expect([third.isAuthenticated, thirdKey.existsSync()], [false, false], reason: 'a session closed takes its key, even already carried elsewhere — and the dead key goes from the phone');
    expect((await api.apiFetch('/api/auth/me')).statusCode, 200, reason: 'the new phone, which has its own key, is untouched');

    expect((await api.apiFetch('/api/auth/account', method: 'DELETE')).statusCode, 200);
    dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 120)));

  test('real backend: an account without an identity goes on, on its restored copy, by the restore key — what the copy had queued arrives', () async {
    SharedPreferences.setMockInitialValues({});
    ApiService.device = 'android';
    addTearDown(() => ApiService.device = null);
    final dir = Directory.systemTemp.createTempSync('dian_e2e_restore_copy_');
    final year = DateTime.now().year;
    final random = Random.secure();
    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 200 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    // The old phone: an account without an identity, a tracker, a day — and its restore key.
    final origin = const Uuid().v4();
    final originKey = base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
    final oldKey = File('${dir.path}/old-key.json');
    final oldApi = ApiService.custom(
        client: _FromItsOwnNetwork(), tokens: MemoryTokens()..userId = origin, keys: MemoryKeys()..keys[origin] = originKey,
        restoreKey: ProcessRestoreKey(oldKey), restoreInvisible: true);
    final born = await oldApi.tryRestoreSession();
    expect([born.outcome, born.profile?['restoreKey']], [RefreshOutcome.ok, false]);
    await oldApi.keepRestoreKey(born.profile!);
    expect(oldKey.existsSync(), isTrue);
    final oldDir = (Directory('${dir.path}/old')..createSync()).path;
    final old = Phone(oldApi, oldDir);
    await old.sync.start(userId: origin, year: year);
    await old.sync.firstSync;
    final sport = await old.pages.createPage('Sport');
    old.cells.setContext(pageId: sport!.id, year: year);
    await old.cells.setCell(1, 1, '#FF0000');
    await old.settle();

    // The new phone: the backup brought the copy and the mark, Google the restore key — not the
    // account's own key. It starts without a network: open on the copy, nothing decided.
    final newDir = (Directory('${dir.path}/new')..createSync()).path;
    File('$oldDir/dian_$origin.db').copySync('$newDir/dian_$origin.db');
    final newKey = File('${dir.path}/new-key.json')..writeAsStringSync(oldKey.readAsStringSync());
    SharedPreferences.setMockInitialValues({'current_account': origin});
    final storage = FakeStorage();
    final network = _Gate();
    final api = ApiService.custom(client: network, tokens: storage, keys: storage, restoreKey: ProcessRestoreKey(newKey), restoreInvisible: true);
    final phone = Phone(api, newDir);
    final auth = AuthProvider.custom(api: api, ws: WsService(), storage: storage, copiesOnPhone: () async => (await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: newDir)).toSet());
    await until(() => !auth.isLoading);
    expect([auth.isAuthenticated, auth.copyOnly, auth.userId], [true, true, origin]);
    // A day coloured on the copy, before any network: it waits in the copy's queue.
    await phone.sync.start(userId: origin, year: year);
    phone.cells.setContext(pageId: sport.id, year: year);
    await phone.cells.setCell(1, 3, '#FF0000');
    await auth.settleCopy();
    expect(auth.copyOnly, isTrue, reason: 'no network: nothing is made of the copy');

    // The network returns: the key opens the copy's own account. No provisional account, no message.
    network.open = true;
    await auth.settleCopy();
    expect([auth.copyOnly, auth.userId, auth.isInvisible, auth.takeCopyNotice()], [false, origin, true, null]);
    expect(await LocalStore.accountsOnPhone(factory: databaseFactoryFfiNoIsolate, dir: newDir), [origin], reason: 'the same copy goes on: none was made beside it');
    final me = jsonDecode((await api.apiFetch('/api/auth/me')).body) as Map<String, dynamic>;
    expect([me['id'], me['kind'], me['copyOf']], [origin, 'invisible', null], reason: 'the account itself, not one made of its copy');
    // The phone holds a key of its own for the account: it reopens it by itself (principle 4).
    final mine = storage.values['key:$origin'];
    expect(mine, allOf(isNotNull, isNot(originKey)));
    expect((await http.post(Uri.parse('${ApiService.baseUrl}/api/auth/key'), headers: {'Content-Type': 'application/json'}, body: jsonEncode({'id': origin, 'key': mine}))).statusCode, 200);

    // What the copy had queued reaches the account, and nothing is doubled.
    await phone.settle();
    await old.settle();
    expect(old.cells.cellsFor(sport.id, year)!.get(1, 3)?.color, '#FF0000', reason: 'the day coloured on the copy');
    await old.cells.setCell(1, 4, '#FF0000');
    await old.settle();
    await phone.settle();
    expect(phone.cells.cellsFor(sport.id, year)!.get(1, 4)?.color, '#FF0000', reason: 'and the two phones are in one account');
    expect([old.pages.pages.map((p) => p.title), phone.pages.pages.map((p) => p.title)], [['Sport'], ['Sport']]);

    await old.sync.clear();
    await phone.sync.clear();
    expect((await api.apiFetch('/api/auth/account', method: 'DELETE')).statusCode, 200);
    dir.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(seconds: 120)));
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

/// The same, except that the first answer to a copy sent never arrives: the
/// server did make the account.
class _LosesTheFirstCopyAnswer extends _FromItsOwnNetwork {
  bool lost = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await super.send(request);
    if (lost || request.url.path != '/api/auth/copy') return response;
    lost = true;
    await response.stream.drain<void>();
    throw http.ClientException('answer lost');
  }
}

/// A network that can be cut: closed, every request fails as offline.
class _Gate extends _FromItsOwnNetwork {
  bool open = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => open ? super.send(request) : Future.error(http.ClientException('no network'));
}
