/// The shell's gate for the Premium pop-up (chantier 6), apart from the
/// shell so that it reads as a table: the reminders' gate (landed, on the
/// list or a tracker, nothing above, in front, no other proposal or tip
/// under way), and — the plan's « Après la relecture des choix » — no brush
/// selected (a catch-up), the full copy here, a free account, never the web
/// build, and an invisible account's invitation first when it is due.
bool upsellMayShow({
  required bool landed,
  required bool onMainScreen,
  required bool somethingAbove,
  required bool brushing,
  required bool appInFront,
  required bool invitationBusy,
  required bool remindersBusy,
  required bool tipBusy,
  required bool fullCopy,
  required bool premium,
  required bool web,
  required bool invitationDue,
}) =>
    landed &&
    onMainScreen &&
    !somethingAbove &&
    !brushing &&
    appInFront &&
    !invitationBusy &&
    !remindersBusy &&
    !tipBusy &&
    fullCopy &&
    !premium &&
    !web &&
    !invitationDue;
