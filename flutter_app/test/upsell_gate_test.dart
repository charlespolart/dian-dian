import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/upsell_gate.dart';

// Chantier 6, task 5: the shell's gate for the Premium pop-up, as a table.

void main() {
  bool gate({
    bool landed = true,
    bool onMainScreen = true,
    bool somethingAbove = false,
    bool brushing = false,
    bool appInFront = true,
    bool invitationBusy = false,
    bool remindersBusy = false,
    bool tipBusy = false,
    bool fullCopy = true,
    bool premium = false,
    bool web = false,
    bool invitationDue = false,
  }) =>
      upsellMayShow(
        landed: landed, onMainScreen: onMainScreen, somethingAbove: somethingAbove, brushing: brushing, appInFront: appInFront,
        invitationBusy: invitationBusy, remindersBusy: remindersBusy, tipBusy: tipBusy, fullCopy: fullCopy, premium: premium, web: web,
        invitationDue: invitationDue,
      );

  test('open: landed on the list or a tracker, nothing above, no brush, in front, nothing else under way, the full copy, free, not the web', () {
    expect(gate(), isTrue);
  });

  test('closed by each of its conditions', () {
    final closed = {
      'not landed': gate(landed: false),
      'another screen (Réglages, Stats)': gate(onMainScreen: false),
      'the day editor, a sheet, a dialog': gate(somethingAbove: true),
      'a brush selected: a catch-up': gate(brushing: true),
      'the app hidden': gate(appInFront: false),
      'the invitation claiming or showing': gate(invitationBusy: true),
      'the reminders\' prompt waiting or showing': gate(remindersBusy: true),
      'a tip on screen': gate(tipBusy: true),
      'the full copy not here yet': gate(fullCopy: false),
      'Premium': gate(premium: true),
      'the web build': gate(web: true),
      'an invitation due, not claimed yet: it goes first': gate(invitationDue: true),
    };
    for (final e in closed.entries) {
      expect(e.value, isFalse, reason: e.key);
    }
  });
}
