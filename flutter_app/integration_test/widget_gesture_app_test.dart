// The real app on a simulator against a RUNNING local backend on :3001 —
// widget 5's gestures, chantier 12 lot 2. A gesture the widget left in the
// shared storage before the session starts is taken into the phone's copy
// once it has arrived, sent, and removed. Run with no session
// (`xcrun simctl keychain <sim> reset`) and an account seeded:
//   cd backend && npx tsx scripts/seed-device-account.ts   # prints the --dart-define arguments
//   cd flutter_app && flutter test integration_test/widget_gesture_app_test.dart -d <device id> <those arguments>
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_widget/home_widget.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';

import 'package:dian_dian/main.dart' as app;
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/services/widget_bridge.dart';
import 'package:dian_dian/services/widget_gestures.dart';

import 'offline_sync_app_test.dart' show settleFor, waitFor;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a gesture left by a widget is in the copy and sent', (tester) async {
    final base = ApiService.baseUrl;
    const email = String.fromEnvironment('DEVICE_EMAIL');
    const password = String.fromEnvironment('DEVICE_PASSWORD');
    expect(email, isNotEmpty, reason: 'run with the --dart-define printed by backend/scripts/seed-device-account.ts');
    final signIn = await http.post(Uri.parse('$base/api/auth/login'),
        headers: {'Content-Type': 'application/json'}, body: jsonEncode({'email': email, 'password': password}));
    expect(signIn.statusCode, 200, reason: signIn.body);
    final session = jsonDecode(signIn.body) as Map<String, dynamic>;
    final token = session['accessToken'] as String;
    final auth = {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'};
    final made = await http.post(Uri.parse('$base/api/pages'), headers: auth, body: jsonEncode({
      'title': 'Sport',
      'legends': [{'color': '#FFD43B', 'label': 'Repos'}, {'color': '#8CE99A', 'label': 'Séance'}],
    }));
    expect(made.statusCode, 201, reason: made.body);
    final page = jsonDecode(made.body) as Map<String, dynamic>;
    final seance = (page['legends'] as List).cast<Map<String, dynamic>>().firstWhere((l) => l['label'] == 'Séance');

    // What widget 5 writes on a tap on « Séance » for today.
    final today = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final id = 'it-${today.microsecondsSinceEpoch}';
    final key = '${WidgetGestures.prefix}$id';
    await HomeWidget.setAppGroupId(HomeWidgetBridge.appGroup);
    await HomeWidget.saveWidgetData<String>(key, jsonEncode({
      'id': id, 'account': session['userId'], 'tracker': page['id'], 'day': '${today.year}-${two(today.month)}-${two(today.day)}',
      'c': '#8CE99A', 'l': seance['id'], 'before': null, 'noted': false, 't': today.millisecondsSinceEpoch,
    }));

    app.main();
    await waitFor(tester, find.text('Continue with email'));
    await settleFor(tester, const Duration(seconds: 1));
    await tester.tap(find.text('Continue with email'));
    await waitFor(tester, find.text('Use my password'));
    await settleFor(tester, const Duration(seconds: 1));
    await tester.tap(find.text('Use my password'));
    final end = DateTime.now().add(const Duration(seconds: 20));
    while (find.byType(TextField).evaluate().length < 2 && DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.enterText(find.byType(TextField).at(0), email);
    await tester.enterText(find.byType(TextField).at(1), password);
    await tester.tap(find.text('Log in').last);

    // On the phone: the day coloured in the copy, once the whole copy arrived.
    final cells = Provider.of<CellsProvider>(tester.element(find.byType(Scaffold).first), listen: false);
    String? shown() => cells.cellsFor(page['id'] as String, today.year)?.get(today.month, today.day)?.color;
    final until = DateTime.now().add(const Duration(seconds: 30));
    while (shown() == null && DateTime.now().isBefore(until)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(shown(), '#8CE99A', reason: 'the gesture is in the phone\'s copy');

    // On the server: sent by the sync, quietly; then the entry is gone.
    List<dynamic> days = const [];
    final sent = DateTime.now().add(const Duration(seconds: 20));
    while (DateTime.now().isBefore(sent)) {
      await settleFor(tester, const Duration(milliseconds: 500));
      final copy = jsonDecode((await http.get(Uri.parse('$base/api/sync?since=0'), headers: auth)).body) as Map<String, dynamic>;
      days = ((copy['cells'] as Map)[page['id']] as List?) ?? const [];
      if (days.isNotEmpty) break;
    }
    expect(days.map((c) => (c as List).sublist(0, 4)), [[today.year, today.month, today.day, '#8CE99A']]);
    expect(await HomeWidget.getWidgetData<String>(key), isNull, reason: 'the entry is removed once a summary that shows the gesture is saved (final review, I1)');

    await http.delete(Uri.parse('$base/api/auth/account'), headers: auth);
    // The app says the deletion in a window, with its sound, which runs to
    // its end before the test does (as in welcome_app_test): a player still
    // ticking when the tree goes is reported as a failure of the test — it
    // was as soon as the server took 200 ms to answer the deletion.
    await settleFor(tester, const Duration(seconds: 2));
  });
}
