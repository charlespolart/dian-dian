import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../services/api_service.dart';
import 'connectivity.dart';
import 'local_store.dart';
import 'mutation.dart';

/// Whether the server can be reached, as the last attempt found it.
enum SyncState { online, offline }

/// What the banner tells (lib/widgets/sync_banner.dart).
abstract class SyncStatus implements Listenable {
  bool get isOffline;

  /// Changes written on the phone and not yet accepted by the server.
  int get pendingCount;

  /// Grows by one at each return: a cycle that reached the server after
  /// being offline, or that sent changes which had waited.
  int get returns;

  /// How many changes the last return sent.
  int get returnedSent;
}

/// Sends the queue and brings back what changed (offline sync, chantier 10).
///
/// A cycle: the queue leaves in order, by batches of 100; the answers leave
/// the queue (LocalStore.settle); then the phone asks what changed since the
/// last number it saw (or the full copy) and updates its copy. A network
/// failure stops the cycle: everything still queued is marked as having
/// waited, and a new attempt is planned, 5 seconds later then doubling up
/// to 2 minutes. The network coming back, the app coming to the front, a
/// `sync` message from the server and every gesture start a cycle at once.
class SyncEngine extends ChangeNotifier implements SyncStatus {
  SyncEngine({
    required LocalStore store,
    required ApiService api,
    NetworkWatcher? network,
    void Function(Duration delay, void Function() run)? schedule,
  })  : _store = store,
        _api = api,
        _schedule = schedule {
    _network = network?.onChange.listen((_) => kick());
  }

  static const batchSize = 100;
  static const firstRetry = Duration(seconds: 5);
  static const lastRetry = Duration(minutes: 2);

  final LocalStore _store;
  final ApiService _api;
  /// Plans the next attempt; a [Timer] unless a test gives its own.
  final void Function(Duration, void Function())? _schedule;
  StreamSubscription<void>? _network;
  Timer? _retry;

  SyncState _state = SyncState.online;
  int _pending = 0;
  int? _lastSentCount;
  Duration? _delay;
  final List<SyncOutcome> _outcomes = [];
  final _copyChanged = StreamController<void>.broadcast();
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;

  SyncState get state => _state;
  @override
  bool get isOffline => _state == SyncState.offline;

  @override
  int get pendingCount => _pending;

  int _returns = 0;
  int _returnedSent = 0;
  @override
  int get returns => _returns;
  @override
  int get returnedSent => _returnedSent;

  /// Something was not kept and is not told yet (the message, H17).
  bool get hasOutcomes => _outcomes.isNotEmpty;

  /// How many changes the last cycle that sent any sent
  /// (« Synchronisé · 31 modifications envoyées »).
  int? get lastSentCount => _lastSentCount;

  /// The copy changed from the server's side: the screens reload it.
  Stream<void> get onCopyChanged => _copyChanged.stream;

  /// Completes when no cycle is running.
  Future<void> get idle => _running ?? Future.value();

  /// Reads what the store holds from a previous run: the queue's size and
  /// what was not kept and not told yet. Whatever is still queued has
  /// waited — at least since the app was closed — and is judged by the
  /// offline rule (I3).
  Future<void> restore() async {
    await _store.markWaited();
    _pending = await _store.pendingCount();
    _outcomes.addAll(await _store.storedOutcomes());
    notifyListeners();
  }

  /// Changes set aside on the phone itself, stored already (a widget's
  /// gesture on a day changed since, chantier 12 lot 2): told like the
  /// server's.
  void noteOutcomes(List<SyncOutcome> outcomes) {
    if (outcomes.isEmpty) return;
    _outcomes.addAll(outcomes);
    notifyListeners();
  }

  /// The changes the server did not keep, to tell once (H17): taken, they
  /// are forgotten.
  List<SyncOutcome> takeOutcomes() {
    final told = List<SyncOutcome>.of(_outcomes);
    _outcomes.clear();
    if (told.isNotEmpty) unawaited(_store.clearOutcomes());
    return told;
  }

  /// What happened from another device (lot 3), as the server says it at
  /// an incremental read: `{kind, count}`.
  void Function(Map<String, dynamic> notice)? onNotice;

  /// Sends the queue, with no read of the server before or after: the copy
  /// of an account absorbed into the one this session is on, sent under it
  /// (lot 3, H25). The answers settle in that copy; what the server did not
  /// keep is returned, to tell. Throws when the server cannot be reached or
  /// refuses the session: nothing is lost, the copy stays.
  Future<List<SyncOutcome>> sendOnly() async {
    final outcomes = <SyncOutcome>[];
    while (true) {
      final batch = _independent(await _store.pending(limit: batchSize));
      if (batch.isEmpty) break;
      await _store.markSent(batch.map((m) => m.id));
      final res = await _api.apiFetch('/api/sync/mutations', method: 'POST', body: {
        'mutations': [for (final m in batch) m.toJson()],
      });
      if (res.statusCode == 401) throw const _SessionRefused();
      if (res.statusCode != 200) throw _Unreachable(res.statusCode);
      final results = [
        for (final r in (jsonDecode(res.body)['results'] as List)) MutationResult.fromJson((r as Map).cast<String, dynamic>()),
      ];
      outcomes.addAll(await _store.settle(results));
    }
    return outcomes;
  }

  /// A gesture was written: count it and start a cycle.
  Future<void> kick() {
    if (_disposed) return Future.value();
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  /// Sends the queue now, for a gesture that must not leave it behind
  /// (sign-out, account gestures). True when nothing is left waiting.
  Future<bool> flush({Duration timeout = const Duration(seconds: 20)}) async {
    try {
      await kick().timeout(timeout);
    } on TimeoutException {
      return false;
    }
    return !isOffline && await _store.pendingCount() == 0;
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _cycle();
    } while (_again && !_disposed && !isOffline);
  }

  Future<void> _cycle() async {
    _pending = await _store.pendingCount();
    notifyListeners();
    var sent = 0;
    var sentWaited = 0;
    final wasOffline = isOffline;
    final outcomes = <SyncOutcome>[];
    try {
      // Changes that waited are judged against what changed meanwhile: read
      // it first, so that they leave as the phone now sees them (a legend
      // recoloured elsewhere recolours them, H29).
      // …and a copy that rejoins its account reads it first: what the
      // account lacks is queued by that read, and leaves in this same cycle.
      if (await _store.hasWaited() || await _store.isRejoining()) await _pull();
      while (true) {
        final batch = _independent(await _store.pending(limit: batchSize));
        if (batch.isEmpty) break;
        await _store.markSent(batch.map((m) => m.id));
        final res = await _api.apiFetch('/api/sync/mutations', method: 'POST', body: {
          'mutations': [for (final m in batch) m.toJson()],
        });
        if (res.statusCode == 401) throw const _SessionRefused();
        if (res.statusCode != 200) throw _Unreachable(res.statusCode);
        final results = [
          for (final r in (jsonDecode(res.body)['results'] as List)) MutationResult.fromJson((r as Map).cast<String, dynamic>()),
        ];
        outcomes.addAll(await _store.settle(results));
        // A widget's gesture leaves like any change, but the widget showed
        // it already: never counted in « N modifications envoyées » (lot 2).
        sent += batch.where((m) => !m.quiet).length;
        sentWaited += batch.where((m) => m.waited && !m.quiet).length;
        _pending = await _store.pendingCount();
        notifyListeners();
      }
      await _pull();
      _state = SyncState.online;
      _delay = null;
      _retry?.cancel();
      if (sent > 0) _lastSentCount = sent;
      if (wasOffline || sentWaited > 0) {
        _returns++;
        _returnedSent = sent;
      }
    } on _SessionRefused {
      _sessionEnded();
    } catch (e) {
      debugPrint('Sync: server unreachable ($e)');
      await _store.markWaited();
      _state = SyncState.offline;
      _planRetry();
    } finally {
      if (outcomes.isNotEmpty) {
        _outcomes.addAll(outcomes); // settle has stored them already
      }
      _pending = await _store.pendingCount();
      if (!_disposed) notifyListeners();
    }
  }

  /// A batch stops before a change that depends on an earlier one in it:
  /// a second change of one element (an answer lost and sent again, a
  /// tracker created then renamed), a change of a legend a tracker was
  /// created with, a tracker's or a legend's deletion after changes inside
  /// that tracker, a day's change after a legend deletion of its tracker
  /// (the day may be one it emptied, which takes its number).
  /// That one leaves once the earlier answers have given it its number; sent
  /// together, the server would judge it against them and set the phone's
  /// own change aside (H21, H28).
  static List<Mutation> _independent(List<Mutation> queued) {
    final provided = <String>{};
    final batch = <Mutation>[];
    for (final m in queued) {
      final page = m.pageId;
      final needs = {
        m.element,
        if ((m.kind == 'page.delete' || m.kind == 'legend.delete') && page != null) 'in:$page',
        if (m.kind.startsWith('cell.') && page != null) 'legend-days:$page',
      };
      if (needs.any(provided.contains)) break;
      batch.add(m);
      provided.add(m.element);
      if (page != null) provided.add('in:$page');
      if (m.kind == 'legend.delete' && page != null) provided.add('legend-days:$page');
      if (m.kind == 'page.create') {
        for (final l in (m.data['legends'] as List?) ?? const []) {
          provided.add('legend:${(l as Map)['id']}');
        }
      }
    }
    return batch;
  }

  /// What changed on the server since the last number the phone saw (or the
  /// full copy), into the copy.
  Future<void> _pull() async {
    final since = await _store.needsFullCopy() ? 0 : await _store.lastRev();
    final res = await _api.apiFetch('/api/sync?since=$since');
    if (res.statusCode == 401) throw const _SessionRefused();
    if (res.statusCode != 200) throw _Unreachable(res.statusCode);
    final delta = SyncDelta.fromJson((jsonDecode(res.body) as Map).cast<String, dynamic>());
    final news = await _store.applyServer(delta);
    // Days coloured offline in a colour deleted elsewhere: told like the server's answers.
    noteOutcomes(_store.takePulledOutcomes());
    for (final notice in delta.notices) {
      onNotice?.call(notice);
    }
    // The screens reload only when the read brought something (review, minor 4).
    if (news && !_copyChanged.isClosed) _copyChanged.add(null);
  }

  /// The server refused the session: ApiService has told the app (log in
  /// again, or the account is gone). Nothing more is tried until then.
  void _sessionEnded() {
    _retry?.cancel();
    _state = SyncState.offline;
  }

  void _planRetry() {
    final next = _delay == null ? firstRetry : _delay! * 2;
    _delay = next > lastRetry ? lastRetry : next;
    final schedule = _schedule;
    if (schedule != null) {
      schedule(_delay!, () => kick());
    } else {
      _retry?.cancel();
      _retry = Timer(_delay!, () => kick());
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _network?.cancel();
    _retry?.cancel();
    _copyChanged.close();
    super.dispose();
  }
}

class _SessionRefused implements Exception {
  const _SessionRefused();
}

class _Unreachable implements Exception {
  _Unreachable(this.status);
  final int status;
  @override
  String toString() => 'HTTP $status';
}
