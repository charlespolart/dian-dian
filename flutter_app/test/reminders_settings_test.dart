import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;

import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/cells_provider.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/providers/pages_provider.dart';
import 'package:dian_dian/providers/premium_provider.dart';
import 'package:dian_dian/services/audio_service.dart';
import 'package:dian_dian/services/reminder_scheduler.dart';
import 'package:dian_dian/services/reminders.dart';
import 'package:dian_dian/widgets/reminders_settings.dart';
import 'package:dian_dian/widgets/tracker_setting_choices.dart';
import 'package:dian_dian/widgets/press_scale.dart';

import 'helpers.dart';
import 'reminder_fakes.dart';

// Chantier 4, task 6: Réglages › Rappels.

class SettingsRig {
  final device = FakeNotificationsDevice();
  final sink = RecordingSink();
  final events = <String>[];
  late final Reminders reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
  late final PagesProvider pages = PagesProvider(audio: AudioService.silent(), sink: sink)
    ..applyBootstrap([
      {...pageJson('h', title: 'Humeur'), 'reminder': 'evening'},
      {...pageJson('s', title: 'Sommeil'), 'reminder': 'morning'},
    ]);
  final cells = CellsProvider(audio: AudioService.silent());
  final language = LanguageProvider();
  late final ReminderScheduler scheduler = ReminderScheduler(
    reminders: reminders,
    pages: pages,
    cells: cells,
    premium: PremiumProvider(),
    language: language,
    track: (e) async {
      events.add(e);
      return true;
    },
    grantedSeen: MemoryInstallMark(),
    debounce: Duration.zero,
  );
  int? picked;

  Widget app(Widget child) => MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: language),
          ChangeNotifierProvider.value(value: pages),
          ChangeNotifierProvider.value(value: scheduler),
        ],
        child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))),
      );
}

void main() {
  setUpAll(tzdata.initializeTimeZones);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<SettingsRig> open(WidgetTester tester, {bool enabled = false}) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final rig = SettingsRig();
    await rig.reminders.start(channelName: 'Reminders');
    await rig.scheduler.load();
    if (enabled) await rig.scheduler.update(rig.scheduler.settings.copyWith(enabled: true));
    await tester.pumpWidget(rig.app(RemindersSettings(reminders: rig.reminders, pickTime: (_, _) async => rig.picked)));
    await tester.pumpAndSettle();
    return rig;
  }

  testWidgets('off by default; turning them on asks the system and closes the prompt for good', (tester) async {
    final rig = await open(tester);
    expect(find.text('Reminders'), findsOneWidget);
    expect(find.text('Reminders off'), findsOneWidget);
    expect(find.text('Each tracker'), findsNothing);
    rig.device.isGranted = false;
    await tester.tap(find.text('Reminders off'));
    await tester.pumpAndSettle();
    expect(rig.scheduler.settings.enabled, isTrue);
    expect(rig.device.log, contains('request'));
    expect((await SharedPreferences.getInstance()).getString('reminders_prompt'), 'done');
    expect(find.text('Reminders on'), findsOneWidget);
  });

  testWidgets('on: the two hours, the names, each tracker with No / Morning / Evening, the line', (tester) async {
    final rig = await open(tester, enabled: true);
    for (final text in ['Morning', 'Evening', '9:00 am', '8:30 pm', 'Show tracker names in reminders', 'on the lock screen too', 'Each tracker', 'Humeur', 'Sommeil',
        "At most two reminders a day, each only if one of its trackers is still waiting for today's color."]) {
      expect(find.text(text), findsWidgets, reason: text);
    }
    await tester.tap(find.text('Show tracker names in reminders'));
    await tester.pumpAndSettle();
    expect(rig.scheduler.settings.nameTrackers, isTrue);
    final humeurRow = find.ancestor(of: find.text('Humeur'), matching: find.byKey(const Key('reminders.tracker')));
    await tester.tap(find.descendant(of: humeurRow, matching: find.text('No')));
    await tester.pumpAndSettle();
    expect(rig.sink.log, [['page.settings', {'id': 'h', 'reminder': 'none'}]]);
  });

  testWidgets('an hour: the morning stays before the evening', (tester) async {
    final rig = await open(tester, enabled: true);
    rig.picked = 7 * 60 + 15;
    await tester.tap(find.text('9:00 am'));
    await tester.pumpAndSettle();
    expect(rig.scheduler.settings.morningMinutes, 7 * 60 + 15);
    rig.picked = 21 * 60;
    await tester.tap(find.text('7:15 am'));
    await tester.pumpAndSettle();
    expect(rig.scheduler.settings.morningMinutes, 7 * 60 + 15, reason: 'after the evening: refused');
    expect(find.text('The morning comes before the evening.'), findsOneWidget);
  });

  testWidgets('the phone refused: one line, « Turn on » asks again, then the phone\'s settings on a tap only', (tester) async {
    final rig = await open(tester, enabled: true);
    rig.device.isGranted = false;
    rig.device.answer = false;
    await rig.scheduler.permissionChanged();
    await tester.pumpAndSettle();
    expect(find.text("The app's notifications are off on this phone."), findsOneWidget);
    expect(rig.device.log, isNot(contains('settings')));
    // A finger's target (Apple: 44 pt), not the height of its words.
    expect(tester.getSize(find.ancestor(of: find.text('Turn on'), matching: find.byType(PressScale)).first).height, greaterThanOrEqualTo(44));
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(rig.device.log.last, 'request');
    await tester.tap(find.text("Open the phone's settings"));
    await tester.pumpAndSettle();
    expect(rig.device.log.last, 'settings');
  });

  testWidgets('turning them off: nothing scheduled, the trackers hidden', (tester) async {
    final rig = await open(tester, enabled: true);
    await tester.tap(find.text('Reminders on'));
    await tester.pumpAndSettle();
    expect(rig.scheduler.settings.enabled, isFalse);
    expect(find.text('Each tracker'), findsNothing);
  });

  testWidgets('the « Rappel » line of a sheet shows this phone\'s hours, or that they are off here', (tester) async {
    final rig = SettingsRig();
    await rig.scheduler.load();
    await rig.scheduler.update(rig.scheduler.settings.copyWith(enabled: true, morningMinutes: 7 * 60, eveningMinutes: 21 * 60));
    Widget choices() => Builder(builder: (context) => ReminderChoices(value: Reminder.evening, onChanged: (_) {}, lang: context.read<LanguageProvider>()));
    await tester.pumpWidget(rig.app(choices()));
    await tester.pumpAndSettle();
    expect(find.text('Morning 7:00 am, evening 9:00 pm (in Settings › Reminders)'), findsOneWidget);
    await rig.scheduler.update(rig.scheduler.settings.copyWith(enabled: false));
    await tester.pumpAndSettle();
    expect(find.text('Reminders are off on this phone (Settings › Reminders).'), findsOneWidget);
  });

  test('the settings\' « Links » title speaks the four languages (it was English in all of them)', () {
    expect([for (final l in Language.values) LanguageProvider.translationFor(l, 'settings.links')], ['Links', 'Liens', '链接', '連結']);
  });

  testWidgets('M9: allowed by the system but the channel off: « Turn on » gives way to the phone\'s settings', (tester) async {
    final rig = await open(tester, enabled: true);
    rig.device.channelOff = true;
    await rig.scheduler.permissionChanged();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(find.text("Open the phone's settings"), findsOneWidget);
  });
}
