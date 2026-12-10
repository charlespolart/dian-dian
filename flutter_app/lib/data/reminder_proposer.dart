import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'window_days.dart';

/// What the person answered the reminders' prompt.
class PromptAnswer {
  final bool yes;

  /// « Afficher le nom des trackers dans les rappels », as the prompt's switch was left.
  final bool nameTrackers;
  const PromptAnswer.yes({required this.nameTrackers}) : yes = true;
  const PromptAnswer.later() : yes = false, nameTrackers = false;
}

/// When the reminders are offered (chantier 4, spec « Demander
/// l'autorisation », amended after the choices review), apart from the
/// shell so that its order can be tested: after a day coloured, on the list
/// or a tracker with nothing above, as this opening's one proposal; « Pas
/// maintenant » brings it back once, at a coloured day of a later day, then
/// never — for an existing user, never; « Oui » ends it for good, whatever
/// the system answers.
class ReminderProposer {
  ReminderProposer({
    required this.mayShowNow,
    required this.openingTaken,
    required this.take,
    required this.hasReminders,
    required this.alreadyOn,
    required this.existingUser,
    required this.show,
    required this.onYes,
    required this.track,
    DateTime Function()? clock,
    this.retryEvery = const Duration(milliseconds: 300),
  }) : clock = clock ?? DateTime.now;

  /// The list or a tracker, nothing above, the app in front, no invitation claiming.
  final bool Function() mayShowNow;

  /// This opening already proposed something of its own.
  final bool Function() openingTaken;

  /// Takes this opening's proposal (synchronously, before showing).
  final void Function() take;

  /// A tracker, not locked, with a reminder.
  final bool Function() hasReminders;
  final bool Function() alreadyOn;

  /// The account existed before this version was first opened on this phone.
  final Future<bool> Function() existingUser;
  final Future<PromptAnswer> Function({required bool existing}) show;
  final Future<void> Function(bool nameTrackers) onYes;
  final void Function(String event) track;
  final DateTime Function() clock;
  final Duration retryEvery;

  static const _stateKey = 'reminders_prompt';

  bool _pending = false;
  bool _showing = false;
  Timer? _retry;

  /// Waiting for its moment, or on screen: the tips wait too (chantier 8).
  bool get busy => _pending || _showing;

  static String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// The day the prompt last showed (its day among the windows' days, which
  /// the tips and the Premium pop-up read: never two windows the same day).
  static Future<DateTime?> shownOn() => WindowDays.of('reminders');

  /// A day was coloured (not cleared).
  Future<void> dayColoured() async {
    if (_pending || _showing || alreadyOn() || !hasReminders()) return;
    final state = (await SharedPreferences.getInstance()).getString(_stateKey);
    if (state == 'done') return;
    // « Pas maintenant » once: again only at a coloured day of a later day.
    if (state != null && state.startsWith('later:') && _day(clock()).compareTo(state.substring(6)) <= 0) return;
    _pending = true;
    _tryShow();
  }

  void _tryShow() {
    _retry?.cancel();
    if (!_pending || _showing) return;
    if (openingTaken()) {
      _pending = false; // a later opening's coloured day
      return;
    }
    if (!mayShowNow()) {
      _retry = Timer(retryEvery, _tryShow);
      return;
    }
    _pending = false;
    _showing = true;
    take();
    unawaited(_show());
  }

  Future<void> _show() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final previous = prefs.getString(_stateKey);
      track('reminder.prompt_shown');
      await WindowDays.note('reminders', at: clock());
      final existing = await existingUser();
      final answer = await show(existing: existing);
      if (answer.yes) {
        track('reminder.prompt_yes');
        await prefs.setString(_stateKey, 'done');
        await onYes(answer.nameTrackers);
      } else {
        track('reminder.prompt_later');
        // New users get one more screen another day; an existing user's is
        // « une seule fois » (spec, « Utilisateurs existants »).
        await prefs.setString(_stateKey, previous == null && !existing ? 'later:${_day(clock())}' : 'done');
      }
    } finally {
      _showing = false;
    }
  }

  /// The reminders were turned on elsewhere (Réglages): never offered again.
  static Future<void> close() async => (await SharedPreferences.getInstance()).setString(_stateKey, 'done');

  /// A session ended: a prompt still waiting goes with it.
  void cancel() {
    _pending = false;
    _retry?.cancel();
  }
}
