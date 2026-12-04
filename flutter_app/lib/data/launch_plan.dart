import '../services/api_service.dart';
import '../services/keychain_keys.dart';

/// What the app does when it starts (chantier 9, lot 5), decided from what
/// the phone holds — never from the network: the account kept in the secure
/// storage and its token, the keys in the keychain, the copies on the
/// phone, the mark of the current account (kept in the preferences, so that
/// it follows a backup with the copy), and the ends that are final.
sealed class LaunchPlan {
  const LaunchPlan();
}

/// Open this account: the app shows its copy at once (cases 9, 67, 84).
class Enter extends LaunchPlan {
  final String userId;
  const Enter(this.userId);
}

/// The copy of this account came without its key (case 85): the app opens
/// on it and asks the server what became of the account.
class RestoredCopy extends LaunchPlan {
  final String userId;
  const RestoredCopy(this.userId);
}

/// The welcome screen. [found]: keys the phone holds, to offer (case 80) —
/// finding a key never enters by itself (principle 7). [ended]: the account
/// whose session ended for good, to say again with its buttons (case 55).
class Welcome extends LaunchPlan {
  final List<KeyEntry> found;
  final ({String userId, SessionEnd end})? ended;
  const Welcome({this.found = const [], this.ended});
}

/// The keychain could not be read: nothing is decided until it can.
class Undecided extends LaunchPlan {
  const Undecided();
}

/// [keys] null: the keychain could not be read. [marker]: the account the
/// app was in (`current_account`). [ended]: account → the end that is final.
LaunchPlan launchPlan({
  required String? storedUserId,
  required bool hasToken,
  required List<KeyEntry>? keys,
  required Set<String> copies,
  required String? marker,
  Map<String, SessionEnd> ended = const {},
}) {
  if (keys == null) return const Undecided();
  bool hasKey(String id) => keys.any((k) => k.userId == id);
  final found = [for (final k in keys) if (!ended.containsKey(k.userId)) k];

  if (storedUserId != null) {
    final end = ended[storedUserId];
    if (end != null) return Welcome(found: found, ended: (userId: storedUserId, end: end));
    if (hasKey(storedUserId)) {
      // An invisible account: only where the phone already had it — its
      // copy, or its mark. A reinstalled app has the key alone (case 87).
      if (copies.contains(storedUserId) || marker == storedUserId) return Enter(storedUserId);
    } else if (hasToken) {
      return Enter(storedUserId);
    }
  }
  final markerEnd = marker == null ? null : ended[marker];
  // A copy whose account has an identity now was said so (case 85): the
  // welcome screen with it — the copy is never shown again unasked.
  if (marker != null && markerEnd != null) return Welcome(found: found, ended: (userId: marker, end: markerEnd));
  if (marker != null && copies.contains(marker)) {
    // The copy of the current account is here. With its key (the phone's
    // entry, or the one the keychain copied): the same account goes on.
    if (hasKey(marker)) return Enter(marker);
    // Without any trace of a session here: a copy restored without its key.
    if (storedUserId == null) return RestoredCopy(marker);
  }
  return Welcome(found: found);
}

/// The keys of other accounts than [current]: what the app may offer from
/// inside (cases 81 and 82).
List<KeyEntry> otherKeys(List<KeyEntry> keys, {required String current}) => [for (final k in keys) if (k.userId != current) k];
