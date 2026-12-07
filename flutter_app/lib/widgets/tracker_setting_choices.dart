import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/reminder_texts.dart';
import '../models/tracker_settings.dart';
import '../providers/language_provider.dart';
import '../services/reminder_scheduler.dart';
import '../theme/app_theme.dart';
import 'press_scale.dart';

// The choices of a tracker's settings (chantier 5), shared by the creation
// dialog, a template's sheet and the tracker settings panel.

/// A small title over a group of choices.
class SettingTitle extends StatelessWidget {
  final String text;
  const SettingTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: AppFonts.pixel(fontSize: 10, color: AppColors.accent)),
      );
}

/// One choice: a title, an optional hint under it, selected or not.
class SettingChoice extends StatelessWidget {
  final String title;
  final String? hint;
  final bool selected;
  final VoidCallback onTap;
  const SettingChoice({super.key, required this.title, this.hint, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: PressScale(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: selected ? AppColors.accent.withValues(alpha: 0.12) : AppColors.inputBg,
              border: Border.all(color: selected ? AppColors.accent : AppColors.inputBorder, width: selected ? 1.5 : 1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
                if (hint != null) ...[
                  const SizedBox(height: 2),
                  Text(hint!, style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
                ],
              ],
            ),
          ),
        ),
      );
}

/// « Tous les jours, même les jours sans » / « Seulement les jours où ça
/// arrive », with their hints; [value] null: nothing chosen yet.
/// [reminderHints]: the hints also say the reminder that follows (one's own
/// tracker); false where a row of its own shows the reminder (a template's
/// sheet — final review, M3).
class CadenceChoices extends StatelessWidget {
  final Cadence? value;
  final ValueChanged<Cadence> onChanged;
  final LanguageProvider lang;
  final bool reminderHints;
  const CadenceChoices({super.key, required this.value, required this.onChanged, required this.lang, this.reminderHints = true});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          SettingChoice(
            title: lang.t('cadence.daily'),
            hint: lang.t(reminderHints ? 'cadence.dailyHint' : 'trackerSettings.dailyHint'),
            selected: value == Cadence.daily,
            onTap: () => onChanged(Cadence.daily),
          ),
          SettingChoice(
            title: lang.t('cadence.occasional'),
            hint: lang.t(reminderHints ? 'cadence.occasionalHint' : 'trackerSettings.occasionalHint'),
            selected: value == Cadence.occasional,
            onTap: () => onChanged(Cadence.occasional),
          ),
        ],
      );
}

/// Non / Matin / Soir side by side, and the times under them.
class ReminderChoices extends StatelessWidget {
  final Reminder value;
  final ValueChanged<Reminder> onChanged;
  final LanguageProvider lang;
  const ReminderChoices({super.key, required this.value, required this.onChanged, required this.lang});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final (i, r) in Reminder.values.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: value == r,
                    child: PressScale(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(r),
                      child: Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          color: value == r ? AppColors.accent.withValues(alpha: 0.12) : AppColors.inputBg,
                          border: Border.all(color: value == r ? AppColors.accent : AppColors.inputBorder, width: value == r ? 1.5 : 1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(lang.t('reminder.${r.name}'), style: AppFonts.dot(fontSize: 12, color: AppColors.text)),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(_times(context), style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
        ],
      );
}

/// The hours of this phone's reminders, or that they are off here
/// (chantier 4); without the reminders' cycle (a screen alone in a test),
/// the default hours.
extension on ReminderChoices {
  String _times(BuildContext context) {
    final scheduler = context.watch<ReminderScheduler?>();
    if (scheduler == null) return lang.t('reminder.times');
    final s = scheduler.settings;
    if (!s.enabled) return lang.t('reminder.timesOff');
    return lang
        .t('reminder.timesAt')
        .replaceAll('{morning}', reminderTime(s.morningMinutes, lang.lang))
        .replaceAll('{evening}', reminderTime(s.eveningMinutes, lang.lang));
  }
}

/// A legend as shown before it exists, or beside its settings: each colour
/// and its label, with TOP, BOTTOM and APART when it is a scale.
class LegendPreview extends StatelessWidget {
  final List<({String color, String label, bool inScale})> rows;
  final bool scale;
  final LanguageProvider lang;
  const LegendPreview({super.key, required this.rows, required this.scale, required this.lang});

  /// A legend colour (#RRGGBB) as a Color.
  static Color colorOf(String hex) => Color(int.parse('FF${hex.replaceFirst('#', '')}', radix: 16));

  @override
  Widget build(BuildContext context) {
    final inScale = [for (final (i, r) in rows.indexed) if (r.inScale) i];
    String? marker(int i) {
      if (!scale) return null;
      if (!rows[i].inScale) return lang.t('legend.apart');
      if (i == inScale.first) return lang.t('legend.top');
      if (i == inScale.last) return lang.t('legend.bottom');
      return null;
    }

    return Column(
      children: [
        for (final (i, r) in rows.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: colorOf(r.color))),
                const SizedBox(width: 10),
                Expanded(child: Text(r.label, style: AppFonts.dot(fontSize: 13, color: AppColors.text))),
                if (marker(i) case final m?)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.accent),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(m, style: AppFonts.pixel(fontSize: 8, color: AppColors.accent)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
