import 'dart:async';

import 'package:purchases_flutter/purchases_flutter.dart' show Offerings, Package;

import 'package:dian_dian/services/purchase_service.dart';

/// RevenueCat's SDK, in memory: what was asked of it, and what it answers.
class FakeSdk implements RcSdk {
  final calls = <String>[];
  String? user;
  bool premium = false;
  String state = 's1';
  void Function(SdkInfo)? listener;
  var listens = 0;

  /// RevenueCat unreachable for a log-in (an account switch that fails).
  bool failLogIn = false;

  /// Reading the customer fails (right after configure).
  bool failCustomerInfo = false;

  /// What the next purchase does: null buys; an error is thrown as the store would.
  Object? purchaseError;

  /// A lifetime held while a subscription renews (the server's `double` shape).
  Map<String, dynamic>? double;

  /// The ids the store says are eligible for their trial (iOS), or an error.
  Set<String> eligible = {};
  Object? eligibilityError;
  final askedEligibility = <List<String>>[];

  /// When the entitlement is in a store trial: the trial's start.
  DateTime? trialSince;

  SdkInfo get info => SdkInfo(appUserId: user ?? r'$RCAnonymousID:x', premium: premium, stateKey: premium ? state : null, double: double, trialSince: premium ? trialSince : null);

  @override
  Future<void> configure(String appUserId) async {
    calls.add('configure $appUserId');
    user = appUserId;
  }

  @override
  Future<SdkInfo> logIn(String appUserId) async {
    calls.add('logIn $appUserId');
    if (failLogIn) throw Exception('RevenueCat unreachable');
    user = appUserId;
    return info;
  }

  /// When set, signing out waits for it (RevenueCat slow to answer).
  Completer<void>? logOutGate;

  @override
  Future<void> logOut() async {
    calls.add('logOut');
    final gate = logOutGate;
    if (gate != null) await gate.future;
    user = null;
  }

  @override
  Future<SdkInfo> customerInfo() async {
    if (failCustomerInfo) throw Exception('RevenueCat unreachable');
    return info;
  }

  @override
  Future<SdkInfo> restore() async {
    calls.add('restore');
    return info;
  }

  /// When set, a purchase waits for it (the store sheet open, then the server checking).
  Completer<void>? purchaseGate;

  @override
  Future<SdkInfo> purchase(Package package) async {
    calls.add('purchase ${package.identifier}');
    final gate = purchaseGate;
    if (gate != null) await gate.future;
    final error = purchaseError;
    if (error != null) throw error;
    premium = true;
    return info;
  }

  @override
  Future<Set<String>> trialEligibility(List<String> productIds) async {
    askedEligibility.add(productIds);
    final error = eligibilityError;
    if (error != null) throw error;
    return eligible;
  }

  /// What RevenueCat offers (null: nothing, as RevenueCat unreachable).
  Offerings? offerings$;

  var offeringsAsked = 0;

  @override
  Future<Offerings?> offerings() async {
    offeringsAsked++;
    return offerings$;
  }

  @override
  Future<SdkInfo> syncPurchases() async {
    calls.add('sync');
    return info;
  }

  @override
  void listen(void Function(SdkInfo info) onInfo) {
    listens++;
    listener = onInfo;
  }

  /// The SDK tells of a change for the customer it is on (a purchase made elsewhere, a restore).
  void tell({bool? premium, String? state}) {
    if (premium != null) this.premium = premium;
    if (state != null) this.state = state;
    listener?.call(info);
  }
}

