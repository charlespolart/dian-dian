// The store screenshots (Charles, 2026-12-11), taken on a simulator by the
// real app against a RUNNING local backend on :3001, signed in to a store
// account: backend/scripts/seed-store-accounts.ts makes the four accounts
// (one per language), backend/scripts/seed-stats-local.ts fills each with a
// year of trackers. At each screen the test asks a small server on the Mac
// (SHOT_PORT) for a simulator screenshot and waits for it, so the status
// bar is the simulator's own (set with `xcrun simctl status_bar override`).
//   zsh marketing/shots/run-shots.zsh <simulator> <en|fr|zhCN|zhTW> <out dir>
// which passes SHOT_EMAIL, SHOT_PASSWORD and SHOT_PREFIX; without them the
// test is skipped.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/main.dart' as app;
import 'package:dian_dian/providers/theme_provider.dart';
import 'package:dian_dian/screens/stats_screen.dart';
import 'package:dian_dian/screens/stats_summary_screen.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/theme/app_theme.dart';
import 'package:dian_dian/widgets/create_tracker_dialog.dart';

const _email = String.fromEnvironment('SHOT_EMAIL');
const _password = String.fromEnvironment('SHOT_PASSWORD');
const _port = int.fromEnvironment('SHOT_PORT', defaultValue: 3999);
const _prefix = String.fromEnvironment('SHOT_PREFIX', defaultValue: 'en');

/// `widgets`: only signs in and lets the home screen widgets refresh, so the
/// widgets placed once on the simulator's home screen show this account (the
/// runner then keeps the app installed: KEEP=1).
const _mode = String.fromEnvironment('SHOT_MODE');

/// The note typed on today's dot, in the account's language.
const _note = {'en': 'Long walk with Sam', 'fr': 'Longue balade avec Sam', 'zhCN': '和朋友散步了很久', 'zhTW': '和朋友散步了很久'};

/// Every gesture the tips teach, as done already: no tip opens over a screenshot.
const _usages = [
  Usage.fillGrid, Usage.fillBrush, Usage.fillToday, Usage.commentAdd, Usage.legendEditor, Usage.trackerSettings,
  Usage.trackerCreate, Usage.dateSwipe, Usage.reorder, Usage.rename, Usage.backEdge, Usage.zoomPinch, Usage.zoomSelector,
  Usage.zoomLetter, Usage.pageSwipe, Usage.pageArrows, Usage.sidebarSwipe, Usage.sidebarChevron, Usage.viewZoomed,
];

Future<void> settleFor(WidgetTester tester, Duration total) async {
  final end = DateTime.now().add(total);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 20)}) async {
  final end = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(end)) {
      final shown = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? t.textSpan?.toPlainText()).toList();
      throw TestFailure('not found in time: $finder\nOn screen: $shown');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> shot(WidgetTester tester, String name, {Duration settle = const Duration(milliseconds: 2000)}) async {
  await settleFor(tester, settle);
  final r = await http.get(Uri.parse('http://127.0.0.1:$_port/shot?name=$_prefix-$name'));
  expect(r.statusCode, 200, reason: r.body);
}

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.text('<').first);
  await settleFor(tester, const Duration(seconds: 2));
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  // Only on demand (marketing/shots/run-shots.zsh): skipped in a plain run of the integration tests.
  testWidgets('store screenshots', skip: _email.isEmpty, (tester) async {
    final base = ApiService.baseUrl;
    final login = await http.post(Uri.parse('$base/api/auth/login'),
        headers: {'Content-Type': 'application/json'}, body: jsonEncode({'email': _email, 'password': _password}));
    expect(login.statusCode, 200, reason: login.body);
    final session = jsonDecode(login.body) as Map<String, dynamic>;
    final copy = jsonDecode((await http.get(Uri.parse('$base/api/sync?since=0'), headers: {'Authorization': 'Bearer ${session['accessToken']}'})).body)
        as Map<String, dynamic>;
    final pages = (copy['pages'] as List).cast<Map<String, dynamic>>();
    final legends = (copy['legends'] as List).cast<Map<String, dynamic>>();
    Map<String, dynamic> pageOf(String template) => pages.firstWhere((p) => p['template'] == template);
    final mood = pageOf('mood')['title'] as String;
    final moodTop = (legends.where((l) => l['pageId'] == pageOf('mood')['id']).toList()
          ..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int)))
        .first['label'] as String;

    // What's new of this version and every tip, as seen already.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('whats_new_seen_version', (await PackageInfo.fromPlatform()).version);
    await prefs.setString(tipKeys(session['userId'] as String)[0], jsonEncode({for (final u in _usages) u: 5}));
    // The welcome screen in English, whatever account was signed in before.
    await prefs.setString('app_language', 'en');

    app.main();
    await waitFor(tester, find.text('Continue with email'));
    if (_mode != 'widgets') await shot(tester, 'x-welcome');
    await tester.tap(find.text('Continue with email'));
    await waitFor(tester, find.text('Use my password'));
    await settleFor(tester, const Duration(seconds: 1));
    await tester.tap(find.text('Use my password'));
    final end = DateTime.now().add(const Duration(seconds: 20));
    while (find.byType(TextField).evaluate().length < 2 && DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.enterText(find.byType(TextField).at(0), _email);
    await tester.enterText(find.byType(TextField).at(1), _password);
    await tester.tap(find.text('Log in').last);
    await waitFor(tester, find.text(mood), timeout: const Duration(seconds: 40));
    if (_mode == 'widgets') {
      await settleFor(tester, const Duration(seconds: 10));
      return;
    }
    await shot(tester, '01-home', settle: const Duration(seconds: 6));

    // Mood: today's dot with a colour and a note, the month and the week, the Stats page.
    await tester.tap(find.text(mood).first);
    await waitFor(tester, find.byKey(const Key('zoom.level.month')));
    await settleFor(tester, const Duration(seconds: 2));
    await shot(tester, 'x-mood-year');
    final today = DateTime.now();
    await tester.tap(find.byKey(Key('grid.day.${today.month}-${today.day}')));
    await waitFor(tester, find.text(moodTop));
    await settleFor(tester, const Duration(seconds: 1));
    await tester.tap(find.text(moodTop).last);
    await settleFor(tester, const Duration(milliseconds: 600));
    await tester.enterText(find.byType(TextField).last, _note[_prefix] ?? _note['en']!);
    FocusManager.instance.primaryFocus?.unfocus();
    await shot(tester, '02-today');
    Navigator.of(tester.element(find.byType(TextField).last)).pop();
    await settleFor(tester, const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('zoom.level.month')));
    await shot(tester, 'x-month', settle: const Duration(seconds: 3));
    await tester.tap(find.byKey(const Key('zoom.level.week')));
    await shot(tester, '06-week', settle: const Duration(seconds: 3));
    await tester.tap(find.byKey(const Key('zoom.level.year')));
    await settleFor(tester, const Duration(seconds: 2));
    await tester.tap(find.byIcon(Icons.bar_chart).first);
    await waitFor(tester, find.byType(StatsScreen));
    await shot(tester, '03-stats', settle: const Duration(seconds: 3));
    final link = find.byKey(const Key('stats.seeDays.links.0'));
    await tester.scrollUntilVisible(link, 300, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(link);
    await Scrollable.ensureVisible(tester.element(link), alignment: 0.4);
    await shot(tester, '04-links');
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -900));
    await shot(tester, 'x-charts');
    Navigator.of(tester.element(find.byType(StatsScreen))).pop();
    await settleFor(tester, const Duration(seconds: 1));
    await back(tester);

    // Sleep: the year, its Stats page.
    final sleep = pageOf('sleep')['title'] as String;
    await tester.tap(find.text(sleep).first);
    await waitFor(tester, find.byKey(const Key('zoom.level.month')));
    await shot(tester, 'x-sleep-year', settle: const Duration(seconds: 3));
    await tester.tap(find.byIcon(Icons.bar_chart).first);
    await waitFor(tester, find.byType(StatsScreen));
    await shot(tester, 'x-sleep-stats', settle: const Duration(seconds: 3));
    Navigator.of(tester.element(find.byType(StatsScreen))).pop();
    await settleFor(tester, const Duration(seconds: 1));
    await back(tester);

    // The templates, My stats.
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await waitFor(tester, find.byType(CreateTrackerDialog));
    // No keyboard over the templates (the name field takes the focus on an iPad).
    await settleFor(tester, const Duration(seconds: 1));
    FocusManager.instance.primaryFocus?.unfocus();
    await shot(tester, '07-templates');
    Navigator.of(tester.element(find.byType(CreateTrackerDialog))).pop();
    await settleFor(tester, const Duration(seconds: 1));
    await tester.tap(find.byIcon(Icons.bar_chart).first);
    await waitFor(tester, find.byType(StatsSummaryScreen));
    await shot(tester, 'x-mystats', settle: const Duration(seconds: 3));
    Navigator.of(tester.element(find.byType(StatsSummaryScreen))).pop();
    await settleFor(tester, const Duration(seconds: 1));

    // A dark theme, then back to the default one.
    final themes = Provider.of<ThemeProvider>(tester.element(find.byKey(const ValueKey('pageList'))), listen: false);
    await themes.setTheme(AppThemeType.midnight);
    await shot(tester, '08-dark', settle: const Duration(seconds: 3));
    await themes.setTheme(AppThemeType.sakura);
    await shot(tester, 'x-sakura', settle: const Duration(seconds: 3));
    await themes.setTheme(AppThemeType.defaultTheme);
    await settleFor(tester, const Duration(seconds: 2));
  });
}
