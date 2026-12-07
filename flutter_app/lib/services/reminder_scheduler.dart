import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/reminder_plan.dart';
import '../models/tracker_settings.dart';
import '../providers/auth_provider.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/pages_provider.dart';
import '../providers/premium_provider.dart';
import 'events_service.dart';
import 'reminders.dart';

/// « The phone has allowed the notifications on this install »: kept out of
/// the backups (Android's include list, iOS's caches), so that settings
/// restored onto a new phone are never read as a permission withdrawn.
abstract class GrantedSeen {
  Future<bool> read();
  Future<void> write(bool value);
}

/// [GrantedSeen] in a file of the app's cache directory.
class CacheGrantedSeen implements GrantedSeen {
  Future<File> _file() async => File('${(await getApplicationCacheDirectory()).path}/reminders_granted_seen');

  @override
  Future<bool> read() async {
    try {
      return await (await _file()).exists();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> write(bool value) async {
    try {
      final f = await _file();
      if (value) {
        await f.writeAsString('1');
      } else if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }
}

/// The reminders' cycle (chantier 4, spec « Le cycle, entièrement local »,
/// amended after the choices review): at each opening, after each day set or
/// cleared, after a sync that brings days, after a change of settings, of
/// trackers, of the free limit or of the language, the plan is made again
/// and handed to [Reminders] — only when it changed, and only once the
/// phone has its full copy (this year and the one before).
class ReminderScheduler extends ChangeNotifier {
  ReminderScheduler({
    required Reminders reminders,
    required PagesProvider pages,
    required CellsProvider cells,
    required PremiumProvider premium,
    required LanguageProvider language,
    DateTime Function()? clock,
    Future<bool> Function(String event)? track,
    GrantedSeen? grantedSeen,
    Duration debounce = const Duration(seconds: 1),
  })  : _reminders = reminders,
        _pages = pages,
        _cells = cells,
        _premium = premium,
        _language = language,
        _clock = clock ?? DateTime.now,
        _track = track ?? EventsService().track,
        _seen = grantedSeen ?? CacheGrantedSeen(),
        _debounce = debounce;

  final Reminders _reminders;
  final PagesProvider _pages;
  final CellsProvider _cells;
  final PremiumProvider _premium;
  final LanguageProvider _language;
  final DateTime Function() _clock;
  final Future<bool> Function(String event) _track;
  final GrantedSeen _seen;
  final Duration _debounce;

  static const _enabledKey = 'reminders_enabled';
  static const _morningKey = 'reminders_morning';
  static const _eveningKey = 'reminders_evening';
  static const _namesKey = 'reminders_name_trackers';
  static const _lastOpenKey = 'reminders_last_open';
  static const _finalAtKey = 'reminders_final_at';
  static const _planKey = 'reminders_plan';
  static const _textsKey = 'reminders_texts_used';
  static const _open2hKey = 'reminders_open_2h';
  static const _openDayKey = 'app_open_day';

  ReminderSettings _settings = const ReminderSettings();
  ReminderSettings get settings => _settings;

  /// Whether the phone allows the notifications, as last read; null before.
  bool? get granted => _granted;
  bool? _granted;

  String? _userId;
  DateTime? _createdAt;
  tz.Location? _location;
  Timer? _timer;
  String? _applied;
  bool _listening = false;

  /// The settings of this phone.
  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _settings = ReminderSettings(
      enabled: p.getBool(_enabledKey) ?? false,
      morningMinutes: p.getInt(_morningKey) ?? 9 * 60,
      eveningMinutes: p.getInt(_eveningKey) ?? 20 * 60 + 30,
      nameTrackers: p.getBool(_namesKey) ?? false,
    );
  }

  /// New settings: kept, and the plan made again (switched off: cleared).
  Future<void> update(ReminderSettings s) async {
    final wasOn = _settings.enabled;
    _settings = s;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_enabledKey, s.enabled);
    await p.setInt(_morningKey, s.morningMinutes);
    await p.setInt(_eveningKey, s.eveningMinutes);
    await p.setBool(_namesKey, s.nameTrackers);
    if (wasOn && !s.enabled) unawaited(_track('reminder.disabled'));
    notifyListeners();
    await reschedule();
  }

  /// After a request to the system, or a return from its settings: the
  /// permission read again, and the plan sent if it now can be.
  Future<void> permissionChanged() async {
    _granted = await _reminders.granted();
    if (_granted!) await _seen.write(true);
    notifyListeners();
    _applied = null;
    await reschedule();
  }

  /// A session landed: its account, then an opening.
  Future<void> sessionStarted(String userId, {DateTime? accountCreatedAt}) async {
    _userId = userId;
    _applied = null;
    _createdAt = accountCreatedAt ?? await AuthProvider.accountCreatedAtOf(userId);
    if (!_listening) {
      _listening = true;
      for (final source in [_pages, _cells, _premium]) {
        source.addListener(_changed);
      }
      _language.addListener(_languageChanged);
    }
    await opened();
  }

  /// A session ended: its reminders named its trackers — they go.
  Future<void> sessionEnded() async {
    _userId = null;
    _timer?.cancel();
    _applied = null;
    if (_listening) {
      _listening = false;
      for (final source in [_pages, _cells, _premium]) {
        source.removeListener(_changed);
      }
      _language.removeListener(_languageChanged);
    }
    await _reminders.clear();
    final p = await SharedPreferences.getInstance();
    await p.remove(_planKey);
  }

  void _changed() {
    if (_userId == null) return;
    _timer?.cancel();
    _timer = Timer(_debounce, () => unawaited(reschedule()));
  }

  void _languageChanged() {
    unawaited(_reminders.renameChannel(_language.t('reminder.channel')));
    _changed();
  }

  /// An opening of the app (a launch, or a return from the background): what
  /// the plan kept says, the day's `app.open`, the permission, then the plan.
  Future<void> opened() async {
    if (_userId == null) return;
    final now = _clock();
    _location = await _reminders.location();
    final p = await SharedPreferences.getInstance();
    final kept = [
      for (final j in (jsonDecode(p.getString(_planKey) ?? '[]') as List)) ?KeptReminder.fromJson(j),
    ];
    final reminders = kept.where((k) => k.moment != ReminderMoment.last).toList();
    final used = {
      for (final e in (jsonDecode(p.getString(_textsKey) ?? '{}') as Map).entries) e.key as String: DateTime.parse(e.value as String),
    };
    final logged = (jsonDecode(p.getString(_open2hKey) ?? '[]') as List).cast<String>().toSet();
    for (final k in kept) {
      if (!k.at.isBefore(now)) continue;
      if (k.moment == ReminderMoment.last) {
        // The last message went: at most one more in 60 days.
        await p.setString(_finalAtKey, k.at.toUtc().toIso8601String());
        if (now.difference(k.at) <= const Duration(hours: 48)) unawaited(_track('reminder.final_open_48h'));
      } else {
        final on = tz.TZDateTime.from(k.at, _location!);
        used[k.textId] = DateTime.utc(on.year, on.month, on.day);
        final key = '${k.id}@${k.at.toUtc().toIso8601String()}';
        if (now.difference(k.at) <= const Duration(hours: 2) && logged.add(key)) unawaited(_track('reminder.open_2h'));
      }
    }
    if (reminders.length == 3 && reminders.every((k) => k.at.isBefore(now))) unawaited(_track('reminder.silence_return'));
    await p.setString(_textsKey, jsonEncode({for (final e in used.entries) e.key: e.value.toIso8601String()}));
    await p.setString(_open2hKey, jsonEncode(logged.toList()));
    await p.setInt(_lastOpenKey, now.millisecondsSinceEpoch);

    // The day's opening, noted only once the server has it.
    final today = _dayOf(now);
    if (p.getString(_openDayKey) != today.toIso8601String() && await _track('app.open')) {
      await p.setString(_openDayKey, today.toIso8601String());
    }

    // The permission, as the phone says it now.
    _granted = await _reminders.granted();
    if (_granted!) {
      await _seen.write(true);
    } else if (await _seen.read()) {
      await _seen.write(false);
      unawaited(_track('reminder.permission_revoked'));
    }
    notifyListeners();
    _applied = null;
    await reschedule();
  }

  DateTime _dayOf(DateTime instant) {
    final local = tz.TZDateTime.from(instant, _location ?? tz.local);
    return DateTime.utc(local.year, local.month, local.day);
  }

  /// Whether the phone has its full copy: this year and the one before.
  bool get ready {
    final year = _dayOf(_clock()).year;
    return _cells.isYearLoaded(year) && _cells.isYearLoaded(year - 1);
  }

  List<ReminderTracker> _trackers() {
    final locked = _premium.lockedTrackerIds(_pages.pages);
    return [
      for (final page in _pages.pages)
        ReminderTracker(
          id: page.id,
          title: page.title,
          reminder: page.reminder,
          days: {
            for (final year in _cells.yearsOf(page.id).values)
              for (final c in year.values) DateTime.utc(c.year, c.month, c.day),
          },
          createdOn: DateTime.tryParse(page.createdAt) == null ? _dayOf(_clock()) : _dayOf(DateTime.parse(page.createdAt)),
          locked: locked.contains(page.id),
          sleep: page.template == 'sleep',
        ),
    ];
  }

  /// The plan made again and handed to the phone, when it changed.
  Future<void> reschedule() async {
    if (_userId == null || !ready) return;
    final location = _location ?? await _reminders.location();
    _location = location;
    final now = tz.TZDateTime.from(_clock(), location);
    final p = await SharedPreferences.getInstance();
    final today = _dayOf(now);
    final trackers = _trackers();
    final coloured = {
      for (final t in trackers)
        for (final d in t.days)
          if (d.year == today.year && d.month == today.month && !d.isAfter(today)) d,
    }.length;
    final finalAt = DateTime.tryParse(p.getString(_finalAtKey) ?? '');
    final plan = planReminders(
      now: now,
      accountCreatedOn: _createdAt == null ? null : _dayOf(_createdAt!),
      lastOpen: DateTime.fromMillisecondsSinceEpoch(p.getInt(_lastOpenKey) ?? now.millisecondsSinceEpoch),
      trackers: trackers,
      settings: _settings,
      lastFinalAt: finalAt,
      textsUsed: {
        for (final e in (jsonDecode(p.getString(_textsKey) ?? '{}') as Map).entries) e.key as String: DateTime.parse(e.value as String),
      },
      lang: _language.lang,
      colouredThisMonth: coloured,
    );
    final signature = jsonEncode([for (final r in plan) [r.id, r.at.toUtc().toIso8601String(), r.textId, r.body]]);
    if (signature == _applied) return;
    final done = await _reminders.apply(plan, channelName: _language.t('reminder.channel'));
    // Not allowed by the phone: nothing went, so the same plan goes as soon as it is.
    _applied = done ? signature : null;
    await p.setString(_planKey, jsonEncode(done ? [for (final r in plan) r.toJson()] : const []));
  }

  /// What a tapped reminder of [moment] opens: its one empty tracker, open
  /// and not locked — or null, the list.
  String? tapTarget(ReminderMoment moment) {
    if (moment == ReminderMoment.last) return null;
    final wanted = moment == ReminderMoment.morning ? Reminder.morning : Reminder.evening;
    final today = _dayOf(_clock());
    final empty = [
      for (final t in _trackers())
        if (t.reminder == wanted && !t.locked && !t.days.contains(today)) t.id,
    ];
    return empty.length == 1 ? empty.single : null;
  }
}
