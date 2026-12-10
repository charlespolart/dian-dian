import 'dart:async';

import '../data/change_sink.dart';
import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/tracker_lock.dart';
import '../models/page_model.dart';
import '../services/api_service.dart';
import '../services/offer_api.dart';
import '../services/purchase_service.dart';

/// What a restore found (cases 32 to 36): [failed] when the SDK could not
/// restore (case 36); [sdkFound] when the store has Premium for the
/// account; [answer] the server's verify, or null when it could not be asked.
class RestoreAttempt {
  final bool failed;
  final bool sdkFound;
  final Map<String, dynamic>? answer;
  const RestoreAttempt({this.failed = false, this.sdkFound = false, this.answer});
}

/// What a purchase did: [bought] on the store's word; [answer] the server's
/// verify, or null when it could not be asked (cases 28, 29, 31).
class PurchaseAttempt {
  final bool bought;
  final Map<String, dynamic>? answer;

  /// The store's state of the purchase (once-per-purchase key while the server has not answered).
  final String? stateKey;

  /// What the store sheet came to (chantier 2: the purchase journey).
  final PurchaseOutcome outcome;

  /// A subscription still renewing beside the lifetime just bought, as the
  /// SDK sees it: said when the server could not be asked (case 26).
  final Map<String, dynamic>? sdkDouble;
  const PurchaseAttempt({required this.bought, this.answer, this.stateKey, this.outcome = PurchaseOutcome.failed, this.sdkDouble});
}

/// Premium on the phone (chantier 9, lot 4): the server decides.
///
/// The store's « yes » (RevenueCat's SDK) only lights Premium provisionally
/// (case 29), per account and kept on the phone, until the server answers a
/// `verify` — never a sync read nor a profile, which may come before the
/// webhook. A server's « no » turns it off, and the same state of the SDK
/// never lights it again; the SDK's « no » turns nothing off. A verify that
/// could not reach the server is kept and tried again.
class PremiumProvider extends ChangeNotifier {
  static const _prefKey = 'is_premium';
  static const _prefAccountKey = 'is_premium_account';
  static const _identifiedKey = 'rc_identified';
  static String _provisionalKey(String account) => 'premium_provisional_$account';
  static String _refusedKey(String account) => 'premium_refused_$account';
  static String _arrivalKey(String account) => 'premium_arrival_$account';
  static const _cursorEnabledKey = 'cursor_enabled';
  static const _cursorIdKey = 'cursor_id';
  static const maxFreeTrackers = 3;

  bool _serverPremium = false;
  bool _isVip = false;
  bool _cursorEnabled = false;
  String _cursorId = 'cat';
  final PurchaseService _purchaseService;
  final Future<Map<String, dynamic>> Function(String path) _verify;
  final Future<Map<String, dynamic>> Function() _takeBack;

  /// The offer to take trackers back by the purchase (cases 37 to 39).
  final OfferApi offers;
  final Duration? _retryEvery;

  String? _account;
  /// Whether RevenueCat may be identified as [_account] (the server has it, or it was before).
  bool _mayIdentify = false;
  /// The SDK state lighting Premium on the store's word, for [_account].
  String? _provisional;
  /// The SDK state the server said no to, for [_account].
  String? _refused;
  /// The SDK state an arrival was verified for, for [_account] (case 31: once).
  String? _arrivalAsked;
  /// A verify to ask again (the server could not be reached, or RevenueCat for it).
  String? _pending;
  Timer? _retry;
  late final Future<void> _ready;

  bool get isPremium => _serverPremium || _provisional != null || _isVip;

  /// The account whose Premium state the server gave — now, or before and
  /// kept on the phone for it (its copy).
  String? _knownFor;

  /// Whether the session's account's Premium state is known: said by the
  /// server in this launch, or kept on the phone as the server's answer
  /// for that account. Until then nothing is asked of Google for the ads
  /// (chantier 11): a Premium account whose answer comes late never sees
  /// the consent form.
  bool get premiumKnown => _account != null && _knownFor == _account;

  /// Premium on the store's word only: a gesture the server refuses meanwhile
  /// says « Votre achat est en cours de validation. Réessayez dans un instant. »
  bool get isProvisional => !_serverPremium && !_isVip && _provisional != null;
  bool get hasPendingVerify => _pending != null;

  /// Premium from a store purchase (not the VIP flag): a deletion's
  /// confirmation says where a subscription is cancelled (case 65).
  bool get hasPurchase => _serverPremium || _provisional != null;
  int get maxTrackers => isPremium ? 999 : maxFreeTrackers;
  bool get canUseCustomThemes => isPremium;
  bool get canUseAnimatedCursor => isPremium && _cursorEnabled;
  bool get canExportImage => isPremium;
  bool get cursorEnabled => _cursorEnabled;
  String get cursorId => _cursorId;

  PurchaseService get purchaseService => _purchaseService;

  /// [verify]: the server's check (`ApiService.verifyPurchase`); [retryEvery]:
  /// how often a pending verify is asked again (null: only when told to).
  PremiumProvider({
    PurchaseService? purchases,
    Future<Map<String, dynamic>> Function(String path)? verify,
    Future<Map<String, dynamic>> Function()? takeBack,
    OfferApi? offers,
    Duration? retryEvery = const Duration(minutes: 1),
  })  : _purchaseService = purchases ?? PurchaseService(),
        offers = offers ?? ApiOffers(ApiService()),
        _verify = verify ?? ApiService().verifyPurchase,
        _takeBack = takeBack ?? ApiService().takeBackPremium,
        _retryEvery = retryEvery {
    _ready = _init();
  }

  Future<void> _init() async {
    // Load cached state for instant UI on cold start.
    final prefs = await SharedPreferences.getInstance();
    _serverPremium = prefs.getBool(_prefKey) ?? false;
    _cursorEnabled = prefs.getBool(_cursorEnabledKey) ?? false;
    _cursorId = prefs.getString(_cursorIdKey) ?? 'default';
    notifyListeners();
    _purchaseService.onInfo = (info) => unawaited(_onInfo(info));
  }

  /// The session's account (from AuthProvider). RevenueCat is identified as
  /// it once the server has it ([serverKnows]: a profile received), or at
  /// once when it was before: never an anonymous customer.
  Future<void> onAccount(String userId, {required bool serverKnows}) async {
    await _ready;
    final prefs = await SharedPreferences.getInstance();
    if (_account != userId) {
      _account = userId;
      _double = null;
      _provisional = prefs.getString(_provisionalKey(userId));
      _refused = prefs.getString(_refusedKey(userId));
      _arrivalAsked = prefs.getString(_arrivalKey(userId));
      _pending = null;
      // The cached server answer is the account's it was read for; an app
      // 1.4.0 kept none with it: it is this one (review of lot 4, minor 3).
      final cachedFor = prefs.getString(_prefAccountKey);
      if (cachedFor == null) {
        await prefs.setString(_prefAccountKey, userId);
      } else if (cachedFor != userId) {
        _serverPremium = false;
      }
      // The server's answer kept for this account: known at once.
      if (prefs.containsKey(_prefKey) && (cachedFor == null || cachedFor == userId)) _knownFor = userId;
      notifyListeners();
    }
    _mayIdentify = serverKnows || prefs.getString(_identifiedKey) == userId;
    await ensureIdentified();
  }

  /// RevenueCat identified as the session's account, asked again when it is
  /// not (a log-in that failed on a change of account): true when it is.
  /// Nothing is bought, restored or synced otherwise — it would land on the
  /// previous account's customer (review of lot 4, I4).
  Future<bool> ensureIdentified() async {
    final account = _account;
    if (account == null) return false;
    if (_purchaseService.identifiedAs == account) return true;
    if (!_mayIdentify) return false;
    await _purchaseService.identify(account);
    if (_purchaseService.identifiedAs != account || _account != account) return false;
    await (await SharedPreferences.getInstance()).setString(_identifiedKey, account);
    return true;
  }

  /// The account was deleted, or erased by the server: RevenueCat forgets
  /// its customer (nothing can be bought from the welcome screen).
  Future<void> forgetAccount() async {
    final account = _account;
    await _purchaseService.forget();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_identifiedKey);
    if (account != null) {
      for (final key in [_provisionalKey(account), _refusedKey(account), _arrivalKey(account)]) {
        await prefs.remove(key);
      }
    }
    _account = null;
    _provisional = null;
    _pending = null;
    // Nothing kept of the server's answer: written « false » without an
    // account, the next account would take it for its own and be « known
    // free » at once — the consent form for a Premium one (review, m2).
    _serverPremium = false;
    _knownFor = null;
    _double = null; // nothing of that customer is said any more (review, m2)
    await prefs.remove(_prefKey);
    await prefs.remove(_prefAccountKey);
    notifyListeners();
  }

  /// A lifetime held while a subscription still renews, as the SDK last
  /// said it for the session's account (case 26, at launch — chantier 2).
  Map<String, dynamic>? get double => _double;
  Map<String, dynamic>? _double;

  /// What the SDK says of the account: a « yes » the server has not given
  /// lights Premium provisionally and asks the server (an arrival without a
  /// gesture, case 31) — once per state of the SDK; a « no » changes nothing.
  /// Its word on a double payment is kept for the account ([double]).
  Future<void> _onInfo(SdkInfo info) async {
    final account = _account;
    if (account != null && info.appUserId == account && !_sameDouble(info.double, _double)) {
      _double = info.double;
      notifyListeners();
    }
    if (account == null || info.appUserId != account || !info.premium || info.stateKey == null) return;
    if (_serverPremium || info.stateKey == _refused) return;
    await _light(account, info.stateKey!);
    if (_arrivalAsked == info.stateKey) return;
    _arrivalAsked = info.stateKey;
    await (await SharedPreferences.getInstance()).setString(_arrivalKey(account), info.stateKey!);
    final answer = await _ask('arrival');
    if (answer != null && answer['checked'] == true) onArrival?.call(answer);
  }

  Future<void> _light(String account, String state) async {
    if (_provisional == state) return;
    _provisional = state;
    await (await SharedPreferences.getInstance()).setString(_provisionalKey(account), state);
    notifyListeners();
  }

  /// Asks the server to check with RevenueCat; its answer is the only thing
  /// that ends the provisional « yes ». Null when it could not be asked.
  Future<Map<String, dynamic>?> _ask(String path) async {
    final account = _account;
    if (account == null) return null;
    Map<String, dynamic> answer;
    try {
      answer = await _verify(path);
    } catch (e) {
      debugPrint('PremiumProvider verify ($path) not reached: ${e.runtimeType}');
      _keepPending(path);
      return null;
    }
    if (_account != account) return answer; // the session changed meanwhile
    if (answer['checked'] != true) {
      _keepPending(path);
      return answer;
    }
    _pending = null;
    _retry?.cancel();
    final premium = answer['premium'] == true;
    final prefs = await SharedPreferences.getInstance();
    if (!premium && _provisional != null) {
      _refused = _provisional;
      await prefs.setString(_refusedKey(account), _refused!);
    }
    _provisional = null;
    await prefs.remove(_provisionalKey(account));
    await _setServerPremium(premium);
    return answer;
  }

  void _keepPending(String path) {
    // A restore or a purchase is a stronger question than an arrival: kept.
    if (_pending == null || _pending == 'arrival') _pending = path;
    final every = _retryEvery;
    if (every == null || (_retry?.isActive ?? false)) return;
    _retry = Timer(every, () => unawaited(retryPendingVerify()));
  }

  /// Asks again a verify that could not be answered (a sync that reached the
  /// server, the app back in front, or the timer).
  Future<void> retryPendingVerify() async {
    final path = _pending;
    if (path == null) return;
    _pending = null;
    await _ask(path);
  }

  /// Buy a specific RC package (monthly / yearly / lifetime): on the store's
  /// word Premium is lit at once, then the server checks (cases 28, 29).
  Future<PurchaseAttempt> purchasePackage(Package package) async {
    final account = _account;
    if (!await ensureIdentified()) return const PurchaseAttempt(bought: false);
    final result = await _purchaseService.purchasePackage(package);
    final info = result.info;
    if (info == null || account == null) return PurchaseAttempt(bought: false, outcome: result.outcome);
    if (info.premium && info.stateKey != null) await _light(account, info.stateKey!);
    return PurchaseAttempt(
      bought: info.premium,
      answer: await _ask('purchase'),
      stateKey: info.stateKey,
      outcome: result.outcome,
      sdkDouble: info.double,
    );
  }

  /// « Restaurer les achats »: the SDK, then always the server (cases 32 to 36).
  Future<RestoreAttempt> restorePurchases() async {
    final account = _account;
    if (!await ensureIdentified()) return const RestoreAttempt(failed: true);
    final info = await _purchaseService.restore();
    if (info == null || account == null) return const RestoreAttempt(failed: true);
    if (info.premium && info.stateKey != null && info.stateKey != _refused) await _light(account, info.stateKey!);
    return RestoreAttempt(sdkFound: info.premium, answer: await _ask('restore'));
  }

  /// A join RevenueCat did not follow (case 25): once identified as the
  /// account the phone arrived on, the store's purchases go to RevenueCat
  /// under it, then the server checks.
  Future<void> followPurchasesAfterJoin() async {
    if (!await ensureIdentified()) return; // not identified: the next arrival does it
    await _purchaseService.syncPurchases();
    await _ask('arrival');
  }

  /// « Reprendre mon Premium » (case 44): the server moves the purchase back;
  /// its answer is the server's word on Premium.
  Future<Map<String, dynamic>> takeBackPremium() async {
    final answer = await _takeBack();
    if (answer['ok'] == true) await _setServerPremium(answer['premium'] == true);
    return answer;
  }

  /// Premium the store brought without a gesture and the server confirmed
  /// (case 31, second path): the shell says it.
  void Function(Map<String, dynamic> answer)? onArrival;

  /// What the server says in a read (the copy's sync, a profile): it sets
  /// Premium, but never ends the store's provisional « yes » — a read can
  /// come before the webhook; only a verify ends it.
  Future<void> applyServerPremium(bool serverPremium) async {
    await _ready;
    // Known now, even when nothing changes (a free account is already false).
    final account = _account;
    if (account != null && _knownFor != account) {
      _knownFor = account;
      if (serverPremium == _serverPremium) notifyListeners();
    }
    if (serverPremium != _serverPremium) await _setServerPremium(serverPremium);
    // The server answers: a log-in that failed is tried again.
    if (_account != null && _purchaseService.identifiedAs != _account) await ensureIdentified();
    if (_pending != null) unawaited(retryPendingVerify()); // the server answers: ask again
  }

  /// Set VIP status (from AuthProvider).
  void setVip(bool value) {
    _isVip = value;
    notifyListeners();
  }

  /// Ids of the trackers locked by the free tier: the user's kept ones stay
  /// open, else the most active (see `lockedTrackerIdsFor`). Never the list
  /// position, which would make the limit trivial to bypass by reordering.
  Set<String> lockedTrackerIds(List<PageModel> allPages) =>
      lockedTrackerIdsFor(allPages, premium: isPremium, maxTrackers: maxFreeTrackers);

  /// Apply settings from server (called after login / session restore).
  void applyServerSettings({String? cursorId, bool? cursorEnabled}) {
    bool changed = false;
    if (cursorId != null && cursorId != _cursorId) {
      _cursorId = cursorId;
      changed = true;
    }
    if (cursorEnabled != null && cursorEnabled != _cursorEnabled) {
      _cursorEnabled = cursorEnabled;
      changed = true;
    }
    if (changed) {
      SharedPreferences.getInstance().then((prefs) {
        prefs.setBool(_cursorEnabledKey, _cursorEnabled);
        prefs.setString(_cursorIdKey, _cursorId);
      });
      notifyListeners();
    }
  }

  /// Toggle animated cursor on/off.
  Future<void> setCursorEnabled(bool value) async {
    if (!SettingsSink.allows()) return;
    _cursorEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cursorEnabledKey, value);
    notifyListeners();
    SettingsSink.record('cursor', {'id': _cursorId, 'enabled': value}).ignore();
  }

  /// Set which cursor to use (for future multiple cursors).
  Future<void> setCursorId(String id) async {
    if (!SettingsSink.allows()) return;
    _cursorId = id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cursorIdKey, id);
    notifyListeners();
    SettingsSink.record('cursor', {'id': id, 'enabled': _cursorEnabled}).ignore();
  }

  Future<void> _setServerPremium(bool value) async {
    _serverPremium = value;
    if (_account != null) _knownFor = _account;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, value);
    final account = _account;
    if (account != null) await prefs.setString(_prefAccountKey, account);
    notifyListeners();
  }

  /// Its work outlives it: an account forgotten, or a state saved, ends
  /// after the provider is gone (the app's tree going away while RevenueCat
  /// signs out) — the work ends, the word to listeners that are gone is
  /// dropped.
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    super.dispose();
  }
}

bool _sameDouble(Map<String, dynamic>? a, Map<String, dynamic>? b) =>
    (a == null && b == null) || (a != null && b != null && a['store'] == b['store'] && a['product'] == b['product'] && a['cancelUrl'] == b['cancelUrl']);
