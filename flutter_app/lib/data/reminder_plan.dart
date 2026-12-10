import 'package:timezone/timezone.dart' as tz;

import '../models/tracker_settings.dart';
import '../providers/language_provider.dart';
import 'reminder_texts.dart';

/// The reminders (chantier 4, spec « Le rappel », « Le cycle, entièrement
/// local », amended after the choices review): which notifications to
/// schedule, computed from what the phone knows, as a pure function. The
/// plugin only schedules the list.

/// The moment of a reminder; [last] is the last message, ten days after the
/// last opening.
enum ReminderMoment { morning, evening, last }

/// A tracker as the reminders see it.
class ReminderTracker {
  final String id;
  final String title;
  final Reminder reminder;

  /// Its coloured days, as `DateTime.utc(y, m, d)` (any year the phone has).
  final Set<DateTime> days;

  /// The day it was made (`DateTime.utc(y, m, d)`).
  final DateTime createdOn;

  /// Locked by the free limit: never named, never reminds (a reminder for a
  /// tracker that opens only after paying would be a promotion).
  final bool locked;

  /// Made from the Sommeil template: « la couleur de votre nuit ».
  final bool sleep;

  const ReminderTracker({
    required this.id,
    required this.title,
    required this.reminder,
    required this.days,
    required this.createdOn,
    this.locked = false,
    this.sleep = false,
  });
}

/// The reminders' settings, local to the phone (spec « Réglages »).
class ReminderSettings {
  final bool enabled;

  /// Minutes after midnight: 9:00 and 20:30 by default.
  final int morningMinutes;
  final int eveningMinutes;

  /// « Afficher le nom des trackers dans les rappels », off by default (spec « Vie privée »).
  final bool nameTrackers;

  const ReminderSettings({this.enabled = false, this.morningMinutes = 9 * 60, this.eveningMinutes = 20 * 60 + 30, this.nameTrackers = false});

  ReminderSettings copyWith({bool? enabled, int? morningMinutes, int? eveningMinutes, bool? nameTrackers}) => ReminderSettings(
        enabled: enabled ?? this.enabled,
        morningMinutes: morningMinutes ?? this.morningMinutes,
        eveningMinutes: eveningMinutes ?? this.eveningMinutes,
        nameTrackers: nameTrackers ?? this.nameTrackers,
      );
}

/// A notification to schedule: ids 1 to 3 for the reminders in time order,
/// 9 for the last message.
class PlannedReminder {
  final int id;
  final tz.TZDateTime at;
  final ReminderMoment moment;
  final String body;
  final String textId;

  /// Its calendar day on the phone (`DateTime.utc(y, m, d)`), and the
  /// trackers it waits for — none for the last message: what a gesture on
  /// widget 5 may cancel (chantier 12, lot 2).
  final DateTime day;
  final List<String> trackers;

  PlannedReminder({required this.id, required this.at, required this.moment, required this.body, required this.textId, this.trackers = const []})
      : day = DateTime.utc(at.year, at.month, at.day);

  /// What is kept of it once applied (no text: it may name a tracker).
  Map<String, dynamic> toJson() => {'id': id, 'at': at.toUtc().toIso8601String(), 'moment': moment.name, 'textId': textId};
}

/// The plan as the widgets read it (`dd_widget_reminders`, lot 2): a gesture
/// that colours the last tracker a reminder waits for cancels it, and the
/// last message goes with any gesture. [account]: the plan's session.
Map<String, dynamic> widgetReminders(String account, List<PlannedReminder> plan) {
  String two(int n) => n.toString().padLeft(2, '0');
  return {
    'account': account,
    'items': [
      for (final r in plan)
        {'id': r.id, 'at': r.at.toUtc().toIso8601String(), 'day': '${r.day.year}-${two(r.day.month)}-${two(r.day.day)}', 'trackers': r.trackers},
    ],
  };
}

/// A reminder of the plan kept on the phone, read back at the next opening.
class KeptReminder {
  final int id;
  final DateTime at;
  final ReminderMoment moment;
  final String textId;
  const KeptReminder({required this.id, required this.at, required this.moment, required this.textId});

  static KeptReminder? fromJson(Object? json) {
    if (json is! Map) return null;
    final at = DateTime.tryParse('${json['at']}');
    final moment = ReminderMoment.values.where((m) => m.name == json['moment']).firstOrNull;
    final id = json['id'];
    if (at == null || moment == null || id is! int) return null;
    return KeptReminder(id: id, at: at, moment: moment, textId: '${json['textId']}');
  }
}

/// How many reminders are scheduled ahead: after them, silence.
const _ahead = 3;

/// A tracker without a day for this many days, made at least this long ago,
/// no longer reminds (spec « Relecture », 1).
const _abandonedAfter = 14;

/// The last message, this many days after the last opening, at most once in [_finalEvery].
const _finalAfter = 10;
const _finalEvery = 60;

/// How far ahead to look for the next due moments.
const _horizon = 31;

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// The notifications to schedule now.
///
/// [now] carries the phone's time zone: the hours are wall-clock hours, a
/// change of time keeps them. [accountCreatedOn]: the account's creation
/// day, null when unknown (today counts as that day). [lastOpen]: the last
/// opening of the app. [lastFinalAt]: when the last message last went.
/// [textsUsed]: each text's last day used. [colouredThisMonth]: the dates
/// coloured this month, all trackers together (the positive fact).
List<PlannedReminder> planReminders({
  required tz.TZDateTime now,
  required DateTime? accountCreatedOn,
  required DateTime lastOpen,
  required List<ReminderTracker> trackers,
  required ReminderSettings settings,
  DateTime? lastFinalAt,
  Map<String, DateTime> textsUsed = const {},
  required Language lang,
  int colouredThisMonth = 0,
}) {
  if (!settings.enabled) return const [];
  final location = now.location;
  final today = _day(now);
  final createdOn = accountCreatedOn == null ? today : _day(accountCreatedOn);
  final texts = reminderTexts(lang);
  final pool = settings.nameTrackers ? texts.named : texts.generic;
  final used = {for (final e in textsUsed.entries) e.key: _day(e.value)};

  /// The trackers of [moment] waiting on [d]: not locked, not abandoned that
  /// day, not coloured that day.
  List<ReminderTracker> waiting(Reminder moment, DateTime d) => [for (final t in trackers) if (isWaiting(t, moment, d)) t];

  final planned = <PlannedReminder>[];
  for (var i = 0; i < _horizon && planned.length < _ahead; i++) {
    final d = today.add(Duration(days: i));
    if (!d.isAfter(createdOn)) continue; // never on the day the account was made
    for (final (moment, minutes, reminder) in [
      (ReminderMoment.morning, settings.morningMinutes, Reminder.morning),
      (ReminderMoment.evening, settings.eveningMinutes, Reminder.evening),
    ]) {
      if (planned.length == _ahead) break;
      final at = tz.TZDateTime(location, d.year, d.month, d.day, minutes ~/ 60, minutes % 60);
      if (!at.isAfter(now)) continue;
      final due = waiting(reminder, d);
      if (due.isEmpty) continue;
      final text = _pick(
        pool,
        moment: moment,
        day: d,
        sleep: due.every((t) => t.sleep),
        positive: colouredThisMonth >= 5 && d.year == today.year && d.month == today.month,
        used: used,
        taken: {for (final p in planned) p.textId},
      );
      used[text.id] = d;
      final names = [for (final t in due) t.title];
      final body = (names.length == 1 ? text.one : text.many)
          .replaceAll('{names}', settings.nameTrackers ? namesLine(names, lang) : '')
          .replaceAll('{n}', '$colouredThisMonth');
      planned.add(PlannedReminder(id: planned.length + 1, at: at, moment: moment, body: body, textId: text.id, trackers: [for (final t in due) t.id]));
    }
  }
  if (planned.isEmpty) return planned;

  // The last message: ten days after the last opening, at the evening hour
  // (the morning's when no tracker reminds in the evening), once in 60 days.
  final evening = trackers.any((t) => t.reminder == Reminder.evening && !t.locked);
  final minutes = evening ? settings.eveningMinutes : settings.morningMinutes;
  final openedOn = tz.TZDateTime.from(lastOpen, location);
  final lastAt = tz.TZDateTime(location, openedOn.year, openedOn.month, openedOn.day + _finalAfter, minutes ~/ 60, minutes % 60);
  final recent = lastFinalAt != null && lastAt.difference(lastFinalAt).inDays < _finalEvery;
  if (lastAt.isAfter(now) && !recent) {
    planned.add(PlannedReminder(id: 9, at: lastAt, moment: ReminderMoment.last, body: texts.lastMessage, textId: 'last'));
  }
  return planned;
}

/// Whether [t] waits for [moment]'s reminder on [d] (`DateTime.utc(y, m, d)`):
/// its moment, not locked, not coloured that day, not abandoned that day.
/// The plan and a tapped reminder judge alike.
bool isWaiting(ReminderTracker t, Reminder moment, DateTime d) =>
    t.reminder == moment && !t.locked && !t.days.contains(d) && !_abandoned(t, d);

/// No day for [_abandonedAfter] days on [d], and made at least that long before it.
bool _abandoned(ReminderTracker t, DateTime d) {
  if (d.difference(t.createdOn).inDays < _abandonedAfter) return false;
  DateTime? last;
  for (final day in t.days) {
    if (!day.isAfter(d) && (last == null || day.isAfter(last))) last = day;
  }
  return last == null || d.difference(last).inDays >= _abandonedAfter;
}

/// The text for a reminder on [day]: suited to its moment (« your night »
/// only for Sommeil, the positive fact only when true), not [taken] by this
/// plan, never the one used the day before when another will do, the least
/// recently used first.
ReminderText _pick(
  List<ReminderText> pool, {
  required ReminderMoment moment,
  required DateTime day,
  required bool sleep,
  required bool positive,
  required Map<String, DateTime> used,
  required Set<String> taken,
}) {
  final suited = [
    for (final t in pool)
      if ((t.moment == TextMoment.any || t.moment.name == moment.name) && (!t.sleep || sleep) && (!t.positive || positive) && !taken.contains(t.id)) t,
  ];
  final yesterday = day.subtract(const Duration(days: 1));
  final notYesterday = [for (final t in suited) if (used[t.id] != yesterday) t];
  final candidates = notYesterday.isNotEmpty ? notYesterday : suited;
  candidates.sort((a, b) {
    final ua = used[a.id], ub = used[b.id];
    if (ua == null || ub == null) return ua == null ? (ub == null ? 0 : -1) : 1;
    return ua.compareTo(ub);
  });
  return candidates.first;
}
