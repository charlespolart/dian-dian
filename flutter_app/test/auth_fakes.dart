import 'dart:async';
import 'dart:convert';

import 'package:dian_dian/services/keychain_keys.dart';
import 'package:dian_dian/services/restore_key.dart';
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

  @override
  Future<String?> restoreNote(String name) async => locked ? throw const KeychainUnavailable() : values['note:$name'];
  @override
  Future<void> setRestoreNote(String name, String? value) async => value == null ? values.remove('note:$name') : values['note:$name'] = value;
}

/// A phone's restore key, in memory (chantier 9, lot 6): what Google Play
/// services hold for the app.
class FakeRestoreKey implements RestoreKeyDevice {
  FakeRestoreKey({this.supported = true, this.held});

  @override
  bool supported;

  /// The key the phone holds, or null.
  String? held;

  /// Whether a key made here can go to the backup.
  bool cloud = true;

  /// What every creation or reading throws, when set.
  Object? failure;

  /// What the next readings throw, one each, in order (null: that one answers).
  final failures = <Object?>[];

  /// A creation, or an erasure, waits for it when set.
  Completer<void>? creating;
  Completer<void>? erasing;

  final calls = <String>[];

  /// What each reading was asked to sign.
  final asked = <Map<String, dynamic>>[];
  int made = 0;

  @override
  Future<({String response, bool cloud})> create(String requestJson) async {
    calls.add('create');
    await creating?.future;
    if (failure != null) throw failure!;
    held = 'key-${++made}';
    return (response: jsonEncode({'id': held, 'made': (jsonDecode(requestJson) as Map)['challenge']}), cloud: cloud);
  }

  @override
  Future<String?> get(String requestJson) async {
    calls.add('get');
    final request = (jsonDecode(requestJson) as Map).cast<String, dynamic>();
    asked.add(request);
    final thrown = failures.isNotEmpty ? failures.removeAt(0) : failure;
    if (thrown != null) throw thrown;
    return held == null ? null : jsonEncode({'id': held, 'signed': request['challenge']});
  }

  @override
  Future<void> clear() async {
    calls.add('clear');
    await erasing?.future;
    held = null;
  }
}
