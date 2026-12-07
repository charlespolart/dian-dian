import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/reminder_plan.dart';

/// What the phone does with notifications, behind a seam for tests (the
/// plugin is [PluginNotificationsDevice]).
abstract class NotificationsDevice {
  /// Once: the plugin, its channel, and what a tap does.
  Future<void> init({required void Function(String? payload) onTap, required String channelName});

  /// The payload of the notification that started the app, if one did.
  Future<String?> launchPayload();

  /// The phone's time zone (IANA id).
  Future<String> timeZone();
  Future<void> schedule(PlannedReminder r, {required String channelName});
  Future<void> cancel(List<int> ids);

  /// Whether the phone lets the app show notifications.
  Future<bool> granted();

  /// Android: a first refusal was given, the second request must be
  /// explained first (`shouldShowRequestPermissionRationale`); iOS: never.
  Future<bool> needsExplanation();

  /// The system's dialog (or, when the refusal is final, its answer at once).
  Future<bool> request();

  /// The phone's notification settings for the app (on a tap only).
  Future<void> openSettings();

  /// The Android channel's name, in the app's language.
  Future<void> renameChannel(String name);
}

/// The reminders on the phone (chantier 4): schedules a plan made by
/// [planReminders], clears it when a session ends, asks the system, and says
/// which moment a tapped reminder was.
class Reminders {
  static Reminders instance = Reminders.custom(device: PluginNotificationsDevice());
  factory Reminders() => instance;
  Reminders.custom({required NotificationsDevice device}) : _device = device;

  final NotificationsDevice _device;
  final _taps = StreamController<ReminderMoment>.broadcast();
  bool _launchRead = false;
  Future<void>? _started;

  /// Every place a reminder can take: the three reminders and the last message.
  static const ids = [1, 2, 3, 9];

  /// The moments tapped while the app runs.
  Stream<ReminderMoment> get taps => _taps.stream;

  Future<void> start({required String channelName}) => _started ??= () async {
        tzdata.initializeTimeZones();
        await _device.init(onTap: (payload) {
          final moment = _moment(payload);
          if (moment != null) _taps.add(moment);
        }, channelName: channelName);
      }();

  static ReminderMoment? _moment(String? payload) => ReminderMoment.values.where((m) => m.name == payload).firstOrNull;

  /// The moment of the reminder that started the app, once.
  Future<ReminderMoment?> takeLaunch() async {
    if (_launchRead) return null;
    _launchRead = true;
    return _moment(await _device.launchPayload());
  }

  /// The phone's time zone now (it may have travelled); one the database does
  /// not know gives a zone at the phone's present offset.
  Future<tz.Location> location() async {
    try {
      return tz.getLocation(await _device.timeZone());
    } catch (_) {
      final hours = DateTime.now().timeZoneOffset.inHours;
      // Etc/GMT zones count the other way: Etc/GMT-1 is one hour ahead of UTC.
      return tz.getLocation(hours == 0 ? 'Etc/UTC' : 'Etc/GMT${hours > 0 ? '-' : '+'}${hours.abs()}');
    }
  }

  /// Replaces what is scheduled by [plan]. Not allowed by the phone: nothing
  /// is scheduled (false).
  Future<bool> apply(List<PlannedReminder> plan, {required String channelName}) async {
    await _device.cancel(ids);
    if (!await _device.granted()) return false;
    for (final r in plan) {
      await _device.schedule(r, channelName: channelName);
    }
    return true;
  }

  /// A session ended: its reminders must not name its trackers any more.
  Future<void> clear() => _device.cancel(ids);

  Future<bool> granted() => _device.granted();
  Future<bool> needsExplanation() => _device.needsExplanation();
  Future<bool> request() => _device.request();
  Future<void> openSettings() => _device.openSettings();
  Future<void> renameChannel(String name) => _device.renameChannel(name);
}

/// [NotificationsDevice] on a real phone: flutter_local_notifications.
class PluginNotificationsDevice implements NotificationsDevice {
  final _plugin = FlutterLocalNotificationsPlugin();
  static const _channelId = 'reminders';
  static const _native = MethodChannel('app.mydiandian/notifications');

  bool get _android => defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> init({required void Function(String? payload) onTap, required String channelName}) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        // The one iOS dialog is never spent by the initialisation, and a
        // reminder never shows over the app while it is open.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestSoundPermission: false,
          requestBadgePermission: false,
          defaultPresentAlert: false,
          defaultPresentBanner: false,
          defaultPresentList: false,
          defaultPresentSound: false,
          defaultPresentBadge: false,
        ),
      ),
      onDidReceiveNotificationResponse: (response) => onTap(response.payload),
    );
    await renameChannel(channelName);
  }

  AndroidFlutterLocalNotificationsPlugin? get _androidPlugin =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  IOSFlutterLocalNotificationsPlugin? get _iosPlugin =>
      _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  @override
  Future<String?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp == true ? details?.notificationResponse?.payload : null;
  }

  @override
  Future<String> timeZone() async => (await FlutterTimezone.getLocalTimezone()).identifier;

  @override
  Future<void> schedule(PlannedReminder r, {required String channelName}) => _plugin.zonedSchedule(
        id: r.id,
        scheduledDate: r.at,
        // No title: the phone already names the app, and a title takes the
        // one line a folded notification shows (choices review).
        body: r.body,
        payload: r.moment.name,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            channelName,
            icon: 'ic_notification',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            visibility: NotificationVisibility.private,
            category: AndroidNotificationCategory.reminder,
            styleInformation: BigTextStyleInformation(r.body),
          ),
          iOS: const DarwinNotificationDetails(presentBadge: false),
        ),
      );

  @override
  Future<void> cancel(List<int> ids) async {
    for (final id in ids) {
      await _plugin.cancel(id: id);
    }
  }

  @override
  Future<bool> granted() async {
    if (_android) return await _androidPlugin?.areNotificationsEnabled() ?? false;
    return (await _iosPlugin?.checkPermissions())?.isEnabled ?? false;
  }

  @override
  Future<bool> needsExplanation() async {
    if (!_android) return false;
    try {
      return await _native.invokeMethod<bool>('shouldShowRationale') ?? false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> request() async {
    if (_android) return await _androidPlugin?.requestNotificationsPermission() ?? false;
    return await _iosPlugin?.requestPermissions(alert: true, sound: true, badge: false) ?? false;
  }

  @override
  Future<void> openSettings() async => _plugin.openAppNotificationSettings();

  @override
  Future<void> renameChannel(String name) async =>
      _androidPlugin?.createNotificationChannel(AndroidNotificationChannel(_channelId, name, importance: Importance.defaultImportance));
}
