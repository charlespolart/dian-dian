import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/audio_service.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'press_scale.dart';

/// A custom confirmation dialog that matches the warm cream pixel aesthetic.
///
/// Returns `true` when the user confirms, `false` or `null` when cancelled.
class ConfirmDialog extends StatelessWidget {
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  /// The moment the confirmation starts (a tracker's deletion, say): played
  /// on the confirm tap, before the pop, so the dialog's own close stays
  /// silent and the gesture sounds once.
  final SoundCue? confirmSound;

  /// When the two buttons are stacked (labels too long to sit side by
  /// side), the confirm button comes first: two choices of equal standing,
  /// in the order they are said — not a question and its way out.
  final bool confirmFirst;

  const ConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    this.destructive = false,
    this.confirmSound,
    this.confirmFirst = false,
  });

  /// Convenience helper to show the dialog and return the result.
  static Future<bool?> show(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required String cancelLabel,
    bool destructive = false,
    SoundCue? confirmSound,
    bool confirmFirst = false,
  }) {
    return showAppDialog<bool>(
      context: context,
      builder: (_) => ConfirmDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        destructive: destructive,
        confirmSound: confirmSound,
        confirmFirst: confirmFirst,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      // Side by side when they fit; stacked when two long labels do not
      // (« Rester connecté » / « Me déconnecter quand même »).
      footer: OverflowBar(
        alignment: MainAxisAlignment.center,
        overflowAlignment: OverflowBarAlignment.center,
        overflowDirection: confirmFirst ? VerticalDirection.up : VerticalDirection.down,
        spacing: 12,
        overflowSpacing: 8,
        children: [
          _buildButton(
            context,
            label: cancelLabel,
            bgColor: AppColors.inputBg,
            borderColor: AppColors.inputBorder,
            // Two choices of equal standing: the other one is not a muted way out.
            textColor: confirmFirst ? AppColors.text : AppColors.textMuted,
            onTap: () => Navigator.of(context).pop(false),
          ),
          _buildButton(
            context,
            label: confirmLabel,
            bgColor: destructive ? AppColors.btnReset : AppColors.btnAdd,
            borderColor: destructive ? AppColors.btnResetBorder : AppColors.btnAddBorder,
            textColor: destructive ? AppColors.btnResetText : AppColors.btnAddText,
            onTap: () {
              final sound = confirmSound;
              if (sound != null) context.read<AudioService?>()?.play(sound);
              Navigator.of(context).pop(true);
            },
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // No title: the message alone (a purchase's answer, chantier 9, lot 4).
            if (title.isNotEmpty) ...[
              Text(
                title,
                style: AppFonts.pixel(fontSize: 16, color: AppColors.title),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
            ],
            Text(
              message,
              style: AppFonts.dot(fontSize: 14, color: AppColors.text),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildButton(
    BuildContext context, {
    required String label,
    required Color bgColor,
    required Color borderColor,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return PressScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: bgColor,
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center, // a label on two lines
          style: AppFonts.pixel(fontSize: 12, color: textColor),
        ),
      ),
    );
  }
}
