import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dian_dian/data/reminder_plan.dart';
import 'package:dian_dian/data/reminder_proposer.dart';
import 'package:dian_dian/data/reminder_texts.dart';
import 'package:dian_dian/models/tracker_settings.dart';
import 'package:dian_dian/providers/language_provider.dart';
import 'package:dian_dian/services/reminders.dart';
import 'package:dian_dian/widgets/reminder_prompt.dart';
import 'package:dian_dian/widgets/press_scale.dart';

import 'reminder_fakes.dart';

// Chantier 4, task 5: the reminders' prompt and the system's request.

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester tester, Widget Function(BuildContext) button, {Language? language}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final lang = LanguageProvider();
    if (language != null) await lang.setLang(language);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: lang,
      child: MaterialApp(home: Builder(builder: button)),
    ));
    await tester.pump();
  }

  const trackers = [(title: 'Sommeil', reminder: Reminder.morning), (title: 'Humeur', reminder: Reminder.evening)];

  testWidgets('the prompt: why, the trackers with their moment and hour, where to change them, the names off', (tester) async {
    PromptAnswer? answer;
    await pump(tester, (context) => TextButton(
          onPressed: () async => answer = await ReminderPrompt.show(context, trackers: trackers, settings: const ReminderSettings(), existing: false),
          child: const Text('open'),
        ), language: Language.fr);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (final text in [
      'Un petit rappel\u00A0?',
      'Seulement quand un tracker attend encore sa couleur du jour. Jamais quand tout est rempli.',
      'Sommeil — le matin, 9 h 00',
      'Humeur — le soir, 20 h 30',
      'Heures et trackers se changent dans Réglages › Rappels.',
      // Charles, 2026-12-10: « Nommer mes trackers » read as « give my trackers a name ».
      'Afficher le nom des trackers dans les rappels',
      'Sinon\u00A0: «\u00A0Une case attend sa couleur du jour.\u00A0»',
      'Oui, me le rappeler',
      'Pas maintenant',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Oui, me le rappeler'));
    await tester.pumpAndSettle();
    expect([answer!.yes, answer!.nameTrackers], [true, true]);
  });

  testWidgets('« Pas maintenant », and an existing user\'s title', (tester) async {
    PromptAnswer? answer;
    await pump(tester, (context) => TextButton(
          onPressed: () async => answer = await ReminderPrompt.show(context, trackers: trackers, settings: const ReminderSettings(), existing: true),
          child: const Text('open'),
        ), language: Language.fr);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau\u00A0: un petit rappel'), findsOneWidget);
    // A finger's target (Apple: 44 pt), not the height of its words.
    expect(tester.getSize(find.ancestor(of: find.text('Pas maintenant'), matching: find.byType(PressScale)).first).height, greaterThanOrEqualTo(44));
    await tester.tap(find.text('Pas maintenant'));
    await tester.pumpAndSettle();
    expect(answer!.yes, isFalse);
  });

  testWidgets('the request: straight to the system when nothing needs explaining', (tester) async {
    final device = FakeNotificationsDevice()..isGranted = false;
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    final events = <String>[];
    bool? ok;
    await pump(tester, (context) => TextButton(
          onPressed: () async => ok = await askReminderPermission(context, reminders, events.add),
          child: const Text('open'),
        ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(ok, isTrue);
    expect(device.log, ['request']);
    expect(events, ['reminder.permission_granted']);
  });

  testWidgets('after a first refusal on Android, the explanation first, then the second and last request', (tester) async {
    final device = FakeNotificationsDevice()..isGranted = false..explanation = true..answer = false;
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    final events = <String>[];
    bool? ok;
    await pump(tester, (context) => TextButton(
          onPressed: () async => ok = await askReminderPermission(context, reminders, events.add),
          child: const Text('open'),
        ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(device.log, isEmpty, reason: 'the explanation is on screen first');
    expect(find.text('One more question from Android'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(device.log, ['request']);
    expect(ok, isFalse);
    expect(events, ['reminder.permission_denied']);
  });

  testWidgets('already allowed: nothing asked', (tester) async {
    final device = FakeNotificationsDevice();
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    bool? ok;
    await pump(tester, (context) => TextButton(
          onPressed: () async => ok = await askReminderPermission(context, reminders, (_) {}),
          child: const Text('open'),
        ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect([ok, device.log], [true, isEmpty]);
  });

  test('the hours as each language writes them', () {
    expect(reminderTime(9 * 60, Language.fr), '9 h 00');
    expect(reminderTime(20 * 60 + 30, Language.fr), '20 h 30');
    expect(reminderTime(9 * 60, Language.en), '9:00 am');
    expect(reminderTime(20 * 60 + 30, Language.en), '8:30 pm');
    expect(reminderTime(12 * 60, Language.en), '12:00 pm');
    expect(reminderTime(20 * 60 + 30, Language.zhCN), '20:30');
  });

  testWidgets('M10b: a refusal counts when a dialog could show — iOS once; Android twice, the second after its explanation', (tester) async {
    for (final android in [false, true]) {
      final device = FakeNotificationsDevice()..isGranted = false..answer = false;
      final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
      final events = <String>[];
      await pump(tester, (context) => TextButton(onPressed: () => askReminderPermission(context, reminders, events.add), child: const Text('open')));
      for (var i = 0; i < 3; i++) {
        device.explanation = android && i == 1; // Android explains before its second and last dialog
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        if (find.text('Continue').evaluate().isNotEmpty) {
          await tester.tap(find.text('Continue'));
          await tester.pumpAndSettle();
        }
      }
      expect(events, List.filled(android ? 2 : 1, 'reminder.permission_denied'), reason: android ? 'Android' : 'iOS');
    }
  });

  testWidgets('M9: the system says yes but the reminders\' channel stays off: not allowed, not counted as granted', (tester) async {
    final device = FakeNotificationsDevice()..channelOff = true;
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    final events = <String>[];
    bool? ok;
    await pump(tester, (context) => TextButton(onPressed: () async => ok = await askReminderPermission(context, reminders, events.add), child: const Text('open')));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(ok, isFalse);
    expect(events, isNot(contains('reminder.permission_granted')));
  });
}
