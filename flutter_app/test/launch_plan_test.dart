import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/data/launch_plan.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/keychain_keys.dart';

const s = 'aaaaaaaa-0000-4000-8000-000000000001';
const m = 'aaaaaaaa-0000-4000-8000-000000000002';
const z = 'aaaaaaaa-0000-4000-8000-000000000003';

KeyEntry key(String id, {bool device = true, bool synced = false}) => KeyEntry(userId: id, key: 'k-$id', device: device, synced: synced);

/// What the plan says, in a few words.
String said(LaunchPlan plan) => switch (plan) {
      Enter(:final userId) => 'enter $userId',
      RestoredCopy(:final userId) => 'copy $userId',
      Welcome(:final found, :final ended) => [
          'welcome',
          if (found.isNotEmpty) found.map((k) => k.userId).join(','),
          if (ended != null) 'ended ${ended.userId} ${ended.end.name}',
        ].join(' '),
      Undecided() => 'undecided',
    };

String plan({String? stored, bool token = false, List<KeyEntry>? keys = const [], Set<String> copies = const {}, String? marker, Map<String, SessionEnd> ended = const {}}) =>
    said(launchPlan(storedUserId: stored, hasToken: token, keys: keys, copies: copies, marker: marker, ended: ended));

void main() {
  test('a fresh install, or after signing out: the welcome screen, nothing found', () {
    expect(plan(), 'welcome');
  });

  test('an account with an identity enters as today: its token is enough, copy or not (an update from 1.4.0 has none yet)', () {
    expect(plan(stored: s, token: true), 'enter $s');
    expect(plan(stored: s, token: true, copies: {s}, marker: s), 'enter $s');
  });

  test('an invisible account enters when the phone has its copy, or its mark (case 84: a phone copied from the old one)', () {
    expect(plan(stored: s, token: true, keys: [key(s)], copies: {s}, marker: s), 'enter $s');
    expect(plan(stored: s, keys: [key(s)], copies: {s}), 'enter $s', reason: 'no token left: its key reopens it');
    expect(plan(stored: s, keys: [key(s)], marker: s), 'enter $s', reason: 'made here, not written yet');
  });

  test('case 87, an app reinstalled: the keychain kept the key, the copy and the mark are gone — never a silent entry', () {
    expect(plan(stored: s, token: true, keys: [key(s)]), 'welcome $s');
  });

  test('case 84 by the keychain: the copy came with a backup, the key from the person\'s other device', () {
    expect(plan(keys: [key(m, device: false, synced: true)], copies: {m}, marker: m), 'enter $m');
    expect(plan(keys: [key(m)], copies: {m}, marker: m), 'enter $m', reason: 'or with the phone\'s own entry');
  });

  test('case 85: the copy came without its key (an iPhone restored from iCloud, an Android restored or copied)', () {
    expect(plan(copies: {m}, marker: m), 'copy $m');
    expect(plan(keys: [key(z)], copies: {m}, marker: m), 'copy $m', reason: 'another account\'s key does not open it');
  });

  test('a copy the mark does not name stays hidden: nothing is guessed', () {
    expect(plan(copies: {m}), 'welcome');
    expect(plan(copies: {m}, marker: z), 'welcome');
  });

  test('a session the server closed keeps its copy hidden, for the reconnection (H25): the welcome screen, as today', () {
    expect(plan(stored: s, copies: {s}, marker: s), 'welcome');
  });

  test('a keychain that cannot be read decides nothing — never « no key », whatever else is there', () {
    expect(plan(keys: null), 'undecided');
    expect(plan(stored: s, token: true, keys: null, copies: {s}, marker: s), 'undecided');
    expect(plan(keys: null, copies: {m}, marker: m), 'undecided', reason: 'never a provisional account on the person\'s own phone');
  });

  test('an end that is final is remembered: the welcome screen with its message, not the copy shown then taken away at each launch', () {
    for (final end in [SessionEnd.identityAdded, SessionEnd.joined, SessionEnd.merged, SessionEnd.notFound]) {
      expect(plan(stored: s, token: true, keys: [key(s)], copies: {s}, marker: s, ended: {s: end}), 'welcome ended $s ${end.name}');
    }
    expect(plan(stored: s, keys: [key(s), key(z)], copies: {s}, marker: s, ended: {s: SessionEnd.identityAdded}), 'welcome $z ended $s identityAdded',
        reason: 'its own key is not offered again, another account\'s is');
  });

  test('a copy whose account has an identity now was said so: the welcome screen with it, the copy never shown again unasked', () {
    expect(plan(copies: {m}, marker: m, ended: {m: SessionEnd.copyOfAccount}), 'welcome ended $m copyOfAccount');
  });

  test('keys found on the welcome screen: every account\'s but the one that ended', () {
    expect(plan(keys: [key(s), key(z, device: false, synced: true)]), 'welcome $s,$z');
  });

  test('inside the app, the keys of other accounts are what may be offered (cases 81, 82)', () {
    expect(otherKeys([key(s), key(z, device: false, synced: true)], current: s).map((k) => k.userId), [z]);
    expect(otherKeys([key(s)], current: s), isEmpty);
  });
}
