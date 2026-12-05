/// What the « Mes données » screen says (chantier 9, lot 5, case 79): three
/// parts, and only what the app knows — it can verify neither that iCloud
/// Keychain is on nor that a backup was made, so it never promises either
/// (case 92).
class MyDataLine {
  final String label;
  final String value;
  final MyDataAction? action;
  const MyDataLine(this.label, this.value, {this.action});
}

enum MyDataAction {
  /// [ Créer mon compte ]
  createAccount,
}

class MyData {
  /// « Où elles sont ».
  final List<MyDataLine> where;

  /// « Mes appareils »: empty when the server could not say (the part is not shown).
  final List<MyDataLine> devices;

  /// « Si je change de téléphone ».
  final List<MyDataLine> change;

  /// Case 81: « D'autres trackers ont été retrouvés · Les voir ».
  final bool others;

  const MyData({required this.where, required this.devices, required this.change, required this.others});

  /// The texts this file shows (every language has them, see its test).
  static const textKeys = [
    'mydata.title', 'mydata.where', 'mydata.here.iphone', 'mydata.here.ipad', 'mydata.here.other', 'mydata.yes',
    'mydata.server', 'mydata.upToDate', 'mydata.pending.one', 'mydata.pending.other', 'mydata.lastSync', 'mydata.neverSynced',
    'mydata.ago.now', 'mydata.ago.minutes.one', 'mydata.ago.minutes.other', 'mydata.ago.hours.one', 'mydata.ago.hours.other', 'mydata.ago.days.one', 'mydata.ago.days.other',
    'mydata.account', 'mydata.account.none',
    'mydata.devices', 'mydata.this.iphone', 'mydata.this.ipad', 'mydata.this.android', 'mydata.this.other',
    'mydata.device.iphone', 'mydata.device.ipad', 'mydata.device.android', 'mydata.device.web', 'mydata.device.other',
    'mydata.opened.today', 'mydata.opened.yesterday', 'mydata.opened.on',
    'mydata.change', 'mydata.withAccount', 'mydata.withAccount.value', 'mydata.toIphone', 'mydata.toIphone.value',
    'mydata.toAndroid', 'mydata.toOtherAndroid', 'mydata.toOtherAndroid.value', 'mydata.toAnIphone', 'mydata.needsAccount',
    'mydata.premium', 'mydata.premium.apple', 'mydata.premium.google', 'mydata.attached', 'mydata.attached.appleOnly',
    'mydata.others', 'mydata.others.see',
  ];
}

/// [device]: what this phone is (`iphone`, `ipad`, `android`…). [devices]:
/// the account's sessions as `GET /api/auth/devices` gives them, or null
/// when the server could not be asked. [lastSyncAt]: when the phone's copy
/// last took what the server sent.
MyData myData({
  required String? device,
  required bool invisible,
  required List<String> methods,
  required String? email,
  required int pending,
  required bool offline,
  required DateTime? lastSyncAt,
  required List<Map<String, dynamic>>? devices,
  required bool purchaseWithoutAccount,
  required bool othersFound,
  required DateTime now,
  required String Function(String key) t,
  required String Function(DateTime) date,
}) {
  String n(String key, int count) => count == 1 ? t('$key.one') : t('$key.other').replaceAll('{n}', '$count');
  final apple = device == 'iphone' || device == 'ipad';
  final kind = const {'iphone', 'ipad', 'android'}.contains(device) ? device! : 'other';

  // « Sur le serveur »: offline, when it last synchronized; else what waits; else up to date.
  final String server;
  if (offline) {
    server = lastSyncAt == null ? t('mydata.neverSynced') : t('mydata.lastSync').replaceAll('{ago}', _ago(now.difference(lastSyncAt), t, n));
  } else {
    server = pending > 0 ? n('mydata.pending', pending) : t('mydata.upToDate');
  }
  final account = invisible
      ? t('mydata.account.none')
      : email ?? (methods.contains('apple') ? 'Apple' : methods.contains('google') ? 'Google' : '');

  // « Mes appareils »: this one first, then the most recently opened.
  final sessions = [
    for (final s in devices ?? const <Map<String, dynamic>>[]) if (s['current'] == true) s,
    for (final s in devices ?? const <Map<String, dynamic>>[]) if (s['current'] != true) s,
  ];
  final deviceLines = [
    for (final s in sessions)
      if (s['current'] == true)
        MyDataLine(t('mydata.this.$kind'), '')
      else
        MyDataLine(
          t('mydata.device.${const {'iphone', 'ipad', 'android', 'web'}.contains(s['device']) ? s['device'] : 'other'}'),
          _opened(DateTime.tryParse(s['lastSeenAt'] as String? ?? ''), now, t, date),
        ),
  ];

  // « Si je change de téléphone ».
  final List<MyDataLine> change;
  if (!invisible) {
    final appleOnly = methods.isNotEmpty && methods.every((m) => m == 'apple');
    change = [MyDataLine('', t(appleOnly ? 'mydata.attached.appleOnly' : 'mydata.attached'))];
  } else {
    // What follows a change of phone is said only for the platforms the
    // spec words it for (the iPad reads the iPhone's): a browser, or a
    // device that named nothing, is promised nothing of the kind (review of
    // lot 5, M17).
    final apple = device == 'iphone' || device == 'ipad';
    change = [
      MyDataLine(t('mydata.withAccount'), t('mydata.withAccount.value'), action: MyDataAction.createAccount),
      if (device == 'android') ...[
        MyDataLine(t('mydata.toOtherAndroid'), t('mydata.toOtherAndroid.value')),
        MyDataLine(t('mydata.toAnIphone'), t('mydata.needsAccount')),
      ] else if (apple) ...[
        MyDataLine(t('mydata.toIphone'), t('mydata.toIphone.value')),
        MyDataLine(t('mydata.toAndroid'), t('mydata.needsAccount')),
      ],
      if (purchaseWithoutAccount && (apple || device == 'android'))
        MyDataLine(t('mydata.premium'), t(device == 'android' ? 'mydata.premium.google' : 'mydata.premium.apple')),
    ];
  }

  return MyData(
    where: [
      MyDataLine(t(apple ? 'mydata.here.$device' : 'mydata.here.other'), t('mydata.yes')),
      MyDataLine(t('mydata.server'), server),
      MyDataLine(t('mydata.account'), account),
    ],
    devices: deviceLines,
    change: change,
    others: othersFound,
  );
}

String _ago(Duration d, String Function(String key) t, String Function(String key, int count) n) {
  if (d.inMinutes < 1) return t('mydata.ago.now');
  if (d.inHours < 1) return n('mydata.ago.minutes', d.inMinutes);
  if (d.inDays < 1) return n('mydata.ago.hours', d.inHours);
  return n('mydata.ago.days', d.inDays);
}

String _opened(DateTime? at, DateTime now, String Function(String key) t, String Function(DateTime) date) {
  if (at == null) return '';
  final local = at.toLocal();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(local.year, local.month, local.day)).inDays;
  if (days <= 0) return t('mydata.opened.today');
  if (days == 1) return t('mydata.opened.yesterday');
  return t('mydata.opened.on').replaceAll('{date}', date(local));
}
