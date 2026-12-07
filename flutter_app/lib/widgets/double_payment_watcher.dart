import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/premium_provider.dart';
import 'purchase_reply_dialog.dart';

/// How often a lifetime paid on top of a renewing subscription is said
/// again at launch: once a week at most (chantier 2).
class DoublePaymentReminder {
  static const key = 'double_payment_shown_at';
  static const every = Duration(days: 7);

  static bool due(SharedPreferences prefs, DateTime now) {
    final last = DateTime.tryParse(prefs.getString(key) ?? '');
    return last == null || now.difference(last) >= every;
  }

  static Future<void> shown(SharedPreferences prefs, DateTime now) => prefs.setString(key, now.toIso8601String());
}

/// Case 26 at launch (chantier 2, docs/PRICING.md « Le paywall », point 5):
/// a lifetime held while a subscription still renews — a second account, a
/// payment being retried — is said with the subscription to cancel and
/// where ([PurchaseReplies.sayDouble], the window a purchase already says
/// it with), once the SDK tells it ([PremiumProvider.double]); at most once
/// a week, never over another window of the app.
class DoublePaymentWatcher extends StatefulWidget {
  const DoublePaymentWatcher({super.key, required this.child});

  final Widget child;

  @override
  State<DoublePaymentWatcher> createState() => _DoublePaymentWatcherState();
}

class _DoublePaymentWatcherState extends State<DoublePaymentWatcher> {
  PremiumProvider? _premium;
  bool _saying = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final premium = context.read<PremiumProvider>();
    if (!identical(premium, _premium)) {
      _premium?.removeListener(_heard);
      _premium = premium..addListener(_heard);
      _heard();
    }
  }

  @override
  void dispose() {
    _premium?.removeListener(_heard);
    super.dispose();
  }

  void _heard() {
    if (_saying || _premium?.double == null) return;
    _saying = true;
    unawaited(_say().whenComplete(() => _saying = false));
  }

  Future<void> _say() async {
    final prefs = await SharedPreferences.getInstance();
    if (!DoublePaymentReminder.due(prefs, DateTime.now())) return;
    // Never over another window: it waits for the screen to be on top.
    while (mounted && !_onTop()) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    final double = _premium?.double;
    if (!mounted || double == null) return;
    await DoublePaymentReminder.shown(prefs, DateTime.now());
    if (mounted) await PurchaseReplies.sayDouble(context, double);
  }

  bool _onTop() {
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return false;
    return ModalRoute.of(context)?.isCurrent ?? true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
