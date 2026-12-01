import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:purchases_flutter/purchases_flutter.dart';

import 'revenue_cat_config.dart';

/// What the SDK says of a customer: who it is, whether the `premium`
/// entitlement is active, and a key of that state (the purchase behind it),
/// so that a « yes » refused by the server is never taken again for the
/// same state.
@immutable
class SdkInfo {
  final String appUserId;
  final bool premium;
  final String? stateKey;
  const SdkInfo({required this.appUserId, required this.premium, required this.stateKey});
}

/// The part of RevenueCat's SDK the app uses: the injection seam of the tests.
abstract class RcSdk {
  Future<void> configure(String appUserId);
  Future<SdkInfo> logIn(String appUserId);
  Future<void> logOut();
  Future<SdkInfo> customerInfo();
  Future<SdkInfo> purchase(Package package);
  Future<SdkInfo> restore();
  Future<Offerings?> offerings();

  /// The store's purchases sent to RevenueCat without a dialog (after a join it did not follow).
  Future<SdkInfo> syncPurchases();
  void listen(void Function(SdkInfo info) onInfo);
}

/// The real SDK.
class _PurchasesSdk implements RcSdk {
  static SdkInfo _of(CustomerInfo info, String appUserId) {
    final premium = info.entitlements.active[RevenueCatConfig.premiumEntitlement];
    return SdkInfo(
      appUserId: appUserId,
      premium: premium != null,
      stateKey: premium == null
          ? null
          : '${premium.store.name}|${premium.productIdentifier}|${premium.originalPurchaseDate}|${premium.latestPurchaseDate}',
    );
  }

  @override
  Future<void> configure(String appUserId) async {
    await Purchases.setLogLevel(kReleaseMode ? LogLevel.warn : LogLevel.debug);
    await Purchases.configure(PurchasesConfiguration(RevenueCatConfig.apiKeyForPlatform()!)..appUserID = appUserId);
  }

  @override
  Future<SdkInfo> logIn(String appUserId) async => _of((await Purchases.logIn(appUserId)).customerInfo, appUserId);

  @override
  Future<void> logOut() async {
    if (await Purchases.isAnonymous) return;
    await Purchases.logOut();
  }

  @override
  Future<SdkInfo> customerInfo() async => _of(await Purchases.getCustomerInfo(), await Purchases.appUserID);

  @override
  Future<SdkInfo> purchase(Package package) async =>
      _of((await Purchases.purchase(PurchaseParams.package(package))).customerInfo, await Purchases.appUserID);

  @override
  Future<SdkInfo> restore() async => _of(await Purchases.restorePurchases(), await Purchases.appUserID);

  @override
  Future<Offerings?> offerings() => Purchases.getOfferings();

  @override
  Future<SdkInfo> syncPurchases() async {
    await Purchases.syncPurchases();
    return _of(await Purchases.getCustomerInfo(), await Purchases.appUserID);
  }

  @override
  void listen(void Function(SdkInfo info) onInfo) {
    Purchases.addCustomerInfoUpdateListener((info) async => onInfo(_of(info, await Purchases.appUserID)));
  }
}

/// RevenueCat for the app (chantier 9, lot 4).
///
/// Never an anonymous customer (principle 3): the SDK is configured only
/// once an account the server knows is there, under that account's id
/// ([identify]); a change of account logs in under the new one; signing out
/// never goes back to anonymous — the SDK stays on the last account, and
/// nothing can be bought outside a session. Only a deletion, or an account
/// the server erased, makes the SDK forget its customer ([forget]): else it
/// would make the deleted customer live again.
///
/// What the SDK says is only ever a provisional « yes » (lib/providers/
/// premium_provider.dart): the server decides.
class PurchaseService {
  static final PurchaseService _instance = PurchaseService.custom();
  factory PurchaseService() => _instance;

  /// The injection seam of the tests (a fake SDK).
  PurchaseService.custom({RcSdk? sdk, bool? apiKeyAvailable})
      : _sdk = sdk ?? _PurchasesSdk(),
        _hasKey = apiKeyAvailable ?? RevenueCatConfig.apiKeyForPlatform() != null;

  final RcSdk _sdk;
  final bool _hasKey;
  bool _configured = false;
  String? _identifiedAs;
  Offerings? _offerings;
  Completer<void> _identified = Completer<void>();

  /// What the SDK says of the account it is identified as: never of another customer.
  void Function(SdkInfo info)? onInfo;

  /// The account the SDK is identified as, or null (none yet, or forgotten).
  String? get identifiedAs => _identifiedAs;
  Offerings? get offerings => _offerings;
  Offering? get currentOffering => _offerings?.current;

  /// Completes once the SDK is identified as an account (the paywall waits for it).
  Future<void> get whenIdentified => _identified.future;

  /// Identifies the SDK as [userId]: configured under it the first time, a
  /// log-in when the account changes, nothing when it is the same. A log-in
  /// that fails leaves the SDK on the previous account: [identifiedAs] says
  /// so, and nothing is bought there (PremiumProvider.ensureIdentified). Two
  /// calls for one account at once share one identification.
  Future<void> identify(String userId) {
    if (!_hasKey || _identifiedAs == userId) return Future.value();
    if (_identifyingAs == userId && _identifying != null) return _identifying!;
    _identifyingAs = userId;
    return _identifying = _identify(userId).whenComplete(() {
      if (_identifyingAs == userId) {
        _identifying = null;
        _identifyingAs = null;
      }
    });
  }

  Future<void> _identify(String userId) async {
    SdkInfo? info;
    try {
      if (!_configured) {
        await _sdk.configure(userId);
        _configured = true;
        _sdk.listen(_heard);
        _identifiedAs = userId;
        if (!_identified.isCompleted) _identified.complete();
        info = await _sdk.customerInfo();
      } else {
        info = await _sdk.logIn(userId);
        _identifiedAs = userId;
        if (!_identified.isCompleted) _identified.complete();
      }
    } catch (e) {
      debugPrint('PurchaseService.identify failed: ${e.runtimeType}');
    }
    if (info != null) _heard(info);
    if (_identifiedAs == userId) unawaited(_refreshOfferings());
  }

  Future<void>? _identifying;
  String? _identifyingAs;

  /// The account was deleted, or erased by the server: the SDK forgets its
  /// customer and goes back to anonymous — nothing can be bought there, the
  /// welcome screen has no paywall.
  Future<void> forget() async {
    if (_identifiedAs == null) return;
    _identifiedAs = null;
    _identified = Completer<void>();
    try {
      await _sdk.logOut();
    } catch (e) {
      debugPrint('PurchaseService.forget failed: ${e.runtimeType}');
    }
  }

  void _heard(SdkInfo info) {
    if (_identifiedAs == null || info.appUserId != _identifiedAs) return; // another customer's
    onInfo?.call(info);
  }

  /// Buys [package] for the account. Null when it was cancelled or failed;
  /// else what the SDK says (Premium on its word, to be verified).
  Future<SdkInfo?> purchasePackage(Package package) async {
    if (_identifiedAs == null) return null;
    try {
      final info = await _sdk.purchase(package);
      _heard(info);
      return info.appUserId == _identifiedAs ? info : null;
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code != PurchasesErrorCode.purchaseCancelledError) debugPrint('PurchaseService.purchasePackage error: ${e.message}');
      return null;
    }
  }

  /// « Restaurer les achats » (Apple requirement): what the SDK found for the
  /// account, or null when it failed (case 36) or no account is there.
  Future<SdkInfo?> restore() async {
    if (_identifiedAs == null) return null;
    try {
      final info = await _sdk.restore();
      _heard(info);
      return info.appUserId == _identifiedAs ? info : null;
    } catch (e) {
      debugPrint('PurchaseService.restore failed: ${e.runtimeType}');
      return null;
    }
  }

  /// The store's purchases, sent to RevenueCat under the account without a
  /// dialog (after a join RevenueCat did not follow, case 25).
  Future<void> syncPurchases() async {
    if (_identifiedAs == null) return;
    try {
      _heard(await _sdk.syncPurchases());
    } catch (e) {
      debugPrint('PurchaseService.syncPurchases failed: ${e.runtimeType}');
    }
  }

  Future<void> _refreshOfferings() async {
    try {
      _offerings = await _sdk.offerings();
    } catch (e) {
      debugPrint('PurchaseService offerings failed: ${e.runtimeType}');
    }
  }

  /// The offerings, once identified (the paywall's).
  Future<Offerings?> loadOfferings() async {
    if (_identifiedAs == null) return null;
    if (_offerings == null) await _refreshOfferings();
    return _offerings;
  }
}
