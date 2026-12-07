import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/reminder_plan.dart';
import '../data/reminder_proposer.dart';
import '../data/reminder_texts.dart';
import '../models/tracker_settings.dart';
import '../providers/language_provider.dart';
import '../services/reminders.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'press_scale.dart';

/// The app's screen before the system's dialog (chantier 4, spec « Demander
/// l'autorisation »): why, the trackers with their moment and hour, where it
/// all changes, « Nommer mes trackers » (off), « Oui, me le rappeler » and
/// « Pas maintenant ». Only « Oui » goes on to the system.
class ReminderPrompt extends StatefulWidget {
  final List<({String title, Reminder reminder})> trackers;
  final ReminderSettings settings;

  /// Titled « Nouveau : un petit rappel » for an account from before.
  final bool existing;

  const ReminderPrompt({super.key, required this.trackers, required this.settings, required this.existing});

  /// What the person answered; closed without an answer, « Pas maintenant ».
  static Future<PromptAnswer> show(
    BuildContext context, {
    required List<({String title, Reminder reminder})> trackers,
    required ReminderSettings settings,
    required bool existing,
  }) async =>
      await showAppDialog<PromptAnswer>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ReminderPrompt(trackers: trackers, settings: settings, existing: existing),
      ) ??
      const PromptAnswer.later();

  @override
  State<ReminderPrompt> createState() => _ReminderPromptState();
}

class _ReminderPromptState extends State<ReminderPrompt> {
  bool _names = false;

  @override
  Widget build(BuildContext context) {
    final lang = context.read<LanguageProvider>();
    final s = widget.settings;
    return AppDialog(
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PressScale(
            onTap: () => Navigator.of(context).pop(PromptAnswer.yes(nameTrackers: _names)),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.btnAdd,
                border: Border.all(color: AppColors.btnAddBorder),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(lang.t('reminderPrompt.yes'), style: AppFonts.pixel(fontSize: 12, color: AppColors.btnAddText)),
            ),
          ),
          const SizedBox(height: 10),
          PressScale(
            behavior: HitTestBehavior.opaque,
            onTap: () => Navigator.of(context).pop(const PromptAnswer.later()),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Text(lang.t('reminderPrompt.later'), style: AppFonts.pixel(fontSize: 11, color: AppColors.textMuted)),
            ),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              lang.t(widget.existing ? 'reminderPrompt.titleNew' : 'reminderPrompt.title'),
              textAlign: TextAlign.center,
              style: AppFonts.pixel(fontSize: 16, color: AppColors.title),
            ),
            const SizedBox(height: 12),
            Text(lang.t('reminderPrompt.lead'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
            const SizedBox(height: 14),
            for (final t in widget.trackers)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  lang
                      .t(t.reminder == Reminder.morning ? 'reminderPrompt.morning' : 'reminderPrompt.evening')
                      .replaceAll('{name}', t.title)
                      .replaceAll('{time}', reminderTime(t.reminder == Reminder.morning ? s.morningMinutes : s.eveningMinutes, lang.lang)),
                  textAlign: TextAlign.center,
                  style: AppFonts.dot(fontSize: 13, color: AppColors.text),
                ),
              ),
            const SizedBox(height: 10),
            Text(lang.t('reminderPrompt.where'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(lang.t('reminderPrompt.names'), style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
                      Text(lang.t('reminderPrompt.namesOff'), style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
                    ],
                  ),
                ),
                Switch(value: _names, activeTrackColor: AppColors.accent, onChanged: (v) => setState(() => _names = v)),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// The system's request after a « Oui » (the prompt's, or the switch in
/// Réglages): already allowed, nothing is asked; after a first refusal on
/// Android, an explanation first, then the second and last request. True
/// when the phone allows the reminders (on Android, their channel too).
Future<bool> askReminderPermission(BuildContext context, Reminders reminders, void Function(String event) track) async {
  if (await reminders.granted()) return true;
  if (await reminders.needsExplanation()) {
    if (!context.mounted) return false;
    final lang = context.read<LanguageProvider>();
    final go = await showAppDialog<bool>(
      context: context,
      builder: (dialog) => AppDialog(
        footer: Center(
          child: PressScale(
            onTap: () => Navigator.of(dialog).pop(true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.btnAdd,
                border: Border.all(color: AppColors.btnAddBorder),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(lang.t('reminderPrompt.continue'), style: AppFonts.pixel(fontSize: 12, color: AppColors.btnAddText)),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(lang.t('reminderPrompt.explainTitle'), textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 14, color: AppColors.title)),
              const SizedBox(height: 12),
              Text(lang.t('reminderPrompt.explain'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (go != true) return false;
  }
  final answer = await reminders.ask();
  // A refusal is counted only when a dialog could show (final review, M10).
  if (answer.allowed) {
    track('reminder.permission_granted');
  } else if (answer.dialog) {
    track('reminder.permission_denied');
  }
  return answer.allowed;
}
