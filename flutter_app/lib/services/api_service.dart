import 'dart:async';
import 'dart:io' show Platform;
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'key_store.dart';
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
  /// the app (30 days without a point, cases 61 and 62, lot 4): the copy is
  /// kept, hidden — its return to the server is lot 5 — never erased as for
  /// a deletion.
  purged;

  /// Whether the phone keeps the account's copy for the reconnection:
  /// every end but a deletion (H25).
  bool get keepsCopy => this != SessionEnd.accountDeleted && this != SessionEnd.deletedHere;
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
  ApiService.custom({http.Client? client, TokenStore? tokens, KeyStore? keys})
      : _client = client ?? http.Client(),
        _tokens = tokens ?? StorageService(),
        _keys = keys ?? (tokens == null ? StorageService() : const NoKeys());

  /// One client for the whole app. The top-level `http.get()` helpers create
  /// and close a client per call, which costs a TCP + TLS handshake on every
  /// request; a shared client keeps connections alive and reuses them.
  final http.Client _client;
  final TokenStore _tokens;
  final KeyStore _keys;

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
    final outcome = await _renew(refused: refused);
    switch (outcome) {
      case RefreshOutcome.ok:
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
        await _endSession(outcome.end!);
        return response;
    }
  }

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
      // Erased by the server (lot 4): the key opens nothing any more either.
      case RefreshOutcome.purged:
        return outcome;
      case RefreshOutcome.invalid:
      case RefreshOutcome.passwordChanged:
      case RefreshOutcome.revoked:
        // Refused, lost or absent: an invisible account reopens its session
        // with its key, unseen (chantier 9, principle 4).
        return await _openWithKey() ?? outcome;
    }
  }

  /// Opens the session of this phone's invisible account with its key:
  /// `/api/auth/invisible` until the server has the account (the account is
  /// born at the first network, case 5), `/api/auth/key` after. Null when the
  /// phone holds no key for its account. A failure on the way (no network,
  /// 429, 5xx, an account the server does not have) is [RefreshOutcome.offline]:
  /// the phone keeps its copy, stays in, and tries again later.
  Future<RefreshOutcome?> _openWithKey() async {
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
            body: jsonEncode({'id': userId, 'key': key}),
          )
          .timeout(_timeout);
      if (response.statusCode == 200 || response.statusCode == 201) {
        if (!created) await _keys.markInvisibleCreated(userId);
        await _sessionOpened(jsonDecode(response.body) as Map<String, dynamic>);
        return RefreshOutcome.ok;
      }
      final code = _refusalCode(response);
      if (code == 'account_deleted') return RefreshOutcome.accountDeleted;
      // An identity given elsewhere, or the account absorbed: the key is spent (lot 3).
      final spent = _refusalOf(code);
      if (spent == RefreshOutcome.identityAdded || spent == RefreshOutcome.joined || spent == RefreshOutcome.merged || spent == RefreshOutcome.purged) return spent!;
      debugPrint('Key session not opened (${response.statusCode} $code): kept for later');
      return RefreshOutcome.offline;
    } catch (e) {
      // The type only: the request carried the key.
      debugPrint('Key session failed (transient): ${e.runtimeType}');
      return RefreshOutcome.offline;
    }
  }

  Future<RefreshOutcome> _doRefresh() async {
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
    final userId = await _tokens.getUserId();
    // Deleted from this phone, now or by a deletion whose answer was lost.
    if (end == SessionEnd.accountDeleted && (_deleting || (userId != null && await _keys.deletionAsked(userId)))) {
      end = SessionEnd.deletedHere;
    }
    _lastEnd = end;
    await _tokens.deleteRefreshToken();
    if (!end.keepsCopy) {
      if (userId != null) await _keys.forgetAccount(userId);
      await _tokens.deleteUserId();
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
    _holdPending(data);
    return data;
  }

  /// A session a code opened, held in memory only until the app opens on it
  /// ([commitPending]): killed or left before, the phone keeps nothing of it.
  Map<String, dynamic>? _pending;

  void _holdPending(Map<String, dynamic> data) {
    _pending = data;
    _accessToken = data['accessToken'] as String;
    _ended = false;
    _lastEnd = null;
  }

  /// The app opens on the session a code opened: it is kept on the phone.
  Future<void> commitPending() async {
    final data = _pending;
    if (data == null) return;
    _pending = null;
    await _sessionOpened(data);
  }

  /// The person left before the app opened: the session is closed on the
  /// server and forgotten here.
  Future<void> abandonPending() async {
    if (_pending == null) return;
    _pending = null;
    final token = _accessToken;
    _accessToken = null;
    _lastProfile = null;
    if (token == null) return;
    try {
      await _client
          .post(Uri.parse('$baseUrl/api/auth/logout'), headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token', ..._clientHeaders})
          .timeout(_timeout);
    } catch (e) {
      debugPrint('Abandoned session not closed: ${e.runtimeType}');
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
    final userId = await _tokens.getUserId();
    try {
      if (!await deletesOnPhoneOnly()) await apiFetch('/api/auth/logout', method: 'POST');
    } catch (e) {
      debugPrint('Logout request failed: ${e.runtimeType}');
    } finally {
      _accessToken = null;
      _lastProfile = null;
      await _tokens.deleteRefreshToken();
      if (userId != null && await _keys.invisibleKey(userId) != null) await _keys.forgetAccount(userId);
      await _tokens.deleteUserId();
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
    _holdPending(data);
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
  Future<Map<String, dynamic>> joinPreview(String token) => _signedPost('/api/auth/join/preview', {'token': token});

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
  Future<Map<String, dynamic>> join({required String token, required String requestId}) async {
    final userId = await _tokens.getUserId();
    final key = userId == null ? null : await _keys.invisibleKey(userId);
    if (userId == null || key == null) throw StateError('No invisible account on this phone');
    _joining = true;
    try {
      var response = await apiFetch('/api/auth/join', method: 'POST', body: {'token': token, 'requestId': requestId, 'key': key});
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
