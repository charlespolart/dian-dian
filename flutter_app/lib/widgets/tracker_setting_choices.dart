import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/reminder_texts.dart';
import '../models/tracker_settings.dart';
import '../providers/language_provider.dart';
import '../services/reminder_scheduler.dart';
import '../theme/app_theme.dart';
import 'dashed_border.dart';
import 'press_scale.dart';

// The choices of a tracker's settings (chantier 5), shared by the creation
// dialog, a template's sheet and the tracker settings panel — drawn as the
// mockups of 2026-11-24 draw them.

/// A small title over a group of choices (« Vous le coloriez… », « Rappel »);
/// [muted]: the quieter one over a field (« Nom », « Légende, prête »).
class SettingTitle extends StatelessWidget {
  final String text;
  final bool muted;
  const SettingTitle(this.text, {super.key, this.muted = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: muted ? AppFonts.dot(fontSize: 12, color: AppColors.textMuted) : AppFonts.dot(fontSize: 13, color: AppColors.text)),
      );
}

/// The quiet frame of the mockups (a choice not chosen, a box, a chip) and
/// the dashed line that parts rows or groups: the input's border, halfway
/// toward the shell.
Color get softBorder => Color.lerp(AppColors.inputBorder, AppColors.shell, 0.5)!;

/// The look of a choice chosen, or not: the accent's frame and tint.
BoxDecoration choiceDecoration({required bool selected, double radius = 8}) => BoxDecoration(
      color: selected ? Color.lerp(AppColors.inputBg, AppColors.accent, 0.14) : AppColors.inputBg,
      border: Border.all(color: selected ? AppColors.accent : softBorder, width: selected ? 2 : 1),
      borderRadius: BorderRadius.circular(radius),
    );

/// One choice: a title, an optional hint under it, selected or not;
/// [radio]: its round mark on the left, filled once chosen (one's own
/// tracker's question, as the mockups draw it).
class SettingChoice extends StatelessWidget {
  final String title;
  final String? hint;
  final bool selected;
  final VoidCallback onTap;
  final bool radio;
  const SettingChoice({super.key, required this.title, this.hint, required this.selected, required this.onTap, this.radio = false});

  @override
  Widget build(BuildContext context) {
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
        if (hint != null) ...[
          const SizedBox(height: 2),
          Text(hint!, style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
        ],
      ],
    );
    return Semantics(
      button: true,
      selected: selected,
      child: PressScale(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: choiceDecoration(selected: selected, radius: radio ? 10 : 6),
          child: radio
              ? Row(
                  children: [
                    _RadioMark(on: selected),
                    const SizedBox(width: 10),
                    Expanded(child: words),
                  ],
                )
              : words,
        ),
      ),
    );
  }
}

/// The round mark of a choice: a ring, a dot in it once chosen.
class _RadioMark extends StatelessWidget {
  final bool on;
  const _RadioMark({required this.on});

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('choice.radio'),
        width: 18,
        height: 18,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppColors.accent, width: 2)),
        child: on
            ? Container(key: const Key('choice.radio.on'), width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.accent))
            : null,
      );
}

/// Short choices side by side, as tall as each other whichever wraps
/// (« Tous les jours » / « Seulement quand ça arrive », Non / Matin / Soir);
/// [hints]: a small line in each, under its words.
class ChoiceSegments<T> extends StatelessWidget {
  final List<(T, String)> options;
  final List<String>? hints;
  final T? value;
  final ValueChanged<T> onChanged;
  const ChoiceSegments({super.key, required this.options, this.hints, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (v, label)) in options.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: ChoiceSegment(label: label, hint: hints?[i], selected: value == v, onTap: () => onChanged(v))),
            ],
          ],
        ),
      );
}

/// One of [ChoiceSegments].
class ChoiceSegment extends StatelessWidget {
  final String label;
  final String? hint;
  final bool selected;
  final VoidCallback onTap;
  const ChoiceSegment({super.key, required this.label, this.hint, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        child: PressScale(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            decoration: choiceDecoration(selected: selected),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppFonts.dot(fontSize: 12, color: selected ? AppColors.text : AppColors.textMuted),
                ),
                if (hint != null) ...[
                  const SizedBox(height: 2),
                  Text(hint!, textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
                ],
              ],
            ),
          ),
        ),
      );
}

/// One's own tracker's question: « Tous les jours, même les jours sans » /
/// « Seulement les jours où ça arrive », each with its round mark and its
/// hint (what an empty day means, and the reminder that follows); [value]
/// null: nothing chosen yet.
class CadenceChoices extends StatelessWidget {
  final Cadence? value;
  final ValueChanged<Cadence> onChanged;
  final LanguageProvider lang;
  const CadenceChoices({super.key, required this.value, required this.onChanged, required this.lang});

  @override
  Widget build(BuildContext context) => Column(
        children: [
          SettingChoice(
            title: lang.t('cadence.daily'),
            hint: lang.t('cadence.dailyHint'),
            selected: value == Cadence.daily,
            radio: true,
            onTap: () => onChanged(Cadence.daily),
          ),
          SettingChoice(
            title: lang.t('cadence.occasional'),
            hint: lang.t('cadence.occasionalHint'),
            selected: value == Cadence.occasional,
            radio: true,
            onTap: () => onChanged(Cadence.occasional),
          ),
        ],
      );
}

/// « Tous les jours » / « Seulement quand ça arrive » side by side, and
/// under them what an empty day means for the one chosen (a template's
/// sheet, the tracker's settings); nothing under them while never asked.
class CadenceSegments extends StatelessWidget {
  final Cadence? value;
  final ValueChanged<Cadence> onChanged;
  final LanguageProvider lang;
  const CadenceSegments({super.key, required this.value, required this.onChanged, required this.lang});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ChoiceSegments<Cadence>(
            options: [(Cadence.daily, lang.t('trackerSettings.daily')), (Cadence.occasional, lang.t('trackerSettings.occasional'))],
            value: value,
            onChanged: onChanged,
          ),
          if (value != null) ...[
            const SizedBox(height: 4),
            Text(
              lang.t(value == Cadence.daily ? 'trackerSettings.dailyHint' : 'trackerSettings.occasionalHint'),
              style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted),
            ),
          ],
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
          ChoiceSegments<Reminder>(
            options: [for (final r in Reminder.values) (r, lang.t('reminder.${r.name}'))],
            value: value,
            onChanged: onChanged,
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

/// A legend as shown before it exists: each colour and its label on a line
/// of its own, parted by dashed lines, with HAUT, BAS and À PART at the
/// line's end when it is a scale.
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
        for (final (i, r) in rows.indexed) ...[
          SizedBox(
            height: 28,
            child: Row(
              children: [
                Container(width: 15, height: 15, decoration: BoxDecoration(shape: BoxShape.circle, color: colorOf(r.color))),
                const SizedBox(width: 8),
                Expanded(child: Text(r.label, style: AppFonts.dot(fontSize: 13, color: AppColors.text))),
                if (marker(i) case final m?) Text(m, style: AppFonts.pixel(fontSize: 9, color: AppColors.accent)),
              ],
            ),
          ),
          SizedBox(width: double.infinity, child: DashedLine(key: const Key('legendPreview.rule'), color: softBorder)),
        ],
      ],
    );
  }
}
