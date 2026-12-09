/// What the app says or proposes on its own once a session has landed
/// (chantier 9, lot 3), apart from the shell so that its order can be
/// tested: the shell (`lib/main.dart`) gives it the screen's state and
/// calls [JoinLandingSayer.maybeSay] and [InvitationProposer.maybePropose]
/// at landing and at each sync or screen change.
library;

/// What a join of this phone leaves to say (cases 18, 19): « N trackers
/// ajoutés à votre compte. », then the choice of the open trackers when
/// this addition went over the free limit. Waits until the account joined
/// has been read in full here; said once.
class JoinLandingSayer {
  final bool Function() fullCopy;
  final bool Function() pending;

  /// Takes what is left to say: how many trackers were added.
  final int Function() take;
  final Future<void> Function(int added) sayAdded;
  final bool Function() overFreeLimit;
  final Future<void> Function() chooseOpenTrackers;

  /// What the join did with a purchase (chantier 9, lot 4): the purchase too
  /// many (case 26), and the store's purchases synced when RevenueCat did not
  /// follow — after the trackers, even when none was added.
  final Future<void> Function()? sayPurchase;

  /// Done when nothing is open above the list or the tracker: the join's
  /// own screen closes down to the list once the join has answered, and a
  /// message shown before would go with it (device check-list, 2026-12-09).
  final Future<void> Function()? whenClear;

  JoinLandingSayer({
    required this.fullCopy,
    required this.pending,
    required this.take,
    required this.sayAdded,
    required this.overFreeLimit,
    required this.chooseOpenTrackers,
    this.sayPurchase,
    this.whenClear,
  });

  bool _saying = false;

  Future<void> maybeSay() async {
    if (_saying || !pending() || !fullCopy()) return;
    _saying = true;
    try {
      await whenClear?.call();
      if (!pending()) return;
      final added = take();
      // Nothing added: nothing to say of trackers, nothing to choose.
      if (added > 0) {
        await sayAdded(added);
        if (overFreeLimit()) await chooseOpenTrackers();
      }
      await sayPurchase?.call();
    } finally {
      _saying = false;
    }
  }
}

/// « Un seul par ouverture » (chantier 9, lot 3): what's new, the
/// reminders, the invitation, the Premium pop-up — one of them per opening.
/// An opening lasts until the end of its calendar day: an app left running
/// for days opens anew each day (final review, M11).
class OpeningSlot {
  OpeningSlot({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;
  DateTime? _takenOn;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  bool get taken => _takenOn == _day(_clock());
  void take() => _takenOn = _day(_clock());
}

/// The invitation to create an account (case 11): never over another
/// screen, and claimed from the server only when it can show — the server
/// remembers it once, whatever the device. Claimed while a screen opened
/// meanwhile, it shows as soon as the screen is free again, in the same
/// opening (review of lot 3).
class InvitationProposer {
  /// The list or a tracker, with nothing open above.
  final bool Function() mayShowNow;

  /// The threshold passed and not shown yet (3 or 7), or null.
  final int? Function() threshold;

  /// True when the server gives this threshold to this phone.
  final Future<bool> Function(int threshold) claim;
  final Future<void> Function() show;

  InvitationProposer({required this.mayShowNow, required this.threshold, required this.claim, required this.show});

  bool _busy = false;
  bool _claimed = false;
  bool _done = false;

  /// Claiming or showing: the reminders' prompt waits (chantier 4).
  bool get busy => _busy;

  /// Over for this session: shown, or refused by the server (shown
  /// elsewhere, or offline). The Premium pop-up stops waiting for it
  /// (chantier 6, final review).
  bool get done => _done;

  Future<void> maybePropose() async {
    if (_busy || _done || !mayShowNow()) return;
    _busy = true;
    try {
      if (!_claimed) {
        final t = threshold();
        if (t == null) return;
        if (!await claim(t)) {
          // Shown already elsewhere, or no network: a later opening.
          _done = true;
          return;
        }
        _claimed = true;
      }
      if (!mayShowNow()) return; // a screen opened meanwhile: next time the screen is free
      _done = true;
      await show();
    } finally {
      _busy = false;
    }
  }
}
