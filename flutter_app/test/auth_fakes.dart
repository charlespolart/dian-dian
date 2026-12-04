import 'package:dian_dian/services/keychain_keys.dart';
import 'package:dian_dian/services/storage_service.dart';

/// The phone's secure storage, in memory.
class FakeStorage implements StorageService {
  final values = <String, String>{};

  /// The accounts whose copy is on the phone, for `AuthProvider.custom`'s
  /// `copiesOnPhone`: the one this storage names (a phone in an account has
  /// its copy), unless a test says otherwise.
  Set<String>? copies;
  Future<Set<String>> copiesOnPhone() async => copies ?? {if (values['user'] != null) values['user']!};
  @override
  Future<String?> getRefreshToken() async => values['refresh'];
  @override
  Future<void> setRefreshToken(String token) async => values['refresh'] = token;
  @override
  Future<void> deleteRefreshToken() async => values.remove('refresh');
  @override
  Future<String?> getUserId() async => values['user'];
  @override
  Future<void> setUserId(String id) async => values['user'] = id;
  @override
  Future<void> deleteUserId() async => values.remove('user');
  @override
  Future<String?> getEmail() async => values['email'];
  @override
  Future<void> setEmail(String email) async => values['email'] = email;
  @override
  Future<void> deleteEmail() async => values.remove('email');
  @override
  Future<String?> invisibleKey(String userId) async => locked ? throw const KeychainUnavailable() : values['key:$userId'];
  @override
  Future<void> setInvisibleKey(String userId, String key) async => values['key:$userId'] = key;
  /// The keychain cannot be read (phone locked): every key read throws.
  bool locked = false;

  /// Whether this phone has a keychain Apple synchronizes (an iPhone).
  bool usesSynced = false;
  @override
  bool get usesSyncedKeys => usesSynced;

  @override
  Future<List<KeyEntry>> keysOnPhone() async {
    if (locked) throw const KeychainUnavailable();
    final ids = {for (final k in values.keys) if (k.startsWith('key:') || k.startsWith('synced:')) k.substring(k.indexOf(':') + 1)};
    return [
      for (final id in ids)
        KeyEntry(userId: id, key: values['key:$id'] ?? values['synced:$id']!, device: values.containsKey('key:$id'), synced: values.containsKey('synced:$id')),
    ];
  }

  @override
  Future<void> writeSynced(String userId, String key) async => values['synced:$userId'] = key;
  @override
  Future<void> dropSynced(String userId) async => values.remove('synced:$userId');
  @override
  Future<void> forgetAccount(String userId) async {
    values.remove('key:$userId');
    values.remove('synced:$userId');
    values.remove('created:$userId');
    values.remove('asked:$userId');
  }

  @override
  Future<bool> deletionAsked(String userId) async => values['asked:$userId'] == 'yes';
  @override
  Future<void> markDeletionAsked(String userId) async => values['asked:$userId'] = 'yes';

  @override
  Future<bool> invisibleCreated(String userId) async => values['created:$userId'] == 'yes';
  @override
  Future<void> markInvisibleCreated(String userId) async => values['created:$userId'] = 'yes';
}
