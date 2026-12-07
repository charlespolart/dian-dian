import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/reminder_proposer.dart';
import 'package:dian_dian/data/window_days.dart';

// Chantier 4, task 5: when the reminders are offered (spec « Demander
// l'autorisation », amended after the choices review).

class Rig {
  bool free = true;
  bool taken = false;
  bool reminders = true;
  bool on = false;
  bool existing = false;
  PromptAnswer answer = const PromptAnswer.later();
  DateTime now = DateTime(2026, 12, 8, 21);
  final shown = <bool>[];
  final events = <String>[];
  final yes = <bool>[];
  late final ReminderProposer proposer = ReminderProposer(
    mayShowNow: () => free,
    openingTaken: () => taken,
    take: () => taken = true,
    hasReminders: () => reminders,
    alreadyOn: () => on,
    existingUser: () async => existing,
    clock: () => now,
    show: ({required bool existing}) async {
      shown.add(existing);
      return answer;
    },
    onYes: (names) async => yes.add(names),
    track: events.add,
    retryEvery: const Duration(milliseconds: 5),
  );
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 30));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('after a coloured day, once; it takes this opening\'s one proposal', () async {
    final rig = Rig();
    await rig.proposer.dayColoured();
    await settle();
    expect(rig.shown, [false]);
    expect(rig.taken, isTrue);
    expect(rig.events, ['reminder.prompt_shown', 'reminder.prompt_later']);
  });

  test('busy screen (a dialog above, the welcome flow, the invitation claiming): it waits until free', () async {
    final rig = Rig()..free = false;
    await rig.proposer.dayColoured();
    await settle();
    expect(rig.shown, isEmpty);
    rig.free = true;
    await settle();
    expect(rig.shown, hasLength(1), reason: 'shown as soon as the screen is free');
  });

  test('not when this opening already proposed something (what\'s new, the invitation)', () async {
    final rig = Rig()..taken = true;
    await rig.proposer.dayColoured();
    await settle();
    expect(rig.shown, isEmpty);
  });

  test('the invitation taking the opening while the prompt waits: only one window', () async {
    final rig = Rig()..free = false;
    await rig.proposer.dayColoured();
    rig.taken = true; // the invitation, claimed meanwhile
    rig.free = true;
    await settle();
    expect(rig.shown, isEmpty);
  });

  test('not without a tracker that has a reminder, nor when the reminders are already on', () async {
    final rig = Rig()..reminders = false;
    await rig.proposer.dayColoured();
    final on = Rig()..on = true;
    await on.proposer.dayColoured();
    await settle();
    expect([...rig.shown, ...on.shown], isEmpty);
  });

  test('« Pas maintenant »: once more at a coloured day of a later day, then never', () async {
    final rig = Rig();
    await rig.proposer.dayColoured();
    await settle();
    rig.taken = false; // another opening
    await rig.proposer.dayColoured();
    await settle();
    expect(rig.shown, hasLength(1), reason: 'the same day: not again');
    rig.now = DateTime(2026, 12, 9, 20);
    await rig.proposer.dayColoured();
    await settle();
    expect(rig.shown, hasLength(2), reason: 'a later day: once more');
    rig.taken = false;
    rig.now = DateTime(2026, 12, 12, 20);
    await rig.proposer.dayColoured();
    await settle();
    expect(rig.shown, hasLength(2), reason: 'then never');
  });

  test('« Oui »: the reminders on, with the names as chosen, and never asked again', () async {
    final rig = Rig()..answer = const PromptAnswer.yes(nameTrackers: true);
    await rig.proposer.dayColoured();
    await settle();
    expect(rig.yes, [true]);
    expect(rig.events, ['reminder.prompt_shown', 'reminder.prompt_yes']);
    rig.taken = false;
    rig.now = DateTime(2026, 12, 20);
    await rig.proposer.dayColoured();
    await settle();
    expect(rig.shown, hasLength(1));
  });

  test('an existing user\'s prompt says it is new', () async {
    final rig = Rig()..existing = true;
    await rig.proposer.dayColoured();
    await settle();
    expect(rig.shown, [true]);
  });

  test('an existing user: « une seule fois » — « Pas maintenant » ends it (the spec, as the final review read it)', () async {
    final rig = Rig()..existing = true;
    await rig.proposer.dayColoured();
    await settle();
    rig.taken = false;
    rig.now = DateTime(2026, 12, 20, 21);
    await rig.proposer.dayColoured();
    await settle();
    expect(rig.shown, [true]);
    expect((await SharedPreferences.getInstance()).getString('reminders_prompt'), 'done');
  });

  test('the day it showed is kept, for the windows that must not follow it the same day (chantiers 6 and 8)', () async {
    final rig = Rig();
    expect(await ReminderProposer.shownOn(), isNull);
    await rig.proposer.dayColoured();
    await settle();
    expect(await ReminderProposer.shownOn(), DateTime(2026, 12, 8));
  });

  test('its day goes to the windows\' days (no tip that day), and it is busy while waiting or shown', () async {
    final rig = Rig()..free = false;
    expect(rig.proposer.busy, isFalse);
    await rig.proposer.dayColoured();
    expect(rig.proposer.busy, isTrue, reason: 'waiting for the screen to be free');
    rig.free = true;
    await settle();
    expect(rig.proposer.busy, isFalse);
    expect(await WindowDays.of('reminders'), DateTime(2026, 12, 8));
  });

  test('a session that ends stops a prompt still waiting', () async {
    final rig = Rig()..free = false;
    await rig.proposer.dayColoured();
    rig.proposer.cancel();
    rig.free = true;
    await settle();
    expect(rig.shown, isEmpty);
  });
}
