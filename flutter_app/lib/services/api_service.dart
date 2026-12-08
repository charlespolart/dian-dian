import 'dart:async';
import 'dart:io' show Platform;
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../data/copy_rekey.dart';
import 'key_store.dart';
import 'keychain_keys.dart';
import 'restore_key.dart';
import 'storage_service.dart';
import 'token_store.dart';
import 'dev_host.dart';

/// How a session renewal went. [offline] covers everything transient (no
/// network, timeout, 429, 5xx): the tokens are kept and the next request
/// tries again. Every other outcome but [ok] ends the session, with why:
/// [invalid], the server refused it (spent, expired, unknown) — log in
/// again, the phone's copy waits for it (H25); [accountDeleted], the account
/// was deleted (from another device): the copy goes too (H24);
/// [passwordChanged] and [revoked], the server closed it (chantier 9, cases
/// 51 and 52) — log in again, the copy waits.
enum RefreshOutcome {
  ok,
  invalid,
  accountDeleted,
  passwordChanged,
  revoked,
  identityAdded,
  joined,
  merged,
  purged,

  /// Its invisible account was joined by the key into another (lot 5): the
  /// key the phone holds opens the one that stays.
  keysMerged,

  /// The server does not know the account, or refuses its key for good,
  /// and the phone has no copy of it to bring back (lot 5).
  notFound,
  offline;

  /// How the session ends on this outcome; null when it does not.
  SessionEnd? get end => switch (this) {
        RefreshOutcome.invalid => SessionEnd.reconnect,
        RefreshOutcome.accountDeleted => SessionEnd.accountDeleted,
        RefreshOutcome.passwordChanged => SessionEnd.passwordChanged,
        RefreshOutcome.revoked => SessionEnd.revoked,
        RefreshOutcome.identityAdded => SessionEnd.identityAdded,
        RefreshOutcome.joined => SessionEnd.joined,
        RefreshOutcome.merged => SessionEnd.merged,
        RefreshOutcome.purged => SessionEnd.purged,
        // Only for a phone that has no key to follow the account with.
        RefreshOutcome.keysMerged => SessionEnd.reconnect,
        RefreshOutcome.notFound => SessionEnd.notFound,
        RefreshOutcome.ok || RefreshOutcome.offline => null,
      };
}

/// Why a session ended: without the user asking, or, for [deletedHere],
/// by the deletion they asked for.
enum SessionEnd {
  /// Log in again: the copy of the phone and its queue are kept, hidden,
  /// for that account (H25).
  reconnect,

  /// The account was deleted elsewhere: forget it, copy included (H24).
  accountDeleted,

  /// The password was changed by « mot de passe oublié » (case 51): log in
  /// again with the new one, the copy waits.
  passwordChanged,

  /// Another phone of the account closed this session (case 52): log in
  /// again, the copy waits.
  revoked,

  /// The account was deleted from this phone, as asked (case 65), or a
  /// retried deletion found it already done (case 66): the copy goes.
  deletedHere,

  /// The invisible account received an identity from another device
  /// (chantier 9, lot 3, case 55): its key no longer opens it; sign in with
  /// that identity — the copy waits.
  identityAdded,

  /// The invisible account joined another account, from another device or
  /// this one (lot 3): the copy and its queue go to that account (H25).
  joined,

  /// The account was merged into another by an address change (case 77):
  /// sign in again — the copy and its queue go to that account.
  merged,

  /// The invisible account was erased by the server after 12 months without
  /// the app (30 days without a point, cases 61 and 62, lot 4). With its
  /// copy still on the phone the account comes back and nothing ends (lot
  /// 5): this end only reaches a phone that has no copy of it — its key
  /// entries, of no use any more, go with it.
  purged,

  /// The server does not know the account, or refuses its key, and the
  /// phone has no copy to bring back (lot 5): case 7's last sentence.
  notFound,

  /// The phone was open on a copy restored without its key, and the
  /// account it comes from has an identity now (case 85): the copy is not
  /// shown — sign in to it; it waits, hidden, with what it had queued.
  copyOfAccount,

  /// …or that account's data was deleted on request (case 86): never
  /// brought back; the copy is erased from the phone.
  copyDeleted;

  /// Whether the phone keeps the account's copy for the reconnection:
  /// every end but a deletion (H25) — and an erasure by the server, which
  /// only ends a session when the phone had no copy to bring back (lot 5).
  bool get keepsCopy => !const {SessionEnd.accountDeleted, SessionEnd.deletedHere, SessionEnd.purged, SessionEnd.copyDeleted}.contains(this);

  /// An end that no later launch will undo by itself (lot 5): the app
  /// remembers it and opens on the welcome screen with its message, rather
  /// than showing the copy at each launch before taking it away.
  bool get isFinal => const {SessionEnd.identityAdded, SessionEnd.joined, SessionEnd.merged, SessionEnd.notFound, SessionEnd.copyOfAccount}.contains(this);
}

/// What asking the phone for its Android restore key gave (chantier 9, lot
/// 6, case 89).
enum RestoreVerdict {
  /// No key on this phone — or one whose session was closed, which was
  /// erased: nothing to open.
  none,

  /// The server refused the key for a reason that keeps it on the phone (a
  /// signature or an origin it does not accept; an account without an
  /// identity that this phone does not hold): not asked again.
  refused,

  /// The network or the server of the moment: nothing is decided.
  later,

  /// The phone failed to read its key this time.
  failed,

  /// A session was opened — not kept yet: the caller enters it
  /// ([ApiService.adoptRestored]) or closes it ([ApiService.closeSession]).
  opened,
}

class RestoreResult {
  final RefreshOutcome outcome;

  /// The user profile returned by `/api/auth/refresh` when [outcome] is [RefreshOutcome.ok].
  final Map<String, dynamic>? profile;

  /// How the session ended, when it did: [outcome]'s ending, or what it
  /// turned out to be (a deletion asked here, case 66).
  final SessionEnd? end;

  const RestoreResult(this.outcome, this.profile, {this.end});
}

/// A request that needed a new access token while the server could not be
/// reached: thrown like any network error.
class ApiUnreachable implements Exception {
  const ApiUnreachable();
  @override
  String toString() => 'ApiUnreachable: the session could not be renewed (no network)';
}

class ApiService {
  static final ApiService _instance = ApiService.custom();
  factory ApiService() => _instance;

  /// Non-singleton constructor: the injection seam for tests (a `MockClient`
  /// + in-memory tokens) and for the end-to-end harness.
  ApiService.custom({http.Client? client, TokenStore? tokens, KeyStore? keys, RestoreKeyDevice? restoreKey, bool? restoreInvisible, DateTime Function()? clock})
      : _client = client ?? http.Client(),
        _tokens = tokens ?? StorageService(),
        _keys = keys ?? (tokens == null ? StorageService() : const NoKeys()),
        _restoreKey = restoreKey ?? (tokens == null ? const ChannelRestoreKey() : const NoRestoreKey()),
        _restoreInvisible = restoreInvisible ?? RestoreKey.forInvisible,
        _now = clock ?? DateTime.now;

  /// One client for the whole app. The top-level `http.get()` helpers create
  /// and close a client per call, which costs a TCP + TLS handshake on every
  /// request; a shared client keeps connections alive and reuses them.
  final http.Client _client;
  final TokenStore _tokens;
  final KeyStore _keys;
  final RestoreKeyDevice _restoreKey;
  final bool _restoreInvisible;
  final DateTime Function() _now;

  static const _timeout = Duration(seconds: 20);

  /// The app's language, sent with every request (`Accept-Language`): the
  /// e-mails the server sends come in it (chantier 9, lot 2). Set by
  /// [LanguageProvider].
  static String? acceptLanguage;

  /// What this phone is (`iphone`, `ipad`, `android`, `web`, `other`), set
  /// at startup (lib/data/device_kind.dart): the server keeps it on the
  /// session for « Mes appareils » (chantier 9, lot 5, case 79).
  static String? device;

  /// What every request says of the phone: its language, and what it is.
  static Map<String, String> get _clientHeaders => {'Accept-Language': ?acceptLanguage, 'X-Device': ?device};

  String? _accessToken;
  Map<String, dynamic>? _lastProfile;
  Future<RefreshOutcome>? _refreshInFlight;

  /// Called when the server refused the session for good, with why. The
  /// caller shows the login screen; it erases the account's copy only for
  /// [SessionEnd.accountDeleted].
  void Function(SessionEnd end)? onSessionEnded;

  /// Called after every successful token refresh with the user profile the
  /// server attached to it (lets an offline-started session fill in later).
  void Function(Map<String, dynamic> profile)? onTokensRefreshed;

  static String get baseUrl =>
      kDebugMode ? 'http://${devApiHost(android: Platform.isAndroid)}:3001' : 'https://diandian.overridedev.com';

  String? get accessToken => _accessToken;

  // ---------------------------------------------------------------------------
  // Core fetch
  // ---------------------------------------------------------------------------

  /// Generic HTTP helper. Attaches the access token and, on a 401, renews
  /// the session once (shared across concurrent callers) before retrying.
  ///
  /// A 401 that says why the server ended the session (chantier 9:
  /// `account_deleted`, `password_changed`, `session_revoked`) is not
  /// renewed: the session ends with that reason — unless the account is
  /// invisible, whose key reopens it (principle 4), or a deletion.
  Future<http.Response> apiFetch(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) async {
    final usedToken = _accessToken;
    if (withoutSession) throw const ApiUnreachable();
    final response = await _send(path, method: method, body: body, headers: headers);
    if (response.statusCode != 401) return response;

    // Another request already rotated the token while this one was in
    // flight: the current token is fresh, just retry with it.
    if (usedToken != _accessToken) {
      return _send(path, method: method, body: body, headers: headers);
    }

    final refused = _refusalOf(_refusalCode(response));
    // The token of a session the server ended is dead: never sent again,
    // even if the key cannot reopen the session now (review, minor 10).
    if (refused != null) _accessToken = null;
    final epoch = _accountEpoch;
    final outcome = await _renew(refused: refused);
    switch (outcome) {
      case RefreshOutcome.ok:
        // The renewal changed what this phone's account is on the server —
        // joined by the key into another, or made again from the phone's
        // copy (lot 5): a request written for the account as it was is
        // never sent to what it became. The sync asks again, on the new terms.
        if (epoch != _accountEpoch) throw const ApiUnreachable();
        return _send(path, method: method, body: body, headers: headers);
      case RefreshOutcome.offline:
        // The token ran out and its renewal cannot reach the server: no
        // network, not a refused session (the sync retries, H5).
        throw const ApiUnreachable();
      case RefreshOutcome.invalid:
      case RefreshOutcome.accountDeleted:
      case RefreshOutcome.passwordChanged:
      case RefreshOutcome.revoked:
      case RefreshOutcome.identityAdded:
      case RefreshOutcome.joined:
      case RefreshOutcome.merged:
      case RefreshOutcome.purged:
      case RefreshOutcome.keysMerged:
      case RefreshOutcome.notFound:
        await _endSession(outcome.end!);
        return response;
    }
  }

  /// Raised each time a renewal changes the account this phone is in, or
  /// makes it again on the server (lot 5).
  int _accountEpoch = 0;

  /// The app is open on a copy restored without its key (case 85): there
  /// is no session, and none to renew — every request waits, as offline,
  /// until the copy has become an account ([sendCopy]).
  bool withoutSession = false;

  /// Deletes the account and its data (cases 65 and 66). True when it is
  /// gone, and the session has ended as [SessionEnd.deletedHere]; false when
  /// the server did not do it (an error, no network) — nothing changes on
  /// the phone — or when the session had already ended for another reason,
  /// which then ends it. While it runs, any « account deleted » — another
  /// request, the live channel, a retried deletion whose first answer was
  /// lost — is this deletion, never « deleted on another device »; and if
  /// its answer never comes, that stays true for later (on the phone).
  Future<bool> deleteAccount() async {
    final userId = await _tokens.getUserId();
    if (await deletesOnPhoneOnly()) {
      await _endSession(SessionEnd.deletedHere);
      return true;
    }
    _deleting = true;
    try {
      final res = await apiFetch('/api/auth/account', method: 'DELETE');
      if (res.statusCode == 200) await _endSession(SessionEnd.deletedHere);
      if (res.statusCode != 200 && !_ended) debugPrint('Delete account failed: ${res.statusCode}');
      return _ended && _lastEnd == SessionEnd.deletedHere;
    } catch (e) {
      // The server may have done it and only the answer was lost (case 66).
      debugPrint('Delete account failed: ${e.runtimeType}');
      if (userId != null) await _keys.markDeletionAsked(userId);
      return _ended && _lastEnd == SessionEnd.deletedHere;
    } finally {
      _deleting = false;
    }
  }

  /// An invisible account the server has never had (its creation never
  /// answered): deleting it, or leaving it, is the phone's business alone.
  Future<bool> deletesOnPhoneOnly() async {
    final userId = await _tokens.getUserId();
    if (userId == null || await _keys.invisibleKey(userId) == null) return false;
    return !await _keys.invisibleCreated(userId);
  }

  bool _deleting = false;

  /// « Mes appareils » (case 79): the sessions of the account as the server
  /// knows them — `{current, device, lastSeenAt}`, the most recent first.
  /// Null when the server could not say (offline): the part is not shown.
  Future<List<Map<String, dynamic>>?> devices() async {
    try {
      final res = await apiFetch('/api/auth/devices');
      if (res.statusCode != 200) return null;
      final list = (jsonDecode(res.body) as Map)['devices'];
      return list is List ? [for (final d in list) Map<String, dynamic>.from(d as Map)] : null;
    } catch (e) {
      debugPrint('Devices not read (transient): ${e.runtimeType}');
      return null;
    }
  }

  /// « Déconnecter mes autres appareils » (case 52): how many sessions were
  /// closed. Throws when the server did not do it.
  Future<int> closeOtherSessions() async {
    final res = await apiFetch('/api/auth/sessions/close-others', method: 'POST');
    if (res.statusCode != 200) throw ApiException(res.statusCode, _errorMessage(res));
    return (jsonDecode(res.body) as Map<String, dynamic>)['closed'] as int? ?? 0;
  }

  /// The live channel said the session ended (chantier 9): the same path as
  /// a request refused with that [code].
  Future<void> sessionEndedByServer(String? code) async {
    final refused = _refusalOf(code);
    if (refused != null) _accessToken = null;
    final end = (await _renew(refused: refused)).end;
    if (end != null) await _endSession(end);
  }

  Future<http.Response> _send(
    String path, {
    required String method,
    Map<String, dynamic>? body,
    Map<String, String>? headers,
  }) {
    final uri = Uri.parse('$baseUrl$path');

    final mergedHeaders = <String, String>{
      'Content-Type': 'application/json',
      ..._clientHeaders,
      if (_accessToken != null) 'Authorization': 'Bearer $_accessToken',
      ...?headers,
    };

    final encodedBody = body != null ? jsonEncode(body) : null;

    final Future<http.Response> future;
    switch (method.toUpperCase()) {
      case 'GET':
        future = _client.get(uri, headers: mergedHeaders);
      case 'POST':
        future = _client.post(uri, headers: mergedHeaders, body: encodedBody);
      case 'PUT':
        future = _client.put(uri, headers: mergedHeaders, body: encodedBody);
      case 'PATCH':
        future = _client.patch(uri, headers: mergedHeaders, body: encodedBody);
      case 'DELETE':
        future = _client.delete(uri, headers: mergedHeaders, body: encodedBody);
      default:
        throw ArgumentError('Unsupported HTTP method: $method');
    }
    return future.timeout(_timeout);
  }

  // ---------------------------------------------------------------------------
  // Token refresh
  // ---------------------------------------------------------------------------

  /// Single-flight: concurrent 401s share one renewal. Without this, N
  /// parallel requests hitting an expired access token each rotated the
  /// refresh token; only the first succeeded and the rest logged the user out.
  /// [refused]: the server already said why the session ended — its refresh
  /// token is not tried.
  Future<RefreshOutcome> _renew({RefreshOutcome? refused}) {
    // Block body on purpose: a `whenComplete` callback that *returns* a
    // future makes the chain wait for it (an arrow returning the cleared
    // slot would be fine here, but keep the shape obviously safe).
    return _refreshInFlight ??= _doRenew(refused).whenComplete(() {
      _refreshInFlight = null;
    });
  }

  Future<RefreshOutcome> _doRenew(RefreshOutcome? refused) async {
    // An invisible account the server does not have yet is created first:
    // a stray refresh token (left by an app before 1.3.0) never pulls it
    // into another account (review, minor 1).
    if (refused == null && await deletesOnPhoneOnly()) return await _openWithKey() ?? RefreshOutcome.invalid;
    final outcome = refused ?? await _doRefresh();
    switch (outcome) {
      case RefreshOutcome.ok:
      case RefreshOutcome.offline:
      case RefreshOutcome.accountDeleted:
      // The key no longer opens these (an identity, or another account, holds them now).
      case RefreshOutcome.identityAdded:
      case RefreshOutcome.joined:
      case RefreshOutcome.merged:
      case RefreshOutcome.notFound:
        return outcome;
      // Erased by the server (lot 4): the key opens nothing any more — but
      // with its copy still on the phone, the account comes back (lot 5).
      case RefreshOutcome.purged:
        return await _returnCopy() ?? outcome;
      // Joined by the key into another account: the key opens that one —
      // unless it is this phone's own join, still asked or to ask again.
      case RefreshOutcome.keysMerged:
        if (_keysJoining) return RefreshOutcome.offline;
        final own = onOwnKeysJoin;
        if (own != null && await own()) return _accessToken != null ? RefreshOutcome.ok : RefreshOutcome.offline;
        return await _openWithKey() ?? outcome;
      case RefreshOutcome.invalid:
      case RefreshOutcome.passwordChanged:
      case RefreshOutcome.revoked:
        // Refused, lost or absent: an invisible account reopens its session
        // with its key, unseen (chantier 9, principle 4).
        final byKey = await _openWithKey();
        if (byKey == null) return outcome;
        // The server said why this session was closed (from another device,
        // a password changed): a key that turns out spent adds nothing to
        // it — such a session never ends as « an identity was added », which
        // offers to go on apart with the copy (review of lot 5, C1).
        if (outcome != RefreshOutcome.invalid &&
            const {RefreshOutcome.identityAdded, RefreshOutcome.joined, RefreshOutcome.merged}.contains(byKey)) {
          return outcome;
        }
        return byKey;
    }
  }

  /// Opens the session of this phone's invisible account with its key:
  /// `/api/auth/invisible` until the server has the account (the account is
  /// born at the first network, case 5), `/api/auth/key` after. Null when the
  /// phone holds no key for its account. A failure of the moment (no
  /// network, 429, 5xx) is [RefreshOutcome.offline]: the phone keeps its
  /// copy, stays in, and tries again later. A refusal for good has its own
  /// way on (lot 5): an account the server erased or never knew comes back
  /// from the phone's copy ([_returnCopy]); a key refused, or an id taken,
  /// is [RefreshOutcome.notFound].
  Future<RefreshOutcome?> _openWithKey({bool again = false}) async {
    // Counted before the first read: a sign-out during the keychain's reads
    // counts too (review of the out-of-lot batch, M1).
    final signOuts = _signOuts;
    final userId = await _tokens.getUserId();
    if (userId == null) return null;
    final key = await _keys.invisibleKey(userId);
    if (key == null) return null;
    final created = await _keys.invisibleCreated(userId);
    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/api/auth/${created ? 'key' : 'invisible'}'),
            headers: {'Content-Type': 'application/json', ..._clientHeaders},
            body: jsonEncode({'id': userId, 'key': key, if (created) ...await _previousSession()}),
          )
          .timeout(_timeout);
      // Signed out meanwhile: whatever it says is about a session the person
      // left — a refusal ends nothing (another account may be open by now,
      // M3), and a session it opened is closed, not kept (M2).
      if (signOuts != _signOuts) return await _afterSignOut(response);
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final opened = data['userId'];
        if (opened is String && opened != userId) {
          // Its account was joined by the key into this one (lot 5): the
          // key is filed under it, unless the phone already has one for it.
          if (await _keys.invisibleKey(opened) == null) await _keys.setInvisibleKey(opened, key);
          await _keys.markInvisibleCreated(opened);
          await _keys.forgetAccount(userId);
          _accountEpoch++;
          onKeysMerged?.call(userId, opened);
        } else if (!created) {
          await _keys.markInvisibleCreated(userId);
        }
        await _sessionOpened(data);
        return RefreshOutcome.ok;
      }
      final code = _refusalCode(response);
      if (code == 'account_deleted') return RefreshOutcome.accountDeleted;
      // An identity given elsewhere, or the account absorbed: the key is spent (lot 3).
      final spent = _refusalOf(code);
      if (spent == RefreshOutcome.identityAdded || spent == RefreshOutcome.joined || spent == RefreshOutcome.merged) return spent!;
      // Erased by the server, or never known by it (a database restored to
      // before it): its copy goes back, under its id and its key.
      if (spent == RefreshOutcome.purged) return await _returnCopy() ?? RefreshOutcome.purged;
      if (code == 'unknown') return await _returnCopy() ?? RefreshOutcome.notFound;
      if (!again) {
        // Merged before the phone knew it was born: the key says where it
        // went. `taken` may be this phone's own twin request: once more.
        if (spent == RefreshOutcome.keysMerged && !created) {
          await _keys.markInvisibleCreated(userId);
          return await _openWithKey(again: true);
        }
        if (code == 'taken' && !created) return await _openWithKey(again: true);
      }
      // The key is refused, or the id is another account's: for good.
      if ((created && code == 'invalid') || code == 'taken') return RefreshOutcome.notFound;
      debugPrint('Key session not opened (${response.statusCode} $code): kept for later');
      return RefreshOutcome.offline;
    } catch (e) {
      // The type only: the request carried the key.
      debugPrint('Key session failed (transient): ${e.runtimeType}');
      return RefreshOutcome.offline;
    }
  }

  /// The token of the session this phone still holds, to say with a key:
  /// each opening by the key is a new session, and the one it replaces
  /// would otherwise stay open on the server as « another device » until
  /// its tokens expire — an app reinstalled on an iPhone finds its old
  /// token in the keychain (review of lot 5, I5). The server closes it only
  /// if it is a session of the account the key opens.
  Future<Map<String, String>> _previousSession() async {
    final token = await _tokens.getRefreshToken();
    return token == null ? const {} : {'previous': token};
  }

  /// The copy of [userId] this phone holds, as the server receives it
  /// (LocalStore.exportCopy), or null when it holds none (lot 5).
  Future<({Map<String, dynamic> body, int upTo})?> Function(String userId)? copyOf;

  /// The account of [userId] is on the server again. [made]: of the copy
  /// just sent — the phone's copy starts again from it (LocalStore.restart);
  /// otherwise it was there already (another phone's copy, or an earlier
  /// try whose answer never came) and the server took nothing of this one:
  /// the phone's copy sends what it holds (LocalStore.rejoin).
  Future<void> Function(String userId, int upTo, {required bool made})? onCopyReturned;

  /// The phone's invisible account was joined by the key into another, and
  /// its key now opens that one: `(from, into)`.
  void Function(String from, String into)? onKeysMerged;

  /// The server no longer has this phone's invisible account — erased after
  /// 12 months, or never known (cases 7 and 61) — and the phone still has
  /// its copy: the account comes back under its id and its key, without a
  /// word. Null when the phone holds no key or no copy of it;
  /// [RefreshOutcome.offline] when it could not be done now.
  Future<RefreshOutcome?> _returnCopy() async {
    final signOuts = _signOuts;
    final userId = await _tokens.getUserId();
    if (userId == null) return null;
    try {
      final key = await _keys.invisibleKey(userId);
      if (key == null) return null;
      final copy = await copyOf?.call(userId);
      if (copy == null) return null;
      final response = await _client
          .post(
            Uri.parse('$baseUrl/api/auth/copy'),
            headers: {'Content-Type': 'application/json', ..._clientHeaders},
            body: jsonEncode({'id': userId, 'key': key, 'origin': userId, ...copy.body}),
          )
          .timeout(_copyTimeout);
      // Up to a minute on the wire: a sign-out meanwhile wins (M2).
      if (signOuts != _signOuts) return await _afterSignOut(response);
      if (response.statusCode == 200 || response.statusCode == 201) {
        await _keys.markInvisibleCreated(userId);
        _accountEpoch++;
        await onCopyReturned?.call(userId, copy.upTo, made: response.statusCode == 201);
        await _sessionOpened(jsonDecode(response.body) as Map<String, dynamic>);
        return RefreshOutcome.ok;
      }
      final code = _refusalCode(response);
      if (code == 'account_deleted') return RefreshOutcome.accountDeleted;
      // Not now (too many, the server down): kept for later.
      if (response.statusCode == 429 || response.statusCode >= 500) {
        debugPrint('Copy not returned (${response.statusCode} $code): kept for later');
        return RefreshOutcome.offline;
      }
      // Refused for good — its id is another account's now, one of its
      // trackers' ids is in use, it was joined by the key into an account
      // erased since, the server cannot read it: this key opens nothing any
      // more. Never « later » at every launch for ever (review of lot 5,
      // C3): the copy goes on as one without its key (AuthProvider).
      debugPrint('Copy not returned (${response.statusCode} $code): its key opens nothing');
      return RefreshOutcome.notFound;
    } catch (e) {
      debugPrint('Copy return failed (transient): ${e.runtimeType}');
      return RefreshOutcome.offline;
    }
  }

  /// Makes the new account's copy on the phone from the copy sent
  /// (LocalStore.cloneAs); returns when that copy last heard the server.
  Future<DateTime?> Function({required String source, required String newUserId, required CopyIds ids, required int upTo, required bool keepOrigin})? cloneCopy;

  /// The original of the account [userId] was made from is gone: its copy
  /// leaves the phone (SyncService.dropOrigin).
  Future<void> Function(String userId)? onOriginGone;

  /// Sends a copy to become an account (`POST /api/auth/copy`: the body
  /// with the account's id, key and origin), and gives the answer back with
  /// its status and code. On 200 or 201 the answer is the new account's
  /// session — NOT kept yet: the phone still shows the old copy, and a
  /// session of the new account would send one account's queue to the
  /// other ([adoptCopySession], once the new copy is on the phone; review
  /// of lot 5, I3). Throws when the server could not be reached.
  Future<({int status, Map<String, dynamic> data})> sendCopy(Map<String, dynamic> body) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl/api/auth/copy'),
          headers: {'Content-Type': 'application/json', ..._clientHeaders},
          body: jsonEncode(body),
        )
        .timeout(_copyTimeout);
    Map<String, dynamic> data = const {};
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) data = decoded;
    } catch (_) {
      // not JSON (a proxy's page): the status says enough
    }
    return (status: response.statusCode, data: data);
  }

  /// The new account's copy is on the phone: its session ([sendCopy]'s
  /// answer) is kept, and the phone has one again.
  Future<void> adoptCopySession(Map<String, dynamic> data) async {
    withoutSession = false;
    await _storeSession(data);
    _lastProfile = data;
  }

  /// A whole copy may weigh megabytes on a slow network.
  static const _copyTimeout = Duration(seconds: 60);

  /// What became of the account a copy comes from (`POST /api/auth/copy/status`):
  /// `{state: invisible|attached|deleted|purged|unknown, id?, idle?, at?}`.
  /// Null when the server could not be asked: nothing is decided on a guess.
  /// [ofCopy]: asked for a copy on this phone that wants to become an
  /// account — the server counts the copies it refuses as deleted data.
  Future<Map<String, dynamic>?> copyStatus(String accountId, {bool ofCopy = false}) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/api/auth/copy/status'),
            headers: {'Content-Type': 'application/json', ..._clientHeaders},
            body: jsonEncode({'id': accountId, if (ofCopy) 'copy': true}),
          )
          .timeout(_timeout);
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      return body is Map<String, dynamic> && body['state'] is String ? body : null;
    } catch (e) {
      debugPrint('Copy status failed (transient): ${e.runtimeType}');
      return null;
    }
  }

  /// Raised by each sign-out: a renewal, an opening by the account key, or a
  /// copy coming back, that was on its way when the person signed out is not
  /// kept when its answer arrives — signed out stays signed out.
  int _signOuts = 0;

  /// The answer to a request sent before a sign-out: nothing of it is kept.
  /// A session it opened is noted to close on the server ([closeLeftSessions])
  /// rather than left open there; a refusal ends nothing — it was about the
  /// session left, and the phone may be in another account by now.
  Future<RefreshOutcome> _afterSignOut(http.Response response) async {
    if (response.statusCode == 200 || response.statusCode == 201) {
      try {
        final token = (jsonDecode(response.body) as Map<String, dynamic>)['refreshToken'];
        if (token is String) await _leaveToClose(token);
        unawaited(closeLeftSessions());
      } catch (e) {
        debugPrint('Session opened after a sign-out not noted: ${e.runtimeType}');
      }
    }
    return RefreshOutcome.offline;
  }

  Future<RefreshOutcome> _doRefresh() async {
    final signOuts = _signOuts; // before the keychain's read (M1)
    final refreshToken = await _tokens.getRefreshToken();
    if (refreshToken == null) return RefreshOutcome.invalid;

    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/api/auth/refresh'),
            headers: {'Content-Type': 'application/json', ..._clientHeaders},
            body: jsonEncode({'refreshToken': refreshToken}),
          )
          .timeout(_timeout);

      if (signOuts != _signOuts) return await _afterSignOut(response); // signed out meanwhile (M2, M3)
      if (response.statusCode == 200) {
        await _sessionOpened(jsonDecode(response.body) as Map<String, dynamic>);
        return RefreshOutcome.ok;
      }
      if (response.statusCode == 401 || response.statusCode == 403) {
        return _refusalOf(_refusalCode(response)) ?? RefreshOutcome.invalid;
      }
      // 5xx / 429 / anything else: the server is unhappy, not the session.
      return RefreshOutcome.offline;
    } catch (e) {
      debugPrint('Token refresh failed (transient): $e');
      return RefreshOutcome.offline;
    }
  }

  Future<void> _sessionOpened(Map<String, dynamic> data) async {
    await _storeSession(data);
    _lastProfile = data;
    onTokensRefreshed?.call(data);
  }

  Future<void> _storeSession(Map<String, dynamic> data) async {
    _accessToken = data['accessToken'] as String;
    _ended = false;
    _lastEnd = null;
    await _tokens.setRefreshToken(data['refreshToken'] as String);
    final userId = data['userId'];
    if (userId is String) await _tokens.setUserId(userId);
    // An account that has an identity is never opened by a key: one this
    // phone kept from when the account had none (it got its identity on
    // another device, then the person signed in here) goes, both entries —
    // or a session closed on purpose later would be taken for that of an
    // invisible account (review of lot 5, C1).
    if (userId is String && data['kind'] == 'attached') {
      try {
        if ((await _keys.keysOnPhone()).any((k) => k.userId == userId)) await _keys.forgetAccount(userId);
      } catch (e) {
        debugPrint('Key of an attached account not removed now: ${e.runtimeType}');
      }
    }
  }

  /// The ending a refusal's code names (chantier 9), or null when it names
  /// none: a token that ran out, `invalid`, an older server's
  /// `session_expired`, no code at all.
  static RefreshOutcome? _refusalOf(String? code) => switch (code) {
        'account_deleted' => RefreshOutcome.accountDeleted,
        'password_changed' => RefreshOutcome.passwordChanged,
        'session_revoked' => RefreshOutcome.revoked,
        'identity_added' => RefreshOutcome.identityAdded,
        'joined' => RefreshOutcome.joined,
        'merged' => RefreshOutcome.merged,
        'purged' => RefreshOutcome.purged,
        'keys_merged' => RefreshOutcome.keysMerged,
        _ => null,
      };

  /// The `code` of a refusal (`account_deleted`, `password_changed`,
  /// `session_revoked`, `invalid`; an older server's `session_expired`), or null.
  static String? _refusalCode(http.Response response) {
    try {
      final body = jsonDecode(response.body);
      return body is Map && body['code'] is String ? body['code'] as String : null;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // The Android restore key (chantier 9, lot 6, case 89)
  // ---------------------------------------------------------------------------

  /// Whether this phone may hold a restore key (an Android, the lot on).
  bool get restoreKeySupported => _restoreKey.supported;

  /// One operation at a time on the phone's key, in the order asked: an
  /// erasure asked first never lands after the creation that followed it,
  /// which would leave the phone without the key the server believes it has.
  Future<void> _restoreKeyQueue = Future<void>.value();
  Future<T> _onRestoreKey<T>(Future<T> Function() run) {
    final done = _restoreKeyQueue.then((_) => run());
    _restoreKeyQueue = done.then((_) {}, onError: (_) {});
    return done;
  }

  /// How long a phone that said it cannot hold a key is left alone, and
  /// after how long a key made without the backup is made again.
  static const _restoreUnsupportedFor = Duration(days: 30);
  static const _restoreLocalFor = Duration(days: 7);

  /// How long a key the server refused — to keep, or to open by — is left
  /// alone: asked again the next day, the server may have been put right.
  static const _restoreRefusedFor = Duration(days: 1);

  bool _restoreKeyMaking = false;
  String? _restoreKeyFailedFor;

  Future<DateTime?> _restoreDate(String name) async => DateTime.tryParse(await _keys.restoreNote(name) ?? '');

  /// Makes the restore key of this phone's session when the server says it
  /// has none ([profile]: the answer that opened or renewed the session,
  /// `restoreKey: false`) — or has one that was made without the backup, a
  /// week ago or more. Only on the server's word: a session reopened by an
  /// account key, or by the restore key itself, has none and gets one here.
  /// An account without an identity gets one only where the lot gives it
  /// ([RestoreKey.forInvisible]). One creation at a time; one that fails is
  /// not tried again before the next launch; a phone that cannot is left
  /// alone for a month. Never thrown.
  Future<void> keepRestoreKey(Map<String, dynamic> profile) async {
    if (!_restoreKey.supported || _restoreKeyMaking) return;
    final has = profile['restoreKey'];
    final userId = profile['userId'];
    if (has is! bool || userId is! String || userId == _restoreKeyFailedFor) return;
    if (profile['kind'] != 'attached' && !(_restoreInvisible && profile['kind'] == 'invisible')) return;
    _restoreKeyMaking = true;
    try {
      final unsupported = await _restoreDate('unsupported');
      if (unsupported != null && _now().difference(unsupported) < _restoreUnsupportedFor) return;
      // A key the server refused to keep: not made again — the phone's key
      // replaced each time — at every launch.
      final rejected = await _restoreDate('rejected');
      if (rejected != null && _now().difference(rejected) < _restoreRefusedFor) return;
      if (has) {
        final local = await _restoreDate('local');
        if (local == null || _now().difference(local) < _restoreLocalFor) return;
      }
      var made = false;
      try {
        made = await _onRestoreKey(_makeRestoreKey);
      } catch (e) {
        debugPrint('Restore key not made: ${e.runtimeType}');
      }
      if (!made) _restoreKeyFailedFor = userId;
    } catch (e) {
      debugPrint('Restore key not looked at: ${e.runtimeType}');
    } finally {
      _restoreKeyMaking = false;
    }
  }

  /// The server's challenge, the phone's key, its public half sent back.
  /// True when the server kept it — or when the phone said it cannot hold
  /// one, which is noted and is no failure.
  Future<bool> _makeRestoreKey() async {
    final asked = await apiFetch('/api/auth/restore-key/options', method: 'POST', body: const {});
    if (asked.statusCode != 200) return false;
    final ({String response, bool cloud}) made;
    try {
      made = await _restoreKey.create(jsonEncode((jsonDecode(asked.body) as Map)['options']));
    } on RestoreKeyUnavailable {
      await _keys.setRestoreNote('unsupported', _now().toIso8601String());
      return true;
    }
    // With the session's refresh token: the server keeps a key only for a
    // phone that holds the session, never for an access token alone.
    final kept = await apiFetch('/api/auth/restore-key', method: 'POST', body: {'response': jsonDecode(made.response), 'refreshToken': ?await _tokens.getRefreshToken()});
    if (kept.statusCode != 200) {
      // A refusal, not a server that cannot answer now: asked again tomorrow.
      if (kept.statusCode != 429 && kept.statusCode < 500) await _keys.setRestoreNote('rejected', _now().toIso8601String());
      return false;
    }
    await _keys.setRestoreNote('rejected', null);
    // Made without the backup (no backup, or no screen lock that day): it
    // follows a direct transfer only — made again later, should that change.
    await _keys.setRestoreNote('local', made.cloud ? null : _now().toIso8601String());
    await _keys.setRestoreNote('unsupported', null);
    await _keys.setRestoreNote('tried', null); // a new key deserves a new try
    return true;
  }

  /// The request to open by the restore key that is under way: its number
  /// and the account key this phone drew, kept until a frank answer — asked
  /// again (an answer lost, the app killed), it is the same request, and
  /// the server replaces the session it had opened instead of leaving two.
  Future<({String requestId, String key})> _restorePending() async {
    try {
      final kept = jsonDecode(await _keys.restoreNote('pending') ?? 'null');
      if (kept is Map && kept['requestId'] is String && kept['key'] is String) return (requestId: kept['requestId'] as String, key: kept['key'] as String);
    } on FormatException {
      // Not what was written: a new request.
    }
    final random = Random.secure();
    final pending = (
      requestId: const Uuid().v4(),
      key: base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', ''),
    );
    await _keys.setRestoreNote('pending', jsonEncode({'requestId': pending.requestId, 'key': pending.key}));
    return pending;
  }

  /// How many times in a row the phone failed to read its key.
  Future<int> restoreFailures() async => int.tryParse(await _keys.restoreNote('failures') ?? '') ?? 0;

  /// Whether the phone's restore key may be asked for now: an Android, no
  /// key the server refused within the day (a refusal keeps the key on the
  /// phone: a setting of the server may be why, so it is asked again the
  /// next day, not at every launch and not never), and no sign-out still to
  /// be told to the server — the session the person left is closed first,
  /// never reopened by its own key.
  Future<bool> mayRestore() async {
    if (!_restoreKey.supported) return false;
    try {
      final refused = await _restoreDate('tried');
      if (refused != null && _now().difference(refused) < _restoreRefusedFor) return false;
      await closeLeftSessions();
      return (await _leftSessions()).isEmpty;
    } catch (e) {
      debugPrint('Restore key not asked for: ${e.runtimeType}');
      return false;
    }
  }

  Future<void> _restoreRefused() => _keys.setRestoreNote('tried', _now().toIso8601String());

  /// Asks the phone for its restore key and, when it holds one, the server
  /// to open by it (case 89). [holds]: the accounts whose copy or mark this
  /// phone has, the one it is open on first — an account without an
  /// identity is opened only there (principle 7); twenty at most, and none
  /// where the lot leaves such accounts out. The phone is asked first, with
  /// a challenge of its own and without the network: a phone that holds no
  /// key knows it at once, and the welcome screen of someone new never
  /// waits for the server. Never thrown; nothing is kept — see
  /// [RestoreVerdict.opened]. [accountKey]: the account key this phone drew
  /// and sent, to keep when the session is one of an account without an
  /// identity ([adoptRestored]).
  Future<({RestoreVerdict verdict, Map<String, dynamic>? data, String? accountKey})> restoreByKey({required List<String> holds}) async {
    const none = (verdict: RestoreVerdict.none, data: null, accountKey: null);
    const later = (verdict: RestoreVerdict.later, data: null, accountKey: null);
    const refused = (verdict: RestoreVerdict.refused, data: null, accountKey: null);
    if (!_restoreKey.supported) return none;
    try {
      // Is there a key at all? Only a frank « none » is one: a look that
      // fails goes on to the server's challenge. (No bound of its own: the
      // phone's calls are bounded where they are made, and the launch by
      // its own wait — how long this look takes on a real phone is on the
      // device tests' list.)
      final random = Random.secure();
      final look = {
        'challenge': base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', ''),
        'rpId': RestoreKey.rpId,
        'allowCredentials': const <String>[],
        'userVerification': 'discouraged',
      };
      try {
        if (await _onRestoreKey(() => _restoreKey.get(jsonEncode(look))) == null) return none;
      } on RestoreKeyUnavailable {
        return none;
      } on RestoreKeyFailure {
        // Asked again below, with the server's challenge.
      }

      final http.Response asked;
      try {
        asked = await _client
            .post(Uri.parse('$baseUrl/api/auth/restore/options'), headers: {'Content-Type': 'application/json', ..._clientHeaders}, body: '{}')
            .timeout(_timeout);
      } catch (e) {
        return later;
      }
      if (asked.statusCode == 404) {
        // The lot is switched off on the server (or the server is not the
        // release's yet): not asked at every launch, and a copy restored is
        // not held waiting for it.
        await _restoreRefused();
        return refused;
      }
      if (asked.statusCode != 200) return later;

      final String? signed;
      try {
        signed = await _onRestoreKey(() => _restoreKey.get(jsonEncode((jsonDecode(asked.body) as Map)['options'])));
      } on RestoreKeyUnavailable {
        return none;
      } on RestoreKeyFailure catch (e) {
        debugPrint('Restore key not read: $e');
        final failures = await restoreFailures() + 1;
        if (failures < 3) {
          await _keys.setRestoreNote('failures', '$failures');
          return (verdict: RestoreVerdict.failed, data: null, accountKey: null);
        }
        // Three in a row: as a key that opens nothing for now.
        await _keys.setRestoreNote('failures', null);
        await _restoreRefused();
        return refused;
      }
      await _keys.setRestoreNote('failures', null);
      if (signed == null) return none;

      final pending = await _restorePending();
      final http.Response response;
      try {
        response = await _client
            .post(
              Uri.parse('$baseUrl/api/auth/restore'),
              headers: {'Content-Type': 'application/json', ..._clientHeaders},
              body: jsonEncode({
                'response': jsonDecode(signed),
                'requestId': pending.requestId,
                if (_restoreInvisible) 'holds': holds.take(20).toList(),
                if (_restoreInvisible) 'key': pending.key,
              }),
            )
            .timeout(_timeout);
      } catch (e) {
        // The type only: the request carried a key.
        debugPrint('Restore not asked (transient): ${e.runtimeType}');
        return later;
      }
      if (response.statusCode == 200) {
        return (verdict: RestoreVerdict.opened, data: jsonDecode(response.body) as Map<String, dynamic>, accountKey: _restoreInvisible ? pending.key : null);
      }
      if (response.statusCode == 429 || response.statusCode >= 500) return later;
      // A frank refusal: the request is over, and the key is left alone for a day.
      await _keys.setRestoreNote('pending', null);
      await _restoreRefused();
      if (_refusalCode(response) != 'forgotten') return refused;
      // The session that made this key was closed: it opens nothing, ever —
      // unless the phone signed in meanwhile, and the key it holds now is
      // the one that session just made.
      if (_accessToken == null && await _tokens.getRefreshToken() == null) await _onRestoreKey(_restoreKey.clear);
      return none;
    } catch (e) {
      debugPrint('Restore by the key failed: ${e.runtimeType}');
      return later;
    }
  }

  /// Enters the session a restore key opened ([restoreByKey]). For an
  /// account without an identity, [accountKey] — the account key this phone
  /// drew, the one the server filed — is kept first and read back: a phone
  /// that cannot keep it does not go on (principle 4). Throws then; nothing
  /// is kept.
  Future<void> adoptRestored(Map<String, dynamic> data, {required String? accountKey}) async {
    final userId = data['userId'];
    if (data['kind'] == 'invisible' && userId is String) {
      if (accountKey == null) throw StateError('No account key was sent for this account');
      await _keys.setInvisibleKey(userId, accountKey);
      if (await _keys.invisibleKey(userId) != accountKey) throw StateError('The account key could not be kept on this phone');
      await _keys.markInvisibleCreated(userId);
    }
    await _storeSession(data);
    _lastProfile = data;
    await _keys.setRestoreNote('pending', null);
  }

  /// Closes a session this phone opened and does not enter, by its own
  /// refresh token — now, or when the network returns ([closeLeftSessions]).
  Future<void> closeSession(String refreshToken) async {
    try {
      final response = await _client
          .post(Uri.parse('$baseUrl/api/auth/logout'), headers: {'Content-Type': 'application/json', ..._clientHeaders}, body: jsonEncode({'refreshToken': refreshToken}))
          .timeout(_timeout);
      if (response.statusCode != 429 && response.statusCode < 500) return;
    } catch (e) {
      debugPrint('Session not closed now: ${e.runtimeType}');
    }
    try {
      await _leaveToClose(refreshToken);
    } catch (e) {
      debugPrint('Session to close not kept: ${e.runtimeType}');
    }
  }

  /// The sessions signed out while the server could not be told (their
  /// refresh tokens, at most five): closed by that token alone when the
  /// network returns. Until then the server had forgotten nothing — the
  /// restore key such a session made would still open the account (case
  /// 89: « me déconnecter » forgets it).
  Future<void> closeLeftSessions() => _closingLeft ??= _closeLeftSessions().whenComplete(() {
        _closingLeft = null;
      });

  Future<void>? _closingLeft;

  Future<void> _closeLeftSessions() async {
    try {
      // Never the session a code just opened, while the person is still on
      // the screen that follows it: it is closed if they leave, or if the
      // app is killed there — not under them.
      final held = _pending?['refreshToken'];
      final left = [for (final token in await _leftSessions()) if (token != held) token];
      if (left.isEmpty) return;
      final still = <String>[];
      for (final token in left) {
        try {
          final response = await _client
              .post(Uri.parse('$baseUrl/api/auth/logout'), headers: {'Content-Type': 'application/json', ..._clientHeaders}, body: jsonEncode({'refreshToken': token}))
              .timeout(_timeout);
          // Closed, or no longer known: done. A server that cannot answer now: later.
          if (response.statusCode == 429 || response.statusCode >= 500) still.add(token);
        } catch (e) {
          still.add(token);
        }
      }
      // Those closed go; what was added meanwhile is kept.
      await _editNotes(() async {
        for (final note in _closeNotes) {
          final now = [for (final token in await _leftIn(note)) if (!left.contains(token) || still.contains(token)) token];
          await _keys.setRestoreNote(note, now.isEmpty ? null : jsonEncode(now));
        }
      });
    } catch (e) {
      debugPrint('Sessions left open not closed now: ${e.runtimeType}');
    }
  }

  /// The two notes of sessions to close, five each at most: the sessions
  /// signed out (`close`), and the ones a code or a link opened that nobody
  /// entered yet (`close_code`) — apart, so that the second kind never
  /// pushes the first out (review of the out-of-lot batch, M6).
  static const _closeNotes = ['close', 'close_code'];

  Future<List<String>> _leftIn(String note) async {
    try {
      final raw = jsonDecode(await _keys.restoreNote(note) ?? '[]');
      return raw is List ? raw.whereType<String>().toList() : const [];
    } on FormatException {
      return const [];
    }
  }

  Future<List<String>> _leftSessions() async => [for (final note in _closeNotes) ...await _leftIn(note)];

  /// One edit of the notes at a time: two read-then-write edits at once
  /// would lose one of them (M6).
  Future<void> _editingNotes = Future<void>.value();
  Future<T> _editNotes<T>(Future<T> Function() edit) {
    final done = _editingNotes.then((_) => edit());
    _editingNotes = done.then((_) {}, onError: (_) {});
    return done;
  }

  /// Keeps [refreshToken] to close its session on the server later:
  /// [pending], a session a code opened that the app has not entered.
  Future<void> _leaveToClose(String refreshToken, {bool pending = false}) => _editNotes(() async {
        final note = pending ? 'close_code' : 'close';
        final left = [for (final token in await _leftIn(note)) if (token != refreshToken) token, refreshToken];
        await _keys.setRestoreNote(note, jsonEncode(left.length > 5 ? left.sublist(left.length - 5) : left));
      });

  /// The session of [refreshToken] is no longer to close: it was, or the
  /// app opened on it.
  Future<void> _noLongerToClose(String refreshToken) => _editNotes(() async {
        for (final note in _closeNotes) {
          final left = await _leftIn(note);
          if (!left.contains(refreshToken)) continue;
          final now = [for (final token in left) if (token != refreshToken) token];
          await _keys.setRestoreNote(note, now.isEmpty ? null : jsonEncode(now));
        }
      });

  /// The session is over. The refused token goes; the account id stays
  /// unless the account itself was deleted: it says whose copy the phone
  /// keeps for the reconnection. A deleted account's key goes with it.
  /// Once per session, however many requests learn it at the same time
  /// (review, minor 5); returns how it ended, null when it already had.
  Future<SessionEnd?> _endSession(SessionEnd end, {bool notify = true}) async {
    // This phone joining an account ends its own session: the join itself, no news.
    if (_joining && end == SessionEnd.joined) return null;
    // A join asked from this phone whose answer was lost: the session saying
    // `joined` is that join — asked again by the key (each time it is said,
    // until the network answers), never a session ended from elsewhere
    // (review of lot 3, I1).
    final ownJoin = onOwnJoin;
    if (notify && end == SessionEnd.joined && ownJoin != null) {
      final handled = await (_ownJoinInFlight ??= ownJoin().whenComplete(() => _ownJoinInFlight = null));
      if (handled) return null;
    }
    if (_ended) return null;
    _ended = true;
    _accessToken = null;
    _lastProfile = null;
    // The app learns the end whatever the keychain does: one that cannot be
    // read or written now (the phone is locked) leaves entries behind, never
    // a session ended that nobody was told of (review of lot 5, M12).
    String? userId;
    try {
      userId = await _tokens.getUserId();
      // Deleted from this phone, now or by a deletion whose answer was lost.
      if (end == SessionEnd.accountDeleted && (_deleting || (userId != null && await _keys.deletionAsked(userId)))) {
        end = SessionEnd.deletedHere;
      }
    } catch (e) {
      debugPrint('Session end: keychain not read: ${e.runtimeType}');
      if (end == SessionEnd.accountDeleted && _deleting) end = SessionEnd.deletedHere;
    }
    _lastEnd = end;
    // The server closed this session: its restore key opens nothing any
    // more, and goes from the phone too. Not for an end the server did not
    // decide (a token it no longer knows, an account key it refuses): that
    // session may still live there, and its key reopen the account.
    if (end != SessionEnd.reconnect && end != SessionEnd.notFound) unawaited(_onRestoreKey(_restoreKey.clear));
    try {
      await _tokens.deleteRefreshToken();
      if (!end.keepsCopy) {
        if (userId != null) await _keys.forgetAccount(userId);
        await _tokens.deleteUserId();
      }
    } catch (e) {
      debugPrint('Session end: keychain not written: ${e.runtimeType}');
    }
    if (notify) onSessionEnded?.call(end);
    return end;
  }

  bool _ended = false;
  SessionEnd? _lastEnd;

  /// The phone's own join, its answer lost (lot 3): true when the phone
  /// landed on the account joined, or will once the network answers.
  Future<bool> Function()? onOwnJoin;
  Future<bool>? _ownJoinInFlight;

  // ---------------------------------------------------------------------------
  // Auth endpoints
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> _authPost(String path, Map<String, dynamic> body, {Set<int> ok = const {200}}) async {
    final response = await _client
        .post(
          Uri.parse('$baseUrl$path'),
          headers: {'Content-Type': 'application/json', ..._clientHeaders},
          body: jsonEncode(body),
        )
        .timeout(_timeout);
    if (!ok.contains(response.statusCode)) throw ApiException.of(response);
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  // ---------------------------------------------------------------------------
  // Keys found on the phone (chantier 9, lot 5, case 80)
  // ---------------------------------------------------------------------------

  /// What each key is worth, in the order given (`POST /api/auth/keys/peek`)
  /// — nothing is opened. Null when the server could not be asked.
  Future<List<Map<String, dynamic>>?> peekKeys(List<KeyEntry> keys) async {
    if (keys.isEmpty) return const [];
    try {
      final data = await _authPost('/api/auth/keys/peek', {'keys': [for (final k in keys) {'id': k.userId, 'key': k.key}]});
      final answers = data['keys'];
      if (answers is! List || answers.length != keys.length) return null;
      return [for (final a in answers) Map<String, dynamic>.from(a as Map)];
    } catch (e) {
      // The type only: the request carried keys.
      debugPrint('Keys not looked at (transient): ${e.runtimeType}');
      return null;
    }
  }

  /// « Les retrouver ici »: opens the account of a key found on the phone
  /// and keeps the session. [found]: where the key was (`device`, `synced`),
  /// for the measure. The data's `userId` is the account opened — the one
  /// that stays when the key's own was joined by the key into another.
  Future<Map<String, dynamic>> openFound({required String id, required String key, required String found}) async {
    final data = await _authPost('/api/auth/key', {'id': id, 'key': key, 'found': found, ...await _previousSession()});
    await _storeSession(data);
    _lastProfile = data;
    return data;
  }

  // ---------------------------------------------------------------------------
  // The e-mail by code (chantier 9, lot 2)
  // ---------------------------------------------------------------------------

  /// Sends a code to [email]: the same answer whether it has an account or not.
  Future<void> requestEmailCode(String email) => _authPost('/api/auth/email/code', {'email': email});

  /// Opens the account of [email] with its [code], or creates it; keeps the
  /// session. [requestId] is the same for every retry of one code screen
  /// (a lost answer gets the same answer, case 22). The data says whether
  /// the account was `created` and whether to say it has a password too
  /// (`passwordNotice`, case 70).
  Future<Map<String, dynamic>> verifyEmailCode({required String email, required String code, required String requestId}) async {
    final data = await _authPost(
      '/api/auth/email/verify',
      {'email': email, 'code': code, 'requestId': requestId},
      ok: const {200, 201},
    );
    await _holdPending(data);
    return data;
  }

  /// A session a code opened, held in memory only until the app opens on it
  /// ([commitPending]): killed or left before, the phone keeps nothing of
  /// it but its token, to close it on the server.
  Map<String, dynamic>? _pending;

  /// Holds the session a code (or a link by code) opened. To close on the
  /// server unless the app opens on it: noted at once, so that an app killed
  /// on the next screen does not leave a session open there for eighteen
  /// months ([closeLeftSessions] at the next launch).
  Future<void> _holdPending(Map<String, dynamic> data) async {
    _pending = data;
    _accessToken = data['accessToken'] as String;
    _ended = false;
    _lastEnd = null;
    final token = data['refreshToken'];
    if (token is String) {
      try {
        await _leaveToClose(token, pending: true);
      } catch (e) {
        debugPrint('Pending session not noted: ${e.runtimeType}');
      }
    }
  }

  /// The app opens on the session a code opened: it is kept on the phone.
  Future<void> commitPending() async {
    final data = _pending;
    if (data == null) return;
    // No longer to close — first: should the app die between the two, the
    // session is left open on the server, never closed under a phone that
    // kept it. A note that cannot be removed now (the keychain refuses) is
    // not entered: it would be closed under the phone at the next launch —
    // the person tries again, the session still held (review, M5).
    final token = data['refreshToken'];
    if (token is String) await _noLongerToClose(token);
    _pending = null;
    await _sessionOpened(data);
  }

  /// The person left before the app opened: the session is closed on the
  /// server and forgotten here.
  Future<void> abandonPending() async {
    final data = _pending;
    if (data == null) return;
    _pending = null;
    _accessToken = null;
    _lastProfile = null;
    final refresh = data['refreshToken'];
    if (refresh is! String) return;
    try {
      // By its refresh token alone, as [closeLeftSessions] closes one: its
      // access token lives 15 minutes, and a person may stay longer on the
      // screen that follows the code (review, I3).
      final response = await _client
          .post(Uri.parse('$baseUrl/api/auth/logout'), headers: {'Content-Type': 'application/json', ..._clientHeaders}, body: jsonEncode({'refreshToken': refresh}))
          .timeout(_timeout);
      // Told (closed, or no longer known): nothing left to close. Otherwise its
      // token stays noted, and the server is told when the network returns.
      if (response.statusCode != 429 && response.statusCode < 500) await _noLongerToClose(refresh);
    } catch (e) {
      debugPrint('Abandoned session not closed now: ${e.runtimeType}');
    }
  }

  /// Proves the account's address for this session with a code sent to it.
  Future<void> proveWithCode(String code) => _signedPost('/api/auth/proof', {'code': code});

  /// Adds, changes or removes ([password] null) the password, after a
  /// recent proof by code (case 75). Returns the profile.
  Future<Map<String, dynamic>> setPassword(String? password) => _signedPost('/api/auth/password', {'password': password});

  /// A request of the session whose refusal is the caller's to say.
  Future<Map<String, dynamic>> _signedPost(String path, Map<String, dynamic> body) async {
    final response = await apiFetch(path, method: 'POST', body: body);
    if (response.statusCode != 200) throw ApiException.of(response);
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Asks the server to check the account's purchases with RevenueCat
  /// (chantier 9, lot 4): [path] `purchase`, `restore` or `arrival`. The
  /// answer says `checked` (false: RevenueCat could not be asked, or the
  /// budget is spent — the phone asks again later), `premium`, `found`,
  /// `ended`, `double`, `takeBack`, `offer`. No network: throws, like any request.
  Future<Map<String, dynamic>> verifyPurchase(String path) async {
    final response = await apiFetch('/api/purchase/verify', method: 'POST', body: {'path': path});
    if (response.statusCode == 429) return {'checked': false};
    if (response.statusCode != 200) throw ApiException.of(response);
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// The offer to take trackers back by the purchase (cases 37 to 39).
  Future<Map<String, dynamic>> purchaseOffer() async {
    final response = await apiFetch('/api/purchase/offer');
    if (response.statusCode != 200) throw ApiException.of(response);
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// « Reprendre mes trackers » (case 38): how many were copied.
  Future<int> takeBackTrackers(String requestId) async {
    final data = await _signedPost('/api/purchase/take-back', {'requestId': requestId});
    return (data['taken'] as num?)?.toInt() ?? 0;
  }

  Future<void> declineOffer() => _signedPost('/api/purchase/offer/decline', const {});

  Future<void> offerMovedSeen() => _signedPost('/api/purchase/offer/moved/seen', const {});

  /// « Reprendre mon Premium » (case 44): `{ok: true, premium}`, or
  /// `{ok: false, code: 'fallback', store}` when RevenueCat could not move it
  /// (the app says how to restore it), `{ok: false, code: 'not_yours'}` for
  /// an account that did not buy it.
  Future<Map<String, dynamic>> takeBackPremium() async {
    final response = await apiFetch('/api/purchase/take-back-premium', method: 'POST', body: const {});
    if (response.statusCode == 403) return {'ok': false, 'code': 'not_yours'};
    if (response.statusCode != 200) throw ApiException.of(response);
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Returns the session payload (`accessToken`, `refreshToken`, `userId`, profile).
  Future<Map<String, dynamic>> login(String email, String password) async {
    final data = await _authPost('/api/auth/login', {'email': email, 'password': password});
    await _storeSession(data);
    _lastProfile = data;
    return data;
  }

  /// Signs out on the server, then on the phone whatever the server said:
  /// never thrown, offline included. An invisible account's key is
  /// forgotten with it — and one the server never had asks nothing of it
  /// (review, minor 2).
  Future<void> logout() async {
    _signOuts++;
    String? userId;
    // The session's token, when the server could not be told now: it is
    // told later ([closeLeftSessions], lot 6).
    String? left;
    try {
      userId = await _tokens.getUserId();
      if (!await deletesOnPhoneOnly()) {
        final token = await _tokens.getRefreshToken();
        try {
          final response = await apiFetch('/api/auth/logout', method: 'POST');
          if (response.statusCode == 429 || response.statusCode >= 500) left = token;
        } catch (e) {
          left = token;
          debugPrint('Logout request failed: ${e.runtimeType}');
        }
      }
    } catch (e) {
      debugPrint('Logout request failed: ${e.runtimeType}');
    }
    _accessToken = null;
    _lastProfile = null;
    // Each on its own: a keychain that cannot be read or written now (the
    // phone is locked) leaves the rest done (review of lot 5, M12).
    for (final step in <Future<void> Function()>[
      () async {
        final token = left;
        if (token != null) await _leaveToClose(token);
      },
      _tokens.deleteRefreshToken,
      () async {
        final id = userId;
        if (id != null && await _keys.invisibleKey(id) != null) await _keys.forgetAccount(id);
      },
      _tokens.deleteUserId,
      // The restore key goes from the phone (case 89), whatever the server
      // heard — last: a phone that is slow to erase it never keeps the
      // person signed in meanwhile.
      () => _onRestoreKey(_restoreKey.clear),
    ]) {
      try {
        await step();
      } catch (e) {
        debugPrint('Logout: not removed from the phone now: ${e.runtimeType}');
      }
    }
  }

  /// Attempts to restore a previous session by refreshing the token pair,
  /// or, for an invisible account, by its key (which creates the account
  /// on the server the first time, case 5).
  Future<RestoreResult> tryRestoreSession() async {
    final outcome = await _renew();
    // The caller reads the outcome itself: the tokens are settled here, the
    // callback is not fired.
    final end = outcome.end;
    final ended = end == null ? null : await _endSession(end, notify: false) ?? _lastEnd;
    return RestoreResult(outcome, outcome == RefreshOutcome.ok ? _lastProfile : null, end: ended);
  }

  Future<Map<String, dynamic>> oauthSignIn({
    required String provider,
    required String identityToken,
  }) async {
    // `link`: this app can link an identity to the account of its address
    // by a code; on such an address the server answers 409 `email_taken`,
    // the code already sent (case 24).
    final data = await _authPost(
      '/api/auth/oauth',
      {'provider': provider, 'identityToken': identityToken, 'link': true},
      ok: const {200, 201},
    );
    await _storeSession(data);
    _lastProfile = data;
    return data;
  }

  /// Links Apple or Google to the account of its address with the code sent
  /// there (case 24); keeps the session. The data says `passwordNotice`.
  Future<Map<String, dynamic>> linkProvider({required String provider, required String identityToken, required String code}) async {
    final data = await _authPost('/api/auth/oauth/link', {'provider': provider, 'identityToken': identityToken, 'code': code});
    await _holdPending(data);
    return data;
  }

  /// Proves the account for this session by its password, or by a new
  /// sign-in with Apple or Google (case 77).
  Future<void> proveWithPassword(String password) => _signedPost('/api/auth/proof', {'password': password});
  Future<void> proveWithProvider(String provider, String identityToken) =>
      _signedPost('/api/auth/proof', {'provider': provider, 'identityToken': identityToken});

  /// Gives the account [newEmail], proved by [newCode], after a proof of the
  /// account (case 77). Returns the profile.
  Future<Map<String, dynamic>> changeEmail(String newEmail, String newCode, {String? requestId}) =>
      _signedPost('/api/auth/email/change', {'newEmail': newEmail, 'newCode': newCode, 'requestId': ?requestId});

  /// « Réunir » (case 77): the account at the new address joins this one,
  /// its address becoming this one's. Returns the profile, with `added`.
  Future<Map<String, dynamic>> merge(String token, {required String requestId}) =>
      _signedPost('/api/auth/merge', {'token': token, 'requestId': requestId});

  /// Claims the invitation of [threshold] coloured days (case 11): true when
  /// this call claimed it — it shows then, and never again anywhere.
  Future<bool> claimInvitation(int threshold) async => (await _signedPost('/api/auth/invitation', {'threshold': threshold}))['claimed'] == true;

  /// Claims the Premium pop-up [trigger] (chantier 6): `claimed`, and the
  /// account's `upsell` block as it is now.
  Future<Map<String, dynamic>> claimUpsell(String trigger) => _signedPost('/api/auth/upsell', {'trigger': trigger});

  /// What the person did with the pop-up [trigger]: the button ([tapped]) or
  /// not. Returns the account's `upsell` block.
  Future<Map<String, dynamic>> answerUpsell(String trigger, bool tapped) => _signedPost('/api/auth/upsell/answer', {'trigger': trigger, 'tapped': tapped});

  // --- An identity for an invisible account (chantier 9, lot 3) --------------

  /// Proves an identity from this invisible account (cases 14 to 17, 24): a
  /// code to [email], or Apple or Google ([provider] and [identityToken],
  /// with [code] when its address already has an account). The same
  /// [requestId] for a retry of the same proof. Says whether the identity
  /// has an account, with a token for attaching or joining.
  Future<Map<String, dynamic>> proveIdentity({String? email, String? code, String? provider, String? identityToken, required String requestId}) async {
    final body = <String, dynamic>{
      'email': ?email,
      'code': ?code,
      'provider': ?provider,
      'identityToken': ?identityToken,
      'requestId': requestId,
    };
    // Case 6: an account whose creation the server refused (too many from
    // this network) is born with its proof, by its id and key — the proof
    // is the check against robots — then opens its session by its key.
    if (await deletesOnPhoneOnly() && await _renew() != RefreshOutcome.ok) {
      final userId = (await _tokens.getUserId())!;
      final key = (await _keys.invisibleKey(userId))!;
      final response = await _client
          .post(
            Uri.parse('$baseUrl/api/auth/identity/prove'),
            headers: {'Content-Type': 'application/json', ..._clientHeaders},
            body: jsonEncode({...body, 'id': userId, 'key': key}),
          )
          .timeout(_timeout);
      if (response.statusCode != 200) throw ApiException.of(response);
      await _keys.markInvisibleCreated(userId);
      await _openWithKey();
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    return _signedPost('/api/auth/identity/prove', body);
  }

  /// Gives the proved identity to this invisible account (case 14). Returns the profile.
  Future<Map<String, dynamic>> attachIdentity(String token) => _signedPost('/api/auth/attach', {'token': token});

  /// « Ce n'est pas moi qui l'ai créé » (case 70) on the account a proof leads to.
  Future<void> disownIdentity(String token) => _signedPost('/api/auth/identity/disown', {'token': token});

  /// « Ce compte existe déjà » (cases 15, 16, 77): what each side holds and
  /// what joining will do. Changes nothing.
  /// [copy]: this phone's account is a copy returning to its original, and
  /// replays its trackers itself (lot 5): the summary says `replayed` when
  /// the account the proof leads to is that original.
  Future<Map<String, dynamic>> joinPreview(String token, {bool copy = false}) =>
      _signedPost('/api/auth/join/preview', {'token': token, if (copy) 'copy': true});

  /// « Ce compte existe déjà », by a key found on the phone (cases 81, 82).
  Future<Map<String, dynamic>> keysPreview({required String id, required String key, bool copy = false}) =>
      _signedPost('/api/auth/keys/preview', {'id': id, 'key': key, if (copy) 'copy': true});

  /// This phone's invisible account goes into the one whose key it holds
  /// ([intoId], [intoKey]); the phone gets a session there, stored. Proved
  /// by both keys, without a session: the same request again ([requestId])
  /// after a lost answer gets the same answer. While it is asked, the
  /// phone's own session ending `keys_merged` is this very join.
  Future<Map<String, dynamic>> keysJoin({required String intoId, required String intoKey, required String requestId, bool copy = false}) async {
    // From its very first step: the live channel may say `keys_merged`
    // before the answer comes.
    _keysJoining = true;
    try {
      final userId = await _tokens.getUserId();
      final key = userId == null ? null : await _keys.invisibleKey(userId);
      if (userId == null || key == null) throw StateError('No invisible account on this phone');
      final data = await _authPost('/api/auth/keys/join', {
        'from': {'id': userId, 'key': key},
        'into': {'id': intoId, 'key': intoKey},
        'requestId': requestId,
        if (copy) 'copy': true,
      });
      _accountEpoch++;
      await _storeSession(data);
      _lastProfile = data;
      return data;
    } finally {
      _keysJoining = false;
    }
  }

  bool _keysJoining = false;

  /// A join by the key asked from this phone whose answer was lost: the
  /// session saying `keys_merged` is that join — asked again, with the same
  /// number. True when handled (landed, or still waiting for the network).
  Future<bool> Function()? onOwnKeysJoin;

  /// Of [ids] (the copies other accounts left on this phone), those absorbed
  /// into this session's account (H25): their queues go to it.
  Future<List<String>> absorbedAmong(Iterable<String> ids) async {
    final data = await _signedPost('/api/auth/absorbed', {'ids': ids.toList()});
    return [for (final id in (data['ids'] as List? ?? const [])) id as String];
  }

  bool _joining = false;

  /// « Continuer » (case 18): this phone's invisible account joins the
  /// account [token] proves; the phone gets a session there, stored, and
  /// the answer says how many trackers were added. The join ends this
  /// phone's own session (`joined`), which is no news while it runs. Asked
  /// again with the same [requestId] after an answer lost (case 22), its
  /// session is gone: it proves itself by the account's id and key.
  Future<Map<String, dynamic>> join({required String token, required String requestId, bool copy = false}) async {
    final userId = await _tokens.getUserId();
    final key = userId == null ? null : await _keys.invisibleKey(userId);
    if (userId == null || key == null) throw StateError('No invisible account on this phone');
    _joining = true;
    try {
      var response = await apiFetch('/api/auth/join', method: 'POST', body: {'token': token, 'requestId': requestId, 'key': key, if (copy) 'copy': true});
      if (response.statusCode == 401) response = await _joinByKey(userId, key, requestId);
      return await _joined(response);
    } finally {
      _joining = false;
    }
  }

  /// The same join after a launch (its answer never came): by the key alone.
  Future<Map<String, dynamic>> rejoin({required String userId, required String requestId}) async {
    final key = await _keys.invisibleKey(userId);
    if (key == null) throw StateError('No key for this account');
    return _joined(await _joinByKey(userId, key, requestId));
  }

  Future<http.Response> _joinByKey(String userId, String key, String requestId) => _client
      .post(
        Uri.parse('$baseUrl/api/auth/join'),
        headers: {'Content-Type': 'application/json', ..._clientHeaders},
        body: jsonEncode({'id': userId, 'requestId': requestId, 'key': key}),
      )
      .timeout(_timeout);

  Future<Map<String, dynamic>> _joined(http.Response response) async {
    if (response.statusCode != 200) throw ApiException.of(response);
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    await _storeSession(data);
    _lastProfile = data;
    return data;
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  String _errorMessage(http.Response response) {
    try {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return (data['message'] ?? data['error'] ?? response.body) as String;
    } catch (_) {
      return response.body;
    }
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String message;

  /// The refusal's code (`wrong_code`, `too_many_codes`, …) and its fields
  /// (`retryAfter`, `missing`, `maskedEmail`, …): the app says it in its
  /// own words, never with the server's text.
  final String? code;
  final Map<String, dynamic> data;

  const ApiException(this.statusCode, this.message, {this.code, this.data = const {}});

  factory ApiException.of(http.Response response) {
    Map<String, dynamic> data = const {};
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic>) data = body;
    } catch (_) {}
    final message = (data['message'] ?? data['error'] ?? response.body).toString();
    return ApiException(response.statusCode, message, code: data['code'] as String?, data: data);
  }

  @override
  String toString() => 'ApiException($statusCode): $message';
}
