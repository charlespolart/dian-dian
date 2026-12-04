// What flutter_secure_storage really does with a synchronized keychain item,
// on a simulator or an iPhone (chantier 9, lot 5): the facts the key module
// (lib/services/keychain_keys.dart) and its fake (test/keychain_keys_test.dart)
// stand on. Touches only items named `probe_…` and one made-up account id.
//   cd flutter_app && flutter test integration_test/keychain_probe_test.dart -d <device id>
// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:dian_dian/services/keychain_keys.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const entries = PluginEntries();
  const names = ['probe_dev', 'probe_syn', 'probe_same'];
  const account = '99999999-9999-4999-8999-999999999999';

  Future<void> clean() async {
    for (final n in names) {
      await entries.delete(n, synced: false);
      await entries.delete(n, synced: true);
    }
    await KeychainKeys(entries, synced: true).forget(account);
  }

  Future<Iterable<String>> listed({required bool synced}) async =>
      (await entries.readAll(synced: synced)).keys.where((k) => k.startsWith('probe_'));

  testWidgets('a synchronized item: what a read, a list, a write and a delete do with it', (tester) async {
    await clean();
    final said = <String>[];
    void say(String line) {
      said.add(line);
      print('PROBE $line');
    }

    await entries.write('probe_dev', 'd', synced: false);
    await entries.write('probe_syn', 's', synced: true);
    final devSeenPlain = await entries.read('probe_dev', synced: false);
    final devSeenSynced = await entries.read('probe_dev', synced: true);
    final synSeenPlain = await entries.read('probe_syn', synced: false);
    final synSeenSynced = await entries.read('probe_syn', synced: true);
    say('device item: read without the option → $devSeenPlain, with → $devSeenSynced');
    say('synchronized item: read without the option → $synSeenPlain, with → $synSeenSynced');
    final plainList = (await listed(synced: false)).toList()..sort();
    final syncedList = (await listed(synced: true)).toList()..sort();
    say('readAll without the option → $plainList, with → $syncedList');

    await entries.delete('probe_dev', synced: false);
    say('after deleting the device item by name: the synchronized one of another name → ${await entries.read('probe_syn', synced: true)}');

    // One name, both variants: the trap two names avoid.
    await entries.write('probe_same', 'S', synced: true);
    await entries.write('probe_same', 'D', synced: false);
    say('one name written synchronized then not: read with → ${await entries.read('probe_same', synced: true)}, without → ${await entries.read('probe_same', synced: false)}');
    await entries.write('probe_same', 'S', synced: true);
    await entries.delete('probe_same', synced: false);
    say('one name, synchronized, deleted without the option: read with → ${await entries.read('probe_same', synced: true)}');

    // The module itself, on one made-up account.
    final keys = KeychainKeys(entries, synced: true);
    await keys.setDevice(account, 'k');
    await keys.writeSynced(account, 'k');
    final both = (await keys.onPhone()).where((e) => e.userId == account).toList();
    say('module: both entries → ${[for (final e in both) (e.device, e.synced)]}');
    await keys.dropSynced(account);
    final deviceOnly = (await keys.onPhone()).where((e) => e.userId == account).toList();
    say('module: after dropping the synchronized one → ${[for (final e in deviceOnly) (e.device, e.synced)]}');
    await keys.forget(account);
    final none = (await keys.onPhone()).where((e) => e.userId == account).toList();
    await clean();

    // What the module relies on.
    expect(devSeenPlain, 'd');
    expect(synSeenSynced, 's');
    expect(synSeenPlain, isNull, reason: 'a read without the option does not see a synchronized item');
    expect(plainList, ['probe_dev'], reason: 'the list without the option holds no synchronized item');
    expect(syncedList, contains('probe_syn'));
    expect([for (final e in both) (e.device, e.synced)], [(true, true)]);
    expect([for (final e in deviceOnly) (e.device, e.synced)], [(true, false)]);
    expect(none, isEmpty);
  });
}
