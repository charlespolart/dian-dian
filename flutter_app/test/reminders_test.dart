import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:dian_dian/data/reminder_plan.dart';
import 'package:dian_dian/services/reminders.dart';

import 'reminder_fakes.dart';

// Chantier 4, task 3: the service between the plan and the phone.

void main() {
  setUpAll(tzdata.initializeTimeZones);

  PlannedReminder r(int id, int day, ReminderMoment m) => PlannedReminder(
        id: id, at: tz.TZDateTime(tz.getLocation('Europe/Paris'), 2026, 12, day, 20, 30), moment: m, body: 'Une case attend sa couleur du jour.', textId: 'wait');

  test('a plan: the four places emptied, then exactly the plan scheduled, its moment as the payload', () async {
    final device = FakeNotificationsDevice();
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    await reminders.start(channelName: 'Rappels');
    expect(await reminders.apply([r(1, 8, ReminderMoment.evening), r(9, 18, ReminderMoment.last)], channelName: 'Rappels'), isTrue);
    expect(device.log.skip(1), ['cancel 1,2,3,9', 'schedule 1', 'schedule 9']);
    expect(device.scheduled.keys, [1, 9]);
    await reminders.apply([r(1, 9, ReminderMoment.evening)], channelName: 'Rappels');
    expect(device.scheduled.keys, [1], reason: 'the next plan replaces the last one');
    expect(device.scheduled[1]!.at.day, 9);
  });

  test('not allowed by the phone: nothing scheduled, what was is cancelled', () async {
    final device = FakeNotificationsDevice();
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    await reminders.start(channelName: 'Rappels');
    await reminders.apply([r(1, 8, ReminderMoment.evening)], channelName: 'Rappels');
    device.isGranted = false;
    expect(await reminders.apply([r(1, 8, ReminderMoment.evening)], channelName: 'Rappels'), isFalse);
    expect(device.scheduled, isEmpty);
  });

  test('a session that ends takes its reminders with it', () async {
    final device = FakeNotificationsDevice();
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    await reminders.start(channelName: 'Rappels');
    await reminders.apply([r(1, 8, ReminderMoment.evening)], channelName: 'Rappels');
    await reminders.clear();
    expect(device.scheduled, isEmpty);
  });

  test('the phone\'s time zone, read at each opening; one the database does not know gives the phone\'s offset', () async {
    final device = FakeNotificationsDevice();
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    await reminders.start(channelName: 'Rappels');
    expect((await reminders.location()).name, 'Europe/Paris');
    device.zone = 'Asia/Tokyo';
    expect((await reminders.location()).name, 'Asia/Tokyo', reason: 'a journey');
    device.zone = 'Mars/Olympus_Mons';
    final fallback = await reminders.location();
    expect(fallback.currentTimeZone.offset, Duration(hours: DateTime.now().timeZoneOffset.inHours));
  });

  test('a tap, and the tap that opened the app, come out as their moment', () async {
    final device = FakeNotificationsDevice()..launch = 'evening';
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    await reminders.start(channelName: 'Rappels');
    expect(await reminders.takeLaunch(), ReminderMoment.evening);
    expect(await reminders.takeLaunch(), isNull, reason: 'read once');
    final taps = <ReminderMoment>[];
    reminders.taps.listen(taps.add);
    device.tap('morning');
    device.tap('nonsense');
    await Future<void>.delayed(Duration.zero);
    expect(taps, [ReminderMoment.morning]);
  });

  test('asking: the explanation first when the phone says so, then the system', () async {
    final device = FakeNotificationsDevice()..isGranted = false..explanation = true;
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    await reminders.start(channelName: 'Rappels');
    expect(await reminders.needsExplanation(), isTrue);
    expect(await reminders.request(), isTrue);
    expect(device.log.last, 'request');
    await reminders.renameChannel('Reminders');
    expect(device.channel, 'Reminders');
  });

  test('M15: a tap handed over before anyone listens waits for the first listener', () async {
    final device = FakeNotificationsDevice();
    final reminders = Reminders.custom(device: device, refused: MemoryInstallMark());
    await reminders.start(channelName: 'Reminders');
    device.tap('evening');
    final heard = <ReminderMoment>[];
    final listening = reminders.taps.listen(heard.add);
    await Future<void>.delayed(Duration.zero);
    expect(heard, [ReminderMoment.evening]);
    device.tap('morning');
    await Future<void>.delayed(Duration.zero);
    expect(heard, [ReminderMoment.evening, ReminderMoment.morning], reason: 'once heard, never twice');
    await listening.cancel();
  });

  test('M9: Android — the reminders\' channel turned off in the phone\'s settings counts as not allowed', () {
    AndroidNotificationChannel channel(String id, Importance i) => AndroidNotificationChannel(id, 'Rappels', importance: i);
    expect(PluginNotificationsDevice.channelOpen([channel('reminders', Importance.defaultImportance)]), isTrue);
    expect(PluginNotificationsDevice.channelOpen([channel('reminders', Importance.none)]), isFalse);
    expect(PluginNotificationsDevice.channelOpen(const []), isTrue, reason: 'not made yet: the first reminder makes it');
    expect(PluginNotificationsDevice.channelOpen([channel('other', Importance.none)]), isTrue);
  });
}
