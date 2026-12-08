import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/stats_cards.dart';
import 'package:dian_dian/data/upsell.dart';
import 'package:dian_dian/data/upsell_proposer.dart';
import 'package:dian_dian/data/window_days.dart';

import 'stats_test.dart' show d, five, of, tracker;

// Chantier 6, task 3: when the Premium pop-up is claimed and shown, the
// plan's « Après la relecture des choix » prevailing — a coloured day of
// today, a settle time, the gate, the claim, the gate again, the answer.

class Rig {
  bool free = true;
  bool taken = false;
  bool offlineNow = false;
  bool claimOk = true;
  bool delivered = true;
  String? accountId = 'u1';
  UpsellDue? dueNow = const UpsellTrackers(count: 3, locked: 0);
  int? trialDays = 7;
  Duration trialDelay = Duration.zero;
  bool? answerOf = false;
  Completer<bool?>? showing;
  void Function()? duringClaim;
  bool holdClaims = false;
  final claimWaits = <Completer<bool>>[];
  DateTime now = DateTime(2026, 12, 8, 21);
  final dueFor = <String>[];
  final claims = <String>[];
  final shown = <(String, int?)>[];
  final answers = <(String, bool)>[];
  final events = <String>[];
  late final UpsellProposer proposer = UpsellProposer(
    mayShowNow: () => free,
    openingTaken: () => taken,
    take: () => taken = true,
    account: () => accountId,
    due: (id) {
      dueFor.add(id);
      return dueNow;
    },
    offline: () async => offlineNow,
    trial: () async {
      await Future<void>.delayed(trialDelay);
      return trialDays;
    },
    claim: (t) async {
      claims.add(t);
      duringClaim?.call();
      if (holdClaims) {
        final wait = Completer<bool>();
        claimWaits.add(wait);
        return wait.future;
      }
      return claimOk;
    },
    show: (due, days) async {
      shown.add((due.trigger, days));
      return showing != null ? showing!.future : answerOf;
    },
    answer: (t, tapped) async {
      answers.add((t, tapped));
      return delivered;
    },
    track: events.add,
    clock: () => now,
    retryEvery: const Duration(milliseconds: 5),
    settle: const Duration(milliseconds: 20),
    giveUpAfter: const Duration(milliseconds: 300),
    trialWait: const Duration(milliseconds: 50),
  );
}

Future<void> pause([int ms = 80]) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('nothing due: no claim, the opening stays free', () async {
    final rig = Rig()..dueNow = null;
    await rig.proposer.dayColoured('A');
    expect(rig.proposer.busy, isFalse, reason: 'nothing could come: no wait, the invitation and the tips are not held');
    await pause();
    expect([rig.dueFor, rig.claims, rig.taken, rig.proposer.busy], [['A'], isEmpty, false, false]);
  });

  test('after the settle time: claimed, shown, answered; it takes the opening and notes its window day', () async {
    final rig = Rig();
    await rig.proposer.dayColoured('A');
    expect([rig.proposer.busy, rig.claims], [true, isEmpty], reason: 'waiting for the settle time');
    await pause();
    expect(rig.claims, ['trackers']);
    expect(rig.shown, [('trackers', 7)]);
    expect(rig.taken, isTrue);
    expect(rig.answers, [('trackers', false)]);
    expect(rig.events, ['upsell.trackers.shown', 'upsell.trackers.dismissed']);
    expect(await WindowDays.of('premium_popup'), DateTime(2026, 12, 8));
    expect(await WindowDays.of('stats_ready'), isNull);
    expect(rig.proposer.busy, isFalse);
  });

  test('the button: answered yes; stats_ready notes its own window day too', () async {
    final rig = Rig()
      ..answerOf = true
      ..dueNow = UpsellStatsReady(of(tracker(), five, const [], d(2026, 12, 8)), CardId.monthLevel);
    await rig.proposer.dayColoured('A');
    await pause();
    expect(rig.answers, [('stats_ready', true)]);
    expect(rig.events, ['upsell.stats_ready.shown', 'upsell.stats_ready.tapped']);
    expect(await WindowDays.of('stats_ready'), DateTime(2026, 12, 8));
  });

  test('a touch or another coloured day restarts the settle time; the latest tracker coloured is the one asked', () async {
    final rig = Rig();
    await rig.proposer.dayColoured('A');
    await pause(12);
    rig.proposer.touched();
    await pause(12);
    await rig.proposer.dayColoured('B');
    await pause(12);
    expect(rig.claims, isEmpty, reason: 'never settled 20 ms');
    await pause();
    expect(rig.dueFor, ['A', 'B'], reason: 'A checked at its coloured day (something due: the wait starts), B asked after the settle time');
    expect(rig.claims, hasLength(1));
  });

  test('the gate closed (the day editor, a brush, a tip): no claim; then claimed and shown as soon as it opens', () async {
    final rig = Rig()..free = false;
    await rig.proposer.dayColoured('A');
    await pause();
    expect([rig.claims, rig.proposer.busy], [isEmpty, true]);
    rig.free = true;
    await pause();
    expect(rig.shown, hasLength(1));
  });

  test('the wait ends: after its limit, at a new day, or the app hidden — nothing claimed, nothing used up', () async {
    final late = Rig()..free = false;
    await late.proposer.dayColoured('A');
    await pause(350);
    expect(late.proposer.busy, isFalse);
    late.free = true;
    await pause();
    expect(late.claims, isEmpty);

    final midnight = Rig()..free = false;
    await midnight.proposer.dayColoured('A');
    midnight
      ..now = DateTime(2026, 12, 9, 0, 1)
      ..free = true;
    await pause();
    expect(midnight.claims, isEmpty);

    final hidden = Rig()..free = false;
    await hidden.proposer.dayColoured('A');
    hidden.proposer.hidden();
    hidden.free = true;
    await pause();
    expect([hidden.claims, hidden.proposer.busy], [isEmpty, false]);
  });

  test('the opening taken (the reminders\' prompt, what\'s new, the invitation), before or while it waits: no claim', () async {
    final before = Rig()..taken = true;
    await before.proposer.dayColoured('A');
    await pause();
    expect(before.claims, isEmpty);
    final during = Rig()..free = false;
    await during.proposer.dayColoured('A');
    during
      ..taken = true
      ..free = true;
    await pause();
    expect([during.claims, during.proposer.busy], [isEmpty, false]);
  });

  test('offline: no claim, the opening stays free, a later coloured day tries again', () async {
    final rig = Rig()..offlineNow = true;
    await rig.proposer.dayColoured('A');
    await pause();
    expect([rig.claims, rig.taken, rig.proposer.busy], [isEmpty, false, false]);
    rig.offlineNow = false;
    await rig.proposer.dayColoured('A');
    await pause();
    expect(rig.claims, hasLength(1));
  });

  test('the claim refused: nothing shown, the opening stays free, no claim again that day; the next day, again', () async {
    final rig = Rig()..claimOk = false;
    await rig.proposer.dayColoured('A');
    await pause();
    expect([rig.claims.length, rig.shown, rig.taken], [1, isEmpty, false]);
    await rig.proposer.dayColoured('A');
    await pause();
    expect(rig.claims, hasLength(1));
    rig.now = DateTime(2026, 12, 9, 20);
    await rig.proposer.dayColoured('A');
    await pause();
    expect(rig.claims, hasLength(2));
  });

  test('a screen opened during the claim: shown once it closes, in the same opening; busy all along', () async {
    final rig = Rig();
    rig.duringClaim = () => rig.free = false;
    await rig.proposer.dayColoured('A');
    await pause();
    expect([rig.claims.length, rig.shown, rig.taken, rig.proposer.busy], [1, isEmpty, true, true]);
    rig.free = true;
    await pause();
    expect(rig.shown, hasLength(1));
    expect(rig.proposer.busy, isFalse);
  });

  test('busy while showing; cancelled while waiting: nothing; while showing: no answer', () async {
    final rig = Rig()..showing = Completer<bool?>();
    await rig.proposer.dayColoured('A');
    await pause();
    expect([rig.shown.length, rig.proposer.busy], [1, true]);
    rig.proposer.cancel();
    rig.showing!.complete(false);
    await pause();
    expect([rig.answers, rig.events], [isEmpty, ['upsell.trackers.shown']]);
    expect(rig.proposer.busy, isFalse);

    SharedPreferences.setMockInitialValues({});
    final waiting = Rig()..free = false;
    await waiting.proposer.dayColoured('A');
    waiting.proposer.cancel();
    waiting.free = true;
    await pause();
    expect([waiting.claims, waiting.proposer.busy], [isEmpty, false]);
  });

  test('the dialog gone without an answer (the session ended), or another account now: no answer', () async {
    final gone = Rig()..answerOf = null;
    await gone.proposer.dayColoured('A');
    await pause();
    expect([gone.shown.length, gone.answers], [1, isEmpty]);
    SharedPreferences.setMockInitialValues({});
    final joined = Rig()..showing = Completer<bool?>();
    await joined.proposer.dayColoured('A');
    await pause();
    expect(joined.shown, hasLength(1));
    joined.accountId = 'u2';
    joined.showing!.complete(false);
    await pause();
    expect(joined.answers, isEmpty);
  });

  test('the trial\'s days, or none when unknown in time', () async {
    final none = Rig()..trialDays = null;
    await none.proposer.dayColoured('A');
    await pause();
    SharedPreferences.setMockInitialValues({});
    final slow = Rig()..trialDelay = const Duration(milliseconds: 200);
    await slow.proposer.dayColoured('A');
    await pause(300);
    expect([none.shown, slow.shown], [[('trackers', null)], [('trackers', null)]]);
  });

  test('an answer the server never got: kept, sent at the next session of its own account', () async {
    final rig = Rig()..delivered = false;
    await rig.proposer.dayColoured('A');
    await pause();
    expect(rig.answers, [('trackers', false)]);
    rig
      ..delivered = true
      ..accountId = 'u2';
    await rig.proposer.resendAnswer();
    expect(rig.answers, hasLength(1), reason: 'another account');
    rig.accountId = 'u1';
    await rig.proposer.resendAnswer();
    expect(rig.answers, [('trackers', false), ('trackers', false)]);
    await rig.proposer.resendAnswer();
    expect(rig.answers, hasLength(2), reason: 'sent once');
  });

  test('another window today, or a Premium wall seen today: nothing; yesterday\'s: no matter', () async {
    final window = Rig();
    await WindowDays.note('invitation', at: window.now);
    await window.proposer.dayColoured('A');
    await pause();
    expect(window.claims, isEmpty);

    SharedPreferences.setMockInitialValues({});
    final wall = Rig();
    await PaywallSeen.note(at: wall.now);
    await wall.proposer.dayColoured('A');
    await pause();
    expect(wall.claims, isEmpty);

    SharedPreferences.setMockInitialValues({});
    final yesterday = Rig();
    await WindowDays.note('reminders', at: DateTime(2026, 12, 7, 22));
    await PaywallSeen.note(at: DateTime(2026, 12, 7, 22));
    await yesterday.proposer.dayColoured('A');
    await pause();
    expect(yesterday.claims, hasLength(1));
  });

  test('waiting is not holding: the invitation may come meanwhile; claiming, claimed or showing is', () async {
    final rig = Rig()..free = false;
    await rig.proposer.dayColoured('A');
    await pause();
    expect([rig.proposer.busy, rig.proposer.holding], [true, false], reason: 'waiting for the gate');
    rig.duringClaim = () => rig.free = false;
    rig.free = true;
    await pause();
    expect([rig.claims.length, rig.shown, rig.proposer.holding], [1, isEmpty, true], reason: 'claimed, a screen above');
    rig.free = true;
    await pause();
    expect([rig.shown.length, rig.proposer.holding], [1, false]);
  });

  test('claimed, not shown yet: the app hidden, a new day, a Premium wall seen meanwhile — dropped, nothing answered', () async {
    Future<Rig> claimedBehindAScreen() async {
      SharedPreferences.setMockInitialValues({});
      final rig = Rig();
      rig.duringClaim = () => rig.free = false;
      await rig.proposer.dayColoured('A');
      await pause();
      expect([rig.claims.length, rig.taken, rig.proposer.holding], [1, true, true], reason: 'the fixture');
      return rig;
    }

    final hidden = await claimedBehindAScreen();
    hidden.proposer.hidden();
    hidden.free = true;
    await pause();
    expect([hidden.shown, hidden.answers, hidden.proposer.busy], [isEmpty, isEmpty, false], reason: 'hidden');

    final tomorrow = await claimedBehindAScreen();
    tomorrow
      ..now = DateTime(2026, 12, 9, 0, 1)
      ..free = true;
    await pause();
    expect([tomorrow.shown, tomorrow.proposer.busy], [isEmpty, false], reason: 'a new day');

    final wall = await claimedBehindAScreen();
    await PaywallSeen.note(at: wall.now);
    wall.free = true;
    await pause();
    expect([wall.shown, wall.proposer.busy], [isEmpty, false], reason: 'a Premium wall seen between the claim and the show');
  });

  test('hidden during the claim: nothing shown on return; shown on screen when hidden: still answered', () async {
    final rig = Rig();
    rig.duringClaim = () => rig.proposer.hidden();
    await rig.proposer.dayColoured('A');
    await pause();
    expect([rig.claims.length, rig.shown, rig.taken, rig.proposer.busy], [1, isEmpty, false, false]);

    SharedPreferences.setMockInitialValues({});
    final onScreen = Rig()..showing = Completer<bool?>();
    await onScreen.proposer.dayColoured('A');
    await pause();
    onScreen.proposer.hidden();
    onScreen.showing!.complete(true);
    await pause();
    expect(onScreen.answers, [('trackers', true)], reason: 'the person answers on return');
  });

  test('another proposal took the opening during the claim (the reminders\' prompt): this one is dropped', () async {
    final rig = Rig();
    rig.duringClaim = () => rig.taken = true;
    await rig.proposer.dayColoured('A');
    await pause();
    expect([rig.claims.length, rig.shown, rig.proposer.busy], [1, isEmpty, false]);
  });

  test('cancelled during a claim, then a new one: the old claim\'s end never clears the new one', () async {
    final rig = Rig()
      ..holdClaims = true
      ..free = true;
    await rig.proposer.dayColoured('A');
    await pause();
    expect(rig.claimWaits, hasLength(1));
    rig.proposer.cancel();
    await rig.proposer.dayColoured('A');
    await pause();
    expect([rig.claimWaits.length, rig.proposer.holding], [2, true], reason: 'the second claim under way');
    rig.claimWaits.first.complete(true);
    await pause(10);
    expect(rig.proposer.holding, isTrue, reason: 'still claiming');
    rig.claimWaits.last.complete(true);
    await pause();
    expect(rig.shown, hasLength(1));
  });
}
