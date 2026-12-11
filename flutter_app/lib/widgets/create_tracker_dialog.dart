import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/new_tracker.dart';
import '../data/tracker_catalogue.dart';
import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../models/tracker_settings.dart';
import '../providers/language_provider.dart';
import '../providers/pages_provider.dart';
import '../services/events_service.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'dashed_border.dart';
import 'health_consent_dialog.dart';
import 'press_scale.dart';
import 'tracker_setting_choices.dart';
import 'utf16_length_limit.dart';

/// A tracker just made, opened at once: a template's with its [legends];
/// one's own without, its tip showing where they are made (Charles,
/// 2026-12-10).
class NewTracker {
  final PageModel page;

  /// The legends made with it (a template's), for the screen at once: no
  /// server read brings them while offline (final review, I1).
  final List<LegendModel> legends;
  const NewTracker(this.page, {this.legends = const []});
}

/// « Nouveau tracker » (chantier 5, spec « La création »): start from a
/// template — its sheet, where everything is ready and can be changed — or
/// make one's own, whose cadence is asked as soon as it has a name. A name
/// that is a template's is proposed under the field.
class CreateTrackerDialog extends StatefulWidget {
  /// Records a product event (tests); by default, EventsService.
  final void Function(String event)? track;

  const CreateTrackerDialog({super.key, this.track});

  static Future<NewTracker?> show(BuildContext context, {void Function(String event)? track}) => showAppDialog<NewTracker?>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CreateTrackerDialog(track: track),
      );

  @override
  State<CreateTrackerDialog> createState() => _CreateTrackerDialogState();
}

class _CreateTrackerDialogState extends State<CreateTrackerDialog> {
  final _name = TextEditingController();
  final _focus = FocusNode();
  final _sheetName = TextEditingController();
  bool _busy = false;

  /// One's own tracker: the answer to « Vous allez le colorier… ».
  Cadence? _cadence;

  /// « Create » touched before the question was answered: a line asks for
  /// an answer under it (Charles, 2026-12-10, on his iPhone: the question was
  /// out of sight behind the keyboard and « Create » did nothing).
  bool _askCadence = false;
  final _questionKey = GlobalKey();

  /// The template whose sheet is open, and what its sheet says.
  TrackerTemplate? _sheet;
  Cadence _sheetCadence = Cadence.daily;
  Reminder _sheetReminder = Reminder.evening;
  /// The reminder « Seulement quand » turned to No, given back by « Tous
  /// les jours » unless another one was chosen meanwhile (Charles, 2026-12-10).
  Reminder? _sheetReminderBefore;
  bool _sheetEstimate = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(_onName);
    _sheetName.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusOnceSettled());
  }

  /// The field takes focus once the dialog has fully appeared, not on its
  /// first frame: the first keyboard of a session is prepared on the
  /// platform's main thread and would freeze the entrance.
  void _focusOnceSettled() {
    if (!mounted) return;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      _focus.requestFocus();
      return;
    }
    late final AnimationStatusListener listener;
    listener = (status) {
      if (status != AnimationStatus.completed) return;
      animation.removeStatusListener(listener);
      if (mounted) _focus.requestFocus();
    };
    animation.addStatusListener(listener);
  }

  /// The first letter of a name shows the question under the field: it
  /// scrolls into view, the keyboard taking half the screen. After the
  /// frame's callbacks, the field's own (it keeps its caret in view) would
  /// otherwise stop the scroll where it started.
  bool _named = false;
  void _onName() {
    final named = _name.text.trim().isNotEmpty;
    if (named && !_named) WidgetsBinding.instance.addPostFrameCallback((_) => scheduleMicrotask(_showQuestion));
    _named = named;
    setState(() {});
  }

  void _showQuestion() {
    final question = _questionKey.currentContext;
    if (!mounted || question == null) return;
    Scrollable.ensureVisible(
      question,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    _sheetName.dispose();
    super.dispose();
  }

  void _track(String event) => (widget.track ?? (String e) => unawaited(EventsService().track(e)))(event);

  void _openSheet(TrackerTemplate t) {
    final lang = context.read<LanguageProvider>();
    FocusScope.of(context).unfocus();
    setState(() {
      _sheet = t;
      // Habitudes names one habit (a tracker per habit): no name to keep,
      // the field asks which one (Charles, 2026-12-11: « il track rien en particulier »).
      _sheetName.text = t.id == 'habits' ? '' : t.title(lang.lang);
      _sheetCadence = t.cadence;
      _sheetReminder = t.reminder;
      _sheetReminderBefore = null;
      _sheetEstimate = t.estimate;
    });
  }

  Future<void> _createTemplate() async {
    final t = _sheet;
    final title = _sheetName.text.trim();
    if (t == null || title.isEmpty || _busy) return;
    _busy = true;
    // A Cycle keeps health data: the person's consent first (open points,
    // 2026-12-08). « Annuler » leaves the sheet as it was.
    final consent = t.id == 'cycle';
    if (consent && !await HealthConsentDialog.show(context)) {
      _busy = false;
      return;
    }
    if (!mounted) return;
    final lang = context.read<LanguageProvider>();
    final created = await context.read<PagesProvider>().createFirstTracker(
      title: title,
      legends: [for (final l in t.form(TemplateForm.fresh)) (color: l.color, label: l.label(lang.lang))],
      settings: NewTrackerSettings.template(
        t,
        cadence: _sheetCadence,
        reminder: _sheetReminder,
        estimate: _sheetCadence == Cadence.occasional && _sheetEstimate,
        healthConsent: consent,
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pop(created == null ? null : NewTracker(created.page, legends: created.legends));
  }

  Future<void> _createCustom() async {
    final title = _name.text.trim();
    final cadence = _cadence;
    if (_busy) return;
    if (title.isEmpty) {
      _focus.requestFocus();
      return;
    }
    if (cadence == null) {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _askCadence = true);
      WidgetsBinding.instance.addPostFrameCallback((_) => scheduleMicrotask(_showQuestion));
      return;
    }
    _busy = true;
    final page = await context.read<PagesProvider>().createPage(title, settings: NewTrackerSettings.custom(cadence));
    if (page != null) _track('tracker_created.custom.${cadence.name}');
    if (!mounted) return;
    Navigator.of(context).pop(page == null ? null : NewTracker(page));
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<LanguageProvider>();
    final sheet = _sheet;
    return AppDialog(
      // The buttons out of the body that scrolls: in view above the keyboard
      // (final review, M2).
      footer: sheet == null ? _chooseButtons(lang) : _sheetButtons(lang),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: sheet == null ? _buildChoose(lang) : _buildSheet(lang, sheet),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Choose: a template, or one's own
  // ---------------------------------------------------------------------------

  Widget _buildChoose(LanguageProvider lang) {
    final name = _name.text.trim();
    final proposed = name.isEmpty ? null : templateNamed(name);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(child: Text(lang.t('tracker.newTracker'), style: AppFonts.pixel(fontSize: 16, color: AppColors.title))),
        const SizedBox(height: 16),
        SettingTitle(lang.t('create.fromTemplate'), muted: true),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final t in trackerTemplates) _chip(t, lang)],
        ),
        const SizedBox(height: 14),
        DashedLine(key: const Key('create.separator'), color: softBorder),
        const SizedBox(height: 12),
        SettingTitle(lang.t('create.custom'), muted: true),
        TextField(
          controller: _name,
          focusNode: _focus,
          // Server limit, counted the server's way (UTF-16 units, not characters).
          inputFormatters: const [Utf16LengthLimit(35)],
          style: AppFonts.dot(fontSize: 14, color: AppColors.inputText),
          decoration: InputDecoration(
            hintText: lang.t('tracker.titleHint'),
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            isDense: true,
          ),
          onSubmitted: (_) => _createCustom(),
        ),
        // The template proposed, in a dashed frame: a way out, not a step.
        if (proposed != null) ...[
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(color: AppColors.inputBg, borderRadius: BorderRadius.circular(8)),
            child: DashedBorder(
              color: AppColors.accent,
              borderRadius: 8,
              padding: const EdgeInsets.fromLTRB(10, 7, 0, 7),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      lang
                          .t('create.proposal')
                          .replaceAll('{name}', proposed.title(lang.lang))
                          .replaceAll('{labels}', [for (final l in proposed.form(TemplateForm.fresh)) l.label(lang.lang)].join(', ')),
                      style: AppFonts.dot(fontSize: 12, color: AppColors.text),
                    ),
                  ),
                  WordButton(
                    label: lang.t('create.take'),
                    onTap: () => _openSheet(proposed),
                    style: AppFonts.pixel(fontSize: 10, color: AppColors.accent),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (name.isNotEmpty)
          Column(
            key: _questionKey,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(lang.t('create.question'), style: AppFonts.dot(fontSize: 14, color: AppColors.text)),
              ),
              CadenceChoices(value: _cadence, lang: lang, onChanged: (c) => setState(() => _cadence = c)),
              if (_askCadence && _cadence == null) ...[
                const SizedBox(height: 4),
                Text(lang.t('create.pickCadence'), style: AppFonts.dot(fontSize: 11, color: AppColors.accent)),
              ],
              const SizedBox(height: 4),
              Text(lang.t('tracker.changeAnytime'), style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
            ],
          ),
      ],
    );
  }

  /// A Wrap: the two buttons go under each other rather than overflow a narrow phone.
  Widget _buttons(List<Widget> children) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 20,
          runSpacing: 8,
          children: children,
        ),
      );

  Widget _chooseButtons(LanguageProvider lang) {
    final ready = _name.text.trim().isNotEmpty && _cadence != null;
    return _buttons([
      PressScale(
        onTap: () => Navigator.of(context).pop(),
        child: Text(lang.t('common.cancel'), style: AppFonts.pixel(fontSize: 12, color: AppColors.textMuted)),
      ),
      _createButton(lang, enabled: ready, onTap: _createCustom),
    ]);
  }

  Widget _sheetButtons(LanguageProvider lang) => _buttons([
        PressScale(
          onTap: () => setState(() => _sheet = null),
          child: Text(lang.t('sheet.back'), style: AppFonts.pixel(fontSize: 12, color: AppColors.textMuted)),
        ),
        _createButton(lang, enabled: _sheetName.text.trim().isNotEmpty, onTap: _createTemplate),
      ]);

  /// A template: its name and three colours of its palette.
  Widget _chip(TrackerTemplate t, LanguageProvider lang) {
    final colors = [for (final l in t.form(TemplateForm.fresh)) l.color];
    return Semantics(
      button: true,
      child: PressScale(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openSheet(t),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.inputBg,
            border: Border.all(color: softBorder),
            borderRadius: BorderRadius.circular(12),
          ),
          // Its palette first, then its name (mockups of 2026-11-24).
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final c in colors.take(3))
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: Container(
                    key: const Key('create.chip.dot'),
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: LegendPreview.colorOf(c)),
                  ),
                ),
              const SizedBox(width: 4),
              Text(t.title(lang.lang), style: AppFonts.dot(fontSize: 12, color: AppColors.text)),
            ],
          ),
        ),
      ),
    );
  }

  /// « Créer », faded until it can create (mockups of 2026-11-24); a tap
  /// still says what is missing.
  Widget _createButton(LanguageProvider lang, {required bool enabled, required VoidCallback onTap}) => PressScale(
        onTap: onTap,
        child: Opacity(
          opacity: enabled ? 1 : 0.45,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.btnAdd,
              border: Border.all(color: AppColors.btnAddBorder),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(lang.t('common.create'), style: AppFonts.pixel(fontSize: 12, color: AppColors.btnAddText)),
          ),
        ),
      );

  // ---------------------------------------------------------------------------
  // A template's sheet
  // ---------------------------------------------------------------------------

  Widget _buildSheet(LanguageProvider lang, TrackerTemplate t) {
    final form = t.form(TemplateForm.fresh);
    final usage = t.usage(lang.lang);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: Text(
            lang.t('sheet.title').replaceAll('{name}', t.title(lang.lang)),
            textAlign: TextAlign.center,
            style: AppFonts.pixel(fontSize: 16, color: AppColors.title),
          ),
        ),
        const SizedBox(height: 14),
        SettingTitle(lang.t('sheet.name'), muted: true),
        TextField(
          controller: _sheetName,
          autofocus: t.id == 'habits',
          inputFormatters: const [Utf16LengthLimit(35)],
          style: AppFonts.dot(fontSize: 14, color: AppColors.inputText),
          decoration: InputDecoration(
            hintText: lang.t(t.id == 'habits' ? 'sheet.habitHint' : 'tracker.titleHint'),
            counterText: '',
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            isDense: true,
          ),
        ),
        const SizedBox(height: 12),
        SettingTitle(lang.t('sheet.legendReady'), muted: true),
        LegendPreview(
          rows: [for (final l in form) (color: l.color, label: l.label(lang.lang), inScale: l.inScale)],
          scale: t.scale,
          lang: lang,
        ),
        if (usage != null) ...[
          const SizedBox(height: 8),
          Text(usage, style: AppFonts.dot(fontSize: 12, color: AppColors.text)),
        ],
        const SizedBox(height: 12),
        SettingTitle(lang.t('sheet.colorIt')),
        CadenceSegments(
          value: _sheetCadence,
          lang: lang,
          // « Seulement quand » has no reminder (the plan's amendment).
          onChanged: (c) => setState(() {
            if (c == _sheetCadence) return;
            _sheetCadence = c;
            if (c == Cadence.occasional) {
              if (_sheetReminder != Reminder.none) _sheetReminderBefore = _sheetReminder;
              _sheetReminder = Reminder.none;
            } else {
              _sheetReminder = _sheetReminderBefore ?? _sheetReminder;
              _sheetReminderBefore = null;
            }
          }),
        ),
        const SizedBox(height: 12),
        SettingTitle(lang.t('reminder.title')),
        ReminderChoices(
          value: _sheetReminder,
          lang: lang,
          onChanged: (r) => setState(() {
            _sheetReminder = r;
            _sheetReminderBefore = null;
          }),
        ),
        if (t.id == 'cycle' && _sheetCadence == Cadence.occasional) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: Text(lang.t('sheet.estimateCycle'), style: AppFonts.dot(fontSize: 13, color: AppColors.text))),
              Switch(
                value: _sheetEstimate,
                activeTrackColor: AppColors.accent,
                onChanged: (v) => setState(() => _sheetEstimate = v),
              ),
            ],
          ),
        ],
        // What its stats will say (lot 2), last before the buttons.
        const SizedBox(height: 12),
        Container(
          key: const Key('sheet.stats'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.inputBg,
            border: Border.all(color: softBorder),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(t.statsLine(lang.lang, estimate: _sheetCadence == Cadence.occasional && _sheetEstimate), style: AppFonts.dot(fontSize: 12, color: AppColors.text)),
        ),
      ],
    );
  }
}
