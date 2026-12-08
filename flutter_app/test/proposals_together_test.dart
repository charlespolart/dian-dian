import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/invitation.dart';
import 'package:dian_dian/data/proposals.dart';
import 'package:dian_dian/data/reminder_proposer.dart';
import 'package:dian_dian/data/upsell.dart';
import 'package:dian_dian/data/upsell_gate.dart';
import 'package:dian_dian/data/upsell_proposer.dart';

// Chantier 6, final review: the reminders' prompt, the invitation and the
// Premium pop-up over one opening, their gates wired as the shell wires them
// (lib/main.dart: _reminderProposer, _invitation, _upsell) — no AppShell.

class Shell {
  final opening = OpeningSlot();
  final shown = <String>[];
  final claims = <String>[];
  bool invisible = false;
  int coloredDays = 10, invitationsShown = 0;
  bool invitationClaimOk = true;
  bool remindersDue = false;
  Completer<bool>? holdClaim;
  bool invitationShowing = false;

  late final ReminderProposer reminders = ReminderProposer(
    mayShowNow: () => !invitation.busy && !upsell.holding,
    openingTaken: () => opening.taken,
    take: opening.take,
    hasReminders: () => remindersDue,
    alreadyOn: () => false,
    existingUser: () async => false,
    show: ({required bool existing}) async {
      shown.add('reminders');
      return const PromptAnswer.later();
    },
    onYes: (_) async {},
    track: (_) {},
    retryEvery: const Duration(milliseconds: 5),
  );

  late final InvitationProposer invitation = InvitationProposer(
    mayShowNow: () => !(opening.taken && !invitationShowing) && !upsell.holding && invisible,
    threshold: () => invitationThreshold(coloredDays: coloredDays, shown: invitationsShown),
    claim: (t) async {
      if (!invitationClaimOk) return false;
      opening.take();
      invitationShowing = true;
      return true;
    },
    show: () async => shown.add('invitation'),
  );

  late final UpsellProposer upsell = UpsellProposer(
    mayShowNow: () => upsellMayShow(
      landed: true, onMainScreen: true, somethingAbove: false, brushing: false, appInFront: true,
      invitationBusy: invitation.busy, remindersBusy: reminders.busy, tipBusy: false, fullCopy: true, premium: false, web: false,
      invitationDue: invisible && invitationThreshold(coloredDays: coloredDays, shown: invitationsShown) != null && !invitation.done,
    ),
    openingTaken: () => opening.taken,
    take: opening.take,
    account: () => 'u1',
    due: (_) => const UpsellTrackers(count: 3, locked: 0),
    offline: () async => false,
    trial: () async => null,
    claim: (t) async {
      claims.add(t);
      return holdClaim?.future ?? true;
    },
    show: (due, days) async {
      shown.add('upsell');
      return false;
    },
    answer: (t, tapped) async => true,
    track: (_) {},
    retryEvery: const Duration(milliseconds: 5),
    settle: const Duration(milliseconds: 20),
    giveUpAfter: const Duration(milliseconds: 300),
    trialWait: const Duration(milliseconds: 50),
  );

  /// Today's day coloured, as `_onCellChange` does: the prompt's turn first.
  Future<void> colourToday() async {
    await reminders.dayColoured();
    await upsell.dayColoured('A');
  }
}

Future<void> pause([int ms = 80]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the reminders\' prompt and a pop-up due at the same coloured day: the prompt, and no pop-up that opening, even after it', () async {
    final shell = Shell()..remindersDue = true;
    await shell.colourToday();
    await pause();
    expect(shell.shown, ['reminders']);
    await shell.colourToday();
    await pause();
    expect([shell.shown, shell.claims], [['reminders'], isEmpty]);
  });

  test('an invisible account\'s invitation due while the pop-up waits: the invitation comes at once, the pop-up not that opening', () async {
    final shell = Shell()..invisible = true;
    await shell.colourToday();
    expect(shell.upsell.busy, isTrue, reason: 'the pop-up waits for the invitation');
    await shell.invitation.maybePropose(); // the sync after the coloured day
    expect(shell.shown, ['invitation'], reason: 'never held by the pop-up\'s wait');
    await pause();
    expect([shell.shown, shell.claims, shell.upsell.busy], [['invitation'], isEmpty, false]);
  });

  test('the invitation refused by the server (shown elsewhere): the pop-up may come in this session', () async {
    final shell = Shell()
      ..invisible = true
      ..invitationClaimOk = false;
    await shell.invitation.maybePropose();
    expect(shell.invitation.done, isTrue);
    await shell.colourToday();
    await pause();
    expect(shell.shown, ['upsell']);
  });

  test('the prompt due while the pop-up is being claimed: it waits, and the pop-up takes the opening — never both', () async {
    final shell = Shell()..holdClaim = Completer<bool>();
    await shell.upsell.dayColoured('A');
    await pause();
    expect([shell.claims.length, shell.upsell.holding], [1, true]);
    shell.remindersDue = true;
    await shell.reminders.dayColoured(); // a later coloured day, during the claim
    await pause(20);
    expect(shell.shown, isEmpty, reason: 'the prompt waits for the claim');
    shell.holdClaim!.complete(true);
    await pause();
    expect(shell.shown, ['upsell']);
    await pause();
    expect(shell.shown, ['upsell'], reason: 'one proposal per opening');
  });
}
