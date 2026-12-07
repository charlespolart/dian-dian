import 'package:dian_dian/data/reminder_plan.dart';
import 'package:dian_dian/services/reminders.dart';

/// A phone's notifications, in memory: what was scheduled and cancelled,
/// what the person answers.
class FakeNotificationsDevice implements NotificationsDevice {
  final log = <String>[];
  final scheduled = <int, PlannedReminder>{};
  bool isGranted = true;
  bool explanation = false;
  bool answer = true;
  String zone = 'Europe/Paris';
  String? launch;
  String? channel;

  /// Android: the reminders' channel turned off in the phone's settings.
  bool channelOff = false;
  void Function(String? payload)? _onTap;

  @override
  Future<void> init({required void Function(String? payload) onTap, required String channelName}) async {
    _onTap = onTap;
    channel = channelName;
    log.add('init');
  }

  /// The person taps a notification.
  void tap(String? payload) => _onTap?.call(payload);

  @override
  Future<String?> launchPayload() async => launch;

  @override
  Future<String> timeZone() async => zone;

  @override
  Future<void> schedule(PlannedReminder r, {required String channelName}) async {
    scheduled[r.id] = r;
    channel ??= channelName; // as the plugin: created when missing, never renamed by a schedule
    log.add('schedule ${r.id}');
  }

  @override
  Future<void> cancel(List<int> ids) async {
    for (final id in ids) {
      scheduled.remove(id);
    }
    log.add('cancel ${ids.join(',')}');
  }

  @override
  Future<bool> granted() async => isGranted && !channelOff;

  @override
  Future<bool> needsExplanation() async => explanation;

  @override
  Future<bool> request() async {
    log.add('request');
    isGranted = answer;
    return answer;
  }

  @override
  Future<void> openSettings() async => log.add('settings');

  @override
  Future<void> renameChannel(String name) async => channel = name;
}

/// A mark of this install, in memory.
class MemoryInstallMark implements InstallMark {
  bool value = false;
  @override
  Future<bool> read() async => value;
  @override
  Future<void> write(bool v) async => value = v;
}
