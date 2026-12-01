import 'package:purchases_flutter/purchases_flutter.dart' show Offerings, Package;

import 'package:dian_dian/services/purchase_service.dart';

/// RevenueCat's SDK, in memory: what was asked of it, and what it answers.
class FakeSdk implements RcSdk {
  final calls = <String>[];
  String? user;
  bool premium = false;
  String state = 's1';
  void Function(SdkInfo)? listener;

  SdkInfo get info => SdkInfo(appUserId: user ?? r'$RCAnonymousID:x', premium: premium, stateKey: premium ? state : null);

  @override
  Future<void> configure(String appUserId) async {
    calls.add('configure $appUserId');
    user = appUserId;
  }

  @override
  Future<SdkInfo> logIn(String appUserId) async {
    calls.add('logIn $appUserId');
    user = appUserId;
    return info;
  }

  @override
  Future<void> logOut() async {
    calls.add('logOut');
    user = null;
  }

  @override
  Future<SdkInfo> customerInfo() async => info;

  @override
  Future<SdkInfo> restore() async {
    calls.add('restore');
    return info;
  }

  @override
  Future<SdkInfo> purchase(Package package) async => throw UnimplementedError();

  @override
  Future<Offerings?> offerings() async => null;

  @override
  Future<SdkInfo> syncPurchases() async {
    calls.add('sync');
    return info;
  }

  @override
  void listen(void Function(SdkInfo info) onInfo) => listener = onInfo;

  /// The SDK tells of a change for the customer it is on (a purchase made elsewhere, a restore).
  void tell({bool? premium, String? state}) {
    if (premium != null) this.premium = premium;
    if (state != null) this.state = state;
    listener?.call(info);
  }
}

