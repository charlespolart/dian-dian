import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/language_provider.dart';
import '../theme/app_theme.dart';
import 'press_scale.dart';

/// While a payer has no account (chantier 9, lot 4, case 13): a discreet line
/// at the top of the tracker list, « Premium actif sans compte · Créer mon
/// compte » — a line that stays rather than a screen that comes back at
/// every opening. Gone once the account is attached or the purchase is over.
class NoAccountPremiumLine extends StatelessWidget {
  final bool invisible;

  /// Premium from a purchase (the server's, or the store's word meanwhile), not the VIP flag.
  final bool paid;
  final VoidCallback onCreate;

  const NoAccountPremiumLine({super.key, required this.invisible, required this.paid, required this.onCreate});

  @override
  Widget build(BuildContext context) {
    if (!invisible || !paid) return const SizedBox.shrink();
    final lang = context.watch<LanguageProvider>();
    return PressScale(
      behavior: HitTestBehavior.opaque,
      onTap: onCreate,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
        child: Text(
          lang.t('premium.noAccountLine'),
          textAlign: TextAlign.center,
          style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted),
        ),
      ),
    );
  }
}
