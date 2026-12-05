// The real app on a simulator against a RUNNING local backend on :3001 —
// the key that follows, the copy that comes back (chantier 9, lot 5). One
// scenario per run (simulator booted, app uninstalled, keychain reset:
// `xcrun simctl keychain <sim> reset`):
//   cd flutter_app && flutter test integration_test/lot5_app_test.dart -d <device id> --dart-define=LOT5=key
//   cd flutter_app && flutter test integration_test/lot5_app_test.dart -d <device id> --dart-define=LOT5=copy
// `key`: a key in the entry Apple synchronizes, no copy on the phone (the
// person's other Apple device) — the welcome screen offers the trackers
// (case 80), « Find them here » opens them.
// `copy`: a copy and the mark of its account, nothing in the secure storage
// (a phone restored from a backup, the ten minutes left to the keychain
// over) — a provisional account is made of it and says so once (case 85).
// What a simulator cannot show — iCloud really copying the key, a real
// restore — is in docs/FABLE.md, « Les essais sur appareil ».
// Each run sends one or two copies to the server, which takes 10 an hour
// from one network (COPIES_PER_HOUR): past that, the app keeps the copy for
// later and the `copy` scenario waits in vain — restart the backend.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:dian_dian/data/local_store.dart';
import 'package:dian_dian/data/mutation.dart';
import 'package:dian_dian/main.dart' as app;
import 'package:dian_dian/providers/auth_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/keychain_keys.dart';
import 'package:dian_dian/services/storage_service.dart';

import 'offline_sync_app_test.dart' show settleFor, waitFor;

const _json = {'Content-Type': 'application/json'};

/// An invisible account on the server with one tracker, « Sport », and one
/// day: made as the server makes one of a phone's copy whose account it
/// never knew. Returns its id, its key and a token.
Future<({String id, String key, String token})> _accountWithSport(String base) async {
  final random = Random.secure();
  final id = const Uuid().v4();
  final key = base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
  final made = await http.post(Uri.parse('$base/api/auth/copy'),
      headers: _json,
      body: jsonEncode({
        'id': id,
        'key': key,
        'origin': const Uuid().v4(),
        'pages': [
          {
            'id': const Uuid().v4(),
            'title': 'Sport',
            'legends': [{'id': const Uuid().v4(), 'color': '#8CE99A', 'label': 'Yes'}],
            'cells': [[DateTime.now().year, 1, 1, '#8CE99A', null]],
          },
        ],
      }));
  expect(made.statusCode, 201, reason: made.body);
  return (id: id, key: key, token: jsonDecode(made.body)['accessToken'] as String);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const scenario = String.fromEnvironment('LOT5');
  final base = ApiService.baseUrl;

  testWidgets('a key the keychain brought, no copy: the welcome screen offers the trackers, « Find them here » opens them (case 80)', (tester) async {
    final account = await _accountWithSport(base);
    final keys = KeychainKeys(const PluginEntries(), synced: true);
    await keys.writeSynced(account.id, account.key);

    app.main();
    await waitFor(tester, find.text('Find them here'), timeout: const Duration(seconds: 30));
    expect(find.text('Continue without an account'), findsOneWidget, reason: 'finding a key never enters by itself');
    await waitFor(tester, find.text('Trackers from another of your Apple devices were found: 1 tracker · 1 dot, opened today.'), timeout: const Duration(seconds: 3));
    await settleFor(tester, const Duration(seconds: 2));
    await tester.tap(find.text('Find them here'));
    await waitFor(tester, find.text('Sport'), timeout: const Duration(seconds: 30));

    final auth = Provider.of<AuthProvider>(tester.element(find.text('Sport').first), listen: false);
    expect([auth.userId, auth.isInvisible], [account.id, true]);
    expect(await StorageService().invisibleKey(account.id), account.key, reason: 'the key is now in this device\'s entry too');
    expect((await SharedPreferences.getInstance()).getString('current_account'), account.id);

    // « My data » (case 79): what the app knows, and what follows a change of phone.
    await waitFor(tester, find.text('<'));
    await settleFor(tester, const Duration(seconds: 2)); // the tracker has opened
    await tester.tap(find.text('<').first); // back to the list (the other one is the month's)
    await waitFor(tester, find.byKey(const ValueKey('pageList.settings')));
    await settleFor(tester, const Duration(seconds: 2)); // the list has slid in
    await tester.tap(find.byKey(const ValueKey('pageList.settings')));
    await waitFor(tester, find.text('My data'));
    await settleFor(tester, const Duration(seconds: 2)); // the settings have slid in
    await tester.ensureVisible(find.text('My data'));
    await tester.tap(find.text('My data'));
    await waitFor(tester, find.text('If I change phones'));
    await waitFor(tester, find.text('My devices'), timeout: const Duration(seconds: 10));
    await settleFor(tester, const Duration(seconds: 3));
    for (final said in ['Where it is', 'On this iPhone', 'On the server', 'up to date', 'no account', 'This iPhone', 'To another iPhone']) {
      expect(find.text(said), findsOneWidget, reason: said);
    }
    expect(find.textContaining('The app cannot check it.'), findsOneWidget, reason: 'never a promise the app cannot keep (case 92)');

    expect(await auth.deleteAccount(), isTrue);
    await keys.forget(account.id);
    await settleFor(tester, const Duration(seconds: 2));
  }, skip: scenario != 'key');

  testWidgets('a copy without its key, its account still there: a provisional account, said once (case 85)', (tester) async {
    final original = await _accountWithSport(base);
    // The backup brought the copy and the mark of its account — not the secure storage.
    final sync = await http.get(Uri.parse('$base/api/sync?since=0'), headers: {'Authorization': 'Bearer ${original.token}'});
    expect(sync.statusCode, 200, reason: sync.body);
    final store = await LocalStore.open(original.id);
    await store.applyServer(SyncDelta.fromJson((jsonDecode(sync.body) as Map).cast<String, dynamic>()));
    await store.close();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('current_account', original.id);
    // The ten minutes an iPhone leaves to the keychain are over.
    await prefs.setInt('copy_waiting_${original.id}', DateTime.now().subtract(AuthProvider.keyWait + const Duration(minutes: 1)).millisecondsSinceEpoch);

    app.main();
    // The app is newer than the backup knew: « What's new » is read first —
    // one window at a time.
    final whatsNew = find.textContaining("What's new in");
    final restored = find.textContaining('These trackers come from a backup');
    await waitFor(tester, find.byWidgetPredicate((w) => w is Text && ((w.data ?? '').contains("What's new in") || (w.data ?? '').contains('These trackers come from a backup'))),
        timeout: const Duration(seconds: 40));
    if (whatsNew.evaluate().isNotEmpty) {
      await settleFor(tester, const Duration(seconds: 6)); // the account is made meanwhile
      expect(restored, findsNothing, reason: 'never two windows');
      await tester.tap(find.text('OK'));
    }
    await waitFor(tester, restored, timeout: const Duration(seconds: 40));
    expect(find.textContaining('What was done since on another device is not in it.'), findsOneWidget);
    await settleFor(tester, const Duration(seconds: 1));
    expect(find.text('OK'), findsOneWidget, reason: 'said once: one window');
    await tester.tap(find.text('OK'));
    await waitFor(tester, find.text('Sport'), timeout: const Duration(seconds: 30));

    final auth = Provider.of<AuthProvider>(tester.element(find.text('Sport').first), listen: false);
    expect([auth.isAuthenticated, auth.copyOnly, auth.isInvisible, auth.userId != original.id], [true, false, true, true]);
    // The account as the server sees it, opened by the key the phone made for it.
    final key = await StorageService().invisibleKey(auth.userId!);
    final opened = await http.post(Uri.parse('$base/api/auth/key'), headers: _json, body: jsonEncode({'id': auth.userId, 'key': key}));
    expect(opened.statusCode, 200, reason: opened.body);
    final token = jsonDecode(opened.body)['accessToken'] as String;
    final me = jsonDecode((await http.get(Uri.parse('$base/api/auth/me'), headers: {'Authorization': 'Bearer $token'})).body) as Map<String, dynamic>;
    expect([me['kind'], me['copyOf']], ['invisible', original.id], reason: 'the server remembers the account its copy comes from');
    expect((await KeychainKeys(const PluginEntries(), synced: true).onPhone()).where((k) => k.synced), isEmpty,
        reason: 'a provisional account writes no synchronized entry');

    expect(await auth.deleteAccount(), isTrue);
    await http.delete(Uri.parse('$base/api/auth/account'), headers: {'Authorization': 'Bearer ${original.token}'});
    await settleFor(tester, const Duration(seconds: 2));
  }, skip: scenario != 'copy');
}
