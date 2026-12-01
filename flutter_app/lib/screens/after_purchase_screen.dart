import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import 'identity_flow.dart';

/// Right after a purchase without an account (chantier 9, lot 4, case 12):
/// a full screen — « Votre Premium est actif. Créez votre compte… » — with
/// the three identity buttons and « Plus tard ». Once per purchase.
class AfterPurchase {
  AfterPurchase._();

  static String _shownKey(String purchaseKey) => 'after_purchase_shown_$purchaseKey';

  /// Shows case 12's screen unless it was shown for [purchaseKey] already
  /// (RevenueCat's id of the purchase, else the store's state; empty when
  /// neither is known: shown). [track]: the product events (shown, later,
  /// accepted).
  static Future<void> maybeShow(
    BuildContext context, {
    required String purchaseKey,
    required void Function(String event) track,
    required Future<void> Function(BuildContext context, IdentityProof proof) onExists,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (purchaseKey.isNotEmpty) {
      if (prefs.getBool(_shownKey(purchaseKey)) == true) return;
      await prefs.setBool(_shownKey(purchaseKey), true);
    }
    if (!context.mounted) return;
    track('after_purchase.shown');
    var later = false;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => IdentityFlowScreen(
        door: IdentityDoor.create,
        intro: context.read<LanguageProvider>().t('afterPurchase.message'),
        onLater: () => later = true,
        onExists: onExists,
      ),
    ));
    if (later) {
      track('after_purchase.later');
    } else if (context.mounted && context.read<AuthProvider?>()?.kind == 'attached') {
      track('after_purchase.accepted');
    }
  }
}
