// The real app on a simulator or a phone against a RUNNING local backend on
// :3001 — the invitation to create an account (chantier 9, lot 3, case 11).
// Run (backend up, simulator booted; reset its keychain first, the app
// uninstalled):
//   cd flutter_app && flutter test integration_test/invitation_app_test.dart -d <device id>
// An account without an identity with three coloured days, its key in the
// app's keychain: the app opens on it, the invitation shows once, « Later »
// closes it, and the server remembers it was shown. Deletes the account.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:dian_dian/main.dart' as app;
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/storage_service.dart';

Future<void> settleFor(WidgetTester tester, Duration total) async {
  final end = DateTime.now().add(total);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) {
      final shown = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? t.textSpan?.toPlainText()).toList();
      throw TestFailure('not found in time: $finder\nOn screen: $shown');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('three coloured days without an account: the invitation shows once, « Later » closes it, the server remembers', (tester) async {
    final base = ApiService.baseUrl;
    final net = '10.${Random().nextInt(250)}.${Random().nextInt(250)}.${Random().nextInt(250)}';
    Map<String, String> headers([String? token]) =>
        {'Content-Type': 'application/json', 'X-Forwarded-For': net, if (token != null) 'Authorization': 'Bearer $token'};

    // The account and its days, made as a phone makes them.
    final id = const Uuid().v4();
    final random = Random.secure();
    final key = base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
    final born = await http.post(Uri.parse('$base/api/auth/invisible'), headers: headers(), body: jsonEncode({'id': id, 'key': key}));
    expect(born.statusCode, 201, reason: born.body);
    final token = jsonDecode(born.body)['accessToken'] as String;
    final pageId = const Uuid().v4();
    final today = DateTime.now();
    Map<String, dynamic> day(int back) {
      final d = today.subtract(Duration(days: back));
      return {'id': const Uuid().v4(), 'kind': 'cell.set', 'waited': false, 'base': null,
          'data': {'pageId': pageId, 'year': d.year, 'month': d.month, 'day': d.day, 'color': '#FFEC99', 'comment': null}};
    }
    final seeded = await http.post(Uri.parse('$base/api/sync/mutations'), headers: headers(token), body: jsonEncode({'mutations': [
      {'id': const Uuid().v4(), 'kind': 'page.create', 'waited': false, 'base': null, 'data': {'id': pageId, 'title': 'Mood', 'legends': []}},
      day(0), day(1), day(2),
    ]}));
    expect(seeded.statusCode, 200, reason: seeded.body);

    // On this phone: its key, the mark of the account it is in (since lot 5,
    // a key alone is a reinstalled app's, offered on the welcome screen —
    // case 87), and what's new already seen (one proposal per opening).
    final storage = StorageService();
    await storage.setInvisibleKey(id, key);
    await storage.markInvisibleCreated(id);
    await storage.setUserId(id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('current_account', id);
    await prefs.setString('whats_new_seen_version', (await PackageInfo.fromPlatform()).version);

    app.main();
    await waitFor(tester, find.text('Create your account to keep your dots if you change phones'));
    expect(find.text('Continue with email'), findsOneWidget);
    await settleFor(tester, const Duration(seconds: 1)); // it has arrived
    await tester.tap(find.text('Later'));
    // Closed: the list it was shown over is back (the invitation slides away first).
    final end = DateTime.now().add(const Duration(seconds: 10));
    while (find.text('Create your account to keep your dots if you change phones').evaluate().isNotEmpty && DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Create your account to keep your dots if you change phones'), findsNothing);
    expect(find.text('Mood'), findsWidgets);
    await settleFor(tester, const Duration(seconds: 3)); // syncs go on: it does not come back
    expect(find.text('Create your account to keep your dots if you change phones'), findsNothing);

    final me = await http.get(Uri.parse('$base/api/auth/me'), headers: headers(token));
    expect(jsonDecode(me.body)['invitationsShown'], 3, reason: 'the server remembers it, for every device');

    await http.delete(Uri.parse('$base/api/auth/account'), headers: headers(token));
    await settleFor(tester, const Duration(seconds: 1));
  });
}
