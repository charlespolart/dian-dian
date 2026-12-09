import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local_store.dart';
import '../data/mutation.dart';
import 'events_service.dart';
import 'widget_bridge.dart';

/// A gesture made on widget 5 (chantier 12, lot 2), as the extension (iOS)
/// or the receiver (Android) wrote it in the shared storage: one entry per
/// gesture, `dd_widget_gesture.<id>`.
class WidgetGesture {
  const WidgetGesture({
    required this.id,
    required this.account,
    required this.tracker,
    required this.year,
    required this.month,
    required this.day,
    required this.color,
    required this.legendId,
    required this.before,
    required this.noted,
    required this.at,
  });

  final String id;
  final String account;
  final String tracker;
  final int year;
  final int month;
  final int day;

  /// `#RRGGBB`, or null: the day cleared.
  final String? color;
  final String? legendId;

  /// What the widget showed for that day just before the tap: its colour
  /// (null: empty) and whether it had a comment.
  final String? before;
  final bool noted;

  /// When it was tapped.
  final DateTime at;

  static final _dayPattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// Throws [FormatException] on an entry that cannot be read.
  factory WidgetGesture.fromJson(Map<String, dynamic> json) {
    final day = _dayPattern.firstMatch(json['day'] as String? ?? '');
    final id = json['id'], account = json['account'], tracker = json['tracker'], t = json['t'];
    if (id is! String || account is! String || tracker is! String || t is! num || day == null) {
      throw const FormatException('not a widget gesture');
    }
    return WidgetGesture(
      id: id,
      account: account,
      tracker: tracker,
      year: int.parse(day[1]!),
      month: int.parse(day[2]!),
      day: int.parse(day[3]!),
      color: json['c'] as String?,
      legendId: json['l'] as String?,
      before: json['before'] as String?,
      noted: json['noted'] == true,
      at: DateTime.fromMillisecondsSinceEpoch(t.toInt()),
    );
  }
}

/// The widgets' gestures, taken into an account's copy at the app's opening
/// (spec « Le vidage »): in tap order, each entry removed only once a
/// summary the widgets read holds its change; and the days a gesture was
/// made, reported as `widget.colored` with their day (« Mesure »).
class WidgetGestures {
  WidgetGestures({required WidgetBridge bridge, Future<bool> Function(String name, {DateTime? day})? track})
      : _bridge = bridge,
        _track = track ?? EventsService().track;

  final WidgetBridge _bridge;
  final Future<bool> Function(String name, {DateTime? day}) _track;

  static const prefix = 'dd_widget_gesture.';

  /// The days to report, `account|YYYY-MM-DD`, until the server took them.
  static const _daysKey = 'widgets_colored_days';

  /// When the last gesture taken was made (ms): the person was there, as at
  /// an opening — the reminders' last message counts from it (final review, I2).
  static const lastGestureKey = 'widgets_last_gesture';

  /// Entries taken into the copy (or found there already), by key: their
  /// account. The widgets decide a tap from their summary and the entries
  /// together, so an entry stays until a summary written from a copy that
  /// holds it is saved (final review, I1): [markShown], then the publisher's
  /// [removeWritten].
  final _taken = <String, String>{};
  final _shown = <String, String>{};
  final _shownSignal = StreamController<void>.broadcast();

  /// The app shows a copy holding gestures taken: a summary may let them go.
  Stream<void> get shown => _shownSignal.stream;

  /// The copy the gestures were taken into is shown now (reloaded).
  void markShown() {
    if (_taken.isEmpty) return;
    _shown.addAll(_taken);
    _taken.clear();
    _shownSignal.add(null);
  }

  /// [account]'s entries shown by the app: a summary built now holds them.
  Set<String> shownFor(String account) => {for (final e in _shown.entries) if (e.value == account) e.key};

  /// [keys] are in a summary the widgets read: their entries go.
  Future<void> removeWritten(Set<String> keys) async {
    if (keys.isEmpty) return;
    await _bridge.remove(keys.toList());
    keys.forEach(_shown.remove);
  }

  void _drop(Iterable<String> keys) {
    for (final k in keys) {
      _taken.remove(k);
      _shown.remove(k);
    }
  }

  /// A gesture made while the app runs (Android).
  Stream<void> get arrived => _bridge.arrived;

  /// Every entry, read: the unreadable ones as null.
  Future<Map<String, WidgetGesture?>> _read() async => {
        for (final e in (await _bridge.entries(prefix)).entries) e.key: _parse(e.value),
      };

  static WidgetGesture? _parse(String raw) {
    try {
      return WidgetGesture.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (e) {
      debugPrint('Widget gestures: unreadable entry: $e');
      return null;
    }
  }

  /// Takes [account]'s gestures into [store], oldest first. Returns null
  /// when none was new; else what was set aside (told like the sync's).
  /// Stops at the first that fails: it and the later ones stay for the
  /// next opening, in order. An unreadable entry is removed; the others
  /// stay until a summary shows them ([markShown], [removeWritten]).
  Future<List<SyncOutcome>?> drainInto(LocalStore store, String account) async {
    final read = await _read();
    final unreadable = [for (final e in read.entries) if (e.value == null) e.key];
    final mine = [for (final e in read.entries) if (e.value?.account == account) (key: e.key, gesture: e.value!)]
      ..sort((a, b) {
        final byTime = a.gesture.at.compareTo(b.gesture.at);
        return byTime != 0 ? byTime : a.gesture.id.compareTo(b.gesture.id);
      });
    final outcomes = <SyncOutcome>[];
    final days = <String>{};
    var fresh = false;
    DateTime? latest;
    for (final (:key, :gesture) in mine) {
      try {
        final r = await store.takeGesture(
          id: gesture.id,
          pageId: gesture.tracker,
          year: gesture.year,
          month: gesture.month,
          day: gesture.day,
          color: gesture.color,
          legendId: gesture.legendId,
          before: gesture.before,
          noted: gesture.noted,
        );
        _taken[key] = account;
        // Taken before, its entry not yet let go: already counted.
        if (r.fate == GestureFate.already) continue;
        fresh = true;
        if (r.outcome != null) outcomes.add(r.outcome!);
        days.add('$account|${_dayString(gesture.at)}');
        if (latest == null || gesture.at.isAfter(latest)) latest = gesture.at;
      } catch (e) {
        debugPrint('Widget gestures: not taken now: $e');
        break;
      }
    }
    if (days.isNotEmpty) {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_daysKey, {...?p.getStringList(_daysKey), ...days}.toList());
      // Never later than now: a clock moved back does not push it ahead.
      final now = DateTime.now().millisecondsSinceEpoch;
      final at = latest!.millisecondsSinceEpoch < now ? latest.millisecondsSinceEpoch : now;
      if (at > (p.getInt(lastGestureKey) ?? 0)) await p.setInt(lastGestureKey, at);
      unawaited(reportDays(account));
    }
    if (unreadable.isNotEmpty) await _bridge.remove(unreadable);
    return fresh ? outcomes : null;
  }

  /// How many gestures wait for [account] (a copy left on the phone).
  Future<int> countFor(String account) async => (await _read()).values.where((g) => g?.account == account).length;

  /// The gestures of [accounts] go: their copies are erased.
  Future<void> forget(Iterable<String> accounts) async {
    final gone = accounts.toSet();
    final keys = [for (final e in (await _read()).entries) if (gone.contains(e.value?.account)) e.key];
    await _bridge.remove(keys);
    _drop(keys);
    final p = await SharedPreferences.getInstance();
    final days = p.getStringList(_daysKey);
    if (days != null) await p.setStringList(_daysKey, [for (final d in days) if (!gone.contains(d.split('|').first)) d]);
  }

  /// The gestures of an account with no copy on the phone go: nothing can
  /// take them.
  Future<void> keepOnly(Set<String> accountsOnPhone) async {
    final keys = [for (final e in (await _read()).entries) if (e.value != null && !accountsOnPhone.contains(e.value!.account)) e.key];
    await _bridge.remove(keys);
    _drop(keys);
  }

  Future<void>? _reporting;

  /// Reports [account]'s days not reported yet, each once the server took
  /// it (it is the session's account: the event goes with its sign-in). One
  /// report at a time; a call during one waits for it, then reports again.
  Future<void> reportDays(String account) {
    final previous = _reporting ?? Future<void>.value();
    final next = previous.then((_) => _report(account)).catchError((Object e) => debugPrint('Widget gestures: $e'));
    _reporting = next;
    return next.whenComplete(() {
      if (identical(_reporting, next)) _reporting = null;
    });
  }

  Future<void> _report(String account) async {
    final p = await SharedPreferences.getInstance();
    for (final entry in [...?p.getStringList(_daysKey)]) {
      final day = switch (entry.split('|')) { [final who, final d] when who == account => DateTime.tryParse(d), _ => null };
      if (day == null || !await _track('widget.colored', day: day)) continue;
      await p.setStringList(_daysKey, [...?p.getStringList(_daysKey)]..remove(entry));
    }
  }

  static String _dayString(DateTime t) =>
      '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
}
