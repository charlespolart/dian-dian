import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// A key of an invisible account found on this phone (chantier 9, lot 5).
@immutable
class KeyEntry {
  final String userId;
  final String key;

  /// In the entry of this device: the account was opened here, or the app
  /// was reinstalled, or the phone was copied from another (cases 84, 87).
  final bool device;

  /// In the entry Apple copies to the person's other devices (case 80).
  final bool synced;

  const KeyEntry({required this.userId, required this.key, required this.device, required this.synced});
}

/// The keychain could not be read (phone locked, launch before the first
/// unlock): never « no key » — nothing is decided on it.
class KeychainUnavailable implements Exception {
  const KeychainUnavailable();
  @override
  String toString() => 'KeychainUnavailable';
}

/// The secure storage the keys go through: every call says whether it
/// means the synchronized item. The seam of the tests.
abstract class SecureEntries {
  Future<String?> read(String name, {required bool synced});
  Future<Map<String, String>> readAll({required bool synced});
  Future<void> write(String name, String value, {required bool synced});
  Future<void> delete(String name, {required bool synced});
}

/// flutter_secure_storage, the option stated at every call (iOS: iCloud
/// Keychain's `synchronizable`; ignored elsewhere, where [synced] is never
/// true). Never `deleteAll`: it would remove the synchronized entries from
/// every device of the person.
class PluginEntries implements SecureEntries {
  const PluginEntries([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static IOSOptions _ios(bool synced) => IOSOptions(synchronizable: synced);

  @override
  Future<String?> read(String name, {required bool synced}) => _storage.read(key: name, iOptions: _ios(synced));

  @override
  Future<Map<String, String>> readAll({required bool synced}) => _storage.readAll(iOptions: _ios(synced));

  @override
  Future<void> write(String name, String value, {required bool synced}) =>
      _storage.write(key: name, value: value, iOptions: _ios(synced));

  @override
  Future<void> delete(String name, {required bool synced}) => _storage.delete(key: name, iOptions: _ios(synced));
}

/// Where the key of an invisible account is kept (spec, « Règles, Session »):
/// two keychain entries per account, under two names.
///
/// - `invisible_key_<id>`, never synchronized: the entry of this device. It
///   follows a direct transfer to a new iPhone and most often survives a
///   reinstall. Default accessibility — never a `*_this_device` one, which
///   an encrypted transfer would leave behind.
/// - `invisible_synced_<id>`, synchronized: the person's other Apple
///   devices receive it when iCloud Keychain is on. iOS only, and only for
///   an account that is not provisional.
///
/// Two names, because under one name the plugin's write of one variant
/// removes the other — on every device. Each name is only ever read,
/// written and deleted with its own option, here and nowhere else.
class KeychainKeys {
  /// The fallback of the spec in one constant: false, the synchronized
  /// entry is neither written nor read (cases 81 to 83 leave, case 80 keeps
  /// its first form).
  static const syncedEntry = true;

  /// Whether this platform has a keychain Apple synchronizes.
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  KeychainKeys(this._entries, {bool? synced}) : _synced = synced ?? (syncedEntry && supported);

  final SecureEntries _entries;
  final bool _synced;

  /// Whether the synchronized entry is in use here.
  bool get usesSynced => _synced;

  static const _devicePrefix = 'invisible_key_';
  static const _syncedPrefix = 'invisible_synced_';
  static final _accountId = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);

  Future<T> _reading<T>(Future<T> Function() read) async {
    try {
      return await read();
    } catch (e) {
      // The type only: never what the keychain holds.
      debugPrint('Keychain read failed: ${e.runtimeType}');
      throw const KeychainUnavailable();
    }
  }

  /// The key in this device's entry, or null.
  Future<String?> device(String userId) => _reading(() => _entries.read('$_devicePrefix$userId', synced: false));

  Future<void> setDevice(String userId, String key) => _entries.write('$_devicePrefix$userId', key, synced: false);

  /// Writes the synchronized entry of [userId]. Nothing where there is none.
  Future<void> writeSynced(String userId, String key) async {
    if (!_synced) return;
    await _entries.write('$_syncedPrefix$userId', key, synced: true);
  }

  /// Removes the synchronized entry of [userId] — on every device of the person.
  Future<void> dropSynced(String userId) async {
    if (!_synced) return;
    await _entries.delete('$_syncedPrefix$userId', synced: true);
  }

  /// Removes both entries of [userId].
  Future<void> forget(String userId) async {
    await _entries.delete('$_devicePrefix$userId', synced: false);
    await dropSynced(userId);
  }

  /// Every key on this phone, one entry per account. With two different
  /// keys for one account (a key filed after a merge), the device's.
  Future<List<KeyEntry>> onPhone() => _reading(() async {
        final found = <String, KeyEntry>{};
        void add(Map<String, String> all, String prefix, {required bool synced}) {
          for (final e in all.entries) {
            if (!e.key.startsWith(prefix)) continue;
            final id = e.key.substring(prefix.length);
            if (!_accountId.hasMatch(id)) continue;
            final seen = found[id];
            found[id] = KeyEntry(
              userId: id,
              key: seen?.key ?? e.value,
              device: !synced || (seen?.device ?? false),
              synced: synced || (seen?.synced ?? false),
            );
          }
        }

        add(await _entries.readAll(synced: false), _devicePrefix, synced: false);
        if (_synced) add(await _entries.readAll(synced: true), _syncedPrefix, synced: true);
        return found.values.toList();
      });
}
