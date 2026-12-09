import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/proposals.dart';

/// What the app says or proposes on its own once a session has landed
/// (chantier 9, lot 3): the landing of a join (cases 18, 19), and the
/// invitation to create an account (case 11).
void main() {
  group('the landing of a join', () {
    late bool fullCopy;
    late int? pending; // trackers added, or null when nothing is left to say
    late bool overLimit;
    late List<String> said;
    late JoinLandingSayer sayer;

    setUp(() {
      fullCopy = false;
      pending = 2;
      overLimit = true;
      said = [];
      sayer = JoinLandingSayer(
        fullCopy: () => fullCopy,
        pending: () => pending != null,
        take: () {
          final added = pending;
          pending = null;
          return added!;
        },
        sayAdded: (n) async => said.add('added $n'),
        overFreeLimit: () => overLimit,
        chooseOpenTrackers: () async => said.add('choose'),
      );
    });

    test('what the join did with a purchase is said after the trackers, even when none was added (case 26, lot 4)', () async {
      fullCopy = true;
      sayer = JoinLandingSayer(
        fullCopy: () => fullCopy,
        pending: () => pending != null,
        take: () {
          final added = pending;
          pending = null;
          return added!;
        },
        sayAdded: (n) async => said.add('added $n'),
        overFreeLimit: () => overLimit,
        chooseOpenTrackers: () async => said.add('choose'),
        sayPurchase: () async => said.add('purchase'),
      );
      await sayer.maybeSay();
      expect(said, ['added 2', 'choose', 'purchase']);
      said.clear();
      pending = 0;
      await sayer.maybeSay();
      expect(said, ['purchase']);
    });

    test('waits for the account joined to be read in full: nothing said before, then said once', () async {
      await sayer.maybeSay();
      expect(said, isEmpty);
      expect(pending, 2, reason: 'kept for the next try (each sync tries again)');
      fullCopy = true;
      await sayer.maybeSay();
      await sayer.maybeSay();
      expect(said, ['added 2', 'choose']);
    });

    test('waits for the windows above the list to close: the join screen closing down to the list never takes the message with it', () async {
      fullCopy = true;
      final cleared = Completer<void>();
      var asked = 0;
      sayer = JoinLandingSayer(
        fullCopy: () => fullCopy,
        pending: () => pending != null,
        take: () {
          final added = pending;
          pending = null;
          return added!;
        },
        sayAdded: (n) async => said.add('added $n'),
        overFreeLimit: () => overLimit,
        chooseOpenTrackers: () async => said.add('choose'),
        whenClear: () {
          asked++;
          return cleared.future;
        },
      );
      final saying = sayer.maybeSay();
      await sayer.maybeSay(); // a sync meanwhile: one landing, said once
      await Future<void>.delayed(Duration.zero);
      expect(said, isEmpty, reason: 'the join screen and the settings are still above the list');
      expect(pending, 2, reason: 'not taken while it waits');
      expect(asked, 1);
      cleared.complete();
      await saying;
      expect(said, ['added 2', 'choose']);
    });

    test('the choice of the open trackers only when this addition went over the free limit', () async {
      fullCopy = true;
      overLimit = false;
      await sayer.maybeSay();
      expect(said, ['added 2']);
    });

    test('nothing added: nothing said, no choice, even for an account already over the limit', () async {
      fullCopy = true;
      pending = 0;
      await sayer.maybeSay();
      expect(said, isEmpty);
    });

    test('two tries at once say it once', () async {
      fullCopy = true;
      await Future.wait([sayer.maybeSay(), sayer.maybeSay()]);
      expect(said, ['added 2', 'choose']);
    });
  });

  group('the invitation', () {
    late bool free; // the list or a tracker, nothing open above
    late int? threshold;
    late List<int> claimed;
    late bool serverSaysYes;
    late int shown;
    late InvitationProposer proposer;

    setUp(() {
      free = true;
      threshold = 3;
      claimed = [];
      serverSaysYes = true;
      shown = 0;
      proposer = InvitationProposer(
        mayShowNow: () => free,
        threshold: () => threshold,
        claim: (t) async {
          claimed.add(t);
          return serverSaysYes;
        },
        show: () async => shown++,
      );
    });

    test('shown when the screen is free and the server gives it to this phone', () async {
      await proposer.maybePropose();
      expect([claimed, shown], [[3], 1]);
    });

    test('never over another screen, and not claimed then: a later opening', () async {
      free = false;
      await proposer.maybePropose();
      expect([claimed, shown], [<int>[], 0]);
    });

    test('a screen opened during the claim: shown as soon as the screen is free again, once (review of lot 3)', () async {
      proposer = InvitationProposer(
        mayShowNow: () => free,
        threshold: () => threshold,
        claim: (t) async {
          claimed.add(t);
          free = false; // the person opened the settings meanwhile
          return true;
        },
        show: () async => shown++,
      );
      await proposer.maybePropose();
      expect(shown, 0);
      await proposer.maybePropose();
      expect(shown, 0, reason: 'still busy');
      free = true;
      await proposer.maybePropose();
      await proposer.maybePropose();
      expect([claimed, shown], [[3], 1], reason: 'claimed once, shown once');
    });

    test('shown already on another device, or no network: nothing, and not asked again in this opening', () async {
      serverSaysYes = false;
      await proposer.maybePropose();
      await proposer.maybePropose();
      expect([claimed, shown], [[3], 0], reason: 'tried at each sync otherwise');
    });

    test('no threshold passed: nothing asked of the server', () async {
      threshold = null;
      await proposer.maybePropose();
      expect([claimed, shown], [<int>[], 0]);
    });
  });

  test('M11: « one proposal per opening » — an app left running for days opens anew each day', () {
    var now = DateTime(2026, 12, 7, 20);
    final slot = OpeningSlot(clock: () => now);
    expect(slot.taken, isFalse);
    slot.take();
    expect(slot.taken, isTrue);
    now = DateTime(2026, 12, 7, 23, 59);
    expect(slot.taken, isTrue, reason: 'the same day');
    now = DateTime(2026, 12, 8, 8);
    expect(slot.taken, isFalse, reason: 'the next day');
  });
}
