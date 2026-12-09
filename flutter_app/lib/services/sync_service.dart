import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../data/change_sink.dart';
import '../data/connectivity.dart';
import '../data/copy_diff.dart';
import '../data/copy_rekey.dart';
import '../data/local_store.dart';
import '../data/mutation.dart';
import '../data/network_gate.dart';
import '../data/sync_engine.dart';
import '../providers/cells_provider.dart';
import '../providers/legends_provider.dart';
import '../models/year_cells.dart';
import '../providers/pages_provider.dart';
import 'api_service.dart';
import 'snapshot_store.dart';
import 'widget_gestures.dart';
import 'ws_service.dart';

/// Owns the session's data (offline sync, chantier 10); the providers own
/// what the screens show.
///
/// At [start], the account's copy on the phone (LocalStore) is loaded into
/// the providers and bound to them: every change they make is written there
/// with its entry in the queue ([record]), and the SyncEngine sends the
/// queue and brings back what changed — at once, then whenever the network
/// returns, the app comes back to the front, or the server says something
/// changed. Every year of every tracker is on the phone: [ensureYear] only
/// waits for the session's first sync when the phone has no full copy yet
/// (the first launch after the update from 1.4.0, which shows that version's
/// snapshot meanwhile).
class SyncService with WidgetsBindingObserver implements ChangeSink {
  static const _snapshotVersion = 1;

  final ApiService _api;
  final PagesProvider _pages;
  final CellsProvider _cells;
  final LegendsProvider _legends;
  final WsService _ws;
  final SnapshotStore _snapshots;
  final bool _observeLifecycle;
  final DatabaseFactory? _databaseFactory;
  final String? _databaseDir;
  final NetworkWatcher? _network;

  /// Applies the account's settings (theme, language, cursor) from the copy.
  void Function(Map<String, Object?> settings)? onSettings;

  /// Premium as the server last said it (the copy), once the phone has a
  /// full copy.
  void Function(bool premium)? onPremium;

  /// A change was refused: the phone has no full copy yet (H15). The app
  /// says a connection is needed to finish the update.
  void Function()? onWriteRefused;

  /// The session's engine, for what the screens tell (banner, message).
  final ValueNotifier<SyncEngine?> engine = ValueNotifier(null);

  String? _userId;
  bool _started = false;
  int _activeYear = DateTime.now().year;
  // Bumped by clear(): work that completes after a clear is discarded.
  int _generation = 0;
  LocalStore? _store;
  StreamSubscription<void>? _copyChanged;
  RemoveListener? _removeWsListener;
  final Set<Future<void>> _recording = {};
  // Counts the changes written; a reload that saw one start reads the copy again.
  int _writes = 0;
  bool _hasFullCopy = false;

  /// The account whose copy, open in this session, became another account's
  /// copy ([cloneAs] without its original): erased when the session ends.
  String? _becameAnother;
  Future<void>? _firstSync;
  Future<void> _reloads = Future.value();
  bool? _activated;
  bool? _snapshotActivated;

  SyncService({
    required ApiService api,
    required PagesProvider pages,
    required CellsProvider cells,
    required LegendsProvider legends,
    required WsService ws,
    SnapshotStore? snapshots,
    bool observeLifecycle = true,
    DatabaseFactory? databaseFactory,
    String? databaseDir,
    NetworkWatcher? network,
    WidgetGestures? gestures,
  })  : _gestures = gestures,
        _api = api,
        _pages = pages,
        _cells = cells,
        _legends = legends,
        _ws = ws,
        _snapshots = snapshots ?? FileSnapshotStore(),
        _observeLifecycle = observeLifecycle,
        _databaseFactory = databaseFactory,
        _databaseDir = databaseDir,
        _network = network {
    if (_observeLifecycle) WidgetsBinding.instance.addObserver(this);
    // The copies are this service's: it gives the one an account the server
    // lost comes back from, and starts it again once taken (lot 5).
    _api.copyOf = copyFor;
    _api.onCopyReturned = copyReturned;
    _api.cloneCopy = cloneAs;
    _api.onOriginGone = dropOrigin;
    _ws.onReconnected = () => revalidate();
    _removeWsListener = _ws.addListener((message) {
      if (message.event == 'sync') revalidate();
    });
    // Android: a gesture on widget 5 while the app runs, even hidden (lot 2).
    _gesturesArrived = gestures?.arrived.listen((_) {
      if (_started) unawaited(_takeGesturesThenSync());
    });
  }

  /// The home-screen widgets' gestures (chantier 12, lot 2).
  final WidgetGestures? _gestures;
  StreamSubscription<void>? _gesturesArrived;
  Future<void> _drains = Future.value();

  /// Completes once the widgets' gestures heard so far are taken.
  Future<void> get gesturesTaken => _drains;

  /// The year the UI is currently looking at (last requested).
  int get activeYear => _activeYear;

  /// Whether the account has at least one coloured day, from the full copy;
  /// null until the phone has one.
  bool? get activated => _activated;

  /// The same from what the phone had when the session started (its copy, or
  /// the 1.4.0 snapshot); null when it had nothing.
  bool? get snapshotActivated => _snapshotActivated;

  /// Completes when the session's first sync has ended and the screens show
  /// its result (reached the server or not).
  Future<void> get firstSync => _firstSync ?? Future.value();

  // ---------------------------------------------------------------------------
  // Session
  // ---------------------------------------------------------------------------

  /// Opens [userId]'s copy, shows it, and starts syncing. Returns true when
  /// the UI can render now (the phone had trackers to show). [newAccount]:
  /// the account was just made on this phone, the server has nothing of it
  /// (chantier 9, case 5) — its empty copy is whole from the start.
  Future<bool> start({required String userId, required int year, bool newAccount = false}) async {
    final generation = ++_generation;
    _userId = userId;
    _started = true;
    _activeYear = year;
    final store = await LocalStore.open(userId, factory: _databaseFactory, dir: _databaseDir);
    if (generation != _generation) {
      await store.close();
      return false;
    }
    _store = store;
    if (newAccount) await store.startEmpty();
    final syncEngine = SyncEngine(store: store, api: _api, network: _network ?? DeviceNetwork());
    syncEngine.onNotice = (notice) => onNotice?.call(notice);
    await syncEngine.restore();
    engine.value = syncEngine;
    _copyChanged = syncEngine.onCopyChanged.listen((_) => _reload());
    // Deletions the app was killed holding are done now (H14); they waited
    // since, so another phone's changes meanwhile keep the tracker (H21, I3).
    await store.commitHeldDeletes(offline: true);
    _hasFullCopy = await store.hasFullCopy();
    _bind(this);
    NetworkGate.serverReachable = _reachServerTearOff;
    NetworkGate.serverUnreachableNow = _unreachableNowTearOff;

    var hydrated = false;
    if (_hasFullCopy) {
      // The widgets' gestures, before the copy is shown and before its
      // first sync: they leave with it (lot 2, « Le vidage »).
      await _takeGestures();
      await _reload();
      _gestures?.markShown();
      hydrated = _pages.pages.isNotEmpty;
      _snapshotActivated = _activated;
    } else {
      // First launch after the update from 1.4.0 (H15): that version's year,
      // until the full copy arrives.
      hydrated = await _hydrate(userId, year);
    }
    _firstSync = () async {
      try {
        await syncEngine.kick();
      } catch (e) {
        debugPrint('SyncService: first sync failed: $e');
      }
      // The copy's change reaches the listener in a later microtask.
      await Future<void>.delayed(Duration.zero);
      await _reloads;
    }();
    return hydrated;
  }

  /// Makes [year] the active year. Every year is on the phone once it has
  /// the full copy; until then, this waits for the session's first sync.
  Future<void> ensureYear(int year) async {
    _started = true;
    _activeYear = year;
    if (_hasFullCopy) return;
    await firstSync;
  }

  /// Something may have changed on the server: sync now.
  Future<void> revalidate() async {
    if (!_started) return;
    await engine.value?.kick();
  }

  /// Ends the session and says how many changes were still waiting.
  /// [keepCopy]: the server closed it (H25) — the copy and its queue stay on
  /// the phone, hidden, for the reconnection to this account; otherwise
  /// (sign-out, account deleted) they are erased.
  Future<int> clear({bool keepCopy = false}) async {
    _generation++;
    final userId = _userId;
    // A copy that became another account's ([cloneAs]) is never kept.
    if (_becameAnother != null && _becameAnother == userId) keepCopy = false;
    _becameAnother = null;
    _userId = null;
    _started = false;
    _hasFullCopy = false;
    _firstSync = null;
    _activated = null;
    _snapshotActivated = null;
    _bind(null);
    await _copyChanged?.cancel();
    _copyChanged = null;
    final syncEngine = engine.value;
    engine.value = null;
    final store = _store;
    _store = null;
    if (syncEngine != null) {
      syncEngine.dispose();
      // A cycle in flight finishes on the open copy (a send is never cut in
      // the middle of writing its answers).
      await syncEngine.idle.catchError((Object _) {});
    }
    await Future.wait(_recording.toList());
    await _drains;
    await _reloads;
    final pending = store == null ? 0 : await store.pendingCount();
    // An account made from a copy: when it goes, its original's copy goes
    // with it (case 65: « de cet appareil »).
    final origin = keepCopy || store == null ? null : await store.originAccount();
    await store?.close();
    if (identical(NetworkGate.serverReachable, _reachServerTearOff)) NetworkGate.serverReachable = null;
    if (identical(NetworkGate.serverUnreachableNow, _unreachableNowTearOff)) NetworkGate.serverUnreachableNow = null;
    _pages.clear();
    _legends.clear();
    _cells.clear();
    if (!keepCopy && userId != null) {
      await LocalStore.deleteFor(userId, factory: _databaseFactory, dir: _databaseDir);
      if (origin != null) await LocalStore.deleteFor(origin, factory: _databaseFactory, dir: _databaseDir);
      // Its widgets' gestures go with its copy.
      await _gestures?.forget([userId, ?origin]);
    }
    await _snapshots.delete();
    return pending;
  }

  // ---------------------------------------------------------------------------
  // Changing account (chantier 9, lot 3)
  // ---------------------------------------------------------------------------

  /// What happened from another device (`{kind, count}`), to say once.
  void Function(Map<String, dynamic> notice)? onNotice;

  /// Before the phone changes account (« Ce compte existe déjà »): a
  /// deletion still in its 8 seconds is done now, and everything queued
  /// leaves — the server never judges the phone on an incomplete copy. True
  /// when nothing is left waiting.
  Future<bool> readyForAccountChange() async {
    _pages.commitPendingDelete();
    await Future.wait(_recording.toList());
    final syncEngine = engine.value;
    if (syncEngine == null || _store == null) return false;
    return syncEngine.flush();
  }

  /// Sends what the copy of [absorbedId] — an account absorbed into this
  /// session's (joined, or merged, lot 3) — still waited to send, under this
  /// session, then erases that copy (H25). A tracker it writes into that the
  /// account does not have (not kept by the join: it looked empty, or
  /// identical) is brought back first, whole, from the copy. Returns what
  /// the server did not keep, to tell; null when it cannot be done now (no
  /// full copy of this account yet, no network): the copy stays for later.
  ///
  /// [absorbed]: the accounts absorbed into this session's (the server
  /// said so) — the original of a copy may be one of them, its trackers
  /// then this account's under the same ids (review of lot 5, M9).
  Future<List<SyncOutcome>?> sendAbsorbed(String absorbedId, {Set<String> absorbed = const {}}) async {
    final store = _store;
    if (store == null || !_hasFullCopy) return null;
    final own = {for (final p in (await store.load()).pages) p.id};
    final late = await LocalStore.open(absorbedId, factory: _databaseFactory, dir: _databaseDir);
    final sender = SyncEngine(store: late, api: _api, network: _network ?? DeviceNetwork());
    try {
      await sender.restore();
      final told = sender.takeOutcomes();
      final copy = await late.load();
      var queued = await late.pending(limit: 1 << 30);
      // The copy of an account made from a copy of THIS one, come back to
      // its original (lot 5): what it still had queued on a tracker that
      // has an original is written here under the original's ids, as
      // gestures made offline — such a tracker is never made again.
      final origins = await late.originIds();
      final originAccount = await late.originAccount();
      if (origins != null && (originAccount == _userId || absorbed.contains(originAccount))) {
        final back = CopyIds(pages: origins.pages, legends: origins.legends);
        for (final m in queued.where((m) => m.pageId != null && origins.pages.containsKey(m.pageId))) {
          await store.record(m.kind, back.rekey(m.kind, m.data), offline: true);
        }
        await late.dropQueuedIn(origins.pages.keys);
        queued = await late.pending(limit: 1 << 30);
      }
      final missing = {
        for (final m in queued)
          if (m.pageId != null && !own.contains(m.pageId) && copy.pages.any((p) => p.id == m.pageId)) m.pageId!,
      };
      final brought = <String>{};
      if (missing.isNotEmpty) {
        // 1. The trackers. One already there (this phone's copy of the
        // account was not up to date) answers without a number of the
        // account: it is not brought back, its queue leaves as it is.
        final creations = <String, String>{}; // mutation id → tracker
        final creates = <Map<String, dynamic>>[];
        for (final page in copy.pages.where((p) => missing.contains(p.id))) {
          // As the copy holds it: its colours, its settings, a Cycle's consent
          // (open points, choices review I2) — then its confirmed filling,
          // which a creation cannot carry.
          final made = await late.creationOf(page.id);
          if (made == null) continue;
          final id = const Uuid().v4();
          creations[id] = page.id;
          creates.add({'id': id, 'kind': 'page.create', 'waited': true, 'base': null, 'data': made.data});
          if (made.fillConfirmed) {
            creates.add({'id': const Uuid().v4(), 'kind': 'page.settings', 'waited': true, 'base': null, 'data': {'id': page.id, 'fillConfirmed': true}});
          }
        }
        for (final r in await _sendAll(creates)) {
          final page = creations[r['id']];
          final revs = (r['revs'] as Map?) ?? const {};
          if (page != null && r['status'] == 'applied' && revs['account'] != null) brought.add(page);
        }
        // 2. Their days, whole from the copy. A day the server did not keep
        // keeps its queued change, which then leaves and is told.
        final days = <String, String>{}; // mutation id → day element
        final dayMutations = <Map<String, dynamic>>[];
        for (final pageId in brought) {
          for (final year in (copy.cells[pageId] ?? const <int, YearCells>{}).values) {
            for (final c in year.values) {
              final id = const Uuid().v4();
              days[id] = LocalStore.dayElement(pageId, c.year, c.month, c.day);
              dayMutations.add({'id': id, 'kind': 'cell.set', 'waited': true, 'base': 0, 'data': {
                'pageId': pageId, 'year': c.year, 'month': c.month, 'day': c.day, 'color': c.color, 'comment': c.comment,
              }});
            }
          }
        }
        final refused = <String>{};
        for (final r in await _sendAll(dayMutations)) {
          if (r['status'] != 'applied' && days[r['id']] != null) refused.add(days[r['id']]!);
        }
        // Brought back whole: what was queued in them already went with it.
        // A tracker refused (deleted since, H20) keeps its queue, told below.
        await late.dropQueuedIn(brought, keep: refused);
      }
      told.addAll(await sender.sendOnly());
      sender.dispose();
      await late.close();
      await LocalStore.deleteFor(absorbedId, factory: _databaseFactory, dir: _databaseDir);
      unawaited(revalidate());
      return told;
    } catch (e) {
      debugPrint('SyncService: late queue of an absorbed account not sent: ${e.runtimeType}');
      sender.dispose();
      await late.close();
      return null;
    }
  }

  /// Sends [mutations] as they are, in batches, and returns the server's answers.
  Future<List<Map<String, dynamic>>> _sendAll(List<Map<String, dynamic>> mutations) async {
    final answers = <Map<String, dynamic>>[];
    for (var i = 0; i < mutations.length; i += SyncEngine.batchSize) {
      final batch = mutations.sublist(i, i + SyncEngine.batchSize > mutations.length ? mutations.length : i + SyncEngine.batchSize);
      final res = await _api.apiFetch('/api/sync/mutations', method: 'POST', body: {'mutations': batch});
      if (res.statusCode != 200) throw StateError('HTTP ${res.statusCode}');
      answers.addAll((jsonDecode(res.body)['results'] as List).cast<Map<String, dynamic>>());
    }
    return answers;
  }

  // ---------------------------------------------------------------------------
  // A copy sent to the server to become an account (chantier 9, lot 5)
  // ---------------------------------------------------------------------------

  /// When this session's copy last took what the server sent (« Mes
  /// données », case 79); null when it never did, or without a session.
  Future<DateTime?> lastSyncAt() async => _store?.lastSyncAt();

  /// The copy this phone holds of [userId], as the server receives it
  /// ([LocalStore.exportCopy]) — the open session's, or a closed one's from
  /// its file. Null when the phone has none, or one that never held the
  /// whole account (nothing of it can be given back).
  Future<({Map<String, dynamic> body, int upTo})?> copyFor(String userId) async {
    final open = _userId == userId ? _store : null;
    if (open != null) return await open.hasFullCopy() ? open.exportCopy() : null;
    if (!(await LocalStore.accountsOnPhone(factory: _databaseFactory, dir: _databaseDir)).contains(userId)) return null;
    final store = await LocalStore.open(userId, factory: _databaseFactory, dir: _databaseDir);
    try {
      return await store.hasFullCopy() ? await store.exportCopy() : null;
    } finally {
      await store.close();
    }
  }

  /// The server made [userId]'s account again from the copy sent
  /// ([copyFor]): the copy starts again from it ([LocalStore.restart]) and
  /// reads the account as the server now has it.
  Future<void> copyReturned(String userId, int upTo, {required bool made}) async {
    // [made] false: the account was there already, made of another copy —
    // nothing of this one was taken, and nothing of it is dropped.
    Future<void> again(LocalStore store) => made ? store.restart(upTo) : store.rejoin();
    final open = _userId == userId ? _store : null;
    if (open != null) {
      await Future.wait(_recording.toList());
      await again(open);
      unawaited(revalidate());
      return;
    }
    if (!(await LocalStore.accountsOnPhone(factory: _databaseFactory, dir: _databaseDir)).contains(userId)) return;
    final store = await LocalStore.open(userId, factory: _databaseFactory, dir: _databaseDir);
    try {
      await again(store);
    } finally {
      await store.close();
    }
  }

  /// Makes [newUserId]'s copy on the phone from [source]'s, once the server
  /// made that account of the copy sent ([LocalStore.cloneAs]). Returns
  /// when that copy last heard the server — or, for one that never said,
  /// when its file was last written (« à jour au 12 mars », case 85).
  Future<DateTime?> cloneAs({required String source, required String newUserId, required CopyIds ids, required int upTo, required bool keepOrigin}) async {
    DateTime? written;
    try {
      written = await File(await LocalStore.pathFor(source, factory: _databaseFactory, dir: _databaseDir)).lastModified();
    } catch (_) {
      // no file to date: the copy says when, or nobody does
    }
    // The app may be open on that very copy (a copy restored without its
    // key, shown while the server makes an account of it): it is read as
    // it is, and stays open for the session.
    final open = _userId == source ? _store : null;
    if (open != null) await Future.wait(_recording.toList());
    final at = await LocalStore.cloneAs(
      source: source, newUserId: newUserId, ids: ids, upTo: upTo, keepOrigin: keepOrigin,
      opened: open, factory: _databaseFactory, dir: _databaseDir,
    );
    // It became [newUserId]'s account: it goes when this session leaves it.
    if (open != null && !keepOrigin) _becameAnother = source;
    return at ?? written;
  }

  /// The return to the original (cases 82 and 85): this session's account
  /// was made from a copy whose original still exists. What was done on it
  /// since is written on the original's copy — kept hidden on the phone —
  /// as gestures made offline, under the original's ids
  /// (lib/data/copy_diff.dart). The join then leaves those trackers out,
  /// and the phone lands on the original with that copy, whose queue goes
  /// as changes that waited: nothing doubled, and what the original changed
  /// meanwhile wins, told as ever. Returns how many gestures were written:
  /// asked again (an app killed there), it writes nothing more. Null when
  /// it cannot be done — no session, no original remembered, or its copy is
  /// not on the phone: the join must then be the ordinary one, never one
  /// that leaves these trackers out (review of lot 5, I6).
  Future<int?> replayOntoOrigin() async {
    final store = _store;
    if (store == null) return null;
    final origin = await store.originAccount();
    final ids = await store.originIds();
    if (origin == null || ids == null) return null;
    if (!(await LocalStore.accountsOnPhone(factory: _databaseFactory, dir: _databaseDir)).contains(origin)) return null;
    await Future.wait(_recording.toList());
    final target = await LocalStore.open(origin, factory: _databaseFactory, dir: _databaseDir);
    try {
      // What the backup carried may have been sent by the old phone since:
      // nothing written now is merged into it.
      await target.markAllSent();
      final gestures = copyDiff(origin: await target.load(), provisional: await store.load(), pages: ids.pages, legends: ids.legends);
      for (final g in gestures) {
        await target.record(g.kind, g.data, offline: true);
      }
      // What this account still had queued on those trackers is in the difference.
      await store.dropQueuedIn(ids.pages.keys);
      return gestures.length;
    } finally {
      await target.close();
    }
  }

  /// The account [userId]'s copy was made from, while that one still
  /// exists (an account made from a copy); null otherwise.
  Future<String?> originOf(String userId) async {
    final open = _userId == userId ? _store : null;
    if (open != null) return open.originAccount();
    if (!(await LocalStore.accountsOnPhone(factory: _databaseFactory, dir: _databaseDir)).contains(userId)) return null;
    final store = await LocalStore.open(userId, factory: _databaseFactory, dir: _databaseDir);
    try {
      return await store.originAccount();
    } finally {
      await store.close();
    }
  }

  /// The original of [userId] is gone (deleted, erased, unknown): this
  /// account is no copy of anything any more, and the original's copy
  /// leaves the phone — there is nothing left to return to.
  Future<void> dropOrigin(String userId) async {
    final origin = await originOf(userId);
    if (origin == null) return;
    final open = _userId == userId ? _store : null;
    if (open != null) {
      await open.forgetOrigin();
    } else {
      final store = await LocalStore.open(userId, factory: _databaseFactory, dir: _databaseDir);
      try {
        await store.forgetOrigin();
      } finally {
        await store.close();
      }
    }
    await LocalStore.deleteFor(origin, factory: _databaseFactory, dir: _databaseDir);
  }

  /// The copies other accounts left on this phone (closed sessions, H25),
  /// with how many changes each still waits to send. The copy [userId]'s
  /// own was made from is not one of them: it stays, hidden, for the return
  /// to that original (lot 5).
  Future<Map<String, int>> copiesOfOtherAccounts(String userId) async {
    final copies = <String, int>{};
    final origin = await originOf(userId);
    for (final other in await LocalStore.accountsOnPhone(factory: _databaseFactory, dir: _databaseDir)) {
      if (other == userId || other == origin) continue;
      final store = await LocalStore.open(other, factory: _databaseFactory, dir: _databaseDir);
      try {
        // The gestures its widgets made count as changes waiting (lot 2).
        copies[other] = await store.pendingCount() + (await _gestures?.countFor(other) ?? 0);
      } finally {
        await store.close();
      }
    }
    return copies;
  }

  /// Erases those copies (signing in to another account, H25).
  Future<void> forgetCopies(Iterable<String> userIds) async {
    for (final id in userIds) {
      await LocalStore.deleteFor(id, factory: _databaseFactory, dir: _databaseDir);
    }
    await _gestures?.forget(userIds);
  }

  // ---------------------------------------------------------------------------
  // The widgets' gestures (chantier 12, lot 2)
  // ---------------------------------------------------------------------------

  /// Takes the widgets' gestures into the session's copy, one drain at a
  /// time, once the copy is whole; true when there were some. They are
  /// written to the copy as quiet changes that waited — no sound, no tip,
  /// no pop-up: the screens see them through the reload that follows.
  Future<bool> _takeGestures() {
    final next = _drains.then((_) => _takeGesturesOnce());
    _drains = next.then((_) {}, onError: (Object _) {});
    return next;
  }

  Future<bool> _takeGesturesOnce() async {
    final gestures = _gestures, store = _store, userId = _userId;
    if (gestures == null || store == null || userId == null || !_hasFullCopy) return false;
    final generation = _generation;
    final List<SyncOutcome>? outcomes;
    try {
      outcomes = await gestures.drainInto(store, userId);
    } catch (e) {
      debugPrint('SyncService: widget gestures: $e');
      return false;
    }
    // What was taken is shown and told even when the tidying after it fails
    // (final review, M5).
    try {
      await gestures.keepOnly({...await LocalStore.accountsOnPhone(factory: _databaseFactory, dir: _databaseDir), userId});
      await store.forgetGestureIdsBefore(DateTime.now().subtract(const Duration(days: 90)));
    } catch (e) {
      debugPrint('SyncService: widget gestures, tidying: $e');
    }
    if (outcomes == null || generation != _generation) return false;
    engine.value?.noteOutcomes(outcomes);
    return true;
  }

  /// The widgets' gestures taken and the copy holding them shown — then a
  /// summary may let their entries go (final review, I1). An opening's
  /// reminders wait for it (final review, M2).
  Future<void> takeGesturesNow() async {
    if (!_started) return;
    if (await _takeGestures()) await _reload();
    _gestures?.markShown();
  }

  /// A return, or a gesture heard: take them, show them, sync.
  Future<void> _takeGesturesThenSync() async {
    await takeGesturesNow();
    await revalidate();
  }

  late final bool Function() _unreachableNowTearOff = _unreachableNow;
  bool _unreachableNow() => engine.value?.isOffline ?? false;

  /// For a gesture that needs the server (NetworkGate, H6): one cheap
  /// request, answered or not within 5 seconds — never a whole sync, which a
  /// long queue would make look like no network.
  late final Future<bool> Function() _reachServerTearOff = _reachServer;
  Future<bool> _reachServer() async {
    try {
      final res = await _api.apiFetch('/api/health').timeout(const Duration(seconds: 5));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    if (_observeLifecycle) WidgetsBinding.instance.removeObserver(this);
    unawaited(_gesturesArrived?.cancel());
    _ws.onReconnected = null;
    _removeWsListener?.call();
  }

  // ---------------------------------------------------------------------------
  // Changes (ChangeSink)
  // ---------------------------------------------------------------------------

  /// Without a session nothing is written anyway; within one, only once the
  /// phone has the full copy (H15).
  @override
  bool get canWrite => _store == null || _hasFullCopy;

  @override
  void refused() => onWriteRefused?.call();

  @override
  Future<void> holdDelete(String pageId) async => _store?.holdDelete(pageId);

  @override
  Future<void> releaseDelete(String pageId) async => _store?.releaseDelete(pageId);

  /// Writes a provider's change on the phone with its entry in the queue,
  /// then starts a sync.
  @override
  Future<void> record(String kind, Map<String, dynamic> data, {bool judged = false}) async {
    final store = _store;
    final syncEngine = engine.value;
    if (store == null || syncEngine == null) return;
    _writes++;
    final write = store.record(kind, data, offline: syncEngine.isOffline || judged);
    final done = write.then((_) {});
    _recording.add(done);
    try {
      await write;
    } finally {
      _recording.remove(done);
    }
    unawaited(syncEngine.kick());
  }

  void _bind(ChangeSink? sink) {
    _pages.bind(sink);
    _cells.bind(sink);
    _legends.bind(sink);
    SettingsSink.sink = sink;
  }

  /// Shows the copy again after the server changed it, one reload at a time.
  Future<void> _reload() => _reloads = _reloads.then((_) async {
        try {
          await _reloadOnce();
        } catch (e) {
          // The copy closed meanwhile (sign-out): the next session reloads.
          debugPrint('SyncService: reload failed: $e');
        }
      });

  /// Waits for the changes being written, so that one is never shown undone
  /// for a moment.
  Future<void> _reloadOnce() async {
    final generation = _generation;
    final store = _store;
    if (store == null) return;
    LocalCopy copy;
    int writes;
    do {
      await Future.wait(_recording.toList());
      writes = _writes;
      copy = await store.load();
      if (generation != _generation) return;
    } while (writes != _writes || _recording.isNotEmpty);
    final full = await store.hasFullCopy();
    // The session may have ended during that read too: its copy is not
    // applied to the next one, nor its Premium state (review of chantier 11, m3).
    if (generation != _generation) return;
    final wasFull = _hasFullCopy;
    _hasFullCopy = full;
    // The whole copy just arrived: the widgets' gestures that waited for it.
    if (full && !wasFull) {
      unawaited(_takeGestures().then((taken) async {
        if (taken) await _reload();
        _gestures?.markShown();
        if (taken) await revalidate();
      }));
    }
    _pages.userId = _userId ?? '';
    _pages.applyPages(copy.pages);
    _legends.applyCopy(copy.legends);
    _cells.applyCopy(copy.cells);
    if (_hasFullCopy) {
      _activated = copy.cells.values.any((years) => years.values.any((yc) => !yc.isEmpty));
      unawaited(_snapshots.delete()); // the 1.4.0 snapshot is no longer needed
      onPremium?.call(copy.premium);
    }
    if (copy.settings.isNotEmpty) onSettings?.call(copy.settings);
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_started) return;
    if (state == AppLifecycleState.resumed) {
      // iOS kills sockets in the background; changes made meanwhile come with the sync.
      _ws.ensureConnected();
      unawaited(_takeGesturesThenSync());
    }
  }

  // ---------------------------------------------------------------------------
  // The 1.4.0 snapshot (H15)
  // ---------------------------------------------------------------------------

  Future<bool> _hydrate(String userId, int year) async {
    final raw = await _snapshots.read();
    if (raw == null) return false;
    try {
      final snap = jsonDecode(raw) as Map<String, dynamic>;
      if (snap['v'] != _snapshotVersion || snap['userId'] != userId) return false;
      final data = snap['data'] as Map<String, dynamic>;
      _pages.userId = userId;
      _pages.applyBootstrap(data['pages'] as List<dynamic>);
      _legends.applyBootstrap(data['legends'] as Map<String, dynamic>);
      if (data['year'] == year) _cells.applyBootstrap(data['year'] as int, data['cells'] as Map<String, dynamic>);
      _snapshotActivated = data['activated'] as bool? ?? _activatedFromCells(data);
      return (data['pages'] as List<dynamic>).isNotEmpty;
    } catch (e) {
      debugPrint('SyncService: snapshot hydrate failed: $e');
      return false;
    }
  }

  /// A snapshot written by app ≤ 1.3.0 has no `activated` flag, but a cell
  /// on disk is proof enough. No cell proves nothing (other years exist).
  static bool? _activatedFromCells(Map<String, dynamic> data) {
    final cells = data['cells'] as Map<String, dynamic>?;
    if (cells == null) return null;
    for (final rows in cells.values) {
      if ((rows as List<dynamic>).isNotEmpty) return true;
    }
    return null;
  }
}
