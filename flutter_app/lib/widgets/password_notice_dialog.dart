import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../services/api_service.dart';
import 'code_dialog.dart';
import 'message_dialog.dart';
import 'refusal_text.dart';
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

  /// The notice of case 70, until it is settled: « OK », or the password
  /// really removed. A removal that fails says why and shows the notice
  /// again; one refused for want of a recent proof asks a code to
  /// [address] first (review of lot 2, I3). The server says the notice once:
  /// the person never leaves believing a stranger's password is gone.
  static Future<void> settle(BuildContext context, {required String address}) async {
    final lang = context.read<LanguageProvider>();
    final auth = context.read<AuthProvider>();
    while (true) {
      if (!context.mounted || !await show(context)) return;
      while (context.mounted) {
        try {
          await auth.setPassword(null);
          return;
        } on ApiException catch (e) {
          if (e.code != 'proof_needed' || !context.mounted) {
            if (context.mounted) await MessageDialog.show(context, message: refusalText(lang, e));
            break;
          }
          try {
            await auth.requestCode(address);
          } catch (_) {}
          if (!context.mounted) return;
          final proved = await AskDialog.show(
            context,
            kind: AskKind.code,
            message: lang.t('email.sent').replaceAll('{email}', address),
            submit: auth.proveWithCode,
            resend: () => auth.requestCode(address),
          );
          if (!proved) break;
        } catch (_) {
          if (context.mounted) await MessageDialog.show(context, message: lang.t('email.network'));
          break;
        }
      }
    }
  }

  /// The same notice, from an invisible account that proved the address of
  /// the account it is about (chantier 9, lot 3): no session there, so
  /// « Ce n'est pas moi qui l'ai créé » removes that password by [remove]
  /// (the proof's token). Until it is settled, as [settle].
  static Future<void> settleByProof(BuildContext context, {required Future<void> Function() remove}) async {
    final lang = context.read<LanguageProvider>();
    while (context.mounted && await show(context)) {
      try {
        await remove();
        return;
      } on ApiException catch (e) {
        if (context.mounted) await MessageDialog.show(context, message: refusalText(lang, e));
      } catch (_) {
        if (context.mounted) await MessageDialog.show(context, message: lang.t('email.network'));
      }
    }
  }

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
