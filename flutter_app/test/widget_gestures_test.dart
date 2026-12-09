import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:dian_dian/data/local_store.dart';
import 'package:dian_dian/data/mutation.dart';
import 'package:dian_dian/services/widget_bridge.dart';
import 'package:dian_dian/services/widget_gestures.dart';

import 'local_store_test.dart' show p1, seed;

// Chantier 12, lot 2: the gestures made on widget 5, taken into the copy at
// the app's opening (spec « Le chemin du geste »).

/// The shared storage: a map of keys, as the natives keep them.
class MapBridge implements WidgetBridge {
  final store = <String, String>{};
  final removed = <List<String>>[];
  final _arrived = StreamController<void>.broadcast();

  /// Calls to [entries]; the one numbered [entriesFailAt] throws.
  int entriesCalls = 0;
  int? entriesFailAt;

  @override
  Future<Map<String, String>> entries(String prefix) async {
    if (++entriesCalls == entriesFailAt) throw StateError('storage unreadable');
    return {
      for (final e in store.entries)
        if (e.key.startsWith(prefix)) e.key: e.value,
    };
  }

  @override
  Future<void> remove(List<String> keys) async {
    removed.add(keys);
    keys.forEach(store.remove);
  }

  /// The receiver telling the running app (Android).
  void arrive() => _arrived.add(null);

  @override
  Stream<void> get arrived => _arrived.stream;
  @override
  Future<void> save(String? json) async {}
  /// The reminders' plans written, in order (null: removed).
  final reminders = <String?>[];

  @override
  Future<void> saveReminders(String? json) async => reminders.add(json);
  @override
  Future<void> refresh() async {}
  @override
  Future<Set<String>> installedKinds() async => const {};
}

/// A store whose [failAt]-th gesture fails (the app killed in the middle).
class FailingStore implements LocalStore {
  FailingStore(this.inner, this.failAt);
  final LocalStore inner;
  final int failAt;
  int calls = 0;

  @override
  Future<({GestureFate fate, SyncOutcome? outcome})> takeGesture({
    required String id,
    required String pageId,
    required int year,
    required int month,
    required int day,
    required String? color,
    required String? legendId,
    required String? before,
    required bool noted,
  }) {
    if (++calls == failAt) throw StateError('killed');
    return inner.takeGesture(id: id, pageId: pageId, year: year, month: month, day: day, color: color, legendId: legendId, before: before, noted: noted);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

int ids = 0;

/// Writes a gesture entry as the natives do; returns its key.
String put(MapBridge bridge, {String account = 'u1', int day = 2, String? c = '#BBBBBB', String? before, bool noted = false, required DateTime at, String tracker = p1}) {
  final id = 'g${ids++}';
  bridge.store['dd_widget_gesture.$id'] = jsonEncode({
    'id': id, 'account': account, 'tracker': tracker, 'day': '2026-03-${day.toString().padLeft(2, '0')}',
    'c': c, 'l': null, 'before': before, 'noted': noted, 't': at.millisecondsSinceEpoch,
  });
  return 'dd_widget_gesture.$id';
}

void main() {
  setUpAll(sqfliteFfiInit);

  late MapBridge bridge;
  late LocalStore store;
  late List<(String, DateTime?)> tracked;
  late bool online;
  late WidgetGestures gestures;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    bridge = MapBridge();
    store = await LocalStore.open('u1', factory: databaseFactoryFfiNoIsolate, path: inMemoryDatabasePath);
    await store.applyServer(seed());
    tracked = [];
    online = true;
    gestures = WidgetGestures(bridge: bridge, track: (name, {DateTime? day}) async {
      if (!online) return false;
      tracked.add((name, day));
      return true;
    });
  });

  tearDown(() => store.close());

  test('gestures are taken in tap order, their entries let go once a summary shows them', () async {
    final second = put(bridge, c: '#CCCCCC', before: '#BBBBBB', at: DateTime(2026, 3, 2, 9, 1));
    final first = put(bridge, c: '#BBBBBB', at: DateTime(2026, 3, 2, 9));
    final outcomes = await gestures.drainInto(store, 'u1');
    expect(outcomes, isEmpty);
    expect((await store.load()).cells[p1]![2026]!.get(3, 2)!.color, '#CCCCCC', reason: 'the later tap wins');
    expect(bridge.store.keys, unorderedEquals([first, second]), reason: 'kept while no summary shows them (final review, I1)');
    expect(await gestures.drainInto(store, 'u1'), isNull, reason: 'nothing new to take');
    expect(gestures.shownFor('u1'), isEmpty, reason: 'the app has not shown them yet');
    gestures.markShown();
    await gestures.removeWritten(gestures.shownFor('u1'));
    expect(bridge.store, isEmpty);
    expect(bridge.removed, [unorderedEquals([first, second])], reason: 'removed once');
  });

  test('a gesture taken again is neither reported nor told again (final review, I1)', () async {
    put(bridge, day: 8, at: DateTime(2026, 12, 8, 9));
    put(bridge, day: 1, c: '#CCCCCC', before: '#123456', at: DateTime(2026, 12, 8, 10));
    expect(await gestures.drainInto(store, 'u1'), hasLength(1));
    await gestures.reportDays('u1');
    expect(await gestures.drainInto(store, 'u1'), isNull, reason: 'the app killed before the summary: taken again, nothing new');
    await gestures.reportDays('u1');
    expect(tracked, [('widget.colored', DateTime(2026, 12, 8))], reason: 'its day reported once');
  });

  test('the last gesture taken is kept as the person\'s presence (final review, I2)', () async {
    put(bridge, day: 8, at: DateTime(2026, 3, 8, 9));
    put(bridge, day: 9, at: DateTime(2026, 3, 9, 7));
    await gestures.drainInto(store, 'u1');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(WidgetGestures.lastGestureKey), DateTime(2026, 3, 9, 7).millisecondsSinceEpoch);
    put(bridge, day: 2, at: DateTime(2026, 3, 2, 9));
    await gestures.drainInto(store, 'u1');
    expect(prefs.getInt(WidgetGestures.lastGestureKey), DateTime(2026, 3, 9, 7).millisecondsSinceEpoch, reason: 'never earlier');
    final ahead = DateTime.now().add(const Duration(days: 3));
    put(bridge, day: 3, at: ahead);
    await gestures.drainInto(store, 'u1');
    expect(prefs.getInt(WidgetGestures.lastGestureKey)!, lessThan(ahead.millisecondsSinceEpoch), reason: 'never later than now');
  });

  test('an entry is removed only after the copy has it', () async {
    put(bridge, day: 2, at: DateTime(2026, 3, 2, 9));
    final kept = put(bridge, day: 3, at: DateTime(2026, 3, 3, 9));
    await expectLater(gestures.drainInto(FailingStore(store, 2), 'u1'), completes);
    gestures.markShown();
    await gestures.removeWritten(gestures.shownFor('u1'));
    expect(bridge.store.keys, [kept]);
    expect((await store.load()).cells[p1]![2026]!.get(3, 2), isNotNull);
    await gestures.drainInto(store, 'u1');
    gestures.markShown();
    await gestures.removeWritten(gestures.shownFor('u1'));
    expect(bridge.store, isEmpty);
    expect((await store.load()).cells[p1]![2026]!.get(3, 3), isNotNull);
  });

  test('gestures follow their account', () async {
    final other = put(bridge, account: 'A', at: DateTime(2026, 3, 2, 9));
    put(bridge, account: 'A', day: 3, at: DateTime(2026, 3, 3, 9));
    expect(await gestures.drainInto(store, 'u1'), isNull);
    expect(bridge.store, hasLength(2), reason: 'A\'s gestures wait for A');
    expect(await gestures.countFor('A'), 2);
    expect(await gestures.countFor('u1'), 0);
    await gestures.keepOnly({'A', 'u1'});
    expect(bridge.store, hasLength(2));
    await gestures.keepOnly({'B'});
    expect(bridge.store, isEmpty, reason: 'no copy of A on the phone: its gestures go');
    bridge.store[other] = '{}';
    put(bridge, account: 'A', at: DateTime(2026, 3, 2, 9));
    await gestures.forget(['A']);
    expect(bridge.store.keys, [other], reason: 'an unreadable entry is no account\'s');
    // Taken, then the copy erased: nothing of it is left to let go.
    bridge.store.clear();
    put(bridge, at: DateTime(2026, 3, 2, 9));
    await gestures.drainInto(store, 'u1');
    await gestures.forget(['u1']);
    gestures.markShown();
    expect(gestures.shownFor('u1'), isEmpty);
  });

  test('an unreadable entry is removed', () async {
    bridge.store['dd_widget_gesture.bad'] = 'not json';
    bridge.store['dd_widget_gesture.worse'] = '{"id":"x"}';
    final good = put(bridge, at: DateTime(2026, 3, 2, 9));
    await gestures.drainInto(store, 'u1');
    expect(bridge.store.keys, [good], reason: 'the readable one waits for a summary');
  });

  test('each day with a gesture is reported once, with its day', () async {
    put(bridge, day: 8, at: DateTime(2026, 12, 8, 9));
    put(bridge, day: 8, c: null, before: '#BBBBBB', at: DateTime(2026, 12, 8, 9, 5));
    put(bridge, day: 9, at: DateTime(2026, 12, 9, 0, 10));
    await gestures.drainInto(store, 'u1');
    await gestures.reportDays('u1');
    expect(tracked, unorderedEquals([('widget.colored', DateTime(2026, 12, 8)), ('widget.colored', DateTime(2026, 12, 9))]));
    tracked.clear();
    await gestures.reportDays('u1');
    expect(tracked, isEmpty, reason: 'once');
    // A report that fails is kept, sent later — and only for its account.
    online = false;
    put(bridge, day: 10, at: DateTime(2026, 12, 10, 9));
    await gestures.drainInto(store, 'u1');
    await gestures.reportDays('u1');
    online = true;
    await gestures.reportDays('u2');
    expect(tracked, isEmpty, reason: 'another session never reports u1\'s day');
    await gestures.reportDays('u1');
    expect(tracked, [('widget.colored', DateTime(2026, 12, 10))]);
  });

  test('set-aside gestures come back as outcomes', () async {
    put(bridge, day: 1, c: '#CCCCCC', before: '#123456', at: DateTime(2026, 3, 1, 9));
    put(bridge, tracker: 'gone', at: DateTime(2026, 3, 1, 10));
    final outcomes = await gestures.drainInto(store, 'u1');
    expect(outcomes!.map((o) => o.status), ['changed', 'deleted']);
    gestures.markShown();
    expect(gestures.shownFor('u1'), hasLength(2), reason: 'set aside: let go like the others once a summary is written');
    expect((await store.storedOutcomes()).length, 2);
  });
}
