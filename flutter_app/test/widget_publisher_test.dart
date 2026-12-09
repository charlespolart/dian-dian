import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/local_store.dart';
import 'package:dian_dian/data/mutation.dart';
import 'package:dian_dian/data/widget_summary.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/legends_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/providers/theme_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/widget_bridge.dart';
import 'package:dian_dian/services/widget_gestures.dart';
import 'package:dian_dian/services/widget_publisher.dart';

import 'helpers.dart';

// Chantier 12, task 2: the app writes the widgets' summary (spec « Le
// résumé partagé »; plan amendments A2, A9, A12).

class FakeBridge implements WidgetBridge {
  final log = <String>[];
  final saved = <String?>[];
  Set<String> installed = {};

  @override
  Future<void> save(String? json) async {
    saved.add(json);
    log.add(json == null ? 'remove' : 'save');
  }

  @override
  Future<void> refresh() async => log.add('refresh');

  @override
  Future<Set<String>> installedKinds() async => installed;

  /// The widgets' entries (lot 2).
  final entriesStore = <String, String>{};

  @override
  Future<Map<String, String>> entries(String prefix) async => {
        for (final e in entriesStore.entries)
          if (e.key.startsWith(prefix)) e.key: e.value,
      };
  @override
  Future<void> remove(List<String> keys) async {
    if (keys.isEmpty) return;
    log.add('remove ${keys.join(',')}');
    keys.forEach(entriesStore.remove);
  }
  @override
  Future<void> saveReminders(String? json) async {}
  @override
  Stream<void> get arrived => const Stream.empty();
}

class Rig {
  final bridge = FakeBridge();
  final events = <String>[];
  late final PagesProvider pages = PagesProvider(audio: AudioService.silent())..applyBootstrap([pageJson('a', title: 'Humeur')]);
  late final CellsProvider cells = CellsProvider(audio: AudioService.silent());
  final legends = LegendsProvider(audio: AudioService.silent());
  final premium = PremiumProvider();
  final language = LanguageProvider();
  final theme = ThemeProvider();
  DateTime now = DateTime(2026, 12, 9, 14);
  bool trackWorks = true;
  // A report on a slow network: set, the events wait for it.
  Completer<bool>? network;
  // The widgets' days reported (lot 2), by account.
  final reportedFor = <String>[];
  // The widgets' gestures (lot 2), when the test has some.
  WidgetGestures? gestures;
  late final WidgetPublisher publisher = WidgetPublisher(
    gestures: gestures,
    bridge: bridge,
    pages: pages,
    cells: cells,
    legends: legends,
    premium: premium,
    language: language,
    theme: theme,
    clock: () => now,
    track: (e) async {
      if (network != null && !await network!.future) return false;
      if (trackWorks) events.add(e);
      return trackWorks;
    },
    debounce: const Duration(milliseconds: 5),
    reportDays: (account) async => reportedFor.add(account),
  );

  void fullCopy() => cells.applyCopy({
        'a': {2025: YearCells.fromList('a', 2025, []), 2026: YearCells.fromList('a', 2026, [])},
      });

  Map<String, dynamic> get last => jsonDecode(bridge.saved.lastWhere((s) => s != null)!) as Map<String, dynamic>;
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

/// A copy that takes every gesture.
class TakingStore implements LocalStore {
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
  }) async =>
      (fate: GestureFate.taken, outcome: null);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a gesture\'s entry goes once a summary that shows it is saved (final review, I1)', () async {
    final rig = Rig();
    // The gestures read and remove through the same storage as the summary.
    final gestures = rig.gestures = WidgetGestures(bridge: rig.bridge, track: (name, {DateTime? day}) async => true);
    rig.fullCopy();
    await rig.publisher.sessionStarted('u1');
    await settle();
    const key = 'dd_widget_gesture.g1';
    rig.bridge.entriesStore[key] = jsonEncode({
      'id': 'g1', 'account': 'u1', 'tracker': 'a', 'day': '2026-12-09', 'c': '#BBBBBB', 'l': null, 'before': null, 'noted': false,
      't': DateTime(2026, 12, 9, 14).millisecondsSinceEpoch,
    });
    await gestures.drainInto(TakingStore(), 'u1');
    // A summary written before the app shows the copy that took it: the
    // gesture is not in it, its entry stays.
    rig.pages.applyBootstrap([pageJson('a', title: 'Humeur !')]);
    await settle();
    expect(rig.bridge.saved.length, 2);
    expect(rig.bridge.entriesStore, contains(key));
    // The copy is shown: the next summary holds the day, then the entry goes.
    rig.cells.applyCopy({
      'a': {
        2025: YearCells.fromList('a', 2025, []),
        2026: YearCells.fromList('a', 2026, [CellModel(pageId: 'a', year: 2026, month: 12, day: 9, color: '#BBBBBB', updatedAt: '')]),
      },
    });
    gestures.markShown();
    await settle();
    expect(rig.bridge.entriesStore, isEmpty);
    final removal = rig.bridge.log.indexOf('remove $key');
    expect(rig.bridge.log.sublist(0, removal), contains('save'));
    final before = rig.bridge.saved.lastWhere((s) => s != null)!;
    expect((((jsonDecode(before) as Map)['trackers'] as List).single as Map)['colors'], [
      {'c': '#BBBBBB', 'l': '', 'id': null},
    ], reason: 'the summary saved before the removal shows the gesture');
  });

  test('waits for the full copy before the first write', () async {
    final rig = Rig();
    rig.cells.applyBootstrap(2026, {'a': <dynamic>[]});
    await rig.publisher.sessionStarted('u1');
    await settle();
    expect(rig.bridge.saved, isEmpty);
    rig.fullCopy();
    await settle();
    expect(rig.bridge.saved, hasLength(1));
    expect([for (final t in rig.last['trackers'] as List) (t as Map)['name']], ['Humeur']);
  });

  test('a session started with its full copy writes once', () async {
    final rig = Rig()..fullCopy();
    await rig.publisher.sessionStarted('u1');
    await settle();
    expect(rig.bridge.log, ['save', 'refresh']);
  });

  test('an opening reports the days coloured from widget 5, for the session\'s account (lot 2)', () async {
    final rig = Rig()..fullCopy();
    await rig.publisher.sessionStarted('u1');
    await rig.publisher.opened();
    expect(rig.reportedFor, ['u1', 'u1']);
    await rig.publisher.sessionEnded();
    await rig.publisher.opened();
    expect(rig.reportedFor, hasLength(2), reason: 'no session, no report');
  });

  test('the summary names the session\'s account (lot 2)', () async {
    final rig = Rig()..fullCopy();
    await rig.publisher.sessionStarted('u1');
    await settle();
    expect(rig.last['account'], 'u1');
  });

  test('a day set writes once, one debounce later, then refreshes', () async {
    final rig = Rig()..fullCopy();
    await rig.publisher.sessionStarted('u1');
    await settle();
    rig.bridge.log.clear();
    rig.cells.setContext(pageId: 'a', year: 2026);
    await rig.cells.setCell(12, 8, '#AAAAAA');
    await rig.cells.setCell(12, 9, '#BBBBBB');
    expect(rig.bridge.log, isEmpty, reason: 'not before the debounce');
    await settle();
    expect(rig.bridge.log, ['save', 'refresh']);
    final days = ((rig.last['trackers'] as List).single as Map)['days'] as List;
    expect(days.where((d) => d != -1), hasLength(2));
  });

  test('nothing is written again when the summary did not change', () async {
    final rig = Rig()..fullCopy();
    await rig.publisher.sessionStarted('u1');
    await settle();
    rig.bridge.log.clear();
    rig.cells.setContext(pageId: 'a', year: 2026); // navigation notifies the providers
    rig.legends.setPageId('a');
    await settle();
    await rig.publisher.opened();
    await settle();
    expect(rig.bridge.log, isEmpty);
  });

  test('a theme change and a language change rewrite it', () async {
    final rig = Rig()..fullCopy();
    addTearDown(() => rig.theme.applyServerSettings('defaultTheme'));
    await rig.publisher.sessionStarted('u1');
    await settle();
    expect((rig.last['theme'] as Map)['shell'], '#FAF5EA');
    rig.theme.applyServerSettings('midnight');
    await settle();
    expect((rig.last['theme'] as Map)['shell'], '#222240');
    rig.language.applyServerSettings('en');
    await settle();
    expect((rig.last['words'] as Map)['toColour'], 'To color in');
  });

  test('a tracker that becomes locked leaves the summary', () async {
    final rig = Rig();
    rig.pages.applyBootstrap([pageJson('a', title: 'Humeur'), pageJson('b', position: 1), pageJson('c', position: 2), pageJson('d', position: 3)]);
    rig.cells.applyCopy({
      for (final id in ['a', 'b', 'c', 'd']) id: {2025: YearCells.fromList(id, 2025, []), 2026: YearCells.fromList(id, 2026, [])},
    });
    rig.premium.applyServerPremium(true);
    await rig.publisher.sessionStarted('u1');
    await settle();
    expect(rig.last['trackers'] as List, hasLength(4));
    rig.premium.applyServerPremium(false);
    await settle();
    expect((rig.last['trackers'] as List).length, lessThan(4));
  });

  test('session end removes the summary and refreshes', () async {
    final rig = Rig()..fullCopy();
    await rig.publisher.sessionStarted('u1');
    await settle();
    rig.bridge.log.clear();
    rig.cells.setContext(pageId: 'a', year: 2026);
    await rig.cells.setCell(12, 9, '#AAAAAA'); // a debounce pending
    await rig.publisher.sessionEnded();
    await settle();
    expect(rig.bridge.log, ['remove', 'refresh']);
    await rig.cells.setCell(12, 8, '#AAAAAA');
    await settle();
    expect(rig.bridge.log, ['remove', 'refresh'], reason: 'nothing written without a session');
  });

  test('a pending write is flushed when the app goes to the background', () async {
    final rig = Rig()..fullCopy();
    final slow = WidgetPublisher(
      bridge: rig.bridge, pages: rig.pages, cells: rig.cells, legends: rig.legends, premium: rig.premium,
      language: rig.language, theme: rig.theme, clock: () => rig.now, track: (_) async => true,
      debounce: const Duration(seconds: 30),
    );
    await slow.sessionStarted('u1');
    await settle();
    rig.bridge.log.clear();
    rig.cells.setContext(pageId: 'a', year: 2026);
    await rig.cells.setCell(12, 9, '#AAAAAA');
    await slow.flush();
    expect(rig.bridge.log, ['save', 'refresh']);
    await slow.sessionEnded();
  });

  test('installed widgets are reported once a day', () async {
    final rig = Rig()..fullCopy();
    rig.bridge.installed = {'today', 'lock'};
    await rig.publisher.sessionStarted('u1');
    await settle();
    expect(rig.events..sort(), ['widget.installed.lock', 'widget.installed.today']);
    rig.events.clear();
    await rig.publisher.opened();
    await settle();
    expect(rig.events, isEmpty, reason: 'once a day');
    rig.now = DateTime(2026, 12, 10, 9);
    await rig.publisher.opened();
    await settle();
    expect(rig.events, hasLength(2));
  });

  test('a report the server did not take is made again at the next opening', () async {
    final rig = Rig()..fullCopy();
    rig.bridge.installed = {'year'};
    rig.trackWorks = false;
    await rig.publisher.sessionStarted('u1');
    await settle();
    rig.trackWorks = true;
    await rig.publisher.opened();
    await settle();
    expect(rig.events, ['widget.installed.year']);
  });

  test('an opening on a new day rewrites the summary for the new year', () async {
    final rig = Rig()..fullCopy();
    await rig.publisher.sessionStarted('u1');
    await settle();
    expect(((rig.last['trackers'] as List).single as Map)['from'], '2025-12-25');
    rig.now = DateTime(2027, 1, 1, 9);
    rig.cells.applyCopy({
      'a': {
        2026: YearCells.fromList('a', 2026, [CellModel(pageId: 'a', year: 2026, month: 12, day: 30, color: '#AAAAAA', updatedAt: '')]),
        2027: YearCells.fromList('a', 2027, []),
      },
    });
    await settle();
    await rig.publisher.opened();
    await settle();
    final t = (rig.last['trackers'] as List).single as Map;
    expect(t['from'], '2026-12-25');
    expect((t['days'] as List)[5], 0, reason: 'Dec 30 of the year before');
  });

  test('installed kinds are read from the iOS kind or the Android class', () {
    expect(widgetKindOf(iOSKind: 'DianDianToday'), 'today');
    expect(widgetKindOf(iOSKind: 'DianDianLock'), 'lock');
    expect(widgetKindOf(androidClassName: '.widgets.MonthWidget'), 'month');
    expect(widgetKindOf(androidClassName: 'app.mydiandian.widgets.YearWidget'), 'year');
    expect(widgetKindOf(androidClassName: '.widgets.TrackersWidget'), 'trackers');
    expect(widgetKindOf(iOSKind: 'Other', androidClassName: '.Other'), isNull);
    // Lot 2: widget 5.
    expect(widgetKindOf(iOSKind: 'DianDianColor'), 'color');
    expect(widgetKindOf(androidClassName: '.widgets.ColorWidget'), 'color');
    expect(widgetAndroidClasses.values, everyElement(startsWith('app.mydiandian.widgets.')));
  });

  test('a report waiting on a slow network holds back neither the writes nor the removal', () async {
    // Final review, I1: the day's report goes over the network; the summary
    // is written, flushed and removed on the phone, whatever it waits for.
    final rig = Rig()..fullCopy();
    rig.bridge.installed = {'today', 'year'};
    rig.network = Completer<bool>();
    unawaited(rig.publisher.sessionStarted('u1'));
    await settle();
    expect(rig.bridge.log, ['save', 'refresh'], reason: 'the first write');
    rig.cells.setContext(pageId: 'a', year: 2026);
    await rig.cells.setCell(12, 9, '#AAAAAA');
    await rig.publisher.flush();
    expect(rig.bridge.log, ['save', 'refresh', 'save', 'refresh'], reason: 'the flush on going to the background');
    unawaited(rig.publisher.opened());
    unawaited(rig.publisher.sessionEnded());
    await settle();
    expect(rig.bridge.log.sublist(4), ['remove', 'refresh'], reason: 'the sign-out');
    expect(rig.events, isEmpty);
    rig.network!.complete(true);
    await settle();
    expect(rig.events.toSet(), {'widget.installed.today', 'widget.installed.year'});
  });

  test('an account switch writes the new account\'s trackers, once', () async {
    final rig = Rig()..fullCopy();
    await rig.publisher.sessionStarted('u1');
    await settle();
    await rig.publisher.sessionEnded();
    rig.pages.clear();
    rig.cells.clear();
    await settle();
    rig.bridge.log.clear();
    rig.bridge.saved.clear();
    await rig.publisher.sessionStarted('u2');
    rig.pages.applyBootstrap([pageJson('b', title: 'Sommeil')]);
    rig.cells.applyCopy({
      'b': {2025: YearCells.fromList('b', 2025, []), 2026: YearCells.fromList('b', 2026, [])},
    });
    await settle();
    expect(rig.bridge.log, ['save', 'refresh']);
    expect([for (final t in rig.last['trackers'] as List) (t as Map)['name']], ['Sommeil']);
  });

  test('the summary is keyed for the natives', () {
    expect(widgetSummaryKey, 'dd_widget_summary');
  });
}
