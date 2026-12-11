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
import 'dashed_border.dart';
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

  /// A group of rows, in highlight when the panel was opened for them:
  /// framed in green, as the mockup draws it (histoire 2).
  Widget _group(String key, List<Widget> rows) => Container(
        key: widget.highlight ? Key(key) : null,
        padding: widget.highlight ? const EdgeInsets.all(6) : EdgeInsets.zero,
        decoration: widget.highlight
            ? BoxDecoration(
                color: Color.lerp(AppColors.okBorder, AppColors.shell, 0.82),
                border: Border.all(color: AppColors.okBorder, width: 1.5),
                borderRadius: BorderRadius.circular(10),
              )
            : null,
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
    // Back to « Tous les jours » gives back the reminder it turned to No, as
    // « Rétablir » would (Charles, 2026-12-10).
    final back = cadence == Cadence.daily && page.reminder == Reminder.none ? _reminderBefore : null;
    setState(() => _reminderBefore = silence ? page.reminder : null);
    await context.read<PagesProvider>().updateSettings(widget.pageId, cadence: cadence, reminder: silence ? Reminder.none : back, confirmFill: true);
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
      footer: DialogTextButton(label: lang.t('trackerSettings.close'), onTap: () => Navigator.of(context).pop()),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Text(
                lang.t('trackerSettings.titleOf').replaceAll('{name}', page.title),
                textAlign: TextAlign.center,
                style: AppFonts.pixel(fontSize: 16, color: AppColors.title),
              ),
            ),
            const SizedBox(height: 12),
            _badgePill(page, legends, lang),
            const SizedBox(height: 12),
            SettingTitle(lang.t('sheet.name'), muted: true),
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
            SettingTitle(lang.t('tracker.legend'), muted: true),
            _legendRow(legends, lang),
            const SizedBox(height: 14),
            _group('settings.highlight.fill', [
              SettingTitle(lang.t('sheet.colorIt')),
              CadenceSegments(value: page.cadence, lang: lang, onChanged: (c) => _setCadence(page, c)),
            ]),
            if (legends.length >= 2) ...[
              const SizedBox(height: 12),
              SettingTitle(lang.t('trackerSettings.colorsGo')),
              // What each answer does to the stats, in its button (Charles, 2026-12-10).
              ChoiceSegments<bool>(
                options: [(true, lang.t('legend.order.scale')), (false, lang.t('legend.order.kinds'))],
                hints: [lang.t('trackerSettings.scaleStats'), lang.t('trackerSettings.kindsStats')],
                value: page.scale,
                onChanged: (scale) => _setOrder(page, scale),
              ),
            ],
            const SizedBox(height: 12),
            _group('settings.highlight.reminder', [
              SettingTitle(lang.t('reminder.title')),
              ReminderChoices(value: page.reminder, lang: lang, onChanged: (r) => _setReminder(page, r)),
              if (_reminderBefore != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: Text(lang.t('trackerSettings.reminderOff'), style: AppFonts.dot(fontSize: 11, color: AppColors.text))),
                    WordButton(
                      label: lang.t('trackerSettings.undo'),
                      onTap: _undoReminder,
                      style: AppFonts.pixel(fontSize: 11, color: AppColors.accent),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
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

  /// Where its words come from — its template, kept or left, or its own —
  /// in a pill on the left: a plain frame for a template, a dashed one for
  /// one's own (mockups of 2026-11-24).
  Widget _badgePill(PageModel page, List<LegendModel> legends, LanguageProvider lang) {
    final shape = shapeOf(page, legends);
    final text = switch (shape.badge) {
      ShapeBadge.template => lang.t('trackerSettings.badgeTemplate').replaceAll('{name}', shape.template!.title(lang.lang)),
      ShapeBadge.left => lang.t('trackerSettings.badgeLeft').replaceAll('{name}', shape.template!.title(lang.lang)),
      ShapeBadge.custom => lang.t('trackerSettings.badgeCustom'),
    };
    final words = Text(text, style: AppFonts.dot(fontSize: 11, color: AppColors.text));
    const padding = EdgeInsets.symmetric(horizontal: 9, vertical: 5);
    final template = shape.badge == ShapeBadge.template;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const Key('settings.badge'),
        padding: template ? padding : EdgeInsets.zero,
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          border: template ? Border.all(color: softBorder) : null,
          borderRadius: BorderRadius.circular(12),
        ),
        child: template ? words : DashedBorder(color: AppColors.inputBorder, borderRadius: 12, padding: padding, child: words),
      ),
    );
  }

  /// The legend's dots, and « Modifier la légende › », in a frame of their
  /// own; a tap anywhere on it opens the legend.
  Widget _legendRow(List<LegendModel> legends, LanguageProvider lang) => PressScale(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          // Asked for: the tips' `legend.editor` (not the order check the app opens itself).
          Provider.of<TipJournal?>(context, listen: false)?.note(Usage.legendEditor);
          LegendEditorDialog.show(context, pageId: widget.pageId);
        },
        child: Container(
          key: const Key('settings.legendRow'),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: AppColors.inputBg, border: Border.all(color: softBorder), borderRadius: BorderRadius.circular(8)),
          // « Modifier la légende › » takes what it needs, up to 60 % of the
          // row, wrapping beyond (large text); the dots the rest.
          child: LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 3,
                    runSpacing: 3,
                    children: [
                      for (final l in legends)
                        Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: LegendPreview.colorOf(l.color))),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
                  child: Text(lang.t('trackerSettings.editLegend'), textAlign: TextAlign.right, style: AppFonts.dot(fontSize: 12, color: AppColors.accent)),
                ),
              ],
            ),
          ),
        ),
      );
}
