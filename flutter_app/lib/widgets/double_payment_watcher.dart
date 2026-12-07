import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/double_payment.dart';
import '../providers/premium_provider.dart';
import 'purchase_reply_dialog.dart';

export '../data/double_payment.dart' show DoublePaymentReminder;

/// Case 26 at launch (chantier 2, docs/PRICING.md « Le paywall », point 5):
/// a lifetime held while a subscription still renews — a second account, a
/// payment being retried — is said with the subscription to cancel and
/// where ([PurchaseReplies.sayDouble], the window a purchase already says
/// it with), once the SDK tells it ([PremiumProvider.double]); at most once
/// a week — a purchase's saying counts —, never over another window of the
/// app, and only once [enabled]: the app has landed and said its own
/// windows (« Quoi de neuf », a restored copy, an invitation…), never on
/// the splash or the welcome screen (review of chantier 2, m14, m2).
class DoublePaymentWatcher extends StatefulWidget {
  const DoublePaymentWatcher({super.key, required this.enabled, required this.child});

  final bool enabled;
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
  void didUpdateWidget(DoublePaymentWatcher old) {
    super.didUpdateWidget(old);
    if (widget.enabled && !old.enabled) _heard();
  }

  @override
  void dispose() {
    _premium?.removeListener(_heard);
    super.dispose();
  }

  void _heard() {
    if (!widget.enabled || _saying || _premium?.double == null) return;
    _saying = true;
    unawaited(_say().whenComplete(() => _saying = false));
  }

  Future<void> _say() async {
    final prefs = await SharedPreferences.getInstance();
    if (!DoublePaymentReminder.due(prefs, DateTime.now())) return;
    // Never over another window: it waits for the screen to be on top.
    while (mounted && widget.enabled && !_onTop()) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    final double = _premium?.double;
    // Said meanwhile (a purchase's reply, behind the window it waited for): not twice (review, I-1).
    if (!mounted || !widget.enabled || double == null || !DoublePaymentReminder.due(prefs, DateTime.now())) return;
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
