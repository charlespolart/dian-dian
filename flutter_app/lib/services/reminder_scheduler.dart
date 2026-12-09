import 'dart:async';
import 'dart:convert';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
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
import 'widget_bridge.dart';
import 'widget_gestures.dart';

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
    InstallMark? grantedSeen,
    Duration debounce = const Duration(seconds: 1),
    WidgetBridge? widgets,
  })  : _widgets = widgets,
        _reminders = reminders,
        _pages = pages,
        _cells = cells,
        _premium = premium,
        _language = language,
        _clock = clock ?? DateTime.now,
        _track = track ?? EventsService().track,
        // « The phone allowed them on this install »: settings restored onto
        // a new phone are never read as a permission withdrawn.
        _seen = grantedSeen ?? CacheInstallMark('reminders_granted_seen'),
        _debounce = debounce;

  final Reminders _reminders;
  final PagesProvider _pages;
  final CellsProvider _cells;
  final PremiumProvider _premium;
  final LanguageProvider _language;
  final DateTime Function() _clock;
  final Future<bool> Function(String event) _track;
  final InstallMark _seen;
  final Duration _debounce;

  /// The home-screen widgets (chantier 12, lot 2): the plan is left for
  /// them, and what a gesture on widget 5 cancelled is read back.
  final WidgetBridge? _widgets;

  /// Takes the widgets' gestures into the copy and shows it: an opening
  /// plans from a copy that holds them, so it never arms again a reminder
  /// a gesture made pointless (final review, M2).
  Future<void> Function()? beforeOpening;

  /// A reminder widget 5 cancelled: `dd_widget_cancelled.<id>@<at>`, its
  /// `at` as the plan left it.
  static const _cancelledPrefix = 'dd_widget_cancelled.';

  static const _enabledKey = 'reminders_enabled';
  static const _morningKey = 'reminders_morning';
  static const _eveningKey = 'reminders_evening';
  static const _namesKey = 'reminders_name_trackers';
  static const _lastOpenKey = 'reminders_last_open';
  static const _finalAtKey = 'reminders_final_at';
  static const _planKey = 'reminders_plan';
  static const _pastKey = 'reminders_past';
  static const _textsKey = 'reminders_texts_used';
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
  Future<void>? _loaded;

  /// One thing at a time (final review, M5): a plan going out, an opening, a
  /// session's end never interleave their reads and writes.
  Future<void> _queue = Future.value();

  /// Which session the work belongs to: a session that ended or changed
  /// stops what was started for it.
  int _session = 0;

  Future<void> _serial(Future<void> Function() work) {
    final next = _queue.then((_) => work());
    _queue = next.catchError((Object e) => debugPrint('Reminders: $e'));
    return next;
  }

  /// The settings of this phone, read once — before any plan (final review, M6).
  Future<void> load() => _loaded ??= () async {
        final p = await SharedPreferences.getInstance();
        _settings = ReminderSettings(
          enabled: p.getBool(_enabledKey) ?? false,
          morningMinutes: p.getInt(_morningKey) ?? 9 * 60,
          eveningMinutes: p.getInt(_eveningKey) ?? 20 * 60 + 30,
          nameTrackers: p.getBool(_namesKey) ?? false,
        );
        notifyListeners();
      }();

  /// New settings: kept, and the plan made again (switched off: cleared).
  Future<void> update(ReminderSettings s) async {
    await load();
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

  /// « Oui » (the prompt's, or the switch in Réglages): on, with the names as
  /// chosen, the system asked by [ask], and its answer known at once (final
  /// review, I1).
  Future<void> turnOn({required bool nameTrackers, required Future<bool> Function() ask}) async {
    await update(_settings.copyWith(enabled: true, nameTrackers: nameTrackers));
    await ask();
    await permissionChanged();
  }

  /// After a request to the system, or a return from its settings: the
  /// permission read again, and the plan sent if it now can be.
  Future<void> permissionChanged() => _serial(() async {
        _granted = await _reminders.granted();
        if (_granted! && _settings.enabled) await _seen.write(true);
        notifyListeners();
        _applied = null;
        await _reschedule();
      });

  /// A session landed: its account, then an opening.
  Future<void> sessionStarted(String userId, {DateTime? accountCreatedAt}) async {
    await load();
    final session = ++_session;
    _userId = userId;
    _applied = null;
    // The earlier of what this run knows and what the phone kept: an account
    // born offline on Monday is seen by the server on Tuesday (final review, I2).
    final kept = await AuthProvider.accountCreatedAtOf(userId);
    if (session != _session) return;
    _createdAt = [accountCreatedAt, kept].whereType<DateTime>().fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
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
  Future<void> sessionEnded() {
    _session++;
    _userId = null;
    _timer?.cancel();
    if (_listening) {
      _listening = false;
      for (final source in [_pages, _cells, _premium]) {
        source.removeListener(_changed);
      }
      _language.removeListener(_languageChanged);
    }
    return _serial(() async {
      _applied = null;
      await _reminders.clear();
      await _widgets?.saveReminders(null);
      // Its reminders are gone: what widget 5 cancelled of them means nothing now.
      await _widgets?.remove([...(await _cancelled()).values]);
      final p = await SharedPreferences.getInstance();
      await p.remove(_planKey);
      await p.remove(_pastKey);
    });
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

  /// The kept plan's reminders whose time has passed move to the past: their
  /// texts count as used, the last message as gone, and the next opening
  /// reads them — even after a plan made in between (final review, M7).
  ///
  /// A reminder widget 5 cancelled never went (lot 2): neither past, nor its
  /// text used, nor the last message gone. The widgets' notes of an hour
  /// past are read then, and removed.
  Future<void> _harvest(SharedPreferences p, DateTime now) async {
    final notes = await _cancelled();
    final kept = [for (final j in (jsonDecode(p.getString(_planKey) ?? '[]') as List)) ?KeptReminder.fromJson(j)];
    final passed = [for (final k in kept) if (k.at.isBefore(now) && !notes.containsKey((k.id, k.at.millisecondsSinceEpoch))) k];
    final read = [for (final e in notes.entries) if (e.key.$2 < now.millisecondsSinceEpoch) e.value];
    if (passed.isEmpty) {
      await p.setString(_planKey, jsonEncode([for (final k in kept) if (!k.at.isBefore(now)) _keptJson(k)]));
      await _widgets?.remove(read);
      return;
    }
    final past = [for (final j in (jsonDecode(p.getString(_pastKey) ?? '[]') as List)) ?KeptReminder.fromJson(j)];
    final known = {for (final k in past) '${k.id}@${k.at.toUtc().toIso8601String()}'};
    final used = {
      for (final e in (jsonDecode(p.getString(_textsKey) ?? '{}') as Map).entries) e.key as String: DateTime.parse(e.value as String),
    };
    for (final k in passed) {
      if (known.add('${k.id}@${k.at.toUtc().toIso8601String()}')) past.add(k);
      if (k.moment == ReminderMoment.last) {
        await p.setString(_finalAtKey, k.at.toUtc().toIso8601String());
      } else {
        used[k.textId] = _dayOf(k.at);
      }
    }
    await p.setString(_pastKey, jsonEncode([for (final k in past) {'id': k.id, 'at': k.at.toUtc().toIso8601String(), 'moment': k.moment.name, 'textId': k.textId}]));
    await p.setString(_textsKey, jsonEncode({for (final e in used.entries) e.key: e.value.toIso8601String()}));
    await p.setString(_planKey, jsonEncode([for (final k in kept) if (!k.at.isBefore(now)) _keptJson(k)]));
    await _widgets?.remove(read);
  }

  static Map<String, dynamic> _keptJson(KeptReminder k) => {'id': k.id, 'at': k.at.toUtc().toIso8601String(), 'moment': k.moment.name, 'textId': k.textId};

  /// The widgets' notes of cancelled reminders, by (id, instant): their keys.
  Future<Map<(int, int), String>> _cancelled() async {
    final notes = <(int, int), String>{};
    for (final e in (await _widgets?.entries(_cancelledPrefix) ?? const <String, String>{}).entries) {
      final id = int.tryParse(e.key.substring(_cancelledPrefix.length).split('@').first);
      final at = DateTime.tryParse(e.value);
      if (id != null && at != null) {
        notes[(id, at.millisecondsSinceEpoch)] = e.key;
      } else {
        notes[(-1, 0)] = e.key; // unreadable: read as long past, removed
      }
    }
    return notes;
  }

  /// An opening of the app (a launch, or a return from the background): what
  /// the reminders gone since say, the day's `app.open`, the permission, the
  /// channel's name, then the plan.
  Future<void> opened() async {
    if (_userId != null) {
      try {
        await beforeOpening?.call();
      } catch (e) {
        debugPrint('Reminders: widget gestures: $e');
      }
    }
    return _serial(() async {
        if (_userId == null) return;
        final session = _session;
        final now = _clock();
        _location = await _reminders.location();
        await _reminders.renameChannel(_language.t('reminder.channel'));
        final p = await SharedPreferences.getInstance();
        await _harvest(p, now);
        final past = [for (final j in (jsonDecode(p.getString(_pastKey) ?? '[]') as List)) ?KeptReminder.fromJson(j)];
        final reminders = [for (final k in past) if (k.moment != ReminderMoment.last) k];
        if (reminders.any((k) => now.difference(k.at) <= const Duration(hours: 2))) unawaited(_track('reminder.open_2h'));
        if (past.any((k) => k.moment == ReminderMoment.last && now.difference(k.at) <= const Duration(hours: 48))) {
          unawaited(_track('reminder.final_open_48h'));
        }
        if (reminders.length >= 3) unawaited(_track('reminder.silence_return'));
        await p.remove(_pastKey);
        await p.setInt(_lastOpenKey, now.millisecondsSinceEpoch);

        // The day's opening, noted only once the server has it — sent beside
        // the queue: a slow network must hold back neither the plan, the
        // removal at a sign-out, nor the landing that waits for this opening
        // to read the tap that launched the app (widgets final review, I1).
        unawaited(_reportOpen(_dayOf(now)));

        // The permission, as the phone says it now — theirs to count only
        // while the reminders are on (final review, M10).
        _granted = await _reminders.granted();
        if (_settings.enabled) {
          if (_granted!) {
            await _seen.write(true);
          } else if (await _seen.read()) {
            await _seen.write(false);
            unawaited(_track('reminder.permission_revoked'));
          }
        }
        notifyListeners();
        if (session != _session) return;
        _applied = null;
        await _reschedule();
    });
  }

  Future<void>? _openReport;

  /// One `app.open` at a time: an opening during a slow one adds none.
  Future<void> _reportOpen(DateTime today) => _openReport ??= () async {
        final p = await SharedPreferences.getInstance();
        if (p.getString(_openDayKey) != today.toIso8601String() && await _track('app.open')) {
          await p.setString(_openDayKey, today.toIso8601String());
        }
      }()
          .catchError((Object e) => debugPrint('Reminders: $e'))
          .whenComplete(() => _openReport = null);

  DateTime _dayOf(DateTime instant) {
    final local = tz.TZDateTime.from(instant, _location ?? tz.UTC);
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
  Future<void> reschedule() => _serial(_reschedule);

  Future<void> _reschedule() async {
    if (_userId == null || !ready) return;
    final session = _session;
    final location = _location ?? await _reminders.location();
    _location = location;
    final now = tz.TZDateTime.from(_clock(), location);
    final p = await SharedPreferences.getInstance();
    await _harvest(p, now);
    final today = _dayOf(now);
    final trackers = _trackers();
    final coloured = {
      for (final t in trackers)
        for (final d in t.days)
          if (d.year == today.year && d.month == today.month && !d.isAfter(today)) d,
    }.length;
    final finalAt = DateTime.tryParse(p.getString(_finalAtKey) ?? '');
    // The person was there at the last opening, or at the last gesture on
    // widget 5 the app took — even hidden, on Android (final review, I2).
    final present = max(p.getInt(_lastOpenKey) ?? now.millisecondsSinceEpoch, p.getInt(WidgetGestures.lastGestureKey) ?? 0);
    final plan = planReminders(
      now: now,
      accountCreatedOn: _createdAt == null ? null : _dayOf(_createdAt!),
      lastOpen: DateTime.fromMillisecondsSinceEpoch(present),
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
    if (signature == _applied || session != _session) return;
    final done = await _reminders.apply(plan, channelName: _language.t('reminder.channel'));
    // Not allowed by the phone: nothing went, so the same plan goes as soon as it is.
    _applied = done ? signature : null;
    await p.setString(_planKey, jsonEncode(done ? [for (final r in plan) r.toJson()] : const []));
    // The widgets read what a gesture may cancel (lot 2); a reminder planned
    // again will go: a widget's note of it is no longer true.
    final widgets = _widgets;
    if (widgets != null && _userId != null) {
      await widgets.saveReminders(jsonEncode(widgetReminders(_userId!, done ? plan : const [])));
      final notes = await _cancelled();
      await widgets.remove([
        for (final r in done ? plan : const <PlannedReminder>[]) ?notes[(r.id, r.at.millisecondsSinceEpoch)],
      ]);
    }
  }

  /// What a tapped reminder of [moment] opens: its one empty tracker, open
  /// and not locked — or null, the list.
  String? tapTarget(ReminderMoment moment) {
    if (moment == ReminderMoment.last) return null;
    final wanted = moment == ReminderMoment.morning ? Reminder.morning : Reminder.evening;
    final today = _dayOf(_clock());
    // The plan's own rule: an abandoned tracker is not waiting (final review, M2).
    final empty = [for (final t in _trackers()) if (isWaiting(t, wanted, today)) t.id];
    return empty.length == 1 ? empty.single : null;
  }
}
