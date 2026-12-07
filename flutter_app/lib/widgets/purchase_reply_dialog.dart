import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/purchase_replies.dart';
import '../providers/language_provider.dart';
import '../providers/premium_provider.dart';
import '../screens/after_purchase_screen.dart';
import '../screens/identity_flow.dart';
import '../screens/take_back_offer_screen.dart';
import '../services/api_service.dart';
import '../services/events_service.dart';
import 'account_section.dart';
import 'confirm_dialog.dart';
import 'message_dialog.dart';
import '../data/double_payment.dart';

/// Shows what a purchase, a restore or an arrival answered
/// (lib/data/purchase_replies.dart): its message and button, case 12's
/// screen, the purchase too many (case 26) — and hands the offer to
/// [onOffer] (cases 33, 37).
class PurchaseReplies {
  PurchaseReplies._();

  /// Whether this phone buys through Apple (else Google).
  static bool get apple => defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS;

  static Future<void> say(
    BuildContext context,
    PurchaseReply reply, {
    Future<void> Function(BuildContext context, Map<String, dynamic> offer)? onOffer,
    void Function(String event)? track,
  }) async {
    final lang = context.read<LanguageProvider>();
    final record = track ?? (String e) => unawaited(EventsService().track(e));
    record(reply.event);
    final message = reply.message;
    if (message != null) {
      final action = reply.actions.isEmpty ? null : reply.actions.first;
      if (action == null) {
        await MessageDialog.show(context, message: message);
      } else {
        final go = await ConfirmDialog.show(
          context,
          title: '',
          message: message,
          confirmLabel: lang.t(action == ReplyAction.signIn ? 'identity.signIn' : 'premium.takeBack'),
          cancelLabel: lang.t('common.ok'),
        );
        if (go == true && context.mounted) {
          if (action == ReplyAction.signIn) {
            await Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const IdentityFlowScreen(door: IdentityDoor.signIn, onExists: AccountSection.openAccountExists),
            ));
          } else {
            await takeBackPremium(context, track: record);
          }
        }
      }
    }
    if (!context.mounted) return;
    if (reply.afterPurchase) {
      await AfterPurchase.maybeShow(context, purchaseKey: reply.purchaseKey ?? '', track: record, onExists: AccountSection.openAccountExists);
    }
    // Cases 33, 37: the offer to take trackers back, after the message.
    final offer = reply.offer;
    if (offer != null && context.mounted) await (onOffer ?? (BuildContext c, Map<String, dynamic> o) => TakeBackOffer.show(c, o))(context, offer);
    final double = reply.double;
    if (double != null && context.mounted) await sayDouble(context, double);
  }

  /// Case 26: the purchase too many, and where to cancel it.
  static Future<void> sayDouble(BuildContext context, Map<String, dynamic> double) async {
    final lang = context.read<LanguageProvider>();
    // Counted for the weekly reminder at launch: never said twice in a row (chantier 2).
    unawaited(SharedPreferences.getInstance().then((prefs) => DoublePaymentReminder.shown(prefs, DateTime.now())));
    final go = await ConfirmDialog.show(
      context,
      title: '',
      message: doubleMessage(double, lang.t),
      confirmLabel: lang.t('double.manage'),
      cancelLabel: lang.t('common.ok'),
    );
    final url = Uri.tryParse(double['cancelUrl'] as String? ?? '');
    if (go == true && url != null) await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  /// « Reprendre mon Premium » (case 44): « Premium repris. », or how to
  /// take it back by a restore when RevenueCat could not move it.
  static Future<void> takeBackPremium(BuildContext context, {void Function(String event)? track}) async {
    final lang = context.read<LanguageProvider>();
    Map<String, dynamic> answer;
    try {
      answer = await context.read<PremiumProvider>().takeBackPremium();
    } on ApiException {
      answer = const {'ok': false};
    } catch (_) {
      if (context.mounted) await MessageDialog.show(context, message: lang.t('email.network'));
      return;
    }
    if (!context.mounted) return;
    if (answer['ok'] == true) {
      (track ?? (String e) => unawaited(EventsService().track(e)))('premium.taken_back');
      await MessageDialog.show(context, message: lang.t('premium.takenBack'));
      return;
    }
    final store = answer['store'] == 'google' || (answer['store'] == null && !apple) ? 'google' : 'apple';
    await MessageDialog.show(context, message: lang.t('premium.takeBack.fallback.$store'));
  }
}
