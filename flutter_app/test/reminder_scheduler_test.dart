import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:dian_dian/data/reminder_plan.dart';
import 'package:dian_dian/models/cell_model.dart';
import 'package:dian_dian/models/year_cells.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/reminder_scheduler.dart';
import 'package:dian_dian/services/reminders.dart';

import 'helpers.dart';
import 'reminder_fakes.dart';

// Chantier 4, task 4: the cycle on the phone (spec « Le cycle, entièrement
// local », amended after the choices review).

late tz.Location paris;

class Rig {
  final device = FakeNotificationsDevice();
  final events = <String>[];
  final seen = MemoryInstallMark();
  late final Reminders reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
  late final PagesProvider pages;
  late final CellsProvider cells;
  final premium = PremiumProvider();
  final language = LanguageProvider();
  tz.TZDateTime now;
  late final ReminderScheduler scheduler;
  // A slow network: set, the events wait for it.
  Completer<bool>? network;

  Rig({required List<Map<String, dynamic>> trackers, Map<String, List<DateTime>> days = const {}, bool fullCopy = true, tz.TZDateTime? at})
      : now = at ?? tz.TZDateTime(paris, 2026, 12, 8, 14) {
    pages = PagesProvider(audio: AudioService.silent())..applyBootstrap(trackers);
    cells = CellsProvider(audio: AudioService.silent());
    final byPage = {
      for (final t in trackers)
        t['id'] as String: <int, List<CellModel>>{
          2025: [],
          2026: [for (final d in days[t['id']] ?? const <DateTime>[]) CellModel(pageId: t['id'] as String, year: d.year, month: d.month, day: d.day, color: '#AAAAAA', updatedAt: '')],
        },
    };
    if (fullCopy) {
      cells.applyCopy({for (final e in byPage.entries) e.key: {for (final y in e.value.entries) y.key: YearCells.fromList(e.key, y.key, y.value)}});
    } else {
      cells.applyBootstrap(2026, {for (final t in trackers) t['id'] as String: <dynamic>[]});
    }
    scheduler = ReminderScheduler(
      reminders: reminders,
      pages: pages,
      cells: cells,
      premium: premium,
      language: language,
      clock: () => now,
      track: (e) async {
        if (network != null && !await network!.future) return false;
        events.add(e);
        return true;
      },
      grantedSeen: seen,
      debounce: Duration.zero,
    );
  }

  Future<void> start({bool enabled = true}) async {
    await reminders.start(channelName: 'Rappels');
    await scheduler.load();
    if (enabled) await scheduler.update(scheduler.settings.copyWith(enabled: true));
    await scheduler.sessionStarted('u1', accountCreatedAt: DateTime.utc(2026, 11, 1));
  }

  List<String> get scheduled => [
        for (final r in (device.scheduled.values.toList()..sort((a, b) => a.id.compareTo(b.id))))
          '${r.id} ${r.moment.name} ${r.at.month}-${r.at.day}',
      ];
}

Map<String, dynamic> trackerJson(String id, String reminder, {String createdAt = '2026-12-01T10:00:00.000Z'}) =>
    {...pageJson(id, title: id, createdAt: createdAt), 'reminder': reminder, 'cadence': 'daily'};

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    tzdata.initializeTimeZones();
    paris = tz.getLocation('Europe/Paris');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a session that starts schedules the plan; a day coloured takes that moment away', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.start();
    expect(rig.scheduled, ['1 evening 12-8', '2 evening 12-9', '3 evening 12-10', '9 last 12-18']);
    rig.cells.setContext(pageId: 'Humeur', year: 2026);
    await rig.cells.setCell(12, 8, '#AAAAAA');
    await settle();
    expect(rig.scheduled, ['1 evening 12-9', '2 evening 12-10', '3 evening 12-11', '9 last 12-18']);
  });

  test('a sync that brings today\'s day takes the reminder away', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.start();
    rig.cells.applyCopy({
      'Humeur': {2025: YearCells.fromList('Humeur', 2025, []), 2026: YearCells.fromList('Humeur', 2026, [CellModel(pageId: 'Humeur', year: 2026, month: 12, day: 8, color: '#AAAAAA', updatedAt: '')])},
    });
    await settle();
    expect(rig.scheduled.first, '1 evening 12-9');
  });

  test('before the full copy, the schedule is left as it is', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')], fullCopy: false);
    await rig.start();
    expect(rig.device.log.where((l) => l.startsWith('cancel') || l.startsWith('schedule')), isEmpty);
  });

  test('a session that ends takes its reminders with it: they named its trackers', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.start();
    await rig.scheduler.sessionEnded();
    expect(rig.scheduled, isEmpty);
    rig.cells.setContext(pageId: 'Humeur', year: 2026);
    await rig.cells.setCell(12, 9, '#AAAAAA');
    await settle();
    expect(rig.scheduled, isEmpty, reason: 'nothing scheduled again without a session');
  });

  test('the plan is not applied again when nothing changed', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.start();
    final before = rig.device.log.length;
    rig.cells.setContext(pageId: 'Humeur', year: 2025);
    await settle();
    expect(rig.device.log.length, before);
  });

  test('switched off: nothing scheduled, reminder.disabled', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.start();
    await rig.scheduler.update(rig.scheduler.settings.copyWith(enabled: false));
    expect(rig.scheduled, isEmpty);
    expect(rig.events, contains('reminder.disabled'));
  });

  test('a new language: the reminders take its words', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.language.setLang(Language.fr);
    await rig.start();
    final fr = rig.device.scheduled[1]!.body;
    await rig.language.setLang(Language.en);
    await settle();
    expect(rig.device.scheduled[1]!.body == fr, isFalse);
    expect(rig.device.channel, 'Reminders', reason: 'the channel too');
  });

  test('the permission withdrawn in the phone\'s settings: told once, nothing scheduled', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.start();
    expect(await rig.seen.read(), isTrue, reason: 'granted, seen on this install');
    rig.device.isGranted = false;
    await rig.scheduler.opened();
    await rig.scheduler.opened();
    expect(rig.events.where((e) => e == 'reminder.permission_revoked'), hasLength(1));
    expect(rig.scheduled, isEmpty);
  });

  test('allowed only after the prompt\'s « Oui »: the same plan goes out then', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    rig.device.isGranted = false;
    await rig.start();
    expect(rig.scheduled, isEmpty);
    rig.device.isGranted = true;
    await rig.scheduler.reschedule();
    expect(rig.scheduled, hasLength(4));
  });

  test('restored onto a new phone (the settings came back, not the permission): no « withdrawn »', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    rig.device.isGranted = false;
    await rig.start();
    expect(rig.events, isNot(contains('reminder.permission_revoked')));
  });

  test('an opening: app.open once a day, and what the kept plan tells', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.start();
    expect(rig.events.where((e) => e == 'app.open'), hasLength(1));
    await rig.scheduler.opened();
    expect(rig.events.where((e) => e == 'app.open'), hasLength(1), reason: 'once a day');

    // The three reminders and the last message went without an opening; the app opens 30 min after the last message.
    rig.now = tz.TZDateTime(paris, 2026, 12, 18, 21);
    await rig.scheduler.opened();
    expect(rig.events, containsAll(['reminder.silence_return', 'reminder.final_open_48h']));
    final prefs = await SharedPreferences.getInstance();
    expect(DateTime.parse(prefs.getString('reminders_final_at')!).isAtSameMomentAs(tz.TZDateTime(paris, 2026, 12, 18, 20, 30)), isTrue);
    expect((jsonDecode(prefs.getString('reminders_texts_used')!) as Map).length, greaterThanOrEqualTo(3));
  });

  test('an opening within two hours of a reminder\'s hour: reminder.open_2h, once', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.start();
    rig.now = tz.TZDateTime(paris, 2026, 12, 8, 21);
    await rig.scheduler.opened();
    await rig.scheduler.opened();
    expect(rig.events.where((e) => e == 'reminder.open_2h'), hasLength(1));
  });

  test('a tap: the one empty tracker of its moment opens; otherwise the list', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening'), trackerJson('Sommeil', 'morning'), trackerJson('Lecture', 'evening')],
        days: {'Lecture': [DateTime(2026, 12, 8)]});
    await rig.start();
    expect(rig.scheduler.tapTarget(ReminderMoment.evening), 'Humeur');
    expect(rig.scheduler.tapTarget(ReminderMoment.morning), 'Sommeil');
    expect(rig.scheduler.tapTarget(ReminderMoment.last), isNull);
    rig.cells.setContext(pageId: 'Humeur', year: 2026);
    await rig.cells.setCell(12, 8, '#AAAAAA');
    expect(rig.scheduler.tapTarget(ReminderMoment.evening), isNull, reason: 'filled since: the list');
    rig.pages.applyPages([for (final p in rig.pages.pages) if (p.id != 'Sommeil') p]);
    expect(rig.scheduler.tapTarget(ReminderMoment.morning), isNull, reason: 'deleted since');
  });

  test('a tap on a moment whose one empty tracker is locked by the free limit: the list', () async {
    final rig = Rig(trackers: [
      trackerJson('A', 'none', createdAt: '2026-11-01T00:00:00.000Z'),
      trackerJson('B', 'none', createdAt: '2026-11-02T00:00:00.000Z'),
      trackerJson('C', 'none', createdAt: '2026-11-03T00:00:00.000Z'),
      trackerJson('Anxiété', 'evening', createdAt: '2026-12-01T00:00:00.000Z'),
    ]);
    await rig.start();
    expect(rig.scheduler.tapTarget(ReminderMoment.evening), isNull);
    expect(rig.scheduled, isEmpty, reason: 'its only tracker with a reminder is locked');
  });

  // --- After the final review ---------------------------------------------

  test('I1: « Oui » turns them on, asks, and knows the answer: the settings never say « off » after it', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    rig.device.isGranted = false;
    await rig.start(enabled: false);
    expect(rig.scheduler.granted, isFalse);
    await rig.scheduler.turnOn(nameTrackers: true, ask: () async {
      rig.device.isGranted = true;
      return true;
    });
    expect([rig.scheduler.settings.enabled, rig.scheduler.settings.nameTrackers, rig.scheduler.granted], [true, true, true]);
    expect(await rig.seen.read(), isTrue, reason: 'a later withdrawal is told');
    expect(rig.scheduled, hasLength(4));
  });

  test('I2: the earlier creation day wins across launches (born offline Monday, seen by the server Tuesday)', () async {
    SharedPreferences.setMockInitialValues({'account_created_at_u1': DateTime.utc(2026, 12, 7, 21).toIso8601String()});
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')], at: tz.TZDateTime(paris, 2026, 12, 8, 14));
    await rig.reminders.start(channelName: 'Rappels');
    await rig.scheduler.load();
    await rig.scheduler.update(rig.scheduler.settings.copyWith(enabled: true));
    await rig.scheduler.sessionStarted('u1', accountCreatedAt: DateTime.utc(2026, 12, 8, 9));
    expect(rig.scheduled.first, '1 evening 12-8', reason: 'Tuesday is J1, not the creation day');
  });

  test('M1: the channel takes the app\'s language at each opening', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.reminders.start(channelName: 'Reminders'); // the shell starts before the saved language is read
    await rig.language.setLang(Language.fr);
    await rig.scheduler.sessionStarted('u1', accountCreatedAt: DateTime.utc(2026, 11, 1));
    expect(rig.device.channel, 'Rappels');
  });

  test('M2: a tap never counts an abandoned tracker as waiting', () async {
    final rig = Rig(trackers: [
      trackerJson('Humeur', 'evening'),
      trackerJson('Lecture', 'evening', createdAt: '2026-06-01T00:00:00.000Z'),
    ]);
    await rig.start();
    expect(rig.scheduler.tapTarget(ReminderMoment.evening), 'Humeur');
  });

  test('M5: one thing at a time — a session that ends while a plan goes out leaves nothing behind; two openings count once', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.start();
    final again = rig.scheduler.reschedule();
    final end = rig.scheduler.sessionEnded();
    await Future.wait([again, end]);
    expect(rig.scheduled, isEmpty);
    final other = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await other.start();
    other.now = tz.TZDateTime(paris, 2026, 12, 9, 10);
    other.events.clear();
    await Future.wait([other.scheduler.opened(), other.scheduler.opened()]);
    expect(other.events.where((e) => e == 'app.open'), hasLength(1), reason: 'two openings at once: the 9th counted once');
  });

  test('a slow network holds back neither the landing, the plan nor the removal at a sign-out', () async {
    // Widgets final review, I1: the day's app.open goes over the network; the
    // session's start (which the launch's reminder and widget taps wait for),
    // the plan and the removal are the phone's own work.
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    rig.network = Completer<bool>();
    await rig.start().timeout(const Duration(seconds: 2));
    expect(rig.scheduled, ['1 evening 12-8', '2 evening 12-9', '3 evening 12-10', '9 last 12-18']);
    await rig.scheduler.opened().timeout(const Duration(seconds: 2));
    await rig.scheduler.sessionEnded().timeout(const Duration(seconds: 2));
    expect(rig.scheduled, isEmpty);
    expect(rig.events, isEmpty);
    rig.network!.complete(true);
    await settle();
    expect(rig.events.where((e) => e == 'app.open'), hasLength(1), reason: 'sent once, when the network answers');
  });

  test('M6: the settings are read before the session\'s plan, whoever comes first', () async {
    SharedPreferences.setMockInitialValues({'reminders_enabled': true});
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.reminders.start(channelName: 'Rappels');
    await rig.scheduler.sessionStarted('u1', accountCreatedAt: DateTime.utc(2026, 11, 1));
    expect(rig.scheduled, hasLength(4), reason: 'on, as kept — not the defaults');
  });

  test('M7: a reminder gone before a day coloured is still counted at the next opening', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening'), trackerJson('Eau', 'evening')]);
    await rig.start();
    final evening = rig.device.scheduled[1]!.textId;
    rig.now = tz.TZDateTime(paris, 2026, 12, 8, 20, 35); // the 20:30 reminder went, the app still open
    rig.cells.setContext(pageId: 'Humeur', year: 2026);
    await rig.cells.setCell(12, 8, '#AAAAAA');
    await settle();
    rig.now = tz.TZDateTime(paris, 2026, 12, 8, 21);
    await rig.scheduler.opened();
    expect(rig.events, contains('reminder.open_2h'));
    final used = jsonDecode((await SharedPreferences.getInstance()).getString('reminders_texts_used')!) as Map;
    expect(used[evening], startsWith('2026-12-08'));
  });

  test('M10c: with the reminders off, a withdrawn permission is not theirs to count', () async {
    final rig = Rig(trackers: [trackerJson('Humeur', 'evening')]);
    await rig.start(enabled: false);
    expect(await rig.seen.read(), isFalse, reason: 'allowed by default (Android 12-), never asked by the reminders');
    rig.device.isGranted = false;
    await rig.scheduler.opened();
    expect(rig.events, isNot(contains('reminder.permission_revoked')));
  });
}

