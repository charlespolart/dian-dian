import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/language_provider.dart';
import '../theme/app_theme.dart';
import 'press_scale.dart';

/// The back of every screen: « < » in the pixel font, a finger's target,
/// the press sound ([PressScale]), « Retour » to a screen reader. Never
/// Material's own back (2.0.0, device test: larger, another arrow, silent).
class BackChevron extends StatelessWidget {
  final VoidCallback onTap;

  const BackChevron({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: Provider.of<LanguageProvider?>(context)?.t('settings.back'),
      child: PressScale(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          // « Retour » is said, not « < ».
          child: ExcludeSemantics(child: Text('<', style: AppFonts.pixel(fontSize: 20, color: AppColors.accent))),
        ),
      ),
    );
  }
}

/// Shared top bar: the back and the title — the tracker's, the settings', and
/// every screen pushed over them.
class TopBar extends StatelessWidget {
  final VoidCallback onBack;
  final String title;
  final Widget? trailing;

  const TopBar({
    super.key,
    required this.onBack,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Row(
        children: [
          BackChevron(onTap: onBack),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: AppFonts.pixel(
                fontSize: 16,
                color: AppColors.title,
              ),
              // Never cut: in a large text a long name takes the lines it needs.
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
