// The raw recordings of the promo videos (Charles, 2026-12-13): the real
// app on a simulator, against a RUNNING local backend on :3001, signed in
// to a promo account that backend/scripts/seed-stats-local.ts prepared for
// the scene (most: free, three trackers — `--free
// --only=mood,sleep,reading`). A small server on the Mac (SHOT_PORT)
// records the simulator's screen while a scene plays, and notes each
// gesture: its instant, where on the screen, the sound the app plays. The
// video itself has no sound and shows no touch; marketing/video lays the
// sounds where the dots change.
//   zsh marketing/shots/run-clips.zsh <simulator> <en|fr> <out dir> <clip>
// which passes SHOT_EMAIL, SHOT_PASSWORD, SHOT_PREFIX and CLIP; without
// them the test is skipped.
//
// A scene only shows what someone can do in the app on the day of the
// capture: no clock moved, no day put in the account ahead of its date.
// Each scene says which seed it needs and refuses another starting state:
// other trackers, a free account where Premium is filmed, a year that ends
// in a hole — and another year or day of the week than the one its video
// is written for.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:provider/provider.dart';

import 'package:dian_dian/data/tips.dart';
import 'package:dian_dian/data/tracker_catalogue.dart';
import 'package:dian_dian/main.dart' as app;
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/screens/stats_screen.dart';
import 'package:dian_dian/services/api_service.dart';
import 'package:dian_dian/widgets/cell_editor_dialog.dart';
import 'package:dian_dian/widgets/create_tracker_dialog.dart';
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

/// The year the lot's words name (« 2026, in pixels », « Your 2027 tracker »,
/// « 365 empty dots »: marketing/video/specs.py, slides.py, lot.py). The
/// scenes play in it; once it is over they refuse to, but for `years`,
/// which goes back to it (V8 is filmed again on a full year).
const _lotYear = 2026;

/// week-year-home: the moods of the week, Monday to Sunday, as positions in the
/// Mood template's legend (0 Great … 4 Low) — the row of dots of the App
/// Store header, its last one filled.
const _weekMoods = [3, 2, 1, 1, 4, 2, 0];

/// sleep-week: the nights of the week, as positions in the Sleep template's
/// legend (0 « 9 h or more » … 4 « 5 h or less »).
const _weekNights = [1, 2, 1, 3, 2, 0, 1];

/// What a scene knows of the account before the app starts: its trackers,
/// their legends, the days noted, whether it is Premium (the server's copy).
class _Account {
  _Account(this.pages, this.legends, this.cells, this.premium);
  final List<Map<String, dynamic>> pages, legends;
  final Map<String, dynamic> cells;
  final bool premium;

  /// The server's copy as it is now.
  static Future<_Account> read(String token) async {
    final copy = jsonDecode((await http.get(Uri.parse('${ApiService.baseUrl}/api/sync?since=0'), headers: {'Authorization': 'Bearer $token'})).body)
        as Map<String, dynamic>;
    return _Account((copy['pages'] as List).cast<Map<String, dynamic>>(), (copy['legends'] as List).cast<Map<String, dynamic>>(),
        (copy['cells'] as Map).cast<String, dynamic>(), copy['premium'] == true);
  }

  Map<String, dynamic> page(String template) =>
      pages.firstWhere((p) => p['template'] == template, orElse: () => throw TestFailure('no $template tracker on this account: seed it again'));
  String title(String template) => page(template)['title'] as String;
  List<String> labels(String template) => [for (final l in _legend(template)) l['label'] as String];

  List<Map<String, dynamic>> _legend(String template) =>
      legends.where((l) => l['pageId'] == page(template)['id']).toList()..sort((a, b) => (a['position'] as int).compareTo(b['position'] as int));

  /// The days noted of a tracker in a year, as (month, day).
  Set<(int, int)> noted(String template, int year) => {
        for (final c in ((cells[page(template)['id']] as List?) ?? const []).cast<List>())
          if (c[0] == year) (c[1] as int, c[2] as int),
      };

  /// The colour of each day noted of a tracker in a year, as a position in
  /// its legend.
  Map<(int, int), int> colours(String template, int year) {
    final position = {for (final (i, l) in _legend(template).indexed) l['color']: i};
    return {
      for (final c in ((cells[page(template)['id']] as List?) ?? const []).cast<List>())
        if (c[0] == year) (c[1] as int, c[2] as int): position[c[3]] ?? -1,
    };
  }

  /// Refuses another account than the scene's: [templates] alone (and
  /// [others] trackers of one's own), free or Premium. A video shows the
  /// list, and a free account's screens differ from a Premium one's.
  void expectState({required List<String> templates, required bool premium, int others = 0, required String seed}) {
    expect({for (final p in pages) if (p['template'] != null) p['template']}, templates.toSet(),
        reason: 'the account holds other trackers than the scene\'s: seed it again ($seed)');
    expect(pages.length, templates.length + others, reason: 'the account holds other trackers than the scene\'s: seed it again ($seed)');
    expect(this.premium, premium, reason: 'the scene is filmed on a ${premium ? 'Premium' : 'free'} account: seed it again ($seed)');
  }

  /// Refuses a tracker whose days stop before [before]: a seed that an
  /// earlier scene asked emptied (`--empty-from`) leaves a hole at the end
  /// of the year. The seed itself forgets a day now and then (one in twenty
  /// at most, none in its last three weeks): ten of the fourteen days
  /// before [before] must be noted.
  void expectFilled(String template, DateTime before, {required String seed}) {
    var found = 0;
    for (var back = 1; back <= 14; back++) {
      final d = DateTime(before.year, before.month, before.day - back);
      if (noted(template, d.year).contains((d.month, d.day))) found++;
    }
    expect(found, greaterThanOrEqualTo(10),
        reason: '$template has $found of the 14 days before ${before.toIso8601String().substring(0, 10)}: seed the account again ($seed)');
  }
}

const _three = ['mood', 'sleep', 'reading'];
const _usual = '--free --only=mood,sleep,reading';

/// A rehearsal (REHEARSAL=1 with the launcher) plays a scene on a day its
/// video is not framed for, to test the scene itself. The launcher keeps
/// what it records apart, never among the recordings the videos are made of.
const _rehearsal = bool.fromEnvironment('SHOT_REHEARSAL');

/// Refuses another day than a Sunday — the week's last line is then today's,
/// and the week shown is whole — but in a rehearsal.
void _expectSunday(String reason) {
  if (!_rehearsal) expect(DateTime.now().weekday, DateTime.sunday, reason: reason);
}

/// The legend's chip of a label in the tracker's side panel. The label is
/// written there alone on the year's and the week's screens (a week's line
/// writes its own in capitals — in a language that has them); anywhere it
/// is written twice, the scene stops rather than touch the wrong one.
Finder _chip(String label) {
  expect(find.text(label), findsOneWidget, reason: 'the legend\'s « $label » is not the only text of that name on the screen');
  return find.ancestor(of: find.text(label), matching: find.byType(PressScale)).first;
}

/// The tracker's back arrow, in its top bar: the first « < » of the screen
/// (the period's own comes after it; the tracker draws its arrow itself,
/// not with BackChevron — a rehearsal found that, 2026-12-14).
Finder _back() => find.ancestor(of: find.text('<'), matching: find.byType(PressScale)).first;

/// A tracker's card in the list, by its title.
Finder _card(String title) {
  expect(find.text(title), findsOneWidget, reason: 'the list should write « $title » once');
  return find.text(title);
}

/// A day of the grid in front: turning to another year leaves the page it
/// came from in the tree, with the same days.
Finder _day(int month, int day) => find.byKey(Key('grid.day.$month-$day')).hitTestable();

/// A text of the app in the language it runs in (a button to find).
String _word(WidgetTester tester, String key) =>
    Provider.of<LanguageProvider>(tester.element(find.byType(app.AppShell)), listen: false).t(key);

/// Notes an instant of the scene that is no gesture (a hold begins).
Future<void> instant(String label) => _ask('/mark?label=$label&x=0&y=0');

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

/// A still picture of the screen (the slideshows): `<prefix>-still-<name>.png`.
Future<void> shot(String name) => _ask('/shot?name=$_prefix-still-$name');

late final IntegrationTestWidgetsFlutterBinding _binding;

/// Notes the gesture about to be made at [at] (logical pixels), then makes
/// it as a finger does: the events enter as the device's own. A test's tap
/// (`tester.tapAt`) would draw the live binding's crosshair on the screen,
/// and so in the recording.
Future<void> touch(WidgetTester tester, Offset at, String label, String sound) async {
  final ratio = tester.view.devicePixelRatio;
  await _ask('/mark?label=$label&x=${(at.dx * ratio).round()}&y=${(at.dy * ratio).round()}&sound=$sound');
  await press(tester, at);
}

/// The gesture alone, unnoted (a time-lapse makes hundreds, and keeps the
/// sound of a few).
Future<void> press(WidgetTester tester, Offset at, {Duration hold = const Duration(milliseconds: 70)}) async {
  final finger = TestGesture(dispatcher: (event) async => _binding.handlePointerEventForSource(event, source: TestBindingEventSource.device));
  await finger.down(at);
  await settleFor(tester, hold);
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
    final token = session['accessToken'] as String;
    final account = await _Account.read(token);
    final year = DateTime.now().year;
    expect(year == _lotYear || (_clip == 'years' && year == _lotYear + 1), isTrue,
        reason: 'the lot\'s words name $_lotYear and ${_lotYear + 1}: in $year this scene would film another year under them '
            '(only `years` plays after $_lotYear, on $_lotYear). A new lot: its words in marketing/video, then _lotYear here.');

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
        await _weekYearHome(tester, account, 'week-year-home', 'mood', _weekMoods);
      case 'sleep-week':
        await _weekYearHome(tester, account, 'sleep-week', 'sleep', _weekNights);
      case 'template':
        await _template(tester, account);
      case 'year-lapse':
        await _yearLapse(tester, account, token);
      case 'stats':
        await _stats(tester, account);
      case 'stills':
        await _stills(tester, account);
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

/// From a day to everything (V1 on Mood, V10 on Sleep): a week filled day
/// by day with the brush (choose a colour in the legend, touch the day),
/// then the whole year, then back to the list of the trackers. The week is
/// the latest whose seven days are today or earlier (this one on a Sunday,
/// the one before otherwise), which the seed left empty (`--empty-from`,
/// its Monday). [picks]: Monday to Sunday, as positions in the legend.
/// Seed: `--free --only=mood,sleep,reading --empty-from=<that Monday>`.
Future<void> _weekYearHome(WidgetTester tester, _Account account, String name, String template, List<int> picks) async {
  final today = DateTime.now();
  final monday = DateTime(today.year, today.month, today.day - (today.weekday == DateTime.sunday ? 6 : today.weekday + 6));
  final seed = '$_usual --empty-from=${monday.toIso8601String().substring(0, 10)}';
  account.expectState(templates: _three, premium: false, seed: seed);
  account.expectFilled(template, monday, seed: seed);
  final labels = account.labels(template);
  await _open(tester, account.title(template));
  await tester.tap(find.byKey(const Key('zoom.level.week')));
  await settleFor(tester, const Duration(seconds: 3));
  if (today.weekday != DateTime.sunday) {
    await tester.tap(find.descendant(of: find.byKey(const Key('zoom.period')), matching: find.text('<')));
    await settleFor(tester, const Duration(seconds: 2));
  }
  // The seed must have left the week empty: on a filled day the brush does
  // nothing and the day's editor opens.
  expect(find.text(_word(tester, 'zoom.notYet').toUpperCase()), findsNWidgets(7), reason: 'the week is not empty: seed the account again (--empty-from)');
  await recStart(name);
  await settleFor(tester, const Duration(milliseconds: 1200));
  int? brush;
  for (var i = 0; i < 7; i++) {
    final wanted = picks[i];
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
/// Seed: `--free --only=mood,sleep,reading` (it fills up to yesterday:
/// today is empty in each).
Future<void> _threeDots(WidgetTester tester, _Account account) async {
  final today = DateTime.now();
  // The colour each tracker gets today, as a position in its legend.
  const picks = {'mood': 1, 'sleep': 1, 'reading': 0};
  account.expectState(templates: _three, premium: false, seed: _usual);
  for (final template in picks.keys) {
    account.expectFilled(template, today, seed: _usual);
    expect(account.noted(template, today.year).contains((today.month, today.day)), isFalse,
        reason: '$template already has today: seed the account again');
  }
  await recStart('three-dots');
  await settleFor(tester, const Duration(milliseconds: 1100));
  var i = 0;
  for (final pick in picks.entries) {
    await touch(tester, tester.getCenter(_card(account.title(pick.key))), 'open-$i', 'tracker_open');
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
  await tester.tap(_card(title));
  await waitFor(tester, find.byKey(const Key('zoom.level.week')));
  await settleFor(tester, const Duration(seconds: 2));
}

/// From the year to today (V6): Sleep's year, its month, its week with the
/// selector, today's dot placed in the week, and back to the year.
/// Seed: `--free --only=mood,sleep,reading` (today empty).
Future<void> _zoom(WidgetTester tester, _Account account) async {
  final today = DateTime.now();
  account.expectState(templates: _three, premium: false, seed: _usual);
  account.expectFilled('sleep', today, seed: _usual);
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
/// Seed: `--free --only=mood,sleep,reading` (today empty). On a Sunday.
Future<void> _note(WidgetTester tester, _Account account) async {
  final today = DateTime.now();
  account.expectState(templates: _three, premium: false, seed: _usual);
  account.expectFilled('mood', today, seed: _usual);
  expect(account.noted('mood', today.year).contains((today.month, today.day)), isFalse, reason: 'mood already has today: seed the account again');
  // V5's frame goes down to the week's last line to read the note, and its
  // hook covers Tuesday's: both are today's line on other days.
  _expectSunday('V5 is framed for a Sunday, today\'s line last in the week: capture `note` on a Sunday, or move the frame and the hook in specs.py (REHEARSAL=1 only tests the scene)');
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
  // The touch has no sound, so the render does not look for it: here.
  expect(tester.widget<EditableText>(find.descendant(of: field, matching: find.byType(EditableText))).focusNode.hasFocus, isTrue,
      reason: 'the touch on the note\'s field did not take: the field would fill without its cursor');
  await instant('type');
  for (var n = 1; n <= text.length; n++) {
    await tester.enterText(field, text.substring(0, n));
    await settleFor(tester, const Duration(milliseconds: 55));
  }
  await instant('typed');
  await settleFor(tester, const Duration(milliseconds: 900));
  await touch(tester, tester.getCenter(find.descendant(of: dialog, matching: find.text(_word(tester, 'common.ok')))), 'ok', 'dot_fill');
  await settleFor(tester, const Duration(milliseconds: 2200));
  await touch(tester, tester.getCenter(find.byKey(const Key('zoom.level.year'))), 'year', 'panel_close');
  await settleFor(tester, const Duration(milliseconds: 3600));
  await recStop();
}

/// The new year (V2): Mood's year, the period's arrow to the next one — its
/// grid is empty —, the first dot on 1 January, then January alone.
/// Seed: `--free --only=mood,sleep,reading` (the next year is empty).
Future<void> _newYear(WidgetTester tester, _Account account) async {
  const next = _lotYear + 1;
  account.expectState(templates: _three, premium: false, seed: _usual);
  account.expectFilled('mood', DateTime.now(), seed: _usual);
  expect(account.noted('mood', next), isEmpty, reason: 'mood already has days in $next: seed the account again');
  await _open(tester, account.title('mood'));
  await recStart('new-year');
  await settleFor(tester, const Duration(milliseconds: 2400));
  await touch(tester, tester.getCenter(find.descendant(of: find.byKey(const Key('zoom.period')), matching: find.text('>'))), 'next', 'step_next');
  await settleFor(tester, const Duration(milliseconds: 3000));
  await touch(tester, tester.getCenter(_chip(account.labels('mood')[1])), 'legend', 'select');
  await settleFor(tester, const Duration(milliseconds: 350));
  await touch(tester, tester.getCenter(_day(1, 1)), 'day', 'dot_fill');
  await settleFor(tester, const Duration(milliseconds: 1800));
  await touch(tester, tester.getCenter(find.byKey(const Key('grid.month.1')).hitTestable()), 'january', 'panel_open');
  await settleFor(tester, const Duration(milliseconds: 3600));
  await recStop();
}

/// Each tracker's year, held still (V8, V9): from the list, open, six
/// seconds, back. The year is the lot's: once it is over (V8 filmed again
/// on a full year) the list is taken one year back first.
/// Seed: `--free --only=mood,sleep,reading`.
Future<void> _years(WidgetTester tester, _Account account) async {
  final today = DateTime.now();
  account.expectState(templates: _three, premium: false, seed: _usual);
  for (final template in _three) {
    account.expectFilled(template, today.year == _lotYear ? today : DateTime(_lotYear + 1, 1, 1), seed: _usual);
  }
  if (today.year != _lotYear) {
    await tester.tap(find.text('<'));
    await settleFor(tester, const Duration(seconds: 2));
  }
  expect(find.text('$_lotYear'), findsOneWidget, reason: 'the list is not on $_lotYear');
  await recStart('years');
  await settleFor(tester, const Duration(milliseconds: 1000));
  var i = 0;
  for (final template in const ['mood', 'sleep', 'reading']) {
    await touch(tester, tester.getCenter(_card(account.title(template))), 'open-$i', 'tracker_open');
    await settleFor(tester, const Duration(milliseconds: 1500));
    await instant('still-$i');
    await settleFor(tester, const Duration(milliseconds: 6000));
    await touch(tester, tester.getCenter(_back()), 'back-$i', 'tracker_close');
    await settleFor(tester, const Duration(milliseconds: 1300));
    i++;
  }
  await recStop();
}

/// A tracker from a template (V7): the list, its arrow to the next year,
/// « + », the Reading template, Create — the new tracker opens by itself on
/// its empty year —, its first dot on 1 January.
/// Seed: `--free --only=mood,sleep` (a free account creates up to three
/// trackers).
Future<void> _template(WidgetTester tester, _Account account) async {
  account.expectState(templates: const ['mood', 'sleep'], premium: false, seed: '--free --only=mood,sleep');
  final language = Provider.of<LanguageProvider>(tester.element(find.byType(app.AppShell)), listen: false).lang;
  final reading = trackerTemplates.firstWhere((t) => t.id == 'reading');
  final dialog = find.byType(CreateTrackerDialog);
  final next = find.text('>');
  expect(next, findsOneWidget, reason: "the list's arrow to the next year");

  await recStart('template');
  await settleFor(tester, const Duration(milliseconds: 1500));
  await touch(tester, tester.getCenter(next), 'next', 'step_next');
  await settleFor(tester, const Duration(milliseconds: 1700));
  await touch(tester, tester.getCenter(find.byIcon(Icons.add_rounded)), 'plus', 'dialog_open');
  await waitFor(tester, dialog);
  await settleFor(tester, const Duration(milliseconds: 1500));
  await touch(tester, tester.getCenter(find.descendant(of: dialog, matching: find.text(reading.title(language)))), 'template', 'press');
  await settleFor(tester, const Duration(milliseconds: 2000));
  await touch(tester, tester.getCenter(find.descendant(of: dialog, matching: find.text(_word(tester, 'common.create')))), 'create', 'tracker_create');
  await waitFor(tester, find.byKey(const Key('zoom.level.week')));
  // The morph from the new card, then the tracker's controls coming in.
  await settleFor(tester, const Duration(milliseconds: 1900));
  await touch(tester, tester.getCenter(_chip(reading.form(TemplateForm.fresh)[1].label(language))), 'legend', 'select');
  await settleFor(tester, const Duration(milliseconds: 350));
  await touch(tester, tester.getCenter(_day(1, 1)), 'day', 'dot_fill');
  await settleFor(tester, const Duration(milliseconds: 3600));
  await recStop();
}

/// A year filled by hand (V3, shown speeded up and said so): Mood's year,
/// empty, then every day from 1 January to today with the brush, in runs of
/// a same mood as days go. The first day of each month is noted with its
/// sound: the video keeps those.
/// Seed: `--free --only=mood,sleep,reading --empty-from=<this year>-01-01`.
/// Only the months' first days are looked for by the render: once the
/// recording is done, the server's copy is read again and every day must
/// hold the colour it was given — one press lost and the year has a hole.
Future<void> _yearLapse(WidgetTester tester, _Account account, String token) async {
  final today = DateTime.now();
  account.expectState(templates: _three, premium: false, seed: '$_usual --empty-from=${today.year}-01-01');
  expect(account.noted('mood', today.year), isEmpty, reason: 'mood already has days this year: seed the account again (--empty-from=${today.year}-01-01)');
  final labels = account.labels('mood');
  await _open(tester, account.title('mood'));
  // Where each day and each colour is, read once: the grid does not move.
  final days = <DateTime>[for (var d = DateTime(today.year, 1, 1); !d.isAfter(today); d = DateTime(d.year, d.month, d.day + 1)) d];
  final places = [
    for (final d in days)
      tester.getCenter(d.month == today.month && d.day == today.day
          ? find.byKey(const Key('grid.today'))
          : _day(d.month, d.day)),
  ];
  final chips = [for (final l in labels) tester.getCenter(_chip(l))];
  // Mostly good days, a few low ones; the same at every run.
  final random = Random(2026);
  const weights = [22, 38, 22, 12, 6];
  int draw() {
    var n = random.nextInt(100);
    for (var i = 0; i < weights.length; i++) {
      if ((n -= weights[i]) < 0) return i;
    }
    return 1;
  }

  await recStart('year-lapse');
  await settleFor(tester, const Duration(milliseconds: 1500));
  int? brush;
  var mood = 1, left = 0;
  final given = <(int, int), int>{};
  for (var i = 0; i < days.length; i++) {
    if (left == 0) {
      mood = draw();
      left = 1 + random.nextInt(4);
    }
    left--;
    given[(days[i].month, days[i].day)] = mood;
    if (brush != mood) {
      await press(tester, chips[mood], hold: const Duration(milliseconds: 40));
      await settleFor(tester, const Duration(milliseconds: 50));
      brush = mood;
    }
    if (days[i].day == 1) {
      await touch(tester, places[i], 'month-${days[i].month}', 'dot_fill');
    } else {
      await press(tester, places[i], hold: const Duration(milliseconds: 40));
    }
    await settleFor(tester, const Duration(milliseconds: 60));
  }
  await instant('filled');
  await settleFor(tester, const Duration(milliseconds: 4200));
  await recStop();
  // The app sends what it noted on its own time: wait for the whole year.
  var kept = <(int, int), int>{};
  final end = DateTime.now().add(const Duration(seconds: 40));
  while (kept.length < given.length && DateTime.now().isBefore(end)) {
    await settleFor(tester, const Duration(seconds: 2));
    kept = (await _Account.read(token)).colours('mood', today.year);
  }
  final wrong = [for (final day in given.keys) if (kept[day] != given[day]) '${day.$2}/${day.$1}'];
  expect(wrong, isEmpty, reason: '${wrong.length} of ${given.length} days did not take their colour (a press lost): capture the scene again');
}

/// A year in numbers (V11): Mood's year, the stats icon, the page scrolled
/// slowly to its end.
/// Seed: `--only=mood,sleep,reading` without `--free`: Premium, which sees
/// every card (the video and its post say so). A free account's page
/// scrolls too, over its locked cards: the account itself is asked.
Future<void> _stats(WidgetTester tester, _Account account) async {
  account.expectState(templates: _three, premium: true, seed: '--only=mood,sleep,reading');
  account.expectFilled('mood', DateTime.now(), seed: '--only=mood,sleep,reading');
  await _open(tester, account.title('mood'));
  await recStart('stats');
  await settleFor(tester, const Duration(milliseconds: 1800));
  await touch(tester, tester.getCenter(find.byIcon(Icons.bar_chart).first), 'stats', 'press');
  await waitFor(tester, find.byType(StatsScreen));
  await settleFor(tester, const Duration(milliseconds: 2400));
  // The page moves as under a slow finger, without its stops: one steady
  // scroll, slow enough to read a card on the way.
  final position = tester.state<ScrollableState>(find.descendant(of: find.byType(StatsScreen), matching: find.byType(Scrollable)).first).position;
  expect(position.maxScrollExtent, greaterThan(200), reason: 'the stats page does not scroll');
  final seconds = (position.maxScrollExtent / 110).clamp(6, 14).toDouble();
  await instant('scroll');
  final scrolled = position.animateTo(position.maxScrollExtent, duration: Duration(milliseconds: (seconds * 1000).round()), curve: Curves.easeInOut);
  await settleFor(tester, Duration(milliseconds: (seconds * 1000).round() + 200));
  await scrolled;
  await instant('end');
  await settleFor(tester, const Duration(milliseconds: 2600));
  await recStop();
}

/// Still pictures for the slideshows, no recording: each template's tracker
/// on its year; Mood's year to come, its month, its week, the day's editor
/// with a note, the week once the note is kept.
/// Seed: every template (no `--only`, no `--free`: a free account opens
/// three trackers only). On a Sunday: the week shown is today's, and « a
/// week is seven dots » (D2, D5) shows seven only then.
Future<void> _stills(WidgetTester tester, _Account account) async {
  final today = DateTime.now();
  const seed = 'no option: every template, Premium';
  account.expectState(templates: [for (final t in trackerTemplates) t.id], others: 2, premium: true, seed: seed);
  for (final t in trackerTemplates) {
    if (t.id != 'cycle') account.expectFilled(t.id, today, seed: seed);       // a cycle notes a few days a month
  }
  expect(account.noted('mood', today.year).contains((today.month, today.day)), isFalse, reason: 'mood already has today: seed the account again');
  expect(account.noted('mood', today.year + 1), isEmpty, reason: 'mood already has days next year: seed the account again');
  _expectSunday('the slides show today\'s week whole, seven dots: capture `stills` on a Sunday (REHEARSAL=1 only tests the scene)');
  const texts = {'en': 'Long walk, good coffee', 'fr': 'Grande balade, bon café'};
  final grid = find.descendant(of: find.byType(GridView), matching: find.byType(Scrollable)).first;
  await shot('list');
  for (final template in trackerTemplates.map((t) => t.id)) {
    final card = find.text(account.title(template));
    // From the top each time: the cards are in the account's order, not the catalogue's.
    tester.state<ScrollableState>(grid).position.jumpTo(0);
    await settleFor(tester, const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(card, 150, scrollable: grid);
    await Scrollable.ensureVisible(tester.element(card.first), alignment: 0.4);
    await settleFor(tester, const Duration(milliseconds: 600));
    await _open(tester, account.title(template));
    await settleFor(tester, const Duration(milliseconds: 800));
    await shot('$template-year');
    if (template == 'mood') {
      // The year to come, empty, and back.
      final period = find.byKey(const Key('zoom.period'));
      await tester.tap(find.descendant(of: period, matching: find.text('>')));
      await settleFor(tester, const Duration(seconds: 2));
      await shot('mood-next-year');
      await tester.tap(find.descendant(of: period, matching: find.text('<')));
      await settleFor(tester, const Duration(seconds: 2));
      await tester.tap(find.byKey(const Key('zoom.level.month')));
      await settleFor(tester, const Duration(seconds: 2));
      await shot('mood-month');
      await tester.tap(find.byKey(const Key('zoom.level.week')));
      await settleFor(tester, const Duration(seconds: 2));
      await shot('mood-week');
      final dialog = find.byType(CellEditorDialog);
      await tester.tap(find.byKey(Key('week.dot.${today.weekday - 1}')));
      await waitFor(tester, dialog);
      await settleFor(tester, const Duration(seconds: 1));
      await tester.tap(find.descendant(of: dialog, matching: find.text(account.labels('mood')[1])));
      await settleFor(tester, const Duration(milliseconds: 600));
      await tester.enterText(find.descendant(of: dialog, matching: find.byType(TextField)), texts[_prefix] ?? texts['en']!);
      await settleFor(tester, const Duration(milliseconds: 900));
      await shot('mood-editor');
      await tester.tap(find.descendant(of: dialog, matching: find.text(_word(tester, 'common.ok'))));
      await settleFor(tester, const Duration(seconds: 2));
      await shot('mood-week-note');
      await tester.tap(find.byKey(const Key('zoom.level.year')));
      await settleFor(tester, const Duration(seconds: 2));
    }
    await tester.tap(_back());
    await waitFor(tester, find.byIcon(Icons.add_rounded));
    await settleFor(tester, const Duration(milliseconds: 1500));
  }
}
