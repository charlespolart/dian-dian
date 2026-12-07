import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'key_store.dart';
import 'keychain_keys.dart';
import 'token_store.dart';

class StorageService implements TokenStore, KeyStore {
  static final StorageService _instance = StorageService._internal();
  factory StorageService() => _instance;
  StorageService._internal();

  static const _refreshTokenKey = 'refresh_token';
  static const _emailKey = 'user_email';
  static const _userIdKey = 'user_id';

  final _storage = const FlutterSecureStorage();

  /// The keys of invisible accounts: the only code that touches their
  /// keychain entries (lot 5).
  late final KeychainKeys _keys = KeychainKeys(PluginEntries(_storage));

  @override
  Future<String?> getRefreshToken() async {
    return _storage.read(key: _refreshTokenKey);
  }

  @override
  Future<void> setRefreshToken(String token) async {
    await _storage.write(key: _refreshTokenKey, value: token);
  }

  @override
  Future<void> deleteRefreshToken() async {
    await _storage.delete(key: _refreshTokenKey);
  }

  Future<String?> getEmail() async {
    return _storage.read(key: _emailKey);
  }

  Future<void> setEmail(String email) async {
    await _storage.write(key: _emailKey, value: email);
  }

  Future<void> deleteEmail() async {
    await _storage.delete(key: _emailKey);
  }

  // The user id is kept next to the refresh token so an offline launch can
  // still identify whose cached data to show.
  @override
  Future<String?> getUserId() async {
    return _storage.read(key: _userIdKey);
  }

  @override
  Future<void> setUserId(String id) async {
    await _storage.write(key: _userIdKey, value: id);
  }

  @override
  Future<void> deleteUserId() async {
    await _storage.delete(key: _userIdKey);
  }

  // The key of an invisible account, per account id (chantier 9): this
  // device's entry and, on iOS, the synchronized one (lot 5, KeychainKeys).
  @override
  Future<String?> invisibleKey(String userId) => _keys.device(userId);

  @override
  Future<void> setInvisibleKey(String userId, String key) => _keys.setDevice(userId, key);

  @override
  Future<List<KeyEntry>> keysOnPhone() => _keys.onPhone();

  /// Whether this phone has a keychain Apple synchronizes, in use: a key
  /// may still arrive from another device of the person.
  bool get usesSyncedKeys => _keys.usesSynced;

  @override
  Future<void> writeSynced(String userId, String key) => _keys.writeSynced(userId, key);

  @override
  Future<void> dropSynced(String userId) => _keys.dropSynced(userId);

  @override
  Future<void> forgetAccount(String userId) async {
    await _keys.forget(userId);
    await _storage.delete(key: 'invisible_created_$userId');
    await _storage.delete(key: 'deletion_asked_$userId');
  }

  @override
  Future<bool> deletionAsked(String userId) async => await _storage.read(key: 'deletion_asked_$userId') == 'yes';

  @override
  Future<void> markDeletionAsked(String userId) => _storage.write(key: 'deletion_asked_$userId', value: 'yes');

  @override
  Future<bool> invisibleCreated(String userId) async => await _storage.read(key: 'invisible_created_$userId') == 'yes';

  @override
  Future<void> markInvisibleCreated(String userId) => _storage.write(key: 'invisible_created_$userId', value: 'yes');

  // The notes of the Android restore key (chantier 9, lot 6): per install,
  // here because the secure storage follows no backup and no transfer.
  @override
  Future<String?> restoreNote(String name) => _storage.read(key: 'restore_$name');

  @override
  Future<void> setRestoreNote(String name, String? value) =>
      value == null ? _storage.delete(key: 'restore_$name') : _storage.write(key: 'restore_$name', value: value);
}
