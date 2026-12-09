import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:dian_dian/data/reminder_plan.dart';
import 'package:dian_dian/data/reminder_texts.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/language_provider.dart';

// Chantier 4, task 2: which reminders to schedule (spec « Le rappel », « Le
// cycle, entièrement local », amended after the choices review).

late tz.Location paris;

tz.TZDateTime at(int y, int m, int d, [int h = 0, int min = 0]) => tz.TZDateTime(paris, y, m, d, h, min);
DateTime day(int y, int m, int d) => DateTime.utc(y, m, d);

ReminderTracker tracker(String title, Reminder reminder, {Set<DateTime> days = const {}, DateTime? createdOn, bool locked = false, bool sleep = false}) =>
    // Made a week before the 8th of December by default: young enough never to count as abandoned.
    ReminderTracker(id: title, title: title, reminder: reminder, days: days, createdOn: createdOn ?? day(2026, 12, 1), locked: locked, sleep: sleep);

const on = ReminderSettings(enabled: true);
const named = ReminderSettings(enabled: true, nameTrackers: true);

List<PlannedReminder> plan(
  tz.TZDateTime now,
  List<ReminderTracker> trackers, {
  ReminderSettings settings = on,
  DateTime? createdOn,
  DateTime? lastOpen,
  DateTime? lastFinalAt,
  Map<String, DateTime> textsUsed = const {},
  int coloured = 0,
  Language lang = Language.fr,
}) =>
    planReminders(
      now: now,
      accountCreatedOn: createdOn ?? day(2026, 11, 1),
      lastOpen: lastOpen ?? now,
      trackers: trackers,
      settings: settings,
      lastFinalAt: lastFinalAt,
      textsUsed: textsUsed,
      lang: lang,
      colouredThisMonth: coloured,
    );

/// The reminders (not the last message) as « moment day h:mm ».
List<String> times(List<PlannedReminder> p) => [
      for (final r in p)
        if (r.moment != ReminderMoment.last) '${r.moment.name} ${r.at.day} ${r.at.hour}:${r.at.minute.toString().padLeft(2, '0')}',
    ];

void main() {
  setUpAll(() {
    tzdata.initializeTimeZones();
    paris = tz.getLocation('Europe/Paris');
  });

  test('Sommeil in the morning, Humeur in the evening, opened at 14:00 with Sommeil filled: this evening, tomorrow morning, tomorrow evening', () {
    final p = plan(at(2026, 12, 8, 14), [
      tracker('Sommeil', Reminder.morning, days: {day(2026, 12, 8)}),
      tracker('Humeur', Reminder.evening),
    ]);
    expect(times(p), ['evening 8 20:30', 'morning 9 9:00', 'evening 9 20:30']);
    expect(p.where((r) => r.moment != ReminderMoment.last).map((r) => r.id), [1, 2, 3]);
  });

  test('only Humeur in the evening: three evenings', () {
    expect(times(plan(at(2026, 12, 8, 14), [tracker('Humeur', Reminder.evening)])), ['evening 8 20:30', 'evening 9 20:30', 'evening 10 20:30']);
  });

  test('a moment whose hour is past, or all of whose trackers are filled that day, is not due; a day coloured ahead neither', () {
    expect(times(plan(at(2026, 12, 8, 21), [tracker('Humeur', Reminder.evening)])), ['evening 9 20:30', 'evening 10 20:30', 'evening 11 20:30']);
    expect(times(plan(at(2026, 12, 8, 14), [tracker('Humeur', Reminder.evening, days: {day(2026, 12, 8), day(2026, 12, 9)})])),
        ['evening 10 20:30', 'evening 11 20:30', 'evening 12 20:30']);
  });

  test('never on the day the account was made; unknown, today counts as that day', () {
    final humeur = [tracker('Humeur', Reminder.evening)];
    expect(times(plan(at(2026, 12, 8, 14), humeur, createdOn: day(2026, 12, 8))).first, 'evening 9 20:30');
    final unknown = planReminders(now: at(2026, 12, 8, 14), accountCreatedOn: null, lastOpen: at(2026, 12, 8, 14), trackers: humeur, settings: on, lang: Language.fr);
    expect(times(unknown).first, 'evening 9 20:30');
  });

  test('a tracker without a day for 14 days, made more than 14 days ago, is left out — judged for each moment\'s day', () {
    final abandoned = tracker('Eau', Reminder.evening, days: {day(2026, 11, 20)}, createdOn: day(2026, 10, 1));
    expect(plan(at(2026, 12, 8, 14), [abandoned]), isEmpty, reason: 'nothing due: nothing at all, not even the last message');
    final young = tracker('Eau', Reminder.evening, createdOn: day(2026, 12, 1));
    expect(times(plan(at(2026, 12, 8, 14), [young])).length, 3, reason: 'a new tracker without a day still reminds');
    final fading = tracker('Eau', Reminder.evening, days: {day(2026, 11, 25)}, createdOn: day(2026, 10, 1));
    expect(times(plan(at(2026, 12, 8, 14), [fading, tracker('Humeur', Reminder.morning)])),
        ['evening 8 20:30', 'morning 9 9:00', 'morning 10 9:00'], reason: '13 days without a day today, 14 tomorrow: tomorrow it is left out');
  });

  test('a tracker on Non, or locked by the free limit, is never named and triggers nothing', () {
    final p = plan(at(2026, 12, 8, 14), [
      tracker('Cycle', Reminder.none),
      tracker('Anxiété', Reminder.evening, locked: true),
      tracker('Humeur', Reminder.evening),
    ], settings: named);
    for (final r in p) {
      expect(r.body.contains('Cycle') || r.body.contains('Anxiété'), isFalse, reason: r.body);
    }
    expect(plan(at(2026, 12, 8, 14), [tracker('Cycle', Reminder.none), tracker('Anxiété', Reminder.evening, locked: true)]), isEmpty);
  });

  test('the names when « Nommer » is on, in the list\'s order, « A, B + N »; none when it is off (the default)', () {
    final three = [tracker('Humeur', Reminder.evening), tracker('Lecture', Reminder.evening), tracker('Eau', Reminder.evening)];
    final withNames = plan(at(2026, 12, 8, 14), three, settings: named);
    expect(withNames.first.body, contains('Humeur, Lecture + 1'));
    final without = plan(at(2026, 12, 8, 14), three);
    for (final r in without) {
      expect(r.body.contains('Humeur') || r.body.contains('Lecture'), isFalse, reason: r.body);
    }
    final generic = reminderTexts(Language.fr).generic.map((t) => t.id).toSet();
    expect(without.where((r) => r.moment != ReminderMoment.last).every((r) => generic.contains(r.textId)), isTrue);
  });

  test('the last message: ten days after the last opening, in the evening — in the morning when no tracker has the evening', () {
    final p = plan(at(2026, 12, 8, 14), [tracker('Humeur', Reminder.evening)]);
    final last = p.singleWhere((r) => r.moment == ReminderMoment.last);
    expect([last.id, last.at.month, last.at.day, last.at.hour, last.at.minute], [9, 12, 18, 20, 30]);
    expect(last.body, reminderTexts(Language.fr).lastMessage);
    final morning = plan(at(2026, 12, 8, 14), [tracker('Sommeil', Reminder.morning)]).singleWhere((r) => r.moment == ReminderMoment.last);
    expect([morning.at.day, morning.at.hour], [18, 9]);
  });

  test('the last message at most once in 60 days', () {
    final humeur = [tracker('Humeur', Reminder.evening)];
    expect(plan(at(2026, 12, 8, 14), humeur, lastFinalAt: at(2026, 10, 30, 20, 30)).where((r) => r.moment == ReminderMoment.last), isEmpty,
        reason: 'the 18th of December is 49 days after');
    expect(plan(at(2026, 12, 8, 14), humeur, lastFinalAt: at(2026, 10, 10, 20, 30)).where((r) => r.moment == ReminderMoment.last), hasLength(1));
  });

  test('switched off: nothing at all', () {
    expect(plan(at(2026, 12, 8, 14), [tracker('Humeur', Reminder.evening)], settings: const ReminderSettings()), isEmpty);
  });

  test('a change of time keeps the hours: 20:30 on the last Sunday of March and of October, in Paris', () {
    final march = plan(at(2027, 3, 27, 14), [tracker('Humeur', Reminder.evening, createdOn: day(2027, 3, 20))]);
    expect(times(march), ['evening 27 20:30', 'evening 28 20:30', 'evening 29 20:30']);
    expect(march[1].at.toUtc().hour, 18, reason: 'summer time: UTC+2');
    final october = plan(at(2027, 10, 30, 14), [tracker('Humeur', Reminder.evening, createdOn: day(2027, 10, 25))]);
    expect(times(october), ['evening 30 20:30', 'evening 31 20:30', 'evening 1 20:30']);
    expect(october[1].at.toUtc().hour, 19, reason: 'winter time: UTC+1');
  });

  test('the texts: three different ones in a plan, never yesterday\'s, the least used first', () {
    final humeur = [tracker('Humeur', Reminder.evening)];
    final p = plan(at(2026, 12, 8, 14), humeur);
    final ids = p.where((r) => r.moment != ReminderMoment.last).map((r) => r.textId).toList();
    expect(ids.toSet(), hasLength(3));
    final used = {for (final t in reminderTexts(Language.fr).generic) t.id: day(2026, 11, 1)}..['wait'] = day(2026, 12, 7);
    final q = plan(at(2026, 12, 8, 14), humeur, textsUsed: used);
    expect(q.first.textId == 'wait', isFalse, reason: 'used yesterday');
    // Every other text already used today (this morning): yesterday's still waits a day.
    final today = {for (final t in reminderTexts(Language.fr).generic) t.id: day(2026, 12, 8)}..['tonight'] = day(2026, 12, 7);
    expect(plan(at(2026, 12, 8, 14), humeur, textsUsed: today).first.textId == 'tonight', isFalse, reason: 'never the same two days in a row');
    final fresh = {for (final t in reminderTexts(Language.fr).generic) t.id: day(2026, 12, 1)}..['tonight'] = day(2026, 10, 1);
    expect(plan(at(2026, 12, 8, 14), humeur, textsUsed: fresh).first.textId, 'tonight', reason: 'the least recently used');
  });

  test('the positive fact only when true (five days or more this month), and only this month', () {
    List<String> idsFor(int coloured, tz.TZDateTime now) => [
          for (final r in plan(now, [tracker('Humeur', Reminder.evening, days: {day(2026, 12, 30)})], coloured: coloured, textsUsed: {
            for (final t in reminderTexts(Language.fr).generic)
              if (t.id != 'month') t.id: day(2026, 12, 7),
          }))
            r.textId,
        ];
    expect(idsFor(4, at(2026, 12, 8, 14)).contains('month'), isFalse);
    expect(idsFor(12, at(2026, 12, 8, 14)).first, 'month');
    expect(idsFor(12, at(2026, 12, 31, 21)).contains('month'), isFalse, reason: 'its reminders fall in January');
  });

  test('« your night » only when every tracker of the morning comes from Sommeil', () {
    final used = {for (final t in reminderTexts(Language.fr).named) if (t.id != 'night') t.id: day(2026, 12, 7)};
    final sleep = plan(at(2026, 12, 8, 6), [tracker('Sommeil', Reminder.morning, sleep: true)], settings: named, textsUsed: used);
    expect(sleep.first.textId, 'night');
    expect(sleep.first.body, 'Sommeil attend la couleur de votre nuit.');
    final mixed = plan(at(2026, 12, 8, 6), [tracker('Sommeil', Reminder.morning, sleep: true), tracker('Méditation', Reminder.morning)],
        settings: named, textsUsed: used);
    expect(mixed.map((r) => r.textId), isNot(contains('night')));
  });

  test('a plan keeps what it needs: its times, moments and texts, and reads back', () {
    final p = plan(at(2026, 12, 8, 14), [tracker('Humeur', Reminder.evening)]);
    final back = [for (final j in p.map((r) => r.toJson())) KeptReminder.fromJson(j)!];
    expect(back.map((k) => [k.id, k.at.millisecondsSinceEpoch, k.moment, k.textId]), p.map((r) => [r.id, r.at.millisecondsSinceEpoch, r.moment, r.textId]));
  });

  // Chantier 12, lot 2: what a gesture on widget 5 may cancel.
  test('each reminder knows its day and the trackers it waits for', () {
    final p = plan(at(2026, 12, 8, 14), [
      tracker('Sommeil', Reminder.morning, days: {day(2026, 12, 8)}),
      tracker('Humeur', Reminder.evening),
      tracker('Lecture', Reminder.evening, days: {day(2026, 12, 9)}),
    ]);
    expect([for (final r in p) (r.id, r.day, r.trackers.join(','))], [
      (1, day(2026, 12, 8), 'Humeur,Lecture'),
      (2, day(2026, 12, 9), 'Sommeil'),
      (3, day(2026, 12, 9), 'Humeur'),
      (9, day(2026, 12, 18), ''),
    ]);
    expect(widgetReminders('u1', p), {
      'account': 'u1',
      'items': [
        for (final r in p) {'id': r.id, 'at': r.at.toUtc().toIso8601String(), 'day': '${r.day.year}-${r.day.month}-${r.day.day.toString().padLeft(2, '0')}', 'trackers': r.trackers},
      ],
    });
    expect((widgetReminders('u1', p)['items'] as List).first['day'], '2026-12-08');
  });

  test('a reminder\'s day is the phone\'s, not UTC\'s', () {
    final la = tz.getLocation('America/Los_Angeles');
    final p = planReminders(
      now: tz.TZDateTime(la, 2026, 12, 8, 14),
      accountCreatedOn: day(2026, 11, 1),
      lastOpen: tz.TZDateTime(la, 2026, 12, 8, 14),
      trackers: [tracker('Humeur', Reminder.evening)],
      settings: on,
      lang: Language.fr,
    );
    expect(p.first.at.toUtc().day, 9, reason: '20:30 in Los Angeles is the next day in UTC');
    expect(p.first.day, day(2026, 12, 8));
    expect((widgetReminders('u1', p)['items'] as List).first['day'], '2026-12-08');
  });
}
