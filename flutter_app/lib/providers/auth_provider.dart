import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../services/api_service.dart';
import '../services/storage_service.dart';
import '../services/ws_service.dart';

class AuthProvider extends ChangeNotifier {
  static const _vipKey = 'is_vip';

  final ApiService _api;
  final WsService _ws;
  final StorageService _storage;
  late final RemoveListener _stopListening;

  bool _isLoading = true;
  bool _isAuthenticated = false;
  // Session restored from storage without a network confirmation (airplane
  // mode at launch). Cleared by the first successful token refresh.
  bool _isOffline = false;
  String? _email;
  String? _userId;
  bool _isVip = false;
  String? _kind;
  List<String> _methods = const [];
  // Why the last session ended without the user asking (null otherwise):
  // [SessionEnd.reconnect] keeps the account's copy for its reconnection.
  SessionEnd? _sessionEnded;

  // Server-synced settings (populated on login / restore / refresh)
  Map<String, dynamic>? _serverSettings;

  bool get isLoading => _isLoading;
  bool get isAuthenticated => _isAuthenticated;
  bool get isOffline => _isOffline;
  String? get email => _email;
  String? get userId => _userId;
  bool get isVip => _isVip;
  SessionEnd? get sessionEnded => _sessionEnded;

  /// What the account is, as the server says it (chantier 9, principle 5):
  /// `invisible` (no identity yet) or `attached`; null until the server has
  /// answered in this launch. The app never guesses it.
  String? get kind => _kind;

  /// The identities of an attached account (`email`, `password`, `apple`,
  /// `google`), as the server says them.
  List<String> get methods => _methods;

  /// Which settings form shows (case 10): the server's word; until it has
  /// answered in this launch, an account whose key is on this phone is
  /// invisible (keys go when an identity is attached), any other attached.
  bool get isInvisible => _kind == null ? _hasKey : _kind == 'invisible';
  bool _hasKey = false;

  /// « Supprimer mes données » / « Supprimer mon compte et mes données »
  /// (cases 65 and 66): true when the account is gone, and the session has
  /// ended as [SessionEnd.deletedHere]; false when the server did not do it,
  /// and nothing changed. The live channel is closed first: the server's
  /// « session ended » for this deletion is no news.
  Future<bool> deleteAccount() async {
    _ws.disconnect();
    final gone = await _api.deleteAccount();
    if (!gone && _isAuthenticated) _ws.ensureConnected();
    return gone;
  }

  /// An account born here that the server does not have yet: deleting it
  /// needs no network (review, minor 3).
  Future<bool> deletesOnPhoneOnly() => _api.deletesOnPhoneOnly();

  /// « Déconnecter mes autres appareils » (case 52): how many were closed.
  Future<int> closeOtherSessions() => _api.closeOtherSessions();

  /// The account was just made on this phone by « Continuer sans compte »:
  /// the server has nothing of it, its copy starts whole and empty (case 5).
  bool get isNewAccount => _isNewAccount;
  bool _isNewAccount = false;

  /// The account whose session the server ended (null otherwise): a deleted
  /// account's copy is erased from the phone even when no session had
  /// started yet (review, minor 1).
  String? get endedUserId => _endedUserId;
  String? _endedUserId;

  /// Whether a launch shows the app at once: only on a session still held —
  /// an account id and its renewal token, or the key of an invisible account
  /// (which opens its session, even before the server has it, case 5). A
  /// session the server closed keeps the account id (for the reconnection,
  /// H25) but not the token.
  static bool landsAtOnce({required String? storedUserId, required String? refreshToken, bool hasKey = false}) =>
      storedUserId != null && (refreshToken != null || hasKey);
  Map<String, dynamic>? get serverSettings => _serverSettings;

  AuthProvider() : this.custom(api: ApiService(), ws: WsService(), storage: StorageService());

  /// The seam for tests: a fake server, live channel and secure storage.
  AuthProvider.custom({required ApiService api, required WsService ws, required StorageService storage})
      : _api = api,
        _ws = ws,
        _storage = storage {
    _api.onSessionEnded = _onSessionEnded;
    _api.onTokensRefreshed = _onTokensRefreshed;
    _api.onOwnJoin = _ownJoin;
    _stopListening = _ws.addListener(_onLiveMessage);
    tryRestoreSession();
  }

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  Future<void> login(String email, String password) async {
    final data = await _api.login(email, password);
    await _applySession(data);
  }

  // --- The e-mail by code (chantier 9, lot 2) -------------------------------

  /// Sends a code to [email] (the same answer whether it has an account).
  Future<void> requestCode(String email) => _api.requestEmailCode(email);

  /// Checks [code]: the session is kept, but the app opens only at [enter],
  /// once what the code found was told (case 70).
  Future<CodeSignIn> verifyCode({required String email, required String code, required String requestId}) async =>
      CodeSignIn(await _api.verifyEmailCode(email: email, code: code, requestId: requestId));

  /// Opens the app on the session a code opened: only now is it kept on
  /// the phone (review of lot 2, M8).
  Future<void> enter(CodeSignIn signIn) async {
    await _api.commitPending();
    await _applySession(signIn.profile);
  }

  /// The person left before the app opened: that session goes.
  Future<void> abandonCode() => _api.abandonPending();

  /// Links Apple or Google to the account of its address, with the code sent
  /// there (case 24): the app opens at [enter], once told what it found.
  Future<CodeSignIn> linkProvider({required String provider, required String identityToken, required String code}) async =>
      CodeSignIn(await _api.linkProvider(provider: provider, identityToken: identityToken, code: code));

  /// Proofs of the account for this session (cases 75 and 77).
  Future<void> proveWithCode(String code) => _api.proveWithCode(code);
  Future<void> proveWithPassword(String password) => _api.proveWithPassword(password);
  Future<void> proveWithProvider(String provider, String identityToken) => _api.proveWithProvider(provider, identityToken);

  /// Changes the account's address (case 77), after a proof of the account.
  /// True when an empty account had that address and was replaced. An
  /// account with data there: [ApiException] `account_exists`, with the
  /// token of « Ce compte existe déjà » and « Réunir ». The same
  /// [requestId] for every try of one code (a lost answer gets the same).
  Future<bool> changeEmail(String newEmail, String newCode, {String? requestId}) async {
    final profile = await _api.changeEmail(newEmail, newCode, requestId: requestId);
    _applyProfile(profile);
    notifyListeners();
    return profile['replaced'] == true;
  }

  /// « Réunir » (case 77): how many trackers joined this account, and what
  /// it did with a purchase (lot 4: the one too many, case 26; whether
  /// RevenueCat followed).
  Future<JoinLanding> merge(String token, {required String requestId}) async {
    final profile = await _api.merge(token, requestId: requestId);
    _applyProfile(profile);
    notifyListeners();
    return JoinLanding(
      added: (profile['added'] as num?)?.toInt() ?? 0,
      purchaseFollowed: profile['purchaseFollowed'] != false,
      double: profile['double'] is Map ? Map<String, dynamic>.from(profile['double'] as Map) : null,
    );
  }

  /// The highest invitation threshold already shown, as the server said it.
  int get invitationsShown => _invitationsShown;
  int _invitationsShown = 0;

  /// Claims the invitation of [threshold] (case 11): true when it is this
  /// phone's to show; false when shown already, or offline (next opening).
  Future<bool> claimInvitation(int threshold) async {
    try {
      final claimed = await _api.claimInvitation(threshold);
      if (claimed) _invitationsShown = threshold;
      return claimed;
    } catch (e) {
      debugPrint('AuthProvider: invitation not claimed now: ${e.runtimeType}');
      return false;
    }
  }

  // --- An identity for an invisible account (chantier 9, lot 3) --------------

  /// Proves an identity from this invisible account: nothing changes yet,
  /// on either account (case 21).
  Future<IdentityProof> proveIdentity({String? email, String? code, String? provider, String? identityToken, required String requestId}) async =>
      IdentityProof(await _api.proveIdentity(email: email, code: code, provider: provider, identityToken: identityToken, requestId: requestId));

  /// « Créer mon compte » (case 14): the same account, now attached. Its key
  /// leaves the phone once the server has confirmed: an identity opens it now.
  Future<void> attach(String token) async {
    final profile = await _api.attachIdentity(token);
    final id = _userId;
    _applyProfile(profile);
    _hasKey = false;
    if (id != null) await _storage.forgetAccount(id);
    notifyListeners();
  }

  /// « Ce n'est pas moi qui l'ai créé » (case 70), by the proof.
  Future<void> disownIdentity(String token) => _api.disownIdentity(token);

  /// « Ce compte existe déjà »: what each side holds, what joining does.
  Future<Map<String, dynamic>> joinPreview(String token) => _api.joinPreview(token);

  /// Of the accounts whose copies are on this phone, those absorbed into
  /// this one (their queues go to it, H25); null when the server cannot say
  /// now — then no copy is judged, nor erased.
  Future<List<String>?> absorbedAmong(Iterable<String> ids) async {
    try {
      return await _api.absorbedAmong(ids);
    } catch (e) {
      debugPrint('AuthProvider: absorbed accounts unknown: ${e.runtimeType}');
      return null;
    }
  }

  static const _joinPendingKey = 'join_pending';

  /// « Continuer » (case 18): this phone's invisible account joins the
  /// account the proof leads to, and the phone lands there — its key gone.
  /// The request is remembered on the phone until its answer: a launch that
  /// finds the session ended by it asks again, by the key (case 22). A
  /// network failure throws (« Connexion impossible, réessayez »): ask again
  /// with the same [requestId].
  Future<JoinLanding> join(String token, {required String requestId}) async {
    final from = _userId ?? await _storage.getUserId();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_joinPendingKey, jsonEncode({'userId': from, 'requestId': requestId}));
    // The live channel of this session hears it end: closed first.
    _ws.disconnect();
    final Map<String, dynamic> data;
    try {
      data = await _api.join(token: token, requestId: requestId);
    } catch (e) {
      // Refused: nothing was done, the session goes on. Not answered — no
      // network, or a server error on the way (5xx) — it may have been done:
      // the request stays, asked again with the same number.
      if (e is ApiException && e.statusCode < 500) {
        await prefs.remove(_joinPendingKey);
        if (_isAuthenticated) _ws.ensureConnected();
      }
      rethrow;
    }
    await _landJoined(from, data);
    return _joinLanding!;
  }

  /// What the phone says once it has landed on the account it joined
  /// (« 2 trackers ajoutés à votre compte. », then the choice of the open
  /// trackers when over the free limit, case 19). Taken once.
  JoinLanding? takeJoinLanding() {
    final landing = _joinLanding;
    _joinLanding = null;
    return landing;
  }

  JoinLanding? _joinLanding;

  /// Whether a join's landing is still to say (not taken yet).
  bool get hasJoinLanding => _joinLanding != null;

  Future<void> _landJoined(String? from, Map<String, dynamic> data) async {
    (await SharedPreferences.getInstance()).remove(_joinPendingKey);
    // The key goes once the server has answered: an identity opens it now.
    if (from != null) await _storage.forgetAccount(from);
    _joinLanding = JoinLanding(
      added: (data['added'] as num?)?.toInt() ?? 0,
      purchaseFollowed: data['purchaseFollowed'] != false,
      double: data['double'] is Map ? Map<String, dynamic>.from(data['double'] as Map) : null,
    );
    await _applySession(data);
  }

  /// The session said `joined` while a join of this phone waited for its
  /// answer: it is that join, asked again by the key (review of lot 3, I1).
  /// True when handled — landed, or still waiting for the network.
  Future<bool> _ownJoin() async {
    final id = _userId ?? await _storage.getUserId();
    if (await _resumeJoin(id)) return true;
    return (await SharedPreferences.getInstance()).getString(_joinPendingKey) != null;
  }

  /// A join asked from this phone whose answer never came (the app closed):
  /// asked again by the key. True when the phone landed on the account.
  Future<bool> _resumeJoin(String? userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_joinPendingKey);
    if (raw == null || userId == null) return false;
    final pending = (jsonDecode(raw) as Map).cast<String, dynamic>();
    if (pending['userId'] != userId) {
      // Landed already, before the app closed: the absorbed account's key is spent.
      await prefs.remove(_joinPendingKey);
      if (pending['userId'] is String) await _storage.forgetAccount(pending['userId'] as String);
      return false;
    }
    try {
      await _landJoined(userId, await _api.rejoin(userId: userId, requestId: pending['requestId'] as String));
      return true;
    } on ApiException {
      await prefs.remove(_joinPendingKey); // too late to replay: the session says how it ended
      return false;
    } catch (e) {
      debugPrint('AuthProvider: join not resumed yet: ${e.runtimeType}');
      return false;
    }
  }

  /// Which proof changing the address asks first, as the server says it:
  /// `code`, `password`, `provider`, or null (an invisible account).
  String? get addressProof => _addressProof;
  String? _addressProof;

  /// Adds, changes or removes ([password] null) the password (case 75).
  Future<void> setPassword(String? password) async {
    final profile = await _api.setPassword(password);
    if (_isAuthenticated) {
      _applyProfile(profile);
      notifyListeners();
    }
  }

  /// « Continuer sans compte » (chantier 9, case 5): the phone chooses the
  /// account's id and key, and the app is usable at once under that id,
  /// network or not; the account is born on the server at the first network
  /// (here if there is one, else at the next request). The key is read back
  /// before anything else: a phone that cannot keep it does not go on.
  Future<void> continueWithoutAccount() async {
    final id = const Uuid().v4();
    final random = Random.secure();
    final key = base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
    await _storage.setInvisibleKey(id, key);
    if (await _storage.invisibleKey(id) != key) throw StateError('The account key could not be kept on this phone');
    // A refresh token left behind (an app before 1.3.0 kept it without the
    // account id) must never open another account under this one (review, minor 1).
    await _storage.deleteRefreshToken();
    await _storage.setUserId(id);
    await _storage.deleteEmail();
    _userId = id;
    _isNewAccount = true;
    _hasKey = true;
    _email = null;
    _kind = null;
    _methods = const [];
    _isVip = false;
    _serverSettings = null;
    _sessionEnded = null;
    _endedUserId = null;
    _isAuthenticated = true;
    _isOffline = true; // until the server has the account
    notifyListeners();
    unawaited(_api.tryRestoreSession().catchError((Object e) {
      debugPrint('AuthProvider: invisible account not created yet: ${e.runtimeType}');
      return const RestoreResult(RefreshOutcome.offline, null);
    }));
  }

  /// Signs in (or signs up) via Apple/Google. Pass the provider id ('apple' or
  /// 'google') and the identity token returned by the platform SDK.
  Future<void> oauthSignIn({required String provider, required String identityToken}) async {
    final data = await _api.oauthSignIn(provider: provider, identityToken: identityToken);
    await _applySession(data);
  }

  Future<void> logout() async {
    _ws.disconnect();
    try {
      await _api.logout();
    } finally {
      _email = null;
      _userId = null;
      _isNewAccount = false;
      _hasKey = false;
      _kind = null;
      _methods = const [];
      _isVip = false;
      _isOffline = false;
      _serverSettings = null;
      _isAuthenticated = false;
      _sessionEnded = null;
      await _storage.deleteEmail();
      notifyListeners();
    }
  }

  Future<void> tryRestoreSession() async {
    _isLoading = true;
    notifyListeners();

    // Instant path: a session stored on this device paints the app from the
    // disk snapshot right away (0 round-trips). The refresh below then
    // confirms it (profile, tokens) or revokes it (invalid → login screen).
    final storedUserId = await _storage.getUserId();
    final hasKey = storedUserId != null && await _storage.invisibleKey(storedUserId) != null;
    _hasKey = hasKey;
    if (landsAtOnce(storedUserId: storedUserId, refreshToken: await _storage.getRefreshToken(), hasKey: hasKey)) {
      _userId = storedUserId;
      _email = await _storage.getEmail();
      final prefs = await SharedPreferences.getInstance();
      _isVip = prefs.getBool(_vipKey) ?? false;
      _isAuthenticated = true;
      _isOffline = true; // "not confirmed by the network yet"
      _isLoading = false;
      notifyListeners();
    }

    try {
      final result = await _api.tryRestoreSession();
      // This phone's own join, whose answer never came: it lands there now.
      if (result.outcome == RefreshOutcome.joined && await _resumeJoin(storedUserId)) return;
      if (result.outcome == RefreshOutcome.ok) unawaited(_resumeJoin(result.profile?['userId'] as String?));
      switch (result.outcome) {
        case RefreshOutcome.ok:
          // The profile rides along with the refresh — no /me round-trip.
          _applyProfile(result.profile!);
          _isAuthenticated = true;
          _isOffline = false;
          _ws.connect();

        case RefreshOutcome.invalid:
        case RefreshOutcome.accountDeleted:
        case RefreshOutcome.passwordChanged:
        case RefreshOutcome.revoked:
        case RefreshOutcome.identityAdded:
        case RefreshOutcome.joined:
        case RefreshOutcome.merged:
        case RefreshOutcome.purged:
          _endedUserId = storedUserId;
          _isAuthenticated = false;
          _isOffline = false;
          _userId = null;
          _email = null;
          _kind = null;
          _methods = const [];
          await _storage.deleteEmail();
          _sessionEnded = result.end ?? result.outcome.end;

        case RefreshOutcome.offline:
          // No network: stay on the stored session (if any) with cached data;
          // the first successful request will refresh and confirm it.
          if (storedUserId == null) _isAuthenticated = false;
      }
    } catch (e) {
      debugPrint('AuthProvider: restore session failed: $e');
      if (storedUserId == null) _isAuthenticated = false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Internal
  // ---------------------------------------------------------------------------

  Future<void> _applySession(Map<String, dynamic> data) async {
    _isNewAccount = false;
    _hasKey = false;
    _applyProfile(data);
    if (_userId != null) await _storage.setUserId(_userId!);
    _isAuthenticated = true;
    _isOffline = false;
    _sessionEnded = null;
    _ws.connect();
    notifyListeners();
  }

  void _applyProfile(Map<String, dynamic> data) {
    _userId = data['userId'] as String? ?? _userId;
    // The address exactly as the server sends it: none for an invisible
    // account, never one kept from before (principle 5, case 68).
    if (data.containsKey('email')) {
      _email = data['email'] as String?;
      unawaited(_email == null ? _storage.deleteEmail() : _storage.setEmail(_email!));
    }
    if (data.containsKey('addressProof')) _addressProof = data['addressProof'] as String?;
    if (data['invitationsShown'] is num) _invitationsShown = (data['invitationsShown'] as num).toInt();
    if (data['kind'] is String) {
      _kind = data['kind'] as String;
      _methods = List<String>.unmodifiable((data['methods'] as List? ?? const []).whereType<String>());
    }
    _isVip = data['vip'] == true;
    _serverSettings = {
      'theme': data['theme'],
      'language': data['language'],
      'cursorId': data['cursorId'],
      'cursorEnabled': data['cursorEnabled'],
      'premium': data['premium'],
    };
    // Cached so an offline launch keeps VIP features unlocked.
    SharedPreferences.getInstance().then((p) => p.setBool(_vipKey, _isVip));
  }

  /// Every successful refresh carries the profile. Mid-session this is how an
  /// offline-started session fills in once the network is back.
  void _onTokensRefreshed(Map<String, dynamic> profile) {
    if (!_isAuthenticated) return; // the restore path handles its own refresh
    final wasOffline = _isOffline;
    _applyProfile(profile);
    _isOffline = false;
    _ws.ensureConnected();
    if (wasOffline) notifyListeners();
  }

  /// The live channel says the session ended (chantier 9): the same path as
  /// a request refused with that code.
  void _onLiveMessage(WsMessage message) {
    if (message.event != 'session:ended') return;
    final data = message.data;
    unawaited(_api.sessionEndedByServer(data is Map ? data['code'] as String? : null));
  }

  void _onSessionEnded(SessionEnd end) {
    _sessionEnded = end;
    _endedUserId = _userId;
    _ws.disconnect();
    _userId = null;
    _isNewAccount = false;
    _hasKey = false;
    _email = null;
    _kind = null;
    _methods = const [];
    unawaited(_storage.deleteEmail());
    _serverSettings = null;
    _isOffline = false;
    _isAuthenticated = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _api.onSessionEnded = null;
    _api.onTokensRefreshed = null;
    _stopListening();
    _ws.disconnect();
    super.dispose();
  }
}

/// What a code found (chantier 9, lot 2): the account's profile, whether it
/// was just created, and whether to say it also has a password (case 70).
class CodeSignIn {
  final Map<String, dynamic> profile;
  const CodeSignIn(this.profile);
  bool get created => profile['created'] == true;
  bool get passwordNotice => profile['passwordNotice'] == true;
}

/// A proved identity (chantier 9, lot 3): whether it already has an account,
/// whether to say first that that account also has a password (case 70),
/// and the token that attaches it or joins that account.
class IdentityProof {
  final Map<String, dynamic> data;
  const IdentityProof(this.data);
  String get token => data['token'] as String;
  bool get exists => data['exists'] == true;
  bool get passwordNotice => data['passwordNotice'] == true;
}

/// What a join leaves to say once the phone has landed (lot 3).
class JoinLanding {
  /// Trackers of this phone added to the account (case 18).
  final int added;

  /// Lot 4: false when the absorbed account carried a purchase RevenueCat did
  /// not move — the phone syncs its store purchases under the account (case 25).
  final bool purchaseFollowed;

  /// The purchase too many, when the account now has two (case 26).
  final Map<String, dynamic>? double;
  const JoinLanding({required this.added, this.purchaseFollowed = true, this.double});
}
