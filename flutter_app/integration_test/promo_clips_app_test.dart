// The raw recordings of the promo videos (Charles, 2026-12-13): the real
// app on a simulator, against a RUNNING local backend on :3001, signed in
// to a promo account — free, three trackers (backend/scripts/
// seed-stats-local.ts --free --only=mood,sleep,reading). A small server on
// the Mac (SHOT_PORT) records the simulator's screen while a scene plays,
// and notes each gesture: its instant, where on the screen, the sound the
// app plays. The video itself has no sound and shows no touch;
// marketing/video lays the sounds where the dots change.
//   zsh marketing/shots/run-clips.zsh <simulator> <en|fr|zhCN|zhTW> <out dir> <clip>
// which passes SHOT_EMAIL, SHOT_PASSWORD, SHOT_PREFIX and CLIP; without
// them the test is skipped.
//
// A scene only shows what someone can do in the app on the day of the
// capture: no day in the future, no clock moved.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/main.dart' as app;
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/widgets/press_scale.dart';

const _email = String.fromEnvironment('SHOT_EMAIL');
const _password = String.fromEnvironment('SHOT_PASSWORD');
const _port = int.fromEnvironment('SHOT_PORT', defaultValue: 3999);
const _prefix = String.fromEnvironment('SHOT_PREFIX', defaultValue: 'en');
const _clip = String.fromEnvironment('CLIP');

/// Every gesture the tips teach, as done already: no tip opens over a recording.
const _usages = [
  Usage.fillGrid, Usage.fillBrush, Usage.fillToday, Usage.commentAdd, Usage.legendEditor, Usage.trackerSettings,
  Usage.trackerCreate, Usage.dateSwipe, Usage.reorder, Usage.rename, Usage.backEdge, Usage.zoomPinch, Usage.zoomSelector,
  Usage.zoomLetter, Usage.pageSwipe, Usage.pageArrows, Usage.sidebarSwipe, Usage.sidebarChevron, Usage.viewZoomed,
];

/// week-year-home: the moods of the week, Monday to Sunday, as positions in the
/// Mood template's legend (0 Great … 4 Low) — the row of dots of the App
/// Store header, its last one filled.
const _weekMoods = [3, 2, 1, 1, 4, 2, 0];

Future<void> settleFor(WidgetTester tester, Duration total) async {
  final end = DateTime.now().add(total);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 16));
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

Future<void> _ask(String path) async {
  final r = await http.get(Uri.parse('http://127.0.0.1:$_port$path'));
  expect(r.statusCode, 200, reason: '$path: ${r.body}');
}

Future<void> recStart(String name) => _ask('/rec/start?name=$_prefix-$name');
Future<void> recStop() => _ask('/rec/stop');

late final IntegrationTestWidgetsFlutterBinding _binding;

/// Notes the gesture about to be made at [at] (logical pixels), then makes
/// it as a finger does: the events enter as the device's own. A test's tap
/// (`tester.tapAt`) would draw the live binding's crosshair on the screen,
/// and so in the recording.
Future<void> touch(WidgetTester tester, Offset at, String label, String sound) async {
  final ratio = tester.view.devicePixelRatio;
  await _ask('/mark?label=$label&x=${(at.dx * ratio).round()}&y=${(at.dy * ratio).round()}&sound=$sound');
  final finger = TestGesture(dispatcher: (event) async => _binding.handlePointerEventForSource(event, source: TestBindingEventSource.device));
  await finger.down(at);
  await settleFor(tester, const Duration(milliseconds: 70));
  await finger.up();
}

void main() {
  _binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  _binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  // The recorded gestures are dispatched as the device's (see [touch]).
  _binding.shouldPropagateDevicePointerEvents = true;

  // Only on demand (marketing/shots/run-clips.zsh): skipped in a plain run of the integration tests.
  testWidgets('promo clip', skip: _email.isEmpty, (tester) async {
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
    List<String> labelsOf(String template) => [
          for (final l in legends.where((l) => l['pageId'] == pageOf(template)['id']).toList()
            ..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int)))
            l['label'] as String,
        ];

    // What's new of this version, every tip and the reminders' question, as seen already.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('whats_new_seen_version', (await PackageInfo.fromPlatform()).version);
    await prefs.setString(tipKeys(session['userId'] as String)[0], jsonEncode({for (final u in _usages) u: 5}));
    await prefs.setString('reminders_prompt', 'done');
    await prefs.setString('app_language', 'en');

    app.main();
    await waitFor(tester, find.text('Continue with email'));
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
    final mood = pageOf('mood')['title'] as String;
    await waitFor(tester, find.text(mood), timeout: const Duration(seconds: 40));
    await settleFor(tester, const Duration(seconds: 5));

    switch (_clip) {
      case 'week-year-home':
        await _weekYearHome(tester, mood, labelsOf('mood'));
      default:
        fail('no such clip: "$_clip"');
    }
  });
}

/// From a day to everything (V1): a week of mood filled day by day with the
/// brush (choose a colour in the legend, touch the day), then the whole
/// year, then back to the list of the trackers. The week is the latest
/// whose seven days are today or earlier (this one on a Sunday, the one
/// before otherwise), which the seed left empty (`--empty-from`, its Monday).
Future<void> _weekYearHome(WidgetTester tester, String mood, List<String> labels) async {
  await tester.tap(find.text(mood).first);
  await waitFor(tester, find.byKey(const Key('zoom.level.week')));
  await settleFor(tester, const Duration(seconds: 2));
  await tester.tap(find.byKey(const Key('zoom.level.week')));
  await settleFor(tester, const Duration(seconds: 3));
  if (DateTime.now().weekday != DateTime.sunday) {
    await tester.tap(find.descendant(of: find.byKey(const Key('zoom.period')), matching: find.text('<')));
    await settleFor(tester, const Duration(seconds: 2));
  }
  // The seed must have left the week empty: on a filled day the brush does
  // nothing and the day's editor opens.
  expect(find.text('NOT NOTED YET'), findsNWidgets(7), reason: 'the week is not empty: seed the account again (--empty-from)');
  // The legend's chip of a label: the side panel's, not a day's own line.
  Finder chip(String label) => find.ancestor(of: find.text(label), matching: find.byType(PressScale)).first;

  await recStart('week-year-home');
  await settleFor(tester, const Duration(milliseconds: 1200));
  int? brush;
  for (var i = 0; i < 7; i++) {
    final wanted = _weekMoods[i];
    if (brush != wanted) {
      await touch(tester, tester.getCenter(chip(labels[wanted])), 'legend-$i', 'select');
      brush = wanted;
      await settleFor(tester, const Duration(milliseconds: 260));
    }
    await touch(tester, tester.getCenter(find.byKey(Key('week.dot.$i'))), 'day-$i', 'dot_fill');
    await settleFor(tester, const Duration(milliseconds: 520));
  }
  await settleFor(tester, const Duration(milliseconds: 900));
  // The year: the selector's top level (the app plays the panel's closing
  // sound when the view goes up a level).
  await touch(tester, tester.getCenter(find.byKey(const Key('zoom.level.year'))), 'year', 'panel_close');
  await settleFor(tester, const Duration(milliseconds: 3600));
  // Back to the trackers: the top bar's arrow.
  await touch(tester, tester.getCenter(find.text('<').first), 'back', 'tracker_close');
  // Long enough for a last caption to be read over the list.
  await settleFor(tester, const Duration(milliseconds: 4200));
  await recStop();
}
