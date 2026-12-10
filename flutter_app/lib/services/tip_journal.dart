import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/tips.dart';
import '../data/window_days.dart';
import '../providers/cells_provider.dart';
import '../providers/pages_provider.dart';
import 'events_service.dart';

/// The tip on screen: which, from the notebook or not, and whether its
/// gesture was done (its success is showing).
class TipShowing {
  final TipId id;
  final bool notebook;
  final bool success;

  /// The screen that shows it (its host); null for a notebook tip not yet
  /// claimed by the screen it opens.
  final Object? owner;
  const TipShowing(this.id, {this.notebook = false, this.success = false, this.owner});
}

/// The tips' journal on the phone (chantier 8, spec « Le relevé » and « Le
/// rythme »), one account at a time: the record kept per account, the usage
/// days, the openings (a launch, or a return after 30 minutes hidden), the
/// day of the other windows, the tip on screen and its events. Screens ask
/// it for a tip ([propose]) and tell it what the person did ([note]).
class TipJournal extends ChangeNotifier {
  TipJournal({
    required CellsProvider cells,
    required PagesProvider pages,
    required bool Function() fullCopy,
    Future<bool> Function(String event)? track,
    DateTime Function()? clock,
  })  : _cells = cells,
        _pages = pages,
        _fullCopy = fullCopy,
        _track = track ?? EventsService().track,
        _clock = clock ?? DateTime.now {
    _cells.addListener(_cellsChanged);
    WindowDays.changes.addListener(_windowNoted);
  }

  final CellsProvider _cells;
  final PagesProvider _pages;
  final bool Function() _fullCopy;
  final Future<bool> Function(String event) _track;
  final DateTime Function() _clock;

  /// Whether a tip may show now, as the shell sees it: landed, nothing
  /// above, no invitation nor reminders prompt under way, in front.
  bool Function() mayShow = () => true;

  static const _openingGap = Duration(minutes: 30);

  String? _userId;
  bool _loaded = false;
  bool _wasReady = false;
  DateTime? _createdAt;
  TipRecord _record = TipRecord();
  Map<String, DateTime> _windows = {};
  bool _openingTaken = false;

  /// The legend tip came in this opening: a step of its own, past the
  /// opening another tip took, but once (review of 2026-12-10, C1).
  bool _stepTaken = false;
  bool _stepBefore = false;
  DateTime? _hiddenAt;
  TipShowing? _showing;
  TipState? _stateBefore;
  bool _openingBefore = false;

  /// `tip.shown` went for the tip on screen: it is sent when the tip is
  /// drawn, not when it is proposed (final review, M8).
  bool _shownSent = false;

  TipRecord get record => _record;
  TipShowing? get showing => _showing;

  /// A tip, or its success, is on screen: other windows wait.
  bool get busy => _showing != null;

  /// Known: done, or the account's data says so (the old-accounts rule,
  /// seeded first; a second tracker present — final review, I3 and M6).
  bool known(TipId id) {
    _seedIfReady();
    return _record.known(id) || (id == TipId.secondTracker && _pages.pages.length >= 2);
  }

  /// A tip could come now at all — checked before a screen computes its
  /// facts (final review, M10).
  bool get mayPropose => ready && _showing == null && (!_openingTaken || _stepPending) && mayShow();

  /// The legend step may still come in this opening: not yet, not known,
  /// not put away — otherwise a taken opening needs no facts (M10).
  bool get _stepPending => !_stepTaken && !known(TipId.legend) && _record.state(TipId.legend).end == null;

  /// The account, from the phone's full copy: every tracker, every year.
  int get cellsTotal => _cells.totalDots;
  bool get hasComment => _cells.hasComment;

  /// A session, its record read, and the account's full copy on the phone.
  bool get ready => _userId != null && _loaded && _fullCopy();

  Future<void> sessionStarted(String userId, {DateTime? accountCreatedAt}) async {
    _showing = null;
    _userId = userId;
    _createdAt = accountCreatedAt;
    _loaded = false;
    final prefs = await SharedPreferences.getInstance();
    final windows = await WindowDays.all();
    if (_userId != userId) return;
    Map<String, dynamic> read(String key) {
      try {
        return Map<String, dynamic>.from(jsonDecode(prefs.getString(key) ?? '{}') as Map);
      } catch (_) {
        return const {};
      }
    }
    final keys = tipKeys(userId);
    _record = TipRecord.fromJson({'used': read(keys[0]), ...read(keys[1]), ...read(keys[2])});
    _windows = {..._windows, ...windows};
    _loaded = true;
    _touchDay();
    _seedIfReady();
    _wasReady = ready;
    notifyListeners();
  }

  void sessionEnded() {
    _userId = null;
    _loaded = false;
    _showing = null;
    _record = TipRecord();
    _wasReady = false;
    notifyListeners();
  }

  /// A return to the foreground: a new opening after 30 minutes hidden.
  void opened() {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (hiddenAt != null && _clock().difference(hiddenAt) >= _openingGap) {
      _openingTaken = false;
      _stepTaken = false;
    }
    _touchDay();
  }

  /// The app went to the background: the tip on screen leaves (« ignorée »;
  /// a success simply ends).
  void hidden() {
    _hiddenAt = _clock();
    if (_showing == null) return;
    if (_showing!.success) {
      finished();
    } else {
      ignored();
    }
  }

  /// The tip that may show on a screen with these [facts], marked shown; null
  /// when none may (not ready, the gate closed, a tip already there, the
  /// rhythm, the record).
  ///
  /// [only]: the tip that comes must be one of these, or none comes — the
  /// path's order holds (a prompt for tips 6 and 7 never passes over tip 1).
  TipId? propose(TipFacts facts, {Object? owner, bool Function(TipId id)? canShow, bool Function(TipId id)? only}) {
    if (!ready || _showing != null || !mayShow()) return null;
    // The old-accounts rule before any tip: the copy may have come with no
    // notification after it (the sync notifies, then says it is full — I3).
    _seedIfReady();
    _touchDay();
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    final shownToday = {for (final e in _windows.entries) if (e.value == today) e.key};
    final created = _createdAt?.toLocal();
    final firstDay = created != null && DateTime(created.year, created.month, created.day) == today;
    TipId? id;
    final skip = <TipId>{};
    while (true) {
      id = nextTip(
      facts: facts,
      record: _record,
      now: now,
      openingTaken: _openingTaken,
      stepTaken: _stepTaken,
      otherWindowOn: shownToday.isEmpty ? null : today,
      // The reminders prompt of the account's first day is part of the
      // welcome: it lets tip 1 through (spec, « Le premier jour »).
      firstDayException: firstDay && shownToday.length == 1 && shownToday.single == 'reminders',
      skip: skip,
    );
      if (id == null || canShow == null || canShow(id)) break;
      skip.add(id); // out of sight now: the next one may show
    }
    if (id == null || (only != null && !only(id))) return null;
    _stateBefore = _record.state(id);
    _openingBefore = _openingTaken;
    _stepBefore = _stepTaken;
    _record = _record.shown(id, now);
    _openingTaken = true;
    if (id == TipId.legend) _stepTaken = true;
    _showing = TipShowing(id, owner: owner);
    _shownSent = false;
    _save();
    notifyListeners();
    return id;
  }

  /// « Montrer » in the notebook: at once, without rhythm or showing
  /// counted; it is this opening's tip (no path tip right after — M7).
  void showFromNotebook(TipId id) {
    _showing = TipShowing(id, notebook: true);
    _shownSent = false;
    _openingTaken = true;
    notifyListeners();
  }

  /// The tip on screen was drawn: `tip.shown`, once.
  void drawn() {
    final s = _showing;
    if (s == null || _shownSent) return;
    _shownSent = true;
    unawaited(_track('tip.shown.${s.id.wire}${s.notebook ? '.notebook' : ''}'));
  }

  /// The screen [owner] takes the notebook's tip when it is one of [ids] and
  /// nobody has it yet.
  bool claim(Object owner, Set<TipId> ids) {
    final s = _showing;
    if (s == null || s.owner != null || !ids.contains(s.id)) return false;
    // No notification: the screen claiming may be building (final review, I4).
    _showing = TipShowing(s.id, notebook: s.notebook, success: s.success, owner: owner);
    return true;
  }

  /// The person did [usage] (spec, « Le relevé »): noted; the tip on screen
  /// whose gesture it is succeeds.
  void note(String usage) {
    if (_userId == null || !_loaded) return;
    _touchDay();
    _record = _record.noteUsage(usage);
    final s = _showing;
    if (s != null && !s.success && s.id.finalUsages.contains(usage)) {
      _record = _record.ended(s.id, TipEnd.done);
      _showing = TipShowing(s.id, notebook: s.notebook, success: true, owner: s.owner);
      unawaited(_track('tip.done.${s.id.wire}${s.notebook ? '.notebook' : ''}'));
    }
    _save();
    notifyListeners(); // a line of the notebook may tick
  }

  /// « Compris »: put away for good (from the notebook too).
  void understood() {
    final s = _showing;
    if (s == null) return;
    _record = _record.ended(s.id, TipEnd.dismissed);
    _showing = null;
    _save();
    unawaited(_track('tip.dismissed.${s.id.wire}${s.notebook ? '.notebook' : ''}'));
    notifyListeners();
  }

  /// A touch elsewhere, the screen left: gone; it may come back once.
  void ignored() {
    if (_showing == null) return;
    _showing = null;
    notifyListeners();
  }

  /// A window the app opened by itself: gone without counting a showing,
  /// and the opening not spent.
  void interrupted() {
    final s = _showing;
    if (s == null) return;
    if (!s.notebook && !s.success && _stateBefore != null) {
      // The showing undone, nothing else (what was noted meanwhile stays — M11).
      _record = _record.withState(s.id, _stateBefore!);
      _openingTaken = _openingBefore;
      _stepTaken = _stepBefore;
      _save();
    }
    _showing = null;
    notifyListeners();
  }

  /// Completes once no tip is on screen (its success shown), or after
  /// [timeout]: a window waits for tip 4's success before it closes (M2).
  Future<void> whenSettled(Duration timeout) {
    if (_showing == null) return Future.value();
    final done = Completer<void>();
    void check() {
      if (_showing == null && !done.isCompleted) done.complete();
    }
    addListener(check);
    return done.future.timeout(timeout, onTimeout: () {}).whenComplete(() => removeListener(check));
  }

  /// The success has been shown.
  void finished() {
    if (_showing == null) return;
    _showing = null;
    notifyListeners();
  }

  void _touchDay() {
    if (_userId == null || !_loaded) return;
    final next = _record.noteDay(_clock());
    if (identical(next, _record)) return;
    _record = next;
    _save();
  }

  void _seedIfReady() {
    if (!ready || _record.seeded) return;
    _record = _record.seed(cellsTotal: cellsTotal, hasComment: hasComment, trackers: _pages.pages.length);
    _save();
  }

  void _cellsChanged() {
    _seedIfReady();
    final now = ready;
    if (now != _wasReady) {
      _wasReady = now;
      notifyListeners();
    }
  }

  void _windowNoted() {
    final v = WindowDays.changes.value;
    if (v != null) _windows = {..._windows, v.$1: v.$2};
  }

  void _save() {
    final userId = _userId;
    if (userId == null) return;
    final j = _record.toJson();
    final keys = tipKeys(userId);
    unawaited(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(keys[0], jsonEncode(j['used']));
      await prefs.setString(keys[1], jsonEncode({'tips': j['tips'], 'assumed': j['assumed'], 'seeded': j['seeded']}));
      await prefs.setString(keys[2], jsonEncode({'days': j['days'], if (j['lastDay'] != null) 'lastDay': j['lastDay']}));
    }());
  }

  @override
  void dispose() {
    _cells.removeListener(_cellsChanged);
    WindowDays.changes.removeListener(_windowNoted);
    super.dispose();
  }
}
