import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/language_provider.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'press_scale.dart';

/// « Ce compte a aussi un mot de passe… » (case 70): « OK », and a discreet
/// « Ce n'est pas moi qui l'ai créé » (true), which removes that password.
class PasswordNoticeDialog extends StatelessWidget {
  final LanguageProvider lang;
  const PasswordNoticeDialog({super.key, required this.lang});

  /// True when the person says « Ce n'est pas moi qui l'ai créé ».
  static Future<bool> show(BuildContext context) async =>
      await showAppDialog<bool>(context: context, builder: (_) => PasswordNoticeDialog(lang: context.read<LanguageProvider>())) == true;

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PressScale(
            onTap: () => Navigator.of(context).pop(false),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.btnAdd,
                border: Border.all(color: AppColors.btnAddBorder),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(lang.t('common.ok'), style: AppFonts.pixel(fontSize: 12, color: AppColors.btnAddText)),
            ),
          ),
          const SizedBox(height: 12),
          PressScale(
            onTap: () => Navigator.of(context).pop(true),
            child: Text(lang.t('email.notMine'), style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted)),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Text(lang.t('email.notice'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
      ),
    );
  }
}
