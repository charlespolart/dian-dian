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
import 'tracker_dot.dart';
import 'tracker_setting_choices.dart';

/// A tracker the prompt lists: its name, its moment, its dot's colour
/// ([trackerDotColor]; null without a legend).
typedef PromptTracker = ({String title, Reminder reminder, String? color});

/// The app's screen before the system's dialog (chantier 4, spec « Demander
/// l'autorisation »): why, the trackers with their moment and hour, where it
/// all changes, « Afficher le nom des trackers dans les rappels » (off), « Oui, me le rappeler » and
/// « Pas maintenant ». Only « Oui » goes on to the system. Drawn as the
/// mockup of 2026-11-24 (histoire 1, panel 6).
class ReminderPrompt extends StatefulWidget {
  final List<PromptTracker> trackers;
  final ReminderSettings settings;

  /// Titled « Nouveau : un petit rappel » for an account from before.
  final bool existing;

  const ReminderPrompt({super.key, required this.trackers, required this.settings, required this.existing});

  /// What the person answered; closed without an answer, « Pas maintenant ».
  static Future<PromptAnswer> show(
    BuildContext context, {
    required List<PromptTracker> trackers,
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
    final frame = BoxDecoration(color: AppColors.inputBg, border: Border.all(color: softBorder), borderRadius: BorderRadius.circular(10));
    return AppDialog(
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PressScale(
            onTap: () => Navigator.of(context).pop(PromptAnswer.yes(nameTrackers: _names)),
            child: Container(
              key: const Key('reminderPrompt.yes'),
              constraints: const BoxConstraints(minHeight: 46),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(12)),
              child: Text(lang.t('reminderPrompt.yes'), textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 13, color: Colors.white)),
            ),
          ),
          Center(
            child: WordButton(
              label: lang.t('reminderPrompt.later'),
              onTap: () => Navigator.of(context).pop(const PromptAnswer.later()),
              style: AppFonts.dot(fontSize: 13, color: AppColors.textMuted),
              padding: const EdgeInsets.symmetric(horizontal: 8),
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
            const SizedBox(height: 12),
            // The trackers, framed: each one's dot, its name, its moment on the right.
            Container(
              key: const Key('reminderPrompt.list'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: frame,
              child: Column(
                children: [
                  for (final (i, t) in widget.trackers.indexed)
                    KeyedSubtree(
                      key: ValueKey(i),
                      // Read in one stop: « Sommeil, le matin, 9 h 00 ».
                      child: MergeSemantics(
                        child: Padding(
                          key: const Key('reminderPrompt.tracker'),
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          // The moment takes what it needs, up to 60 % of the line; the name the rest.
                          child: LayoutBuilder(
                            builder: (context, box) => Row(
                              children: [
                                TrackerDot(color: t.color),
                                const SizedBox(width: 8),
                                Expanded(child: Text(t.title, style: AppFonts.dot(fontSize: 13, color: AppColors.text))),
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
                                  child: Text(
                                    lang
                                        .t(t.reminder == Reminder.morning ? 'reminderPrompt.morning' : 'reminderPrompt.evening')
                                        .replaceAll('{time}', reminderTime(t.reminder == Reminder.morning ? s.morningMinutes : s.eveningMinutes, lang.lang)),
                                    textAlign: TextAlign.right,
                                    style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(lang.t('reminderPrompt.where'), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
            const SizedBox(height: 10),
            Container(
              key: const Key('reminderPrompt.names'),
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: frame,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(lang.t('reminderPrompt.names'), style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
                        const SizedBox(height: 2),
                        Text(lang.t('reminderPrompt.namesOff'), style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  Switch(value: _names, onChanged: (v) => setState(() => _names = v)),
                ],
              ),
            ),
            const SizedBox(height: 12),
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
