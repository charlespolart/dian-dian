import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/purchase_replies.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../providers/premium_provider.dart';
import 'connection_needed_dialog.dart';
import 'offer_line.dart';
import 'purchase_reply_dialog.dart';

/// The settings' rows of the purchase, under the Premium tile (2.0.1,
/// Charles: the order made logical — they lay under the account, far from
/// Premium): the offer to take trackers back (case 39), then « Restaurer les
/// achats » (cases 32 to 36), for every account (case 10).
class PurchaseRows extends StatelessWidget {
  /// The settings' row.
  final Widget Function(String label, VoidCallback onTap) tile;

  const PurchaseRows({super.key, required this.tile});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OfferLine(),
        tile(lang.t('account.restore'), () => _restore(context)),
      ],
    );
  }

  /// « Restaurer les achats »: always an answer.
  Future<void> _restore(BuildContext context) async {
    if (await ConnectionNeededDialog.blockIfOffline(context)) return;
    if (!context.mounted) return;
    final lang = context.read<LanguageProvider>();
    final invisible = context.read<AuthProvider>().isInvisible;
    final attempt = await context.read<PremiumProvider>().restorePurchases();
    if (!context.mounted) return;
    await PurchaseReplies.say(context, restoreReply(attempt, invisible: invisible, apple: PurchaseReplies.apple, t: lang.t));
  }
}
