import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/premium_notices.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../providers/pages_provider.dart';
import '../providers/premium_provider.dart';
import '../screens/identity_flow.dart';
import '../services/events_service.dart';
import 'account_section.dart';
import 'confirm_dialog.dart';
import 'keep_trackers_dialog.dart';
import 'message_dialog.dart';
import 'purchase_reply_dialog.dart';

/// Says a notice of a Premium that changed from elsewhere (chantier 9, lot 4,
/// cases 40, 43, 44, 47; lib/data/premium_notices.dart), with its button;
/// then, when the account is free again with more than 3 trackers, the
/// choice of the open ones (locked, not erased).
class PremiumNotices {
  PremiumNotices._();

  static Future<void> say(BuildContext context, Map<String, dynamic> notice) async {
    final lang = context.read<LanguageProvider>();
    final invisible = context.read<AuthProvider>().isInvisible;
    final premium = context.read<PremiumProvider>();
    String? deadline;
    if (notice['kind'] == 'premium_ended' && invisible) {
      // Case 47: an offer of trackers still open is recalled, with its date.
      try {
        final offer = await premium.offers.offer();
        final available = offer['available'];
        if (available is Map) deadline = available['deadline'] as String?;
      } catch (_) {
        // Offline: said without it.
      }
      if (!context.mounted) return;
    }
    final reply = premiumNoticeReply(notice, invisible: invisible, t: lang.t, date: lang.shortDate, offerDeadline: deadline);
    if (reply == null) return;
    unawaited(EventsService().track(reply.event));
    if (reply.identityScreen) {
      // Case 47 on an invisible account: the three identity buttons and « Plus tard ».
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => IdentityFlowScreen(door: IdentityDoor.create, intro: reply.message, onLater: () {}, onExists: AccountSection.openAccountExists),
      ));
    } else if (reply.actions.isEmpty) {
      await MessageDialog.show(context, message: reply.message);
    } else {
      final action = reply.actions.first;
      final go = await ConfirmDialog.show(
        context,
        title: '',
        message: reply.message,
        confirmLabel: lang.t(switch (action) {
          NoticeAction.create => 'identity.create',
          NoticeAction.signIn => 'identity.signIn',
          NoticeAction.takeBack => 'premium.takeBack',
        }),
        cancelLabel: lang.t('common.ok'),
      );
      if (go == true && context.mounted) {
        if (action == NoticeAction.takeBack) {
          await PurchaseReplies.takeBackPremium(context);
        } else {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => IdentityFlowScreen(
              door: action == NoticeAction.create ? IdentityDoor.create : IdentityDoor.signIn,
              onExists: AccountSection.openAccountExists,
            ),
          ));
        }
      }
    }
    if (!context.mounted || !reply.chooseOpenTrackers) return;
    if (!premium.isPremium && context.read<PagesProvider>().pages.length > PremiumProvider.maxFreeTrackers) {
      await KeepTrackersDialog.show(context, maxTrackers: PremiumProvider.maxFreeTrackers);
    }
  }
}
