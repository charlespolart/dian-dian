import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/language_provider.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'in_app_web_page.dart';
import 'press_scale.dart';

/// The consent asked before a Cycle tracker is made (open points,
/// 2026-12-08; register, fiche 3): its days are health data (GDPR art. 9),
/// kept on the person's explicit consent. It says what is kept, why, where,
/// that it is never shared, how to withdraw it, what a refusal changes, and
/// asks; only « J'accepte » says yes.
class HealthConsentDialog extends StatelessWidget {
  const HealthConsentDialog({super.key});

  static const _privacyUrl = 'https://diandian.overridedev.com/privacy';

  /// True only when the person accepts.
  static Future<bool> show(BuildContext context) async =>
      await showAppDialog<bool>(context: context, builder: (_) => const HealthConsentDialog()) == true;

  @override
  Widget build(BuildContext context) {
    final lang = context.read<LanguageProvider>();
    return AppDialog(
      // The question stays with its answers, in view whatever the body's
      // length (a 320 px screen scrolls the body, never the question).
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(lang.t('healthConsent.question'),
                key: const Key('healthConsent.question'), style: AppFonts.dot(fontSize: 14, color: AppColors.text), textAlign: TextAlign.center),
          ),
          const SizedBox(height: 10),
          OverflowBar(
            alignment: MainAxisAlignment.center,
            overflowAlignment: OverflowBarAlignment.center,
            spacing: 12,
            overflowSpacing: 8,
            children: [
              _button(const Key('healthConsent.cancel'), lang.t('common.cancel'), primary: false, onTap: () => Navigator.of(context).pop(false)),
              _button(const Key('healthConsent.accept'), lang.t('healthConsent.accept'), primary: true, onTap: () => Navigator.of(context).pop(true)),
            ],
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Text(lang.t('healthConsent.title'), style: AppFonts.pixel(fontSize: 16, color: AppColors.title), textAlign: TextAlign.center)),
            const SizedBox(height: 14),
            Text(lang.t('healthConsent.body'), key: const Key('healthConsent.body'), style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
            const SizedBox(height: 10),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showInAppWebPage(context,
                  uri: localizedDianDianUri(_privacyUrl, lang.lang), title: lang.t('healthConsent.policy')),
              child: Text(lang.t('healthConsent.policy'),
                  style: AppFonts.dot(fontSize: 12, color: AppColors.accent).copyWith(decoration: TextDecoration.underline)),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _button(Key key, String label, {required bool primary, required VoidCallback onTap}) => PressScale(
        key: key,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          decoration: BoxDecoration(
            color: primary ? AppColors.btnAdd : AppColors.inputBg,
            border: Border.all(color: primary ? AppColors.btnAddBorder : AppColors.inputBorder),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(label, style: AppFonts.pixel(fontSize: 12, color: primary ? AppColors.btnAddText : AppColors.text)),
        ),
      );
}
