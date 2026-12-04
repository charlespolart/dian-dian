import 'package:flutter_test/flutter_test.dart';

import 'package:dian_dian/services/keychain_keys.dart';

const a = '11111111-1111-4111-8111-111111111111';
const b = '22222222-2222-4222-8222-222222222222';
const k1 = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
const k2 = 'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB';

/// The secure storage as flutter_secure_storage 11.2.0 behaves on iOS
/// (darwin 0.4.3; probed on the simulator on 2026-12-04,
/// integration_test/keychain_probe_test.dart): an item is a name and a
/// « synchronized » flag. Without the option, a read and a list see only
/// what is not synchronized; with it, they see both. A delete by name
/// removes both variants; a write that finds the other variant of the name
/// replaces it.
class FakeEntries implements SecureEntries {
  final items = <(String, bool), String>{};
  final calls = <String>[];
  bool broken = false;

  void _check(String call) {
    calls.add(call);
    if (broken) throw StateError('errSecInteractionNotAllowed');
  }

  @override
  Future<String?> read(String name, {required bool synced}) async {
    _check('read $name $synced');
    return items[(name, synced)] ?? (synced ? items[(name, false)] : null);
  }

  @override
  Future<Map<String, String>> readAll({required bool synced}) async {
    _check('readAll $synced');
    return {for (final e in items.entries) if (synced || !e.key.$2) e.key.$1: e.value};
  }

  @override
  Future<void> write(String name, String value, {required bool synced}) async {
    _check('write $name $synced');
    if (items.containsKey((name, !synced))) items.remove((name, !synced));
    items[(name, synced)] = value;
  }

  @override
  Future<void> delete(String name, {required bool synced}) async {
    _check('delete $name $synced');
    items.remove((name, true));
    items.remove((name, false));
  }
}

List<(String, String, bool, bool)> flat(List<KeyEntry> keys) => [for (final e in keys) (e.userId, e.key, e.device, e.synced)];

void main() {
  late FakeEntries entries;
  KeychainKeys keys({bool synced = true}) => KeychainKeys(entries, synced: synced);

  setUp(() => entries = FakeEntries());

  test('the key of the device is read back, under today\'s name, never synchronized', () async {
    await keys().setDevice(a, k1);
    expect(await keys().device(a), k1);
    expect(entries.items, {('invisible_key_$a', false): k1});
    expect(flat(await keys().onPhone()), [(a, k1, true, false)]);
  });

  test('the synchronized entry has its own name and its own option: neither write touches the other', () async {
    await keys().setDevice(a, k1);
    await keys().writeSynced(a, k1);
    expect(entries.items, {('invisible_key_$a', false): k1, ('invisible_synced_$a', true): k1});
    expect(flat(await keys().onPhone()), [(a, k1, true, true)]);
    await keys().setDevice(a, k1); // written again: the synchronized one stays
    expect(entries.items.containsKey(('invisible_synced_$a', true)), isTrue);
  });

  test('a key that came from another Apple device is listed as synchronized only', () async {
    entries.items[('invisible_synced_$b', true)] = k2;
    await keys().setDevice(a, k1);
    expect(flat(await keys().onPhone()), unorderedEquals([(a, k1, true, false), (b, k2, false, true)]));
    expect(await keys().device(b), isNull, reason: 'not adopted yet');
  });

  test('two keys of one account (a key filed after a merge): the device\'s is the one given', () async {
    entries.items[('invisible_synced_$a', true)] = k2;
    await keys().setDevice(a, k1);
    expect(flat(await keys().onPhone()), [(a, k1, true, true)]);
  });

  test('forgetting an account removes both entries, each with its option; dropping the synchronized one leaves the device\'s', () async {
    await keys().setDevice(a, k1);
    await keys().writeSynced(a, k1);
    await keys().dropSynced(a);
    expect(entries.items, {('invisible_key_$a', false): k1});
    await keys().writeSynced(a, k1);
    entries.calls.clear();
    await keys().forget(a);
    expect(entries.items, isEmpty);
    expect(entries.calls, ['delete invisible_key_$a false', 'delete invisible_synced_$a true']);
  });

  test('without the synchronized entry (Android, the web, or the fallback of the spec): never written, never read', () async {
    entries.items[('invisible_synced_$b', true)] = k2;
    final plain = keys(synced: false);
    await plain.setDevice(a, k1);
    await plain.writeSynced(a, k1);
    await plain.dropSynced(b);
    expect(flat(await plain.onPhone()), [(a, k1, true, false)]);
    await plain.forget(a);
    expect(entries.calls.where((c) => c.endsWith('true')), isEmpty, reason: 'no call with the option');
    expect(entries.items, {('invisible_synced_$b', true): k2});
  });

  test('a keychain that cannot be read is unavailable, never empty', () async {
    await keys().setDevice(a, k1);
    entries.broken = true;
    expect(keys().onPhone(), throwsA(isA<KeychainUnavailable>()));
    expect(keys().device(a), throwsA(isA<KeychainUnavailable>()));
  });

  test('only names that carry an account id are keys', () async {
    entries.items.addAll({
      ('refresh_token', false): 'r',
      ('invisible_key_not-an-id', false): k1,
      ('invisible_created_$a', false): 'yes',
      ('invisible_synced_', true): k2,
      ('invisible_key_$a', false): k1,
    });
    expect(flat(await keys().onPhone()), [(a, k1, true, false)]);
  });

  test('the traps of the plugin, as the fake keeps them', () async {
    entries.items[('probe', true)] = 'synced';
    expect(await entries.read('probe', synced: false), isNull, reason: 'a read without the option does not see it');
    await entries.write('probe', 'device', synced: false);
    expect(entries.items, {('probe', false): 'device'}, reason: 'a write without the option replaced it');
    entries.items[('other', true)] = 'x';
    await entries.delete('probe', synced: false);
    expect(entries.items, {('other', true): 'x'}, reason: 'a delete by name leaves other names alone');
    entries.items[('plain', false)] = 'p';
    expect(await entries.read('plain', synced: true), 'p', reason: 'a read with the option sees both kinds');
    expect((await entries.readAll(synced: true)).keys, unorderedEquals(['other', 'plain']), reason: 'and so does a list');
  });

  test('a list with the option also returns this device\'s entries: they are not taken for synchronized ones', () async {
    await keys().setDevice(a, k1);
    expect((await entries.readAll(synced: true)).keys, ['invisible_key_$a']);
    expect(flat(await keys().onPhone()), [(a, k1, true, false)]);
  });
}
