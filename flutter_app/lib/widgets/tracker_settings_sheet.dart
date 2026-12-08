import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/tips.dart';
import '../services/tip_journal.dart';
import '../data/tracker_shape.dart';
import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/tracker_settings.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../providers/pages_provider.dart';
import '../services/events_service.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'legend_editor_dialog.dart';
import 'press_scale.dart';
import 'tracker_setting_choices.dart';
import 'utf16_length_limit.dart';

/// A tracker's settings (chantier 5, spec « Les réglages du tracker »), in
/// order: its badge, its name, its legend, how it is coloured, how its
/// colours go, its reminder, its estimate (« seulement quand »), the closing
/// line. Everything changes at once; nothing is definitive.
class TrackerSettingsSheet extends StatefulWidget {
  final String pageId;

  /// Records a product event (tests); by default, EventsService.
  final void Function(String event)? track;

  /// Opened right after the Stats page's safety net (chantier 5, lot 2): the
  /// filling and the reminder in highlight, and [reminderBefore] — the
  /// reminder the answer put to No — one gesture away.
  final bool highlight;
  final Reminder? reminderBefore;

  const TrackerSettingsSheet({super.key, required this.pageId, this.track, this.highlight = false, this.reminderBefore});

  static Future<void> show(BuildContext context, {required String pageId, Offset? origin, void Function(String event)? track, bool highlight = false, Reminder? reminderBefore}) =>
      showAppDialog(
        context: context,
        origin: origin,
        builder: (_) => TrackerSettingsSheet(pageId: pageId, track: track, highlight: highlight, reminderBefore: reminderBefore),
      );

  @override
  State<TrackerSettingsSheet> createState() => _TrackerSettingsSheetState();
}

class _TrackerSettingsSheetState extends State<TrackerSettingsSheet> {
  final _name = TextEditingController();

  /// The reminder put to No by « Seulement quand »: one gesture restores it.
  Reminder? _reminderBefore;

  @override
  void initState() {
    super.initState();
    _name.text = _pageOf(context.read<PagesProvider>())?.title ?? '';
    _reminderBefore = widget.reminderBefore;
  }

  /// A group of rows, in highlight when the panel was opened for them.
  Widget _group(String key, List<Widget> rows) => Container(
        key: widget.highlight ? Key(key) : null,
        padding: widget.highlight ? const EdgeInsets.all(6) : EdgeInsets.zero,
        decoration: widget.highlight ? BoxDecoration(color: Color.lerp(AppColors.accent, AppColors.shell, 0.86), borderRadius: BorderRadius.circular(8)) : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows),
      );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  PageModel? _pageOf(PagesProvider pages) {
    for (final p in pages.pages) {
      if (p.id == widget.pageId) return p;
    }
    return null;
  }

  void _track(String event) => (widget.track ?? (String e) => unawaited(EventsService().track(e)))(event);

  Future<void> _setCadence(PageModel page, Cadence cadence) async {
    if (page.cadence == cadence) return;
    // « Seulement quand » has no reminder: it would ring on the days without.
    final silence = cadence == Cadence.occasional && page.reminder != Reminder.none;
    setState(() => _reminderBefore = silence ? page.reminder : null);
    await context.read<PagesProvider>().updateSettings(widget.pageId, cadence: cadence, reminder: silence ? Reminder.none : null, confirmFill: true);
  }

  Future<void> _undoReminder() async {
    final before = _reminderBefore;
    if (before == null) return;
    setState(() => _reminderBefore = null);
    await context.read<PagesProvider>().updateSettings(widget.pageId, reminder: before);
  }

  Future<void> _setReminder(PageModel page, Reminder reminder) async {
    // The one it has: nothing to send — a change would set aside another
    // phone's change of this tracker made offline (final review, M8).
    if (page.reminder == reminder) return;
    setState(() => _reminderBefore = null);
    await context.read<PagesProvider>().updateSettings(widget.pageId, reminder: reminder);
  }

  /// « Du plus au moins » on a tracker that has days: its legend opens to
  /// check the order first (spec « Les trackers déjà créés », point 4).
  Future<void> _setOrder(PageModel page, bool scale) async {
    if (page.scale == scale) return;
    final hasDays = context.read<CellsProvider>().allDays(widget.pageId).isNotEmpty;
    final pages = context.read<PagesProvider>();
    if (page.scale == null) _track('tracker.order_answered.${scale ? 'scale' : 'kinds'}');
    await pages.updateSettings(widget.pageId, scale: scale);
    if (!mounted || !scale || !hasDays) return;
    await LegendEditorDialog.show(context, pageId: widget.pageId, verifyOrder: true);
  }

  /// The name, kept however the panel closes — « Fermer », outside it, or
  /// back — like every other setting here (a blank one changes nothing;
  /// final review, M1).
  void _saveName() {
    final page = _pageOf(context.read<PagesProvider>());
    final name = _name.text.trim();
    if (page != null && name.isNotEmpty && name != page.title) {
      context.read<PagesProvider>().updatePage(widget.pageId, {'title': name});
      Provider.of<TipJournal?>(context, listen: false)?.note(Usage.rename);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<LanguageProvider>();
    final page = _pageOf(context.watch<PagesProvider>());
    final legends = [...context.watch<LegendsProvider>().legendsFor(widget.pageId)]..sort((a, b) => a.position.compareTo(b.position));
    if (page == null) return const SizedBox.shrink();
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _saveName();
      },
      child: AppDialog(
      // Out of the body that scrolls: always in view (final review, M1).
      footer: Center(
        child: PressScale(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(lang.t('trackerSettings.close'), style: AppFonts.pixel(fontSize: 12, color: AppColors.accent)),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Text(lang.t('trackerSettings.title'), style: AppFonts.pixel(fontSize: 16, color: AppColors.title))),
            const SizedBox(height: 12),
            Center(child: Text(_badge(page, legends, lang), textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted))),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              inputFormatters: const [Utf16LengthLimit(35)],
              style: AppFonts.dot(fontSize: 14, color: AppColors.inputText),
              decoration: InputDecoration(
                hintText: lang.t('tracker.titleHint'),
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            _legendRow(legends, lang),
            const SizedBox(height: 14),
            _group('settings.highlight.fill', [
              SettingTitle(lang.t('sheet.colorIt')),
              SettingChoice(
                title: lang.t('trackerSettings.daily'),
                hint: lang.t('trackerSettings.dailyHint'),
                selected: page.cadence == Cadence.daily,
                onTap: () => _setCadence(page, Cadence.daily),
              ),
              SettingChoice(
                title: lang.t('trackerSettings.occasional'),
                hint: lang.t('trackerSettings.occasionalHint'),
                selected: page.cadence == Cadence.occasional,
                onTap: () => _setCadence(page, Cadence.occasional),
              ),
            ]),
            if (legends.length >= 2) ...[
              const SizedBox(height: 10),
              SettingTitle(lang.t('trackerSettings.colorsGo')),
              SettingChoice(
                title: lang.t('legend.order.scale'),
                hint: lang.t('legend.order.scaleHint'),
                selected: page.scale == true,
                onTap: () => _setOrder(page, true),
              ),
              SettingChoice(
                title: lang.t('legend.order.kinds'),
                hint: lang.t('legend.order.kindsHint'),
                selected: page.scale == false,
                onTap: () => _setOrder(page, false),
              ),
            ],
            const SizedBox(height: 10),
            _group('settings.highlight.reminder', [
              SettingTitle(lang.t('reminder.title')),
              ReminderChoices(value: page.reminder, lang: lang, onChanged: (r) => _setReminder(page, r)),
              if (_reminderBefore != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: Text(lang.t('trackerSettings.reminderOff'), style: AppFonts.dot(fontSize: 11, color: AppColors.text))),
                    PressScale(
                      behavior: HitTestBehavior.opaque,
                      onTap: _undoReminder,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Text(lang.t('trackerSettings.undo'), style: AppFonts.pixel(fontSize: 11, color: AppColors.accent)),
                      ),
                    ),
                  ],
                ),
              ],
            ]),
            if (page.cadence == Cadence.occasional) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      // « Les prochaines règles » only while the Cycle keeps its shape, as on its Stats card.
                      lang.t(page.template == 'cycle' && shapeOf(page, legends).badge == ShapeBadge.template ? 'sheet.estimateCycle' : 'trackerSettings.estimate'),
                      style: AppFonts.dot(fontSize: 13, color: AppColors.text),
                    ),
                  ),
                  Switch(
                    value: page.estimate,
                    activeTrackColor: AppColors.accent,
                    onChanged: (v) => context.read<PagesProvider>().updateSettings(widget.pageId, estimate: v),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Text(lang.t('trackerSettings.closing'), style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
          ],
        ),
      ),
      ),
    );
  }

  /// Where its words come from: its template, kept or left, or its own.
  String _badge(PageModel page, List<LegendModel> legends, LanguageProvider lang) {
    final shape = shapeOf(page, legends);
    return switch (shape.badge) {
      ShapeBadge.template => lang.t('trackerSettings.badgeTemplate').replaceAll('{name}', shape.template!.title(lang.lang)),
      ShapeBadge.left => lang.t('trackerSettings.badgeLeft').replaceAll('{name}', shape.template!.title(lang.lang)),
      ShapeBadge.custom => lang.t('trackerSettings.badgeCustom'),
    };
  }

  /// The legend's dots, and « Modifier la légende › ».
  Widget _legendRow(List<LegendModel> legends, LanguageProvider lang) => Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final l in legends)
                  Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, color: LegendPreview.colorOf(l.color))),
              ],
            ),
          ),
          PressScale(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              // Asked for: the tips' `legend.editor` (not the order check the app opens itself).
              Provider.of<TipJournal?>(context, listen: false)?.note(Usage.legendEditor);
              LegendEditorDialog.show(context, pageId: widget.pageId);
            },
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Text(lang.t('trackerSettings.editLegend'), style: AppFonts.dot(fontSize: 12, color: AppColors.accent)),
            ),
          ),
        ],
      );
}
