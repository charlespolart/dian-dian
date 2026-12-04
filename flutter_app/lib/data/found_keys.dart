import '../services/keychain_keys.dart';

/// A key found on the phone and what the server says it is worth
/// (`POST /api/auth/keys/peek`, chantier 9, lot 5, case 80).
class FoundAccount {
  final KeyEntry entry;

  /// `invisible` (it opens an account), `attached`, `deleted`, `purged`,
  /// `unknown`; null when the server could not be asked.
  final String? state;

  /// The account the key opens — the one that stays when its own was
  /// joined by the key into another.
  final String? accountId;
  final int trackers;
  final int points;
  final DateTime? lastSeenAt;

  /// `iphone`, `ipad`… — the device that last opened it, when it said so.
  final String? lastDevice;

  const FoundAccount({required this.entry, required this.state, this.accountId, this.trackers = 0, this.points = 0, this.lastSeenAt, this.lastDevice});

  /// [answer]: the server's answer for this key, or null when not asked.
  factory FoundAccount.fromPeek(KeyEntry entry, Map<String, dynamic>? answer) => FoundAccount(
        entry: entry,
        state: answer?['state'] as String?,
        accountId: answer?['id'] as String?,
        trackers: (answer?['trackers'] as num?)?.toInt() ?? 0,
        points: (answer?['points'] as num?)?.toInt() ?? 0,
        lastSeenAt: DateTime.tryParse(answer?['lastSeenAt'] as String? ?? ''),
        lastDevice: answer?['lastDevice'] as String?,
      );
}

/// What the welcome screen says of a key found, above its four buttons.
class FoundLine {
  final FoundAccount account;
  final String message;

  /// « Les retrouver ici ».
  final bool canOpen;

  const FoundLine({required this.account, required this.message, required this.canOpen});

  /// The texts this file shows (every language has them, see its test).
  static const textKeys = [
    'found.device', 'found.synced', 'found.device.plain', 'found.synced.plain', 'found.counts',
    'found.opened.today', 'found.opened.yesterday', 'found.opened.on', 'found.on.iphone', 'found.on.ipad',
    'found.attached', 'found.open', 'found.offline', 'session.purged.body',
    'found.new.synced', 'found.new.device', 'found.later',
    'exists.trackers.one', 'exists.trackers.other', 'account.points.one', 'account.points.other',
  ];
}

/// The line of one key (case 80), or null when nothing is to be shown: an
/// account deleted or unknown, one without a tracker, or an erased one
/// whose key only came by the keychain. The app never says by which way
/// the trackers would arrive — only where the key was.
FoundLine? foundLine(FoundAccount a, {required String Function(String key) t, required DateTime now, required String Function(DateTime) date}) {
  // In this device's entry: used here (an app reinstalled, a phone handed
  // on). Only in the synchronized one: another Apple device of the person.
  final here = a.entry.device;
  switch (a.state) {
    case null:
      return FoundLine(account: a, message: t(here ? 'found.device.plain' : 'found.synced.plain'), canOpen: true);
    case 'attached':
      return FoundLine(account: a, message: t('found.attached'), canOpen: false);
    case 'purged':
      return here ? FoundLine(account: a, message: t('session.purged.body'), canOpen: false) : null;
    case 'invisible':
      if (a.trackers == 0) return null;
      final counts = _counts(a, t);
      var opened = _opened(a.lastSeenAt ?? now, now, t, date);
      if (!here && (a.lastDevice == 'iphone' || a.lastDevice == 'ipad')) opened = t('found.on.${a.lastDevice}').replaceAll('{opened}', opened);
      return FoundLine(
        account: a,
        message: t(here ? 'found.device' : 'found.synced').replaceAll('{counts}', counts).replaceAll('{opened}', opened),
        canOpen: true,
      );
    default:
      return null;
  }
}

/// « 3 trackers · 210 points »
String _counts(FoundAccount a, String Function(String key) t) {
  String n(String key, int count) => count == 1 ? t('$key.one') : t('$key.other').replaceAll('{n}', '$count');
  return t('found.counts').replaceAll('{t}', n('exists.trackers', a.trackers)).replaceAll('{p}', n('account.points', a.points));
}

/// Case 82: a key that arrived while the app was open (the keychain
/// finished copying it), said once with « Les retrouver ici » and « Plus tard ».
String newKeyMessage(FoundAccount a, {required String Function(String key) t}) =>
    t(a.entry.device ? 'found.new.device' : 'found.new.synced').replaceAll('{counts}', _counts(a, t));

/// « ouverts aujourd'hui », « ouverts hier », « ouverts le 3 mars », by the phone's days.
String _opened(DateTime at, DateTime now, String Function(String key) t, String Function(DateTime) date) {
  final local = at.toLocal();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(local.year, local.month, local.day)).inDays;
  if (days <= 0) return t('found.opened.today');
  if (days == 1) return t('found.opened.yesterday');
  return t('found.opened.on').replaceAll('{date}', date(local));
}
