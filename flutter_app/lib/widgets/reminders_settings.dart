import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/reminder_proposer.dart';
import '../data/reminder_texts.dart';
import '../models/tracker_settings.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../providers/pages_provider.dart';
import '../services/events_service.dart';
import '../services/reminder_scheduler.dart';
import '../services/reminders.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'press_scale.dart';
import 'dashed_border.dart';
import 'reminder_prompt.dart';
import 'tracker_dot.dart';
import 'tracker_setting_choices.dart';

/// Réglages › Rappels (chantier 4, spec « Réglages : section Rappels »),
/// beside Sons and Vibrations, in their style: the switch, the two hours,
/// « Afficher le nom des trackers dans les rappels », each tracker's moment, the line; when the phone
/// refused, one line and, on a tap only, its settings. Switch, hours and
/// names belong to this phone; each tracker's moment is synced.
class RemindersSettings extends StatefulWidget {
  final Reminders? reminders;

  /// Picks an hour (minutes after midnight) from [initial]; null: kept as
  /// it was. A seam for tests: by default, the system's time picker.
  final Future<int?> Function(BuildContext context, int initial)? pickTime;

  const RemindersSettings({super.key, this.reminders, this.pickTime});

  @override
  State<RemindersSettings> createState() => _RemindersSettingsState();
}

class _RemindersSettingsState extends State<RemindersSettings> {
  /// The system was asked from here and still says no: its settings next.
  bool _askedHere = false;

  /// A morning picked after the evening, or an evening before the morning.
  bool _badOrder = false;

  Reminders get _reminders => widget.reminders ?? Reminders();

  Future<void> _toggle(ReminderScheduler scheduler) async {
    if (scheduler.settings.enabled) {
      await scheduler.update(scheduler.settings.copyWith(enabled: false));
      return;
    }
    // On here: the prompt never comes again; the system is asked as its « Oui » does.
    await ReminderProposer.close();
    await scheduler.turnOn(
      nameTrackers: scheduler.settings.nameTrackers,
      ask: () async => mounted && await askReminderPermission(context, _reminders, (e) => unawaited(EventsService().track(e))),
    );
  }

  Future<void> _allow(ReminderScheduler scheduler) async {
    if (_askedHere) {
      await _reminders.openSettings();
      return;
    }
    await askReminderPermission(context, _reminders, (e) => unawaited(EventsService().track(e)));
    await scheduler.permissionChanged();
    // Still not allowed (refused, or Android's channel off): the phone's settings next.
    if (mounted) setState(() => _askedHere = scheduler.granted != true);
  }

  Future<void> _pick(ReminderScheduler scheduler, {required bool morning}) async {
    final s = scheduler.settings;
    final initial = morning ? s.morningMinutes : s.eveningMinutes;
    final picked = await (widget.pickTime ?? _systemPicker)(context, initial);
    if (picked == null || !mounted) return;
    final ok = morning ? picked < s.eveningMinutes : picked > s.morningMinutes;
    setState(() => _badOrder = !ok);
    if (!ok) return;
    await scheduler.update(morning ? s.copyWith(morningMinutes: picked) : s.copyWith(eveningMinutes: picked));
  }

  static Future<int?> _systemPicker(BuildContext context, int initial) async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: initial ~/ 60, minute: initial % 60));
    return t == null ? null : t.hour * 60 + t.minute;
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final scheduler = context.watch<ReminderScheduler>();
    final pages = context.watch<PagesProvider>().pages;
    // Each tracker's dot; without the legends (a screen alone in a test), empty rings.
    final legends = context.watch<LegendsProvider?>();
    final s = scheduler.settings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title(lang.t('remindersSettings.title')),
        const SizedBox(height: 8),
        _tile(lang.t(s.enabled ? 'remindersSettings.on' : 'remindersSettings.off'), onTap: () => _toggle(scheduler)),
        if (s.enabled) ...[
          if (scheduler.granted == false) ...[
            const SizedBox(height: 4),
            Text(lang.t('remindersSettings.blocked'), style: AppFonts.dot(fontSize: 12, color: AppColors.text)),
            WordButton(
              label: lang.t(_askedHere ? 'remindersSettings.openSettings' : 'remindersSettings.allow'),
              onTap: () => _allow(scheduler),
              style: AppFonts.pixel(fontSize: 11, color: AppColors.accent),
              padding: EdgeInsets.zero,
            ),
          ],
          const SizedBox(height: 4),
          _tile(lang.t('reminder.morning'), value: reminderTime(s.morningMinutes, lang.lang), onTap: () => _pick(scheduler, morning: true)),
          _tile(lang.t('reminder.evening'), value: reminderTime(s.eveningMinutes, lang.lang), onTap: () => _pick(scheduler, morning: false)),
          if (_badOrder) Text(lang.t('remindersSettings.order'), style: AppFonts.dot(fontSize: 11, color: AppColors.btnResetText)),
          _tile(
            lang.t('reminderPrompt.names'),
            hint: lang.t('remindersSettings.namesHint'),
            value: s.nameTrackers ? '✓' : '',
            onTap: () => scheduler.update(s.copyWith(nameTrackers: !s.nameTrackers)),
          ),
          const SizedBox(height: 12),
          // « Chaque tracker », its title and its trackers in a frame of
          // their own, as the mockup draws it (histoire 8).
          Container(
            key: const Key('reminders.each'),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            decoration: BoxDecoration(color: AppColors.shell, border: Border.all(color: AppColors.shellBorder), borderRadius: BorderRadius.circular(10)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(lang.t('remindersSettings.each'), style: AppFonts.pixel(fontSize: 11, color: AppColors.textMuted)),
                const SizedBox(height: 8),
                // Each tracker as the mockup draws it (histoire 8): its dot and
                // name, then No / Morning / Evening side by side, a dashed line under.
                for (final page in pages)
                  KeyedSubtree(
                    key: ValueKey(page.id),
                    child: Padding(
                      key: const Key('reminders.tracker'),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              TrackerDot(color: trackerDotColor(legends?.legendsFor(page.id) ?? const [])),
                              const SizedBox(width: 8),
                              Expanded(child: Text(page.title, style: AppFonts.dot(fontSize: 13, color: AppColors.text))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ChoiceSegments<Reminder>(
                            options: [for (final r in Reminder.values) (r, lang.t('reminder.${r.name}'))],
                            value: page.reminder,
                            onChanged: (r) {
                              if (page.reminder != r) context.read<PagesProvider>().updateSettings(page.id, reminder: r);
                            },
                          ),
                          const SizedBox(height: 8),
                          DashedLine(color: softBorder),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(lang.t('remindersSettings.line'), style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted)),
        ],
      ],
    );
  }

  Widget _title(String text) => Text(text, style: AppFonts.pixel(fontSize: 13, color: AppColors.subtitle));

  /// A row in the style of Sons and Vibrations.
  Widget _tile(String label, {String? hint, String? value, required VoidCallback onTap}) => PressScale(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          margin: const EdgeInsets.only(bottom: 4),
          decoration: BoxDecoration(
            color: AppColors.shell,
            border: Border.all(color: AppColors.shellBorder),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppFonts.dot(fontSize: 14, color: AppColors.text)),
                    if (hint != null) Text(hint, style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
                  ],
                ),
              ),
              if (value != null) Text(value, style: AppFonts.dot(fontSize: 13, color: AppColors.accent)),
              const SizedBox(width: 8),
              Text('>', style: AppFonts.pixel(fontSize: 12, color: AppColors.textMuted)),
            ],
          ),
        ),
      );
}
