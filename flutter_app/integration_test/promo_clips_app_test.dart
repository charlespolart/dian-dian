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
// capture: no clock moved, no day put in the account ahead of its date.
// Each scene says which seed it needs and refuses another starting state.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:provider/provider.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/main.dart' as app;
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/widgets/cell_editor_dialog.dart';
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

/// What a scene knows of the account before the app starts: its trackers,
/// their legends, the days noted (the server's copy).
class _Account {
  _Account(this.pages, this.legends, this.cells);
  final List<Map<String, dynamic>> pages, legends;
  final Map<String, dynamic> cells;

  Map<String, dynamic> page(String template) =>
      pages.firstWhere((p) => p['template'] == template, orElse: () => throw TestFailure('no $template tracker on this account: seed it again'));
  String title(String template) => page(template)['title'] as String;
  List<String> labels(String template) => [
        for (final l in legends.where((l) => l['pageId'] == page(template)['id']).toList()
          ..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int)))
          l['label'] as String,
      ];

  /// The days noted of a tracker in a year, as (month, day).
  Set<(int, int)> noted(String template, int year) => {
        for (final c in ((cells[page(template)['id']] as List?) ?? const []).cast<List>())
          if (c[0] == year) (c[1] as int, c[2] as int),
      };
}

/// The legend's chip of a label in the tracker's side panel (a day's own
/// line writes its label in capitals: another text).
Finder _chip(String label) => find.ancestor(of: find.text(label), matching: find.byType(PressScale)).first;

/// The tracker's back arrow, in its top bar.
Finder _back() => find.ancestor(of: find.text('<'), matching: find.byType(PressScale)).first;

/// A text of the app in the language it runs in (a button to find).
String _word(WidgetTester tester, String key) =>
    Provider.of<LanguageProvider>(tester.element(find.byType(app.AppShell)), listen: false).t(key);

/// Notes an instant of the scene that is no gesture (a hold begins).
Future<void> note(String label) => _ask('/mark?label=$label&x=0&y=0');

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
    final account = _Account((copy['pages'] as List).cast<Map<String, dynamic>>(), (copy['legends'] as List).cast<Map<String, dynamic>>(),
        (copy['cells'] as Map).cast<String, dynamic>());

    // What's new of this version, every tip and the reminders' question, as
    // seen already; and the Premium pop-up, which opens by itself once today
    // is coloured on a free account, as shown today already.
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    await prefs.setString('whats_new_seen_version', (await PackageInfo.fromPlatform()).version);
    await prefs.setString(tipKeys(session['userId'] as String)[0], jsonEncode({for (final u in _usages) u: 5}));
    await prefs.setString('reminders_prompt', 'done');
    await prefs.setString('paywall_seen_day', DateTime(now.year, now.month, now.day).toIso8601String());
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
    final mood = account.title('mood');
    await waitFor(tester, find.text(mood), timeout: const Duration(seconds: 40));
    await settleFor(tester, const Duration(seconds: 5));

    switch (_clip) {
      case 'week-year-home':
        await _weekYearHome(tester, mood, account.labels('mood'));
      case 'three-dots':
        await _threeDots(tester, account);
      case 'zoom':
        await _zoom(tester, account);
      case 'note':
        await _note(tester, account);
      case 'new-year':
        await _newYear(tester, account);
      case 'years':
        await _years(tester, account);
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
  await _open(tester, mood);
  await tester.tap(find.byKey(const Key('zoom.level.week')));
  await settleFor(tester, const Duration(seconds: 3));
  if (DateTime.now().weekday != DateTime.sunday) {
    await tester.tap(find.descendant(of: find.byKey(const Key('zoom.period')), matching: find.text('<')));
    await settleFor(tester, const Duration(seconds: 2));
  }
  // The seed must have left the week empty: on a filled day the brush does
  // nothing and the day's editor opens.
  expect(find.text('NOT NOTED YET'), findsNWidgets(7), reason: 'the week is not empty: seed the account again (--empty-from)');
  await recStart('week-year-home');
  await settleFor(tester, const Duration(milliseconds: 1200));
  int? brush;
  for (var i = 0; i < 7; i++) {
    final wanted = _weekMoods[i];
    if (brush != wanted) {
      await touch(tester, tester.getCenter(_chip(labels[wanted])), 'legend-$i', 'select');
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
  await touch(tester, tester.getCenter(_back()), 'back', 'tracker_close');
  // Long enough for a last caption to be read over the list.
  await settleFor(tester, const Duration(milliseconds: 4200));
  await recStop();
}

/// One dot each (V4; its first tracker alone is V12): from the list, each
/// tracker in turn — open it, choose a colour in its legend, today's dot in
/// the year's grid, back to the list.
/// Seed: `--only=mood,sleep,reading` (it fills up to yesterday: today is
/// empty in each).
Future<void> _threeDots(WidgetTester tester, _Account account) async {
  final today = DateTime.now();
  // The colour each tracker gets today, as a position in its legend.
  const picks = {'mood': 1, 'sleep': 1, 'reading': 0};
  for (final template in picks.keys) {
    expect(account.noted(template, today.year).contains((today.month, today.day)), isFalse,
        reason: '$template already has today: seed the account again');
  }
  await recStart('three-dots');
  await settleFor(tester, const Duration(milliseconds: 1100));
  var i = 0;
  for (final pick in picks.entries) {
    await touch(tester, tester.getCenter(find.text(account.title(pick.key)).first), 'open-$i', 'tracker_open');
    // The screens' morph, then the tracker's controls coming in: a tap
    // before that is dropped.
    await settleFor(tester, const Duration(milliseconds: 1250));
    await touch(tester, tester.getCenter(_chip(account.labels(pick.key)[pick.value])), 'legend-$i', 'select');
    await settleFor(tester, const Duration(milliseconds: 320));
    await touch(tester, tester.getCenter(find.byKey(const Key('grid.today'))), 'day-$i', 'dot_fill');
    await settleFor(tester, const Duration(milliseconds: 850));
    await touch(tester, tester.getCenter(_back()), 'back-$i', 'tracker_close');
    await settleFor(tester, const Duration(milliseconds: 1050));
    i++;
  }
  // Long enough for a last caption to be read over the list.
  await settleFor(tester, const Duration(milliseconds: 2600));
  await recStop();
}

/// Opens a tracker from the list, off the record, and waits for its screen.
Future<void> _open(WidgetTester tester, String title) async {
  await tester.tap(find.text(title).first);
  await waitFor(tester, find.byKey(const Key('zoom.level.week')));
  await settleFor(tester, const Duration(seconds: 2));
}

/// From the year to today (V6): Sleep's year, its month, its week with the
/// selector, today's dot placed in the week, and back to the year.
/// Seed: `--only=mood,sleep,reading` (today empty).
Future<void> _zoom(WidgetTester tester, _Account account) async {
  final today = DateTime.now();
  expect(account.noted('sleep', today.year).contains((today.month, today.day)), isFalse, reason: 'sleep already has today: seed the account again');
  await _open(tester, account.title('sleep'));
  await recStart('zoom');
  await settleFor(tester, const Duration(milliseconds: 1800));
  await touch(tester, tester.getCenter(find.byKey(const Key('zoom.level.month'))), 'month', 'panel_open');
  await settleFor(tester, const Duration(milliseconds: 2200));
  await touch(tester, tester.getCenter(find.byKey(const Key('zoom.level.week'))), 'week', 'panel_open');
  await settleFor(tester, const Duration(milliseconds: 2000));
  await touch(tester, tester.getCenter(_chip(account.labels('sleep')[1])), 'legend', 'select');
  await settleFor(tester, const Duration(milliseconds: 350));
  await touch(tester, tester.getCenter(find.byKey(Key('week.dot.${today.weekday - 1}'))), 'day', 'dot_fill');
  await settleFor(tester, const Duration(milliseconds: 1500));
  await touch(tester, tester.getCenter(find.byKey(const Key('zoom.level.year'))), 'year', 'panel_close');
  await settleFor(tester, const Duration(milliseconds: 3600));
  await recStop();
}

/// A note on a dot (V5): Mood's week, today's line opens the day's editor,
/// a colour, a note typed, OK; then the year, where the dot keeps its mark.
/// Seed: `--only=mood,sleep,reading` (today empty).
Future<void> _note(WidgetTester tester, _Account account) async {
  final today = DateTime.now();
  expect(account.noted('mood', today.year).contains((today.month, today.day)), isFalse, reason: 'mood already has today: seed the account again');
  const texts = {'en': 'Long walk, good coffee', 'fr': 'Grande balade, bon café'};
  final text = texts[_prefix] ?? texts['en']!;
  await _open(tester, account.title('mood'));
  await tester.tap(find.byKey(const Key('zoom.level.week')));
  await settleFor(tester, const Duration(seconds: 3));
  final dialog = find.byType(CellEditorDialog);

  await recStart('note');
  await settleFor(tester, const Duration(milliseconds: 1500));
  await touch(tester, tester.getCenter(find.byKey(Key('week.dot.${today.weekday - 1}'))), 'open', 'dialog_open');
  await waitFor(tester, dialog);
  await settleFor(tester, const Duration(milliseconds: 1100));
  await touch(tester, tester.getCenter(find.descendant(of: dialog, matching: find.text(account.labels('mood')[1]))), 'pick', 'select');
  await settleFor(tester, const Duration(milliseconds: 700));
  final field = find.descendant(of: dialog, matching: find.byType(TextField));
  await touch(tester, tester.getCenter(field), 'field', '');
  await settleFor(tester, const Duration(milliseconds: 500));
  await note('type');
  for (var n = 1; n <= text.length; n++) {
    await tester.enterText(field, text.substring(0, n));
    await settleFor(tester, const Duration(milliseconds: 55));
  }
  await note('typed');
  await settleFor(tester, const Duration(milliseconds: 900));
  await touch(tester, tester.getCenter(find.descendant(of: dialog, matching: find.text(_word(tester, 'common.ok')))), 'ok', 'dot_fill');
  await settleFor(tester, const Duration(milliseconds: 2200));
  await touch(tester, tester.getCenter(find.byKey(const Key('zoom.level.year'))), 'year', 'panel_close');
  await settleFor(tester, const Duration(milliseconds: 3600));
  await recStop();
}

/// The new year (V2): Mood's year, the period's arrow to the next one — its
/// grid is empty —, the first dot on 1 January, then January alone.
/// Seed: any (the next year must be empty).
Future<void> _newYear(WidgetTester tester, _Account account) async {
  final next = DateTime.now().year + 1;
  expect(account.noted('mood', next), isEmpty, reason: 'mood already has days in $next: seed the account again');
  await _open(tester, account.title('mood'));
  await recStart('new-year');
  await settleFor(tester, const Duration(milliseconds: 2400));
  await touch(tester, tester.getCenter(find.descendant(of: find.byKey(const Key('zoom.period')), matching: find.text('>'))), 'next', 'step_next');
  await settleFor(tester, const Duration(milliseconds: 3000));
  await touch(tester, tester.getCenter(_chip(account.labels('mood')[1])), 'legend', 'select');
  await settleFor(tester, const Duration(milliseconds: 350));
  await touch(tester, tester.getCenter(find.byKey(const Key('grid.day.1-1')).last), 'day', 'dot_fill');
  await settleFor(tester, const Duration(milliseconds: 1800));
  await touch(tester, tester.getCenter(find.byKey(const Key('grid.month.1')).last), 'january', 'panel_open');
  await settleFor(tester, const Duration(milliseconds: 3600));
  await recStop();
}

/// Each tracker's year, held still (V8, V9, and stills): from the list,
/// open, six seconds, back.
/// Seed: `--only=mood,sleep,reading`.
Future<void> _years(WidgetTester tester, _Account account) async {
  await recStart('years');
  await settleFor(tester, const Duration(milliseconds: 1000));
  var i = 0;
  for (final template in const ['mood', 'sleep', 'reading']) {
    await touch(tester, tester.getCenter(find.text(account.title(template)).first), 'open-$i', 'tracker_open');
    await settleFor(tester, const Duration(milliseconds: 1500));
    await note('still-$i');
    await settleFor(tester, const Duration(milliseconds: 6000));
    await touch(tester, tester.getCenter(_back()), 'back-$i', 'tracker_close');
    await settleFor(tester, const Duration(milliseconds: 1300));
    i++;
  }
  await recStop();
}
