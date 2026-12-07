import 'keychain_keys.dart';

/// What the phone keeps per account in its secure storage (chantier 9). The
/// key of an invisible account: 32 random bytes made by the phone, sent
/// only to the server's key routes. On iOS it is kept in two keychain
/// entries (lot 5, [KeychainKeys]): this device's, and the one Apple copies
/// to the person's other devices. Abstracted from the plugin so
/// [ApiService] can be unit tested in memory.
abstract class KeyStore {
  /// The key in this device's entry. Throws [KeychainUnavailable] when the
  /// keychain cannot be read: that is never « no key ».
  Future<String?> invisibleKey(String userId);

  /// Writes this device's entry.
  Future<void> setInvisibleKey(String userId, String key);

  /// Every key on this phone, this device's and the synchronized ones
  /// (cases 80 to 82). Throws [KeychainUnavailable] when it cannot be read.
  Future<List<KeyEntry>> keysOnPhone();

  /// Writes, or removes, the synchronized entry of the account — on every
  /// device of the person. Nothing where there is none (Android, the web).
  Future<void> writeSynced(String userId, String key);
  Future<void> dropSynced(String userId);

  /// Forgets everything kept for the account: both entries of its key and
  /// the marks below (the account was deleted, attached, or left on this
  /// phone). The synchronized entry goes from every device.
  Future<void> forgetAccount(String userId);

  /// Whether the server already has the account: `/api/auth/key` reopens
  /// it; until then, `/api/auth/invisible` creates it (case 5).
  Future<bool> invisibleCreated(String userId);
  Future<void> markInvisibleCreated(String userId);

  /// A deletion of the account was asked here and its answer never came:
  /// the server may have done it. A later « account deleted » is then that
  /// deletion, not one made on another device (case 66).
  Future<bool> deletionAsked(String userId);
  Future<void> markDeletionAsked(String userId);

  /// A note about the Android restore key (chantier 9, lot 6), kept per
  /// install, in the secure storage — which no backup and no transfer from
  /// phone to phone carries: a note never follows to the next phone.
  /// `tried`: the key was refused in a way that keeps it, never asked again;
  /// `unsupported`, `local`: when the phone said it cannot hold a key, when
  /// one was made without the backup; `pending`: a restore under way;
  /// `close`: sessions signed out offline, to close on the server;
  /// `failures`: native failures in a row. [value] null removes the note.
  Future<String?> restoreNote(String name);
  Future<void> setRestoreNote(String name, String? value);
}

/// A phone with no key at all: the token store of a test or of the
/// end-to-end harness, which only sign in by address.
class NoKeys implements KeyStore {
  const NoKeys();
  @override
  Future<String?> invisibleKey(String userId) async => null;
  @override
  Future<void> setInvisibleKey(String userId, String key) async => throw UnsupportedError('No key store');
  @override
  Future<List<KeyEntry>> keysOnPhone() async => const [];
  @override
  Future<void> writeSynced(String userId, String key) async {}
  @override
  Future<void> dropSynced(String userId) async {}
  @override
  Future<void> forgetAccount(String userId) async {}
  @override
  Future<bool> invisibleCreated(String userId) async => false;
  @override
  Future<void> markInvisibleCreated(String userId) async {}
  @override
  Future<bool> deletionAsked(String userId) async => false;
  @override
  Future<void> markDeletionAsked(String userId) async {}
  @override
  Future<String?> restoreNote(String name) async => null;
  @override
  Future<void> setRestoreNote(String name, String? value) async {}
}
