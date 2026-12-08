import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../data/connectivity.dart';
import '../data/copy_rekey.dart';
import '../data/found_keys.dart';
import '../data/launch_plan.dart';
import '../data/local_store.dart';
import '../data/tips.dart';
import '../data/upsell.dart';
import '../services/api_service.dart';
import '../services/keychain_keys.dart';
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
  bool get isInvisible => _kind == null ? (_hasKey || _copyOnly) : _kind == 'invisible';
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

  /// « Mes appareils » (case 79), or null when the server cannot say.
  Future<List<Map<String, dynamic>>?> devices() => _api.devices();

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

  /// Whether « Continuer sans compte avec les trackers de cet appareil »
  /// (case 55) is offered: the session that ended was that of an account
  /// without an identity, as this phone last knew it — never a session of
  /// the account that has one, closed for whatever reason (review of lot
  /// 5, C1).
  bool get canContinueApart =>
      _endedInvisible && _endedCopyHere && (_sessionEnded == SessionEnd.identityAdded || _sessionEnded == SessionEnd.joined);
  bool _endedInvisible = false;

  /// Whether the copy of the account that ended is on this phone: without
  /// it (an app reinstalled since) there is nothing to go on apart with
  /// (review of lot 5, M6).
  bool _endedCopyHere = true;
  Set<String> _copiesAtLaunch = const {};
  static String _apartKey(String userId) => 'account_apart_$userId';

  /// The keys the phone holds that are not this session's (chantier 9, lot
  /// 5): on the welcome screen, what may be offered (case 80); inside the
  /// app, the keys of other accounts (cases 81 and 82). Read at each launch
  /// and each return to the foreground — nothing tells the app a key came.
  List<KeyEntry> get foundKeys => _found;
  List<KeyEntry> _found = const [];

  /// The keychain could not be read at launch: nothing was decided yet
  /// ([onForeground] asks again).
  bool get undecided => _undecided;
  bool _undecided = false;

  /// The mark of the account the app is in, kept in the preferences so that
  /// it follows a backup with the copy (lib/data/launch_plan.dart). Not a secret.
  static const _markerKey = 'current_account';
  static String _endKey(String userId) => 'account_end_$userId';

  /// The accounts whose copy is on this phone.
  final Future<Set<String>> Function() _copies;

  Map<String, dynamic>? get serverSettings => _serverSettings;

  AuthProvider() : this.custom(api: ApiService(), ws: WsService(), storage: StorageService(), network: DeviceNetwork());

  StreamSubscription<void>? _networkChanges;

  /// The seam for tests: a fake server, live channel and secure storage.
  AuthProvider.custom({
    required ApiService api,
    required WsService ws,
    required StorageService storage,
    Future<Set<String>> Function()? copiesOnPhone,
    NetworkWatcher? network,
    Duration? restoreBudget,
  })  : _api = api,
        _ws = ws,
        _storage = storage,
        _restoreBudget = restoreBudget ?? const Duration(seconds: 5),
        _copies = copiesOnPhone ?? (() async => (await LocalStore.accountsOnPhone()).toSet()) {
    // A copy open without its key asks what became of its account as soon
    // as the network is there (case 85).
    // …and a sign-out made offline is told to the server then (lot 6).
    _networkChanges = network?.onChange.listen((_) {
      unawaited(settleCopy());
      unawaited(_api.closeLeftSessions());
    });
    _api.onSessionEnded = _onSessionEnded;
    _api.onTokensRefreshed = _onTokensRefreshed;
    _api.onOwnJoin = _ownJoin;
    _api.onKeysMerged = (_, _) => _keysMerged = true;
    _api.onOwnKeysJoin = _ownKeysJoin;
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

  /// The Premium pop-up's block (chantier 6): from the last profile, claim
  /// or answer; null before one, or from a server that sends none.
  UpsellState? get upsell => _upsell;
  UpsellState? _upsell;

  /// When the account was made (chantier 4: the reminders never come that
  /// day): the earlier of the moment this phone made it and the server's
  /// date — an account born offline exists for the server only at its first
  /// network. Null until one of them is known.
  DateTime? get accountCreatedAt => _createdFor == _userId ? _accountCreatedAt : null;
  DateTime? _accountCreatedAt;
  String? _createdFor;

  static String _createdKey(String userId) => 'account_created_at_$userId';

  /// [userId]'s creation date as kept on this phone: an offline launch still
  /// knows it. Null when neither this phone nor the server ever said it here.
  static Future<DateTime?> accountCreatedAtOf(String userId) async {
    try {
      final kept = (await SharedPreferences.getInstance()).getString(_createdKey(userId));
      return kept == null ? null : DateTime.tryParse(kept);
    } catch (_) {
      return null;
    }
  }

  /// [at] for [userId]'s creation, when earlier than what is known.
  void _noteCreated(String userId, DateTime at) {
    if (_createdFor != userId) {
      _createdFor = userId;
      _accountCreatedAt = null;
    }
    if (_accountCreatedAt == null || at.isBefore(_accountCreatedAt!)) _accountCreatedAt = at;
    unawaited(_keepCreated(userId, at));
  }

  static Future<void> _keepCreated(String userId, DateTime at) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final kept = DateTime.tryParse(prefs.getString(_createdKey(userId)) ?? '');
      if (kept == null || at.isBefore(kept)) await prefs.setString(_createdKey(userId), at.toUtc().toIso8601String());
    } catch (_) {}
  }

  /// Claims the Premium pop-up [trigger] (chantier 6): true when it is this
  /// phone's to show; false when the server says no, or offline.
  Future<bool> claimUpsell(String trigger) async {
    try {
      final answer = await _api.claimUpsell(trigger);
      _upsell = UpsellState.fromJson(answer['upsell']) ?? _upsell;
      return answer['claimed'] == true;
    } catch (e) {
      debugPrint('AuthProvider: pop-up not claimed now: ${e.runtimeType}');
      return false;
    }
  }

  /// Tells the server what the person did with the pop-up [trigger]: true
  /// once it answered (a refusal of the request too: sending it again would
  /// change nothing); false without network or while the server fails (5xx,
  /// a restart) — the proposer keeps the answer for the next session.
  Future<bool> answerUpsell(String trigger, bool tapped) async {
    try {
      _upsell = UpsellState.fromJson((await _api.answerUpsell(trigger, tapped))['upsell']) ?? _upsell;
      return true;
    } on ApiException catch (e) {
      return e.statusCode < 500;
    } catch (e) {
      debugPrint('AuthProvider: pop-up answer kept for later: ${e.runtimeType}');
      return false;
    }
  }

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
    // With an identity it is no copy of anything any more (the server
    // forgets its original too): the original's copy, kept hidden on the
    // phone for a return that will not happen, goes (review of lot 5, M10).
    if (id != null) await _api.onOriginGone?.call(id);
    notifyListeners();
  }

  /// « Ce n'est pas moi qui l'ai créé » (case 70), by the proof.
  Future<void> disownIdentity(String token) => _api.disownIdentity(token);

  /// « Ce compte existe déjà »: what each side holds, what joining does.
  /// [copy]: the phone's account is a copy that may be returning to its
  /// original (lot 5) — the summary's `replayed` says whether it is.
  Future<Map<String, dynamic>> joinPreview(String token, {bool copy = false}) => _api.joinPreview(token, copy: copy);

  /// « Ce compte existe déjà », by a key found on the phone (cases 81, 82).
  Future<Map<String, dynamic>> keysPreview(FoundAccount found, {bool copy = false}) =>
      _api.keysPreview(id: found.entry.userId, key: found.entry.key, copy: copy);

  static const _keysJoinPendingKey = 'keys_join_pending';

  /// « Continuer », by the key (cases 81, 82): this phone's invisible
  /// account goes into the one whose key it found, and the phone lands
  /// there — that key is now this phone's too, both entries of the account
  /// that went are erased. The request is remembered until its answer: a
  /// session that then says `keys_merged` is this join, asked again with
  /// the same number. [copy]: what was done on a copy since was replayed
  /// onto its original first (SyncService.replayOntoOrigin).
  Future<JoinLanding> keysJoin(FoundAccount found, {required String requestId, bool copy = false}) async {
    final from = _userId ?? await _storage.getUserId();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keysJoinPendingKey, jsonEncode({'from': from, 'into': found.entry.userId, 'requestId': requestId, 'copy': copy}));
    _ws.disconnect();
    final Map<String, dynamic> data;
    try {
      data = await _api.keysJoin(intoId: found.entry.userId, intoKey: found.entry.key, requestId: requestId, copy: copy);
    } catch (e) {
      // Refused: nothing was done. Not answered: it may have been done — the
      // request stays, asked again with the same number.
      if (e is ApiException && e.statusCode < 500) {
        await prefs.remove(_keysJoinPendingKey);
        if (_isAuthenticated) _ws.ensureConnected();
      }
      rethrow;
    }
    await _landKeysJoined(from, found.entry, data);
    return _joinLanding!;
  }

  Future<void> _landKeysJoined(String? from, KeyEntry entry, Map<String, dynamic> data) async {
    (await SharedPreferences.getInstance()).remove(_keysJoinPendingKey);
    final opened = data['userId'] as String? ?? entry.userId;
    if (await _storage.invisibleKey(opened) == null) await _storage.setInvisibleKey(opened, entry.key);
    await _storage.markInvisibleCreated(opened);
    // The account that went: both its entries, from every device.
    if (from != null && from != opened) await _storage.forgetAccount(from);
    if (entry.userId != opened) await _storage.forgetAccount(entry.userId);
    _joinLanding = JoinLanding(
      added: (data['added'] as num?)?.toInt() ?? 0,
      purchaseFollowed: data['purchaseFollowed'] != false,
      double: data['double'] is Map ? Map<String, dynamic>.from(data['double'] as Map) : null,
    );
    await _applySession(data);
    _hasKey = true;
    _found = _found.where((k) => k.userId != entry.userId && k.userId != opened).toList();
    notifyListeners();
  }

  /// The session said `keys_merged` while a join by the key of this phone
  /// waited for its answer: it is that join, asked again. True when handled
  /// — landed, or still waiting for the network.
  Future<bool> _ownKeysJoin() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keysJoinPendingKey);
    final userId = _userId ?? await _storage.getUserId();
    if (raw == null || userId == null) return false;
    final pending = (jsonDecode(raw) as Map).cast<String, dynamic>();
    if (pending['from'] != userId) {
      await prefs.remove(_keysJoinPendingKey); // landed already, before the app closed
      return false;
    }
    try {
      final entry = (await _storage.keysOnPhone()).where((k) => k.userId == pending['into']).firstOrNull;
      if (entry == null) {
        await prefs.remove(_keysJoinPendingKey);
        return false;
      }
      final data = await _api.keysJoin(intoId: entry.userId, intoKey: entry.key, requestId: pending['requestId'] as String, copy: pending['copy'] == true);
      await _landKeysJoined(userId, entry, data);
      return true;
    } on ApiException {
      await prefs.remove(_keysJoinPendingKey); // refused: the key says where the account went
      return false;
    } catch (e) {
      debugPrint('AuthProvider: join by the key not resumed yet: ${e.runtimeType}');
      return true;
    }
  }

  /// A key that appeared while the app was in an invisible account (case
  /// 82: the keychain finished copying it): what the server says it opens,
  /// to offer once — « Des trackers d'un autre de vos appareils Apple
  /// viennent d'être retrouvés ». Null when there is none to say, or the
  /// server cannot be asked now. It stays offered in « Mes données ».
  Future<FoundAccount?> newlyFound() async {
    if (!_isAuthenticated || _copyOnly || !isInvisible || _found.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    if (_found.every((k) => prefs.getBool(_saidKey(k.userId)) == true)) return null;
    FoundAccount? toSay;
    for (final account in await peekFound()) {
      final id = account.entry.userId;
      if (account.state == null || prefs.getBool(_saidKey(id)) == true) continue;
      final worth = account.state == 'invisible' && account.trackers > 0 && account.accountId != _userId;
      // One at a time: another key that arrived with it is said at the next
      // look, not marked as said unsaid (review of lot 5, M3).
      if (worth && toSay != null) continue;
      await prefs.setBool(_saidKey(id), true);
      if (worth) toSay = account;
    }
    return toSay;
  }

  /// The keys of other accounts that open trackers (case 81): « D'autres
  /// trackers ont été retrouvés · Les voir », in « Mes données ».
  Future<List<FoundAccount>> othersFound() async {
    if (!_isAuthenticated || _copyOnly || !isInvisible || _found.isEmpty) return const [];
    return [for (final a in await peekFound()) if (a.state == 'invisible' && a.trackers > 0 && a.accountId != _userId) a];
  }

  static String _saidKey(String userId) => 'key_said_$userId';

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
  Future<JoinLanding> join(String token, {required String requestId, bool copy = false}) async {
    final from = _userId ?? await _storage.getUserId();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_joinPendingKey, jsonEncode({'userId': from, 'requestId': requestId}));
    // The live channel of this session hears it end: closed first.
    _ws.disconnect();
    final Map<String, dynamic> data;
    try {
      data = await _api.join(token: token, requestId: requestId, copy: copy);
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
    await _entered(id);
    _userId = id;
    // Born now, on this phone: the server will only see it at its first network.
    _noteCreated(id, DateTime.now().toUtc());
    _isNewAccount = true;
    _hasKey = true;
    _email = null;
    _kind = null;
    _methods = const [];
    _upsell = null;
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
      _upsell = null;
      _isVip = false;
      _isOffline = false;
      _serverSettings = null;
      _isAuthenticated = false;
      _sessionEnded = null;
      await _storage.deleteEmail();
      (await SharedPreferences.getInstance()).remove(_markerKey);
      notifyListeners();
    }
  }

  /// The person entered [userId]: it is the current account, and no end is
  /// left to say.
  Future<void> _entered(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_markerKey, userId);
    for (final k in prefs.getKeys().where((k) => k.startsWith('account_end_') || k.startsWith('account_apart_')).toList()) {
      await prefs.remove(k);
    }
    _endedInvisible = false;
    // The keys found before entering were offered on the welcome screen
    // (case 81): they are not announced again as just arrived (case 82).
    for (final k in _found) {
      await prefs.setBool(_saidKey(k.userId), true);
    }
  }

  /// A session of [userId] ended with [end]: an end that is final is kept
  /// for the next launches; an account that leaves no copy is no longer the
  /// current one.
  Future<void> _rememberEnd(String? userId, SessionEnd end) async {
    final prefs = await SharedPreferences.getInstance();
    if (userId != null && end.isFinal) {
      await prefs.setString(_endKey(userId), end.name);
      if (_endedInvisible) await prefs.setBool(_apartKey(userId), true);
    }
    if (!end.keepsCopy) await prefs.remove(_markerKey);
    // The account is gone: the birth date the phone kept goes with it (final review, M13).
    if (userId != null && const {SessionEnd.accountDeleted, SessionEnd.deletedHere, SessionEnd.purged}.contains(end)) {
      await prefs.remove(_createdKey(userId));
      // And its tips' record (chantier 8).
      for (final k in tipKeys(userId)) {
        await prefs.remove(k);
      }
    }
  }

  /// What the keys found on the phone are worth (case 80), asked of the
  /// server without opening anything. The entries of an account deleted or
  /// erased leave the keychain — from every device, for a synchronized one;
  /// an unknown one's stay. Without a network every key comes back unasked.
  Future<List<FoundAccount>> peekFound() async {
    final keys = List.of(_found);
    final answers = await _api.peekKeys(keys);
    final found = <FoundAccount>[];
    for (var i = 0; i < keys.length; i++) {
      final account = FoundAccount.fromPeek(keys[i], answers?[i]);
      if (account.state == 'deleted' || account.state == 'purged') {
        try {
          await _storage.forgetAccount(keys[i].userId);
        } catch (e) {
          debugPrint('AuthProvider: a spent key not removed: ${e.runtimeType}');
        }
      }
      found.add(account);
    }
    return found;
  }

  /// « Les retrouver ici » (case 80): the phone enters the account its key
  /// opens, at the person's request — the key is now in this phone's entry
  /// too, and the two devices share the account (case 55). Throws when the
  /// server did not open it (« Il faut une connexion pour les retrouver »).
  Future<void> enterFound(FoundAccount account) async {
    final entry = account.entry;
    final data = await _api.openFound(id: entry.userId, key: entry.key, found: entry.device ? 'device' : 'synced');
    final opened = data['userId'] as String? ?? entry.userId;
    if (await _storage.invisibleKey(opened) == null) await _storage.setInvisibleKey(opened, entry.key);
    await _storage.markInvisibleCreated(opened);
    // The key's own account was joined into this one: its entries are spent.
    if (opened != entry.userId) await _storage.forgetAccount(entry.userId);
    await _applySession(data);
    _hasKey = true;
    _found = _found.where((k) => k.userId != entry.userId && k.userId != opened).toList();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // A copy restored without its key (chantier 9, lot 5, cases 85, 86, 88)
  // ---------------------------------------------------------------------------

  /// The app is open on a copy that came without its key (an iPhone
  /// restored from iCloud, an Android restored or copied): its trackers are
  /// shown and written to, but there is no session yet. The copy never
  /// becomes an account without the server saying what became of the one it
  /// comes from ([settleCopy]).
  bool get copyOnly => _copyOnly;
  bool _copyOnly = false;

  /// Case 85, to say once: these trackers come from a backup, as they were
  /// at [CopyNotice.at].
  CopyNotice? takeCopyNotice() {
    final notice = _copyNotice;
    _copyNotice = null;
    return notice;
  }

  CopyNotice? _copyNotice;

  /// Case 86: when the data this copy held was deleted on request.
  DateTime? get copyDeletedAt => _copyDeletedAt;
  DateTime? _copyDeletedAt;

  /// Whether a copy was just erased because its data had been deleted on
  /// request, and it is still to say — once, wherever the app is then: a
  /// session that had started says it as it closes, the welcome screen
  /// otherwise (review of lot 5, I9).
  bool takeCopyDeleted() {
    final toSay = _copyDeletedToSay;
    _copyDeletedToSay = false;
    return toSay;
  }

  bool _copyDeletedToSay = false;

  static const _copyPendingKey = 'copy_pending';

  /// The account a copy on its way is to become (`copy_pending`): its key is
  /// already on the phone, and is never one « found » to offer.
  String? _pendingCopyId;
  List<KeyEntry> _offered(List<KeyEntry> keys) => _pendingCopyId == null ? keys : [for (final k in keys) if (k.userId != _pendingCopyId) k];

  static ({String origin, String id, bool said})? _pendingCopy(SharedPreferences prefs) {
    final raw = prefs.getString(_copyPendingKey);
    if (raw == null) return null;
    try {
      final pending = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return (origin: pending['origin'] as String, id: pending['id'] as String, said: pending['said'] == true);
    } catch (_) {
      return null;
    }
  }
  static String _copyWaitKey(String origin) => 'copy_waiting_$origin';

  /// How long an iPhone waits for the key the keychain may still copy,
  /// before making a provisional account of the copy.
  static const keyWait = Duration(minutes: 10);
  Timer? _keyWaitTimer;

  /// What a copy open without its key becomes, once the server can say
  /// what its account is now — asked at launch, at each return to the
  /// foreground and when the network comes back; nothing is decided
  /// without that answer. [now]: a gesture needs an account on the server
  /// (buying, restoring, creating an account) — an iPhone no longer waits
  /// for the key.
  Future<void> settleCopy({bool now = false}) async {
    // One at a time. A gesture that needs the account now ([now]) waits
    // for a settle already under way, then asks once more: answered at
    // once, it would be told « Il faut une connexion » while online
    // (review of lot 5, M5).
    while (_settleInFlight != null) {
      await _settleInFlight;
      if (!now) return;
    }
    if (!_copyOnly) return;
    final run = _settleOnce(now);
    _settleInFlight = run;
    try {
      await run;
    } finally {
      if (identical(_settleInFlight, run)) _settleInFlight = null;
    }
  }

  Future<void>? _settleInFlight;

  Future<void> _settleOnce(bool now) async {
    try {
      await _settleCopy(now);
    } catch (e) {
      debugPrint('AuthProvider: the copy is not settled yet: ${e.runtimeType}');
    }
  }

  Future<void> _settleCopy(bool now) async {
    final origin = _userId;
    if (origin == null) return;
    final prefs = await SharedPreferences.getInstance();

    // Its key arrived (the keychain copied it): the same account goes on, on
    // this phone too (case 84) — a copy with its key is no restored copy.
    final entry = (await _storage.keysOnPhone()).where((k) => k.userId == origin).firstOrNull;
    if (entry != null) {
      if (!entry.device) await _storage.setInvisibleKey(origin, entry.key);
      await _storage.markInvisibleCreated(origin);
      await _storage.deleteRefreshToken();
      await _storage.setUserId(origin);
      await prefs.remove(_copyWaitKey(origin));
      // A copy had been sent (its answer lost): the account it was to
      // become is not wanted any more — its pending mark goes, and its key
      // with it, never to be offered later as trackers of another device
      // (review of lot 5, M7).
      final pending = _pendingCopy(prefs);
      if (pending != null) await _dropPendingCopy(prefs, pending.id);
      _copyOnly = false;
      _api.withoutSession = false;
      _hasKey = true;
      await _confirmSession(origin);
      return;
    }

    // A copy already sent whose answer never came: the same copy again.
    if (prefs.getString(_copyPendingKey) != null) {
      _afterCopy(await _sendCopy(origin));
      return;
    }

    // An Android restored or copied may hold a restore key (lot 6, case
    // 89): it says which account this phone was in — asked before anything
    // is made of the copy, and nothing is made of it without that answer.
    if (await _restoreOnCopy(origin, prefs)) return;
    if (!_copyOnly) return;

    final fate = await _api.copyStatus(origin, ofCopy: true);
    if (fate == null || !_copyOnly) return; // the server cannot be asked: nothing on a guess
    switch (fate['state']) {
      case 'attached':
        _endCopy(SessionEnd.copyOfAccount);
      case 'deleted':
        _copyDeletedAt = DateTime.tryParse(fate['at'] as String? ?? '');
        _endCopy(SessionEnd.copyDeleted);
      case 'invisible':
        // On an iPhone the key most often arrives shortly after a restore:
        // the copy waits for it, rather than say « une sauvegarde » and then
        // have to return to the original.
        if (_storage.usesSyncedKeys && !now) {
          var since = prefs.getInt(_copyWaitKey(origin));
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          if (since == null) {
            since = nowMs;
            await prefs.setInt(_copyWaitKey(origin), nowMs);
          }
          final left = keyWait.inMilliseconds - (nowMs - since);
          if (left > 0) {
            // The wait ends by itself, the app left open: without this the
            // copy stayed « hors ligne » until the app came back to the
            // foreground (the reviewer of lot 5, on « 10 minutes at most »).
            _keyWaitTimer?.cancel();
            _keyWaitTimer = Timer(Duration(milliseconds: left + 200), () => unawaited(settleCopy()));
            return;
          }
        }
        _afterCopy(await _sendCopy(origin, said: true));
      case 'purged' || 'unknown':
        _afterCopy(await _sendCopy(origin, said: false));
    }
  }

  // ---------------------------------------------------------------------------
  // The Android restore key (chantier 9, lot 6, case 89)
  // ---------------------------------------------------------------------------

  /// How long the launch waits for the restore key's session before it
  /// shows the welcome screen.
  final Duration _restoreBudget;

  /// Closes a session a restore key opened and the app does not enter.
  Future<void> _closeRestored(Map<String, dynamic>? data) async {
    final token = data?['refreshToken'];
    if (token is String) await _api.closeSession(token);
  }

  /// The launch found no session (the welcome screen is next): when this
  /// phone holds a restore key, the session it opens is entered — the app
  /// opens already in the person's account, nothing asked (case 89). True
  /// when it was. Within [_restoreBudget]: a session that comes later is
  /// closed, never entered under the eyes of someone looking at the welcome
  /// screen, and the key is asked again at the next launch.
  Future<bool> _restoreAtLaunch(Set<String> holds, List<KeyEntry> keys) async {
    // Whatever fails here, the launch goes on to the welcome screen: never
    // a splash left for ever by a secure storage that cannot be read.
    try {
      if (!await _api.mayRestore()) return false;
      final asking = _api.restoreByKey(holds: holds.toList());
      final ({RestoreVerdict verdict, Map<String, dynamic>? data, String? accountKey}) answer;
      try {
        answer = await asking.timeout(_restoreBudget);
      } on TimeoutException {
        unawaited(asking.then((late) => late.verdict == RestoreVerdict.opened ? _closeRestored(late.data) : null));
        return false;
      }
      if (answer.verdict != RestoreVerdict.opened) return false;
      final data = answer.data!;
      try {
        await _api.adoptRestored(data, accountKey: answer.accountKey);
      } catch (e) {
        debugPrint('AuthProvider: the restored session could not be kept: ${e.runtimeType}');
        await _closeRestored(data);
        return false;
      }
      final userId = data['userId'] as String?;
      _found = _offered(userId == null ? keys : otherKeys(keys, current: userId));
      _isLoading = false;
      await _applySession(data);
      if (data['kind'] == 'invisible') {
        _hasKey = true;
        notifyListeners();
      }
      return true;
    } catch (e) {
      debugPrint('AuthProvider: the restore key was not followed: ${e.runtimeType}');
      return _isAuthenticated;
    }
  }

  /// The app is open on a copy that came without its key ([_settleCopy])
  /// and this phone may hold a restore key. True when there is nothing more
  /// to do now: the key opened the copy's own account and the app goes on,
  /// on it, in that account (case 84 in place of case 85) — or the server
  /// could not answer, and nothing is decided. False: the copy goes its way
  /// of lot 5 (no key, a key refused, three failures of the phone in a row).
  /// A key that opens ANOTHER account than the copy's does not enter it:
  /// that session is closed and the copy goes its way. Most often it is the
  /// copy of an account absorbed or deleted since: it ends with its
  /// sentence, and the key is asked again from the welcome screen, at the
  /// next launch. Should the copy's account still exist without an
  /// identity, the copy becomes a provisional account: the app then has a
  /// session, and the key is not asked for again.
  /// Never the trackers of one account replaced by another's without a word
  /// (principle 2).
  Future<bool> _restoreOnCopy(String origin, SharedPreferences prefs) async {
    if (!await _api.mayRestore()) return false;
    final answer = await _api.restoreByKey(holds: {origin, ..._copiesAtLaunch}.toList());
    if (!_copyOnly || _userId != origin) {
      // The app left the copy meanwhile: nothing of this answer is for it.
      if (answer.verdict == RestoreVerdict.opened) await _closeRestored(answer.data);
      return true;
    }
    switch (answer.verdict) {
      case RestoreVerdict.none || RestoreVerdict.refused:
        // No key, or one that opens nothing for now (refused; or three
        // readings failed in a row — never a phone left on its copy for ever
        // by a key it cannot read): the copy goes its way.
        return false;
      case RestoreVerdict.later || RestoreVerdict.failed:
        return true;
      case RestoreVerdict.opened:
        final data = answer.data!;
        if (data['userId'] != origin) {
          await _closeRestored(data);
          return false;
        }
        try {
          await _api.adoptRestored(data, accountKey: answer.accountKey);
        } catch (e) {
          debugPrint('AuthProvider: the restored session could not be kept: ${e.runtimeType}');
          await _closeRestored(data);
          return true;
        }
        await prefs.remove(_copyWaitKey(origin));
        _copyOnly = false;
        _api.withoutSession = false;
        await _applySession(data);
        if (data['kind'] == 'invisible') {
          _hasKey = true;
          notifyListeners();
        }
        return true;
    }
  }

  /// What the server answered to the copy the app was open on.
  void _afterCopy(_CopySent sent) {
    if (sent == _CopySent.deleted) _endCopy(SessionEnd.copyDeleted);
    if (sent == _CopySent.attached) _endCopy(SessionEnd.copyOfAccount);
  }

  /// « Continuer sans compte avec les trackers de cet appareil » (case 55):
  /// this phone was in an invisible account that got an identity from
  /// another device. Its copy becomes a new invisible account — the person
  /// asked for it — which remembers the account it comes from: signing in
  /// to that one later doubles nothing. Throws when it could not be done
  /// now (« Connexion impossible, réessayez »).
  Future<void> continueWithCopy() async {
    final origin = _endedUserId ?? await _storage.getUserId();
    if (origin == null || !canContinueApart) throw StateError('No copy to go on with');
    final sent = await _sendCopy(origin, said: false, asked: true);
    switch (sent) {
      case _CopySent.made:
        // The key of the account that has an identity now opens nothing.
        await _storage.forgetAccount(origin);
      case _CopySent.deleted:
        // Deleted meanwhile, on request: never brought back (case 86). The
        // copy goes, it is said, and nothing of that account stays to offer
        // this again: its end's mark, its id, its key.
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_endKey(origin));
        await prefs.remove(_apartKey(origin));
        try {
          await _storage.forgetAccount(origin);
          await _storage.deleteRefreshToken();
          await _storage.deleteUserId();
        } catch (e) {
          debugPrint('AuthProvider: keychain not written: ${e.runtimeType}');
        }
        _found = _found.where((k) => k.userId != origin).toList();
        _sessionEnded = SessionEnd.copyDeleted;
        _endedUserId = origin;
        _endedInvisible = false;
        _copyDeletedToSay = true;
        await _rememberEnd(origin, SessionEnd.copyDeleted);
        notifyListeners();
      case _CopySent.attached:
      case _CopySent.notNow:
        throw const ApiUnreachable();
    }
  }

  /// Sends the copy of [origin] to become an account (`POST /api/auth/copy`).
  /// The account's id, its key and the new ids of its trackers are kept on
  /// the phone BEFORE the copy leaves: a lost answer is asked again as the
  /// same copy — never an empty account made in its place.
  Future<_CopySent> _sendCopy(String origin, {bool? said, bool asked = false}) async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, dynamic>? kept;
    final raw = prefs.getString(_copyPendingKey);
    if (raw != null) {
      try {
        kept = (jsonDecode(raw) as Map).cast<String, dynamic>();
      } catch (_) {
        kept = null;
      }
      // Another copy's (left by an earlier state of the phone), or
      // unreadable: dropped, with the key kept for the account it was to
      // become — and this copy goes now, not at a second try (review of
      // lot 5, M6).
      if (kept == null || kept['origin'] != origin) {
        final stale = kept?['id'];
        await prefs.remove(_copyPendingKey);
        if (stale is String) await _dropPendingCopy(prefs, stale);
        kept = null;
      }
    }
    final pending = kept ?? <String, dynamic>{'origin': origin, 'id': const Uuid().v4(), 'ids': <String, dynamic>{}, 'said': said ?? false, 'asked': asked};
    if (asked) pending['asked'] = true;
    final id = pending['id'] as String;
    var key = await _storage.invisibleKey(id);
    if (key == null) {
      final random = Random.secure();
      key = base64Url.encode(List<int>.generate(32, (_) => random.nextInt(256))).replaceAll('=', '');
      await _storage.setInvisibleKey(id, key);
      if (await _storage.invisibleKey(id) != key) throw StateError('The account key could not be kept on this phone');
    }
    final export = await _api.copyOf?.call(origin);
    if (export == null) return _CopySent.notNow;
    // New ids for what the first try carries. A tracker or a legend made
    // since — the account may exist already, an answer lost — keeps its id:
    // it will reach the account by the queue, where no body says what it
    // copies, so it must be one tracker under one id on every side, or the
    // return to the original would bring it twice (review of lot 5, C4).
    final again = pending['firstUpTo'] != null;
    final ids = CopyIds.fromJson((pending['ids'] as Map).cast<String, dynamic>())..cover(export.body, again ? null : () => const Uuid().v4());
    pending['ids'] = ids.toJson();
    pending['firstUpTo'] ??= export.upTo;
    await prefs.setString(_copyPendingKey, jsonEncode(pending));
    _pendingCopyId = id;

    final ({int status, Map<String, dynamic> data}) answer;
    try {
      answer = await _api.sendCopy({'id': id, 'key': key, 'origin': origin, if (pending['asked'] == true) 'asked': true, ...ids.rekeyBody(export.body)});
    } catch (e) {
      debugPrint('AuthProvider: the copy did not leave: ${e.runtimeType}');
      return _CopySent.notNow;
    }
    final data = answer.data;
    if (answer.status == 200 || answer.status == 201) {
      // Made now: what the body held is in the account. It existed already
      // (an earlier try the server did answer): every gesture since the
      // first try follows.
      final upTo = answer.status == 201 ? export.upTo : (pending['firstUpTo'] as num).toInt();
      final keepOrigin = data['copyOf'] != null;
      // The new copy first, then the session: nothing of the new account
      // opens anything while the phone still shows the old copy. A clone
      // that fails, or an app killed here, leaves the copy pending — asked
      // again, the same account (review of lot 5, I3).
      final at = await _api.cloneCopy?.call(source: origin, newUserId: id, ids: ids, upTo: upTo, keepOrigin: keepOrigin);
      await _storage.markInvisibleCreated(id);
      await _api.adoptCopySession(data);
      await prefs.remove(_copyPendingKey);
      _pendingCopyId = null;
      await prefs.remove(_copyWaitKey(origin));
      _copyOnly = false;
      if (pending['said'] == true) _copyNotice = CopyNotice(at);
      await _applySession(data);
      _hasKey = true;
      notifyListeners();
      return _CopySent.made;
    }
    switch (data['code']) {
      case 'deleted':
        _copyDeletedAt = DateTime.tryParse(data['at'] as String? ?? '');
        await _dropPendingCopy(prefs, id);
        return _CopySent.deleted;
      case 'attached':
        await _dropPendingCopy(prefs, id);
        return _CopySent.attached;
      case 'ids_taken':
        // An id of its trackers is in use: new ones at the next try, which
        // is a first try again (the server took nothing).
        pending['ids'] = <String, dynamic>{};
        pending.remove('firstUpTo');
        await prefs.setString(_copyPendingKey, jsonEncode(pending));
      case 'taken':
        // The account's id is another's: another one at the next try.
        await _dropPendingCopy(prefs, id);
      default:
        debugPrint('AuthProvider: the copy was not taken (${answer.status}): kept for later');
    }
    return _CopySent.notNow;
  }

  Future<void> _dropPendingCopy(SharedPreferences prefs, String id) async {
    await prefs.remove(_copyPendingKey);
    _pendingCopyId = null;
    await _storage.forgetAccount(id);
  }

  /// The copy the app was open on is not to be shown (an account's, case
  /// 85) or to be kept (deleted on request, case 86): back to the welcome
  /// screen, saying why.
  void _endCopy(SessionEnd end) {
    _copyOnly = false;
    _api.withoutSession = false;
    if (end == SessionEnd.copyDeleted) _copyDeletedToSay = true;
    _onSessionEnded(end);
  }

  /// Whether its account was joined by the key into another (case 55): to
  /// say once, « Vos trackers ont été réunis avec ceux d'un autre de vos
  /// appareils. ».
  bool takeKeysMerged() {
    final merged = _keysMerged;
    _keysMerged = false;
    return merged;
  }

  bool _keysMerged = false;

  /// The app came back to the foreground: a launch that could not read the
  /// keychain decides now; otherwise the keychain is read again (a key may
  /// have arrived, rule « Session »).
  Future<void> onForeground() async {
    if (_undecided) {
      await tryRestoreSession();
      return;
    }
    if (_copyOnly) {
      await settleCopy();
      return;
    }
    try {
      final keys = await _storage.keysOnPhone();
      final current = _userId;
      final found = _offered(_isAuthenticated && current != null ? otherKeys(keys, current: current) : [for (final k in keys) if (k.userId != _endedUserId) k]);
      if (found.map((k) => '${k.userId}${k.device}${k.synced}').join() != _found.map((k) => '${k.userId}${k.device}${k.synced}').join()) {
        _found = found;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('AuthProvider: keychain not read: ${e.runtimeType}');
    }
  }

  /// Writes the synchronized keychain entry of this phone's invisible
  /// account — only on the server's word, at this launch: [profile] says it
  /// is invisible, the server has it, and it is not provisional (a copy of
  /// an invisible account still in use has none: another device must not
  /// find it and join it with its original the wrong way round). Never from
  /// what the phone remembers: that would bring back, on every device, a key
  /// an account made, joined or deleted elsewhere had just erased.
  Future<void> _keepSyncedEntry(Map<String, dynamic> profile) async {
    if (profile['kind'] != 'invisible') return;
    final id = profile['userId'];
    if (id is! String || _syncedChecked.contains(id)) return;
    try {
      final key = await _storage.invisibleKey(id);
      if (key == null || !await _storage.invisibleCreated(id)) return;
      final copyOf = profile['copyOf'];
      // The answer that made the account of a copy says it itself.
      if (profile['provisional'] == true) {
        _syncedChecked.add(id);
        return;
      }
      if (copyOf is String && profile['provisional'] != false) {
        final fate = await _api.copyStatus(copyOf);
        if (fate == null) return; // cannot be asked: nothing on a guess
        if (fate['state'] == 'invisible' && fate['idle'] != true) {
          _syncedChecked.add(id);
          return;
        }
        // Its original is gone: nothing left to return to — that copy
        // leaves the phone, and this account is an ordinary one.
        if (const {'deleted', 'purged', 'unknown'}.contains(fate['state'])) await _api.onOriginGone?.call(id);
      }
      _syncedChecked.add(id);
      // The server was asked meanwhile: the account must still be the one
      // the app is in, with this same key — it may have got an identity, or
      // have been left, and its key must not come back on every device
      // (review of lot 5, M2).
      if (_userId != id || !isInvisible || await _storage.invisibleKey(id) != key) return;
      if ((await _storage.keysOnPhone()).any((k) => k.userId == id && k.synced)) return;
      await _storage.writeSynced(id, key);
    } catch (e) {
      debugPrint('AuthProvider: synchronized entry not written: ${e.runtimeType}');
    }
  }

  /// The accounts checked at this launch: each once (review of lot 5, M1 —
  /// one flag for all left an account entered later without its entry until
  /// the app was started again).
  final _syncedChecked = <String>{};

  Future<void> tryRestoreSession() async {
    _isLoading = true;
    notifyListeners();
    // A session signed out while the server could not be told (lot 6).
    unawaited(_api.closeLeftSessions());

    // What the phone holds decides (lib/data/launch_plan.dart), never the
    // network: enter, the welcome screen with what was found, or wait.
    final prefs = await SharedPreferences.getInstance();
    String? storedUserId;
    String? refreshToken;
    List<KeyEntry>? keys;
    try {
      storedUserId = await _storage.getUserId();
      refreshToken = await _storage.getRefreshToken();
      keys = await _storage.keysOnPhone();
    } catch (e) {
      // Phone locked, or a launch before its first unlock: not « no key ».
      debugPrint('AuthProvider: keychain unreadable: ${e.runtimeType}');
      keys = null;
    }
    var marker = prefs.getString(_markerKey);
    // A copy that was on its way to becoming an account when the app last
    // stopped (`copy_pending`, review of lot 5, I3).
    final pending = _pendingCopy(prefs);
    _pendingCopyId = pending?.id;
    final copiesHere = keys == null ? const <String>{} : await _copies();
    _copiesAtLaunch = copiesHere;
    if (pending != null && storedUserId == pending.id) {
      if (copiesHere.contains(pending.id)) {
        // Its copy was made, its session kept: the account is this one.
        await prefs.remove(_copyPendingKey);
        _pendingCopyId = null;
        if (pending.said) _copyNotice = const CopyNotice(null);
      } else if (copiesHere.contains(pending.origin)) {
        // Its session was kept but its copy never made (an app of before
        // that fix, killed there): back to the copy it comes from, which
        // goes again — the same account.
        try {
          await _storage.deleteRefreshToken();
          await _storage.deleteUserId();
        } catch (e) {
          debugPrint('AuthProvider: keychain not written: ${e.runtimeType}');
        }
        storedUserId = null;
        refreshToken = null;
        marker = pending.origin;
        await prefs.setString(_markerKey, pending.origin);
      }
    }
    SessionEnd? endOf(String? id) {
      final name = id == null ? null : prefs.getString(_endKey(id));
      return SessionEnd.values.where((e) => e.name == name).firstOrNull;
    }

    final plan = launchPlan(
      storedUserId: storedUserId,
      hasToken: refreshToken != null,
      keys: keys,
      copies: copiesHere,
      marker: marker,
      ended: {
        if (endOf(storedUserId) != null) storedUserId!: endOf(storedUserId)!,
        if (endOf(marker) != null) marker!: endOf(marker)!,
      },
    );
    _undecided = plan is Undecided;
    if (plan is Undecided) {
      notifyListeners();
      return;
    }
    // A copy restored without its key (case 85): the app opens on the copy
    // — there is no session — and asks what became of its account.
    if (plan is RestoredCopy) {
      _copyOnly = true;
      _api.withoutSession = true;
      _found = _offered(otherKeys(keys!, current: plan.userId));
      _hasKey = false;
      _userId = plan.userId;
      _email = null;
      _kind = null;
      _isAuthenticated = true;
      _isOffline = true;
      _isLoading = false;
      notifyListeners();
      unawaited(settleCopy());
      return;
    }
    if (plan is Welcome) {
      // An Android restored or copied from the person's last one holds a
      // restore key (lot 6, case 89): the session it opens, before the
      // welcome screen is shown.
      if (await _restoreAtLaunch({?marker, ...copiesHere}, keys!)) return;
      final welcome = plan;
      _found = _offered(welcome.found);
      _isAuthenticated = false;
      _isOffline = false;
      _userId = null;
      _hasKey = false;
      if (welcome.ended != null) {
        _sessionEnded = welcome.ended!.end;
        _endedUserId = welcome.ended!.userId;
        _endedInvisible = prefs.getBool(_apartKey(welcome.ended!.userId)) ?? false;
        _endedCopyHere = copiesHere.contains(welcome.ended!.userId);
      }
      _isLoading = false;
      notifyListeners();
      return;
    }

    // Enter: the app paints the account's copy right away (0 round-trips).
    // The refresh below then confirms it (profile, tokens) or ends it.
    plan as Enter;
    final entry = keys!.where((k) => k.userId == plan.userId).firstOrNull;
    // A key that is only in the entry Apple synchronizes is written to this
    // device's: a session is reopened by that one (review of lot 5, M11).
    if (entry != null && !entry.device) await _storage.setInvisibleKey(plan.userId, entry.key);
    if (plan.userId != storedUserId) {
      // Its copy and its key are here, but no session yet (the key came by
      // the keychain, case 84): the account goes on, on this phone too.
      await _storage.markInvisibleCreated(plan.userId);
      await _storage.deleteRefreshToken();
      await _storage.setUserId(plan.userId);
      storedUserId = plan.userId;
    }
    _found = _offered(otherKeys(keys, current: plan.userId));
    _hasKey = entry != null;
    _userId = storedUserId;
    // The account the app is in is the current one, whatever was left of
    // an earlier one.
    if (marker != plan.userId) await prefs.setString(_markerKey, plan.userId);
    _email = await _storage.getEmail();
    _isVip = prefs.getBool(_vipKey) ?? false;
    _isAuthenticated = true;
    _isOffline = true; // "not confirmed by the network yet"
    _isLoading = false;
    notifyListeners();

    await _confirmSession(storedUserId);
  }

  /// The server confirms the session of [storedUserId] the app entered
  /// (profile, tokens) or ends it.
  Future<void> _confirmSession(String? storedUserId) async {
    try {
      final result = await _api.tryRestoreSession();
      // This phone's own join, whose answer never came: it lands there now.
      if (result.outcome == RefreshOutcome.joined && await _resumeJoin(storedUserId)) return;
      if (result.outcome == RefreshOutcome.ok) unawaited(_resumeJoin(result.profile?['userId'] as String?));
      // Its key is refused for good, its whole copy is here: the app stays on it.
      if (result.outcome == RefreshOutcome.notFound && storedUserId != null && await _copyWithoutKey(storedUserId)) return;
      switch (result.outcome) {
        case RefreshOutcome.ok:
          // The profile rides along with the refresh — no /me round-trip.
          _applyProfile(result.profile!);
          _isAuthenticated = true;
          _isOffline = false;
          _ws.connect();
          unawaited(_keepSyncedEntry(result.profile!));
          unawaited(_api.keepRestoreKey(result.profile!));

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
          _endedUserId = storedUserId;
          _endedInvisible = isInvisible;
          _endedCopyHere = _copiesAtLaunch.contains(storedUserId);
          _isAuthenticated = false;
          _isOffline = false;
          _userId = null;
          _email = null;
          _kind = null;
          _methods = const [];
          _upsell = null;
          await _storage.deleteEmail();
          _sessionEnded = result.end ?? result.outcome.end;
          if (_sessionEnded != null) await _rememberEnd(storedUserId, _sessionEnded!);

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
    if (_userId != null) {
      await _storage.setUserId(_userId!);
      await _entered(_userId!);
    }
    _isAuthenticated = true;
    _isOffline = false;
    _sessionEnded = null;
    _ws.connect();
    notifyListeners();
    // The server just said what this account is: its synchronized entry,
    // and on an Android the restore key of this session (lot 6, case 89).
    unawaited(_keepSyncedEntry(data));
    unawaited(_api.keepRestoreKey(data));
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
    if (data.containsKey('upsell')) _upsell = UpsellState.fromJson(data['upsell']);
    // When the account was made (chantier 4: never a reminder that day),
    // kept per account for a launch without network.
    final createdAt = data['createdAt'] is String ? DateTime.tryParse(data['createdAt'] as String) : null;
    final owner = _userId;
    if (createdAt != null && owner != null) _noteCreated(owner, createdAt);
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
    final before = _userId;
    _applyProfile(profile);
    _isOffline = false;
    _ws.ensureConnected();
    // Its account was joined by the key into another (lot 5): the phone is
    // in the one that stays now, which becomes the current account.
    final moved = _userId != null && _userId != before;
    if (moved) unawaited(_entered(_userId!));
    unawaited(_keepSyncedEntry(profile));
    unawaited(_api.keepRestoreKey(profile));
    if (wasOffline || moved) notifyListeners();
  }

  /// The live channel says the session ended (chantier 9): the same path as
  /// a request refused with that code.
  void _onLiveMessage(WsMessage message) {
    if (message.event != 'session:ended') return;
    final data = message.data;
    unawaited(_api.sessionEndedByServer(data is Map ? data['code'] as String? : null));
  }

  void _onSessionEnded(SessionEnd end) {
    // A key refused for good, the account's whole copy still here: the app
    // stays open on that copy (plan, choice 10).
    final id = _userId;
    if (end == SessionEnd.notFound && id != null && !_copyOnly) {
      unawaited(_copyWithoutKey(id).then((kept) {
        if (!kept) _sessionOver(end);
      }));
      return;
    }
    _sessionOver(end);
  }

  /// The key of [id] opens nothing any more, for good — refused by the
  /// server, or its account's return was — and this phone still holds the
  /// account's whole copy: it is a copy without its key (plan, choice 10;
  /// review of lot 5, I2 and C3). The app goes on, on it, and what the
  /// server says of its account decides the rest ([settleCopy]). False when
  /// the phone holds no such copy: the session ends, as it always did.
  Future<bool> _copyWithoutKey(String id) async {
    try {
      if (await _api.copyOf?.call(id) == null) return false;
      // The key that opens nothing goes (both entries): kept, the copy
      // would be taken for one whose key arrived, again and again.
      await _storage.forgetAccount(id);
      await _storage.deleteRefreshToken();
      await _storage.deleteUserId();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_markerKey, id);
      await prefs.remove(_endKey(id));
      await prefs.remove(_apartKey(id));
    } catch (e) {
      debugPrint('AuthProvider: the copy could not go on without its key: ${e.runtimeType}');
      return false;
    }
    _copyOnly = true;
    _api.withoutSession = true;
    _hasKey = false;
    _userId = id;
    _email = null;
    _kind = null;
    _methods = const [];
    _upsell = null;
    _isAuthenticated = true;
    _isOffline = true;
    _sessionEnded = null;
    _endedUserId = null;
    _ws.disconnect();
    notifyListeners();
    unawaited(settleCopy());
    return true;
  }

  void _sessionOver(SessionEnd end) {
    _sessionEnded = end;
    _endedUserId = _userId;
    _endedInvisible = isInvisible;
    _endedCopyHere = true; // a session that was running had its copy
    unawaited(_rememberEnd(_userId, end));
    _ws.disconnect();
    _userId = null;
    _isNewAccount = false;
    _hasKey = false;
    _email = null;
    _kind = null;
    _methods = const [];
    _upsell = null;
    unawaited(_storage.deleteEmail());
    _serverSettings = null;
    _isOffline = false;
    _isAuthenticated = false;
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_networkChanges?.cancel());
    _keyWaitTimer?.cancel();
    _api.onOwnKeysJoin = null;
    _api.onOwnJoin = null;
    _api.onKeysMerged = null;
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

/// Case 85, said once: the trackers come from a backup, as they were at
/// [at] (null when the copy never said when it last heard the server).
class CopyNotice {
  final DateTime? at;
  const CopyNotice(this.at);
}

/// How sending a copy to become an account ended.
enum _CopySent { made, deleted, attached, notNow }
