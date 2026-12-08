import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'upsell.dart';
import 'window_days.dart';

/// The day a Premium wall was last seen on this phone (PaywallDialog notes
/// it, its pop-up walls apart): never a Premium pop-up that day. Kept apart
/// from the windows' days — a wall is not a window, the tips may come.
abstract final class PaywallSeen {
  static const _key = 'paywall_seen_day';

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static Future<void> note({DateTime? at}) async =>
      (await SharedPreferences.getInstance()).setString(_key, _day(at ?? DateTime.now()).toIso8601String());

  /// A wall was seen on [now]'s calendar day.
  static Future<bool> on(DateTime now) async => DateTime.tryParse((await SharedPreferences.getInstance()).getString(_key) ?? '') == _day(now);
}

/// When the Premium pop-up is claimed and shown (chantier 6), apart from
/// the shell so that its order can be tested, the plan's « Après la
/// relecture des choix » prevailing:
/// - a coloured day of today starts it, unless this opening proposed
///   something already, or a window or a Premium wall was seen today;
/// - a settle time, started again by every touch and every coloured day:
///   never in the middle of a catch-up;
/// - the gate (the list or a tracker, nothing above, no brush, no other
///   proposal under way…); it waits at most [giveUpAfter], the same day,
///   the app in front — nothing is claimed meanwhile, so nothing is used up;
/// - nothing waits when no reason is due at the coloured day (the
///   invitation and the tips are never held for nothing);
/// - which reason is due, then offline or not, the trial's days, the claim:
///   refused, nothing more that day; given, it is this opening's proposal
///   and shows as soon as the gate is open again, the same day, the app in
///   front, no Premium wall nor other window seen meanwhile, no other
///   proposal of this opening — otherwise it is dropped, unanswered (the
///   server counts it shown: one pop-up lost, never one at the wrong time);
/// - the answer goes to the account that claimed, never to another; one the
///   server never got is kept and sent at that account's next session.
class UpsellProposer {
  UpsellProposer({
    required this.mayShowNow,
    required this.openingTaken,
    required this.take,
    required this.account,
    required this.due,
    required this.offline,
    required this.trial,
    required this.claim,
    required this.show,
    required this.answer,
    required this.track,
    DateTime Function()? clock,
    this.retryEvery = const Duration(milliseconds: 300),
    this.settle = const Duration(milliseconds: 1500),
    this.giveUpAfter = const Duration(seconds: 60),
    this.trialWait = const Duration(seconds: 8),
  }) : clock = clock ?? DateTime.now;

  /// The shell's gate (lib/data/upsell_gate.dart).
  final bool Function() mayShowNow;

  /// This opening already proposed something of its own.
  final bool Function() openingTaken;

  /// Takes this opening's proposal (synchronously, once claimed).
  final void Function() take;

  /// The account of the session, null without one.
  final String? Function() account;

  /// The reason due after [pageId] got today's point, or null.
  final UpsellDue? Function(String pageId) due;
  final Future<bool> Function() offline;

  /// The trial's days the store offers this person, null when none or unknown.
  final Future<int?> Function() trial;

  /// True when the server gives this pop-up to this phone.
  final Future<bool> Function(String trigger) claim;

  /// True: the button; false: « Plus tard », the barrier, back; null: the
  /// pop-up was taken away (the session ended) — nothing is answered.
  final Future<bool?> Function(UpsellDue due, int? trialDays) show;

  /// True when the server got the answer.
  final Future<bool> Function(String trigger, bool tapped) answer;
  final void Function(String event) track;
  final DateTime Function() clock;
  final Duration retryEvery, settle, giveUpAfter, trialWait;

  static const _pendingKey = 'upsell_pending_answer';

  bool _waiting = false, _claiming = false, _claimed = false, _showing = false;
  String? _pageId;
  DateTime? _since;
  final _waited = Stopwatch();
  DateTime? _triedOn, _claimedOn;
  UpsellDue? _due;
  int? _days;
  String? _claimer;
  int _gen = 0;
  Timer? _timer;

  /// Waiting, claiming or on screen: the tips wait.
  bool get busy => _waiting || _claiming || _claimed || _showing;

  /// Claiming, claimed or on screen — never the mere wait: the invitation
  /// and the reminders' prompt wait for this only (final review, I1).
  bool get holding => _claiming || _claimed || _showing;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// [pageId] got today's point (coloured, not cleared).
  Future<void> dayColoured(String pageId) async {
    if (_claiming || _claimed || _showing) return;
    if (_waiting) {
      _pageId = pageId;
      _restart();
      return;
    }
    final now = clock();
    if (_triedOn == _day(now) || openingTaken()) return;
    final gen = _gen;
    if (await _windowToday(now)) return;
    if (gen != _gen || busy) return;
    // Nothing due (the block, its first days, Premium, a Cycle tracker…):
    // no wait at all.
    if (due(pageId) == null) return;
    _waiting = true;
    _pageId = pageId;
    _since = now;
    _waited
      ..reset()
      ..start();
    _restart();
  }

  /// A touch, or a day changed anywhere: the settle time starts again.
  void touched() {
    if (_waiting) _restart();
  }

  /// The app went to the background: what waits, is being claimed or is
  /// claimed and not shown yet goes (never a pop-up the instant the person
  /// comes back); one on screen stays, and is answered on return.
  void hidden() {
    if (!_showing && (_waiting || _claiming || _claimed)) _drop();
  }

  /// A session ended or the account changed: what waits goes, and what is
  /// on screen answers nothing.
  void cancel() => _drop();

  void _drop() {
    _gen++;
    _waiting = _claiming = _claimed = false;
    _timer?.cancel();
  }

  Future<bool> _windowToday(DateTime now) async {
    final today = _day(now);
    if ((await WindowDays.all()).values.any((d) => d == today)) return true;
    return PaywallSeen.on(now);
  }

  void _restart() {
    _timer?.cancel();
    _timer = Timer(settle, _attempt);
  }

  void _stopWaiting() {
    _waiting = false;
    _timer?.cancel();
  }

  void _attempt() {
    _timer?.cancel();
    if (!_waiting) return;
    final now = clock();
    if (_day(now) != _day(_since!) || _waited.elapsed > giveUpAfter || openingTaken()) return _stopWaiting();
    if (!mayShowNow()) {
      _timer = Timer(retryEvery, _attempt);
      return;
    }
    final d = due(_pageId!);
    if (d == null) return _stopWaiting();
    _waiting = false;
    _claiming = true;
    unawaited(_claimThenShow(d, _gen, now));
  }

  Future<void> _claimThenShow(UpsellDue d, int gen, DateTime now) async {
    try {
      if (await offline() || await _windowToday(now)) return;
      final days = await trial().timeout(trialWait, onTimeout: () => null).catchError((Object _) => null);
      if (gen != _gen || openingTaken()) return;
      final claimed = await claim(d.trigger).catchError((Object _) => false);
      if (gen != _gen) return;
      if (!claimed) {
        _triedOn = _day(now); // shown elsewhere, refused: a later day
        return;
      }
      // Another proposal took this opening during the claim (the reminders'
      // prompt): never two in one opening.
      if (openingTaken()) return;
      take();
      _due = d;
      _days = days;
      _claimer = account();
      _claimedOn = _day(now);
      _claimed = true;
    } finally {
      // A cancelled generation's end never clears a newer claim's flag.
      if (gen == _gen) _claiming = false;
    }
    _showWhenFree(gen);
  }

  void _showWhenFree(int gen) {
    _timer?.cancel();
    if (gen != _gen || !_claimed) return;
    if (_day(clock()) != _claimedOn) return _drop(); // a new day: not today's point any more
    if (!mayShowNow()) {
      _timer = Timer(retryEvery, () => _showWhenFree(gen));
      return;
    }
    unawaited(_checkThenShow(gen));
  }

  /// Right before showing: a Premium wall or another window seen since the
  /// claim drops it.
  Future<void> _checkThenShow(int gen) async {
    final seen = await _windowToday(clock());
    if (gen != _gen || !_claimed) return;
    if (seen) return _drop();
    if (!mayShowNow()) {
      _timer = Timer(retryEvery, () => _showWhenFree(gen));
      return;
    }
    _claimed = false;
    _showing = true;
    unawaited(_show(_due!, _days, _claimer, gen));
  }

  Future<void> _show(UpsellDue d, int? days, String? claimer, int gen) async {
    try {
      track('upsell.${d.trigger}.shown');
      await WindowDays.note('premium_popup', at: clock());
      if (d is UpsellStatsReady) await WindowDays.note('stats_ready', at: clock());
      final tapped = await show(d, days);
      if (tapped == null || gen != _gen || claimer == null || account() != claimer) return;
      track('upsell.${d.trigger}.${tapped ? 'tapped' : 'dismissed'}');
      if (!await answer(d.trigger, tapped).catchError((Object _) => false)) await _keep(claimer, d.trigger, tapped);
    } finally {
      // Not guarded by the generation: nothing new starts while it shows
      // (dayColoured returns), so this end is always the current one.
      _showing = false;
    }
  }

  Future<void> _keep(String account, String trigger, bool tapped) async => (await SharedPreferences.getInstance())
      .setString(_pendingKey, jsonEncode({'account': account, 'trigger': trigger, 'tapped': tapped}));

  /// At a session's start: an answer the server never got, sent for its own
  /// account (another account's waits for that account's session).
  Future<void> resendAnswer() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pendingKey);
    if (raw == null) return;
    final kept = (() {
      try {
        return jsonDecode(raw);
      } catch (_) {
        return null;
      }
    })();
    if (kept is! Map || kept['trigger'] is! String || kept['tapped'] is! bool || kept['account'] is! String) {
      await prefs.remove(_pendingKey);
      return;
    }
    if (kept['account'] != account()) return;
    if (await answer(kept['trigger'] as String, kept['tapped'] as bool).catchError((Object _) => false)) await prefs.remove(_pendingKey);
  }
}
