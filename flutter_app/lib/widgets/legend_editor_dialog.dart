import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/legend_colors.dart';
import '../data/tracker_shape.dart';
import '../models/legend_model.dart';
import '../models/page_model.dart';
import '../services/audio_service.dart';
import '../services/events_service.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../providers/pages_provider.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'marquee_text.dart';
import 'confirm_dialog.dart';
import 'drag_feedback.dart';
import 'utf16_length_limit.dart';
import 'press_scale.dart';

/// Dialog for managing legends: list, add, delete, reorder — and, since
/// chantier 5, the order of the colours: the question of the second colour,
/// the markers of a scale (TOP, BOTTOM, APART) with the chip that puts a
/// colour apart, « Reverse the order », the line of a template that lost
/// its shape. A colour already in the legend cannot be taken by another.
class LegendEditorDialog extends StatefulWidget {
  final String pageId;

  /// Opened to check the order before it becomes a scale (a tracker with
  /// days switched to « From more to less »): one line asks it.
  final bool verifyOrder;

  /// Records a product event (tests); by default, EventsService.
  final void Function(String event)? track;

  const LegendEditorDialog({super.key, required this.pageId, this.verifyOrder = false, this.track});

  static Future<void> show(BuildContext context, {required String pageId, Offset? origin, bool verifyOrder = false, void Function(String event)? track}) {
    return showAppDialog(
      context: context,
      origin: origin,
      builder: (_) => LegendEditorDialog(pageId: pageId, verifyOrder: verifyOrder, track: track),
    );
  }

  @override
  State<LegendEditorDialog> createState() => _LegendEditorDialogState();
}

class _LegendEditorDialogState extends State<LegendEditorDialog> {
  final _labelController = TextEditingController();
  final _editLabelController = TextEditingController();
  String _selectedColor = AppTheme.defaultPalette[0][0];
  // Track selection by position: "row,col" (e.g. "0,3" or "custom,2")
  String _selectedPos = '0,0';
  List<dynamic> _legends = [];
  int? _draggingIndex;
  // Legend being edited (label + color on one screen); null = the list.
  int? _editIndex;
  late List<List<String>> _palette;
  // The order to check (chantier 5): asked when opened, or after answering
  // « From more to less » on a tracker that has days.
  late bool _verify = widget.verifyOrder;
  // A colour another legend has was picked: one line says so.
  bool _taken = false;

  @override
  void initState() {
    super.initState();
    _legends = List.of(context.read<LegendsProvider>().legends);
    // Deep copy the default palette so edits don't affect the original
    _palette = AppTheme.defaultPalette
        .map((row) => List<String>.from(row))
        .toList();
    _selectFree();
  }

  /// Selects the colour the next legend gets: one of each hue first, never
  /// the palette's palest (review of 2026-12-10).
  void _selectFree() {
    final free = AppTheme.firstFreeColor(_takenBy, palette: _palette);
    if (free == null) return;
    for (var r = 0; r < _palette.length; r++) {
      final c = _palette[r].indexOf(free);
      if (c >= 0) {
        _selectedColor = free;
        _selectedPos = '$r,$c';
        return;
      }
    }
  }

  List<LegendModel> get _models => _legends.cast<LegendModel>();

  /// The tracker, for its settings; null without a PagesProvider (tests of
  /// the plain list).
  PageModel? get _page {
    for (final p in context.read<PagesProvider?>()?.pages ?? const <PageModel>[]) {
      if (p.id == widget.pageId) return p;
    }
    return null;
  }

  /// Whether a legend other than [except] has [hex], case aside.
  bool _takenBy(String hex, {String? except}) =>
      _models.any((l) => l.id != except && l.color.toUpperCase() == hex.toUpperCase());

  /// Two legends of the same colour, made before the editor forbade them.
  bool get _hasDuplicates => _models.map((l) => l.color.toUpperCase()).toSet().length < _models.length;

  void _track(String event) => (widget.track ?? (String e) => unawaited(EventsService().track(e)))(event);

  /// The answer to the question of the second colour.
  Future<void> _answerOrder(bool scale) async {
    final pages = context.read<PagesProvider?>();
    if (pages == null) return;
    final hasDays = context.read<CellsProvider>().allDays(widget.pageId).isNotEmpty;
    await pages.updateSettings(widget.pageId, scale: scale);
    _track('tracker.order_answered.${scale ? 'scale' : 'kinds'}');
    if (mounted) setState(() => _verify = _verify || (scale && hasDays));
  }

  /// « ⇅ Reverse the order »: the whole list turned over, one change.
  void _reverse() {
    setState(() => _legends = _legends.reversed.toList());
    _prov.reorderLegends(_models.map((l) => l.id).toList());
  }

  Future<void> _toggleInScale(LegendModel legend) async {
    await _prov.updateLegendSettings(legend.id, inScale: !legend.inScale);
    _refresh();
  }

  Color _parseHex(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    return Color(int.parse('FF$cleaned', radix: 16));
  }

  LegendsProvider get _prov => context.read<LegendsProvider>();

  dynamic get _editing => _editIndex == null ? null : _legends[_editIndex!];

  @override
  void dispose() {
    _labelController.dispose();
    _editLabelController.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) {
      setState(() => _legends = List.of(_prov.legends));
    }
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      final item = _legends.removeAt(oldIndex);
      _legends.insert(newIndex, item);
    });
    final ids = _legends.map((l) => l.id as String).toList();
    _prov.reorderLegends(ids);
  }

  void _openEdit(int i) {
    _editLabelController.text = _legends[i].label as String;
    setState(() => _editIndex = i);
  }

  /// Back to the list; the label is saved if it changed and is not blank.
  Future<void> _closeEdit() async {
    final legend = _editing;
    if (legend == null) return;
    final label = _editLabelController.text.trim();
    setState(() => _editIndex = null);
    if (label.isNotEmpty && label != legend.label) {
      await _prov.updateLegend(legend.id as String, label: label);
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<LanguageProvider>();
    final editing = _editIndex != null;
    return AppDialog(
      footer: editing ? _buildEditFooter(lang) : _buildListFooter(lang),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: editing ? _buildEdit(lang) : _buildList(lang),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Edit one legend: its label and its color, nothing else on screen
  // ---------------------------------------------------------------------------

  Widget _buildEdit(LanguageProvider lang) {
    final legend = _editing;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          lang.t('tracker.editLegends'),
          style: AppFonts.pixel(fontSize: 16, color: AppColors.title),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _parseHex(legend.color as String),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                key: const Key('legend.editLabel'),
                controller: _editLabelController,
                inputFormatters: const [Utf16LengthLimit(30)],
                style: AppFonts.dot(fontSize: 13, color: AppColors.inputText),
                decoration: InputDecoration(
                  hintText: lang.t('tracker.legendPlaceholder'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  isDense: true,
                ),
                onSubmitted: (_) => _closeEdit(),
              ),
            ),
          ],
        ),
        // A scale: this colour in it, or apart (it was a chip on each row of
        // the list, not understood as a button; Charles, 2026-12-10).
        if (_page?.scale == true) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(lang.t('legend.inScaleTitle'), style: AppFonts.dot(fontSize: 13, color: AppColors.text)),
                    Text(lang.t('legend.inScaleHint'), style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
                  ],
                ),
              ),
              Switch(
                value: (legend as LegendModel).inScale,
                activeTrackColor: AppColors.accent,
                onChanged: (_) => _toggleInScale(legend),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        CustomPaint(
          size: const Size(double.infinity, 1),
          painter: _DashedHLinePainter(color: AppColors.sectionBorder),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            lang.t('tracker.pickColor'),
            style: AppFonts.pixel(fontSize: 10, color: AppColors.accent),
          ),
        ),
        _buildPalettePicker(lang),
      ],
    );
  }

  Widget _buildEditFooter(LanguageProvider lang) {
    return Center(
      child: Semantics(
        button: true,
        child: PressScale(
          onTap: _closeEdit,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.btnAdd,
              border: Border.all(color: AppColors.btnAddBorder),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              lang.t('common.ok'),
              style: AppFonts.pixel(fontSize: 12, color: AppColors.btnAddText),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // The list: reorder, open one, delete, add
  // ---------------------------------------------------------------------------

  Widget _buildList(LanguageProvider lang) {
    final legends = _legends;
    final page = _page;
    final scale = page?.scale == true;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          page == null ? lang.t('tracker.legend') : lang.t('legend.titleOf').replaceAll('{name}', page.title),
          textAlign: TextAlign.center,
          style: AppFonts.pixel(fontSize: 16, color: AppColors.title),
        ),
        const SizedBox(height: 16),
        if (_verify) ...[
          _box('legend.verifyBox', lang.t('legend.verifyOrder'), AppColors.accent),
          const SizedBox(height: 12),
        ],

        // An empty legend says how one is made (Charles, 2026-12-10: the
        // ready-made legends of chantier 5 read as templates nobody wanted).
        if (legends.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: _note(lang.t('legend.firstHint')),
          )
        else
          Column(
            children: List.generate(legends.length, (i) {
              return _DraggableLegendTile(
                index: i,
                legend: legends[i],
                marker: _markerOf(legends[i] as LegendModel, lang),
                isDragging: _draggingIndex == i,
                parseHex: _parseHex,
                onDragStarted: () {
                  context.read<AudioService?>()?.play(SoundCue.dragPick);
                  setState(() => _draggingIndex = i);
                },
                onDragEnd: () => setState(() => _draggingIndex = null),
                onAccept: (fromIndex) {
                  context.read<AudioService?>()?.play(SoundCue.dragDrop);
                  _onReorder(fromIndex, i);
                },
                onTap: () => _openEdit(i),
                deleteLabel: '${lang.t('common.delete')} ${legends[i].label}',
                onDelete: () async {
                  final confirmed = await ConfirmDialog.show(
                    context,
                    title: lang.t('common.delete'),
                    message: lang.t('tracker.deleteLegendConfirm'),
                    confirmLabel: lang.t('common.delete'),
                    cancelLabel: lang.t('common.cancel'),
                    destructive: true,
                  );
                  if (confirmed == true && mounted) {
                    // Its dots go with it, as the confirmation says; a colour
                    // another legend has keeps them, they are that one's too.
                    final legend = legends[i] as LegendModel;
                    final shared = _models.any((l) => l.id != legend.id && l.color.toUpperCase() == legend.color.toUpperCase());
                    final cells = context.read<CellsProvider>();
                    await _prov.deleteLegend(legend.id);
                    if (!shared) await cells.clearColor(legend.color);
                    _refresh();
                  }
                },
              );
            }),
          ),
        // « ⇅ Inverser l'ordre », a pill on the right under the rows (mockup, histoire 7).
        if (scale && legends.length >= 2)
          Align(
            alignment: Alignment.centerRight,
            child: PressScale(
              behavior: HitTestBehavior.opaque,
              onTap: _reverse,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Container(
                  key: const Key('legend.reversePill'),
                  constraints: const BoxConstraints(minHeight: 28),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.inputBg,
                    border: Border.all(color: AppColors.shellBorder),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  // « ⇅ » drawn as an icon: the fonts have no such glyph.
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.swap_vert, size: 14, color: AppColors.text),
                      const SizedBox(width: 4),
                      Flexible(child: Text(lang.t('legend.reverse'), style: AppFonts.dot(fontSize: 12, color: AppColors.text))),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (page != null && page.scale == null && legends.length >= 2) ...[
          const SizedBox(height: 8),
          _buildOrderCard(lang),
        ],
        if (_hasDuplicates) ...[
          const SizedBox(height: 8),
          _note(lang.t('legend.duplicates')),
        ],
        if (_shapeLine(lang) case final line?) ...[
          const SizedBox(height: 8),
          _box('legend.shapeBox', line, _warning),
        ],

        const SizedBox(height: 16),
        CustomPaint(
          size: const Size(double.infinity, 1),
          painter: _DashedHLinePainter(color: AppColors.sectionBorder),
        ),
        const SizedBox(height: 16),

        // Color of the legend to add
        _buildPalettePicker(lang),

        const SizedBox(height: 12),

        // Add new legend (max 12)
        if (legends.length < 12)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: TextField(
                    controller: _labelController,
                    inputFormatters: const [Utf16LengthLimit(30)],
                    style: AppFonts.dot(
                      fontSize: 13,
                      color: AppColors.inputText,
                    ),
                    decoration: InputDecoration(
                      hintText: lang.t('tracker.legendPlaceholder'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PressScale(
                  onTap: () async {
                    final label = _labelController.text.trim();
                    if (label.isEmpty) return;
                    if (_takenBy(_selectedColor)) {
                      setState(() => _taken = true);
                      return;
                    }
                    await _prov.createLegend(_selectedColor, label);
                    _labelController.clear();
                    _refresh();
                    // The next legend in a free colour, without a touch.
                    if (mounted) setState(_selectFree);
                  },
                  child: Container(
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: AppColors.btnAdd,
                      border: Border.all(color: AppColors.btnAddBorder),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      lang.t('common.add'),
                      style: AppFonts.pixel(
                        fontSize: 12,
                        color: AppColors.btnAddText,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildListFooter(LanguageProvider lang) {
    return DialogTextButton(label: lang.t('settings.back'), onTap: () => Navigator.of(context).pop());
  }

  // ---------------------------------------------------------------------------
  // Palette
  // ---------------------------------------------------------------------------

  void _onPaletteColorTap(String hex, String pos) async {
    context.read<AudioService?>()?.play(SoundCue.select);
    final legend = _editing;
    // A colour another legend has: two would make a day ambiguous.
    if (_takenBy(hex, except: legend?.id as String?)) {
      setState(() => _taken = true);
      return;
    }
    if (_taken) setState(() => _taken = false);
    if (legend != null) {
      // Recolor the edited legend and its cells; stay on the editor. A colour
      // an earlier legend shares keeps its days: they count as that first
      // one's; the first one's recolour carries them (final review, M4).
      final oldColor = legend.color as String;
      final shared = legendOfColor(_models, oldColor)?.id != legend.id;
      final cells = context.read<CellsProvider>();
      await _prov.updateLegend(legend.id as String, color: hex);
      if (oldColor != hex && !shared) {
        await cells.recolorCells({oldColor: hex});
      }
      _refresh();
    } else {
      setState(() {
        _selectedColor = hex;
        _selectedPos = pos;
      });
    }
  }

  Widget _buildColorDot(String hex, String pos, {VoidCallback? onLongPress}) {
    final editing = _editing;
    final isSelected = editing != null
        ? editing.color == hex
        : _selectedPos == pos;
    // Another legend's colour: shown faded, it cannot be taken.
    final taken = _takenBy(hex, except: editing?.id as String?);
    // Selection = an accent ring separated from the dot by a shell-colored
    // gap, so it reads on dark blues and purples as well as on pastels.
    // Unselected dots keep the same footprint (transparent ring).
    final parts = pos.split(',');
    final n = int.parse(parts[0]) * _palette.first.length + int.parse(parts[1]) + 1;
    return Semantics(
      key: Key('palette.$pos'),
      button: true,
      label: context.read<LanguageProvider>().t('legend.colorN').replaceAll('{n}', '$n'),
      selected: isSelected,
      enabled: !taken,
      excludeSemantics: true,
      onTap: () => _onPaletteColorTap(hex, pos),
      onLongPress: onLongPress,
      child: GestureDetector(
      // The whole box takes the touch, not only the circle.
      behavior: HitTestBehavior.opaque,
      onTap: () => _onPaletteColorTap(hex, pos),
      onLongPress: onLongPress,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 1),
        padding: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.shell,
          border: Border.all(
            color: isSelected ? AppColors.accent : Colors.transparent,
            width: 2,
          ),
        ),
        child: Opacity(
          opacity: taken ? 0.3 : 1,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _parseHex(hex),
              border: Border.all(color: AppColors.dotBorder, width: 0.5),
            ),
          ),
        ),
      ),
      ),
    );
  }

  void _editPaletteColor(int rowIdx, int colIdx) {
    showAppDialog(
      context: context,
      builder: (_) => _ColorPickerDialog(
        initialColor: _parseHex(_palette[rowIdx][colIdx]),
        onColorSelected: (hex) {
          setState(() {
            _palette[rowIdx][colIdx] = hex;
            _selectedColor = hex;
            _selectedPos = '$rowIdx,$colIdx';
          });
          context.read<AudioService?>()?.play(SoundCue.select);
        },
      ),
    );
  }

  Widget _buildPalettePicker(LanguageProvider lang) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...List.generate(_palette.length, (rowIdx) {
          final row = _palette[rowIdx];
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(row.length, (colIdx) {
                return _buildColorDot(
                  row[colIdx],
                  '$rowIdx,$colIdx',
                  onLongPress: () => _editPaletteColor(rowIdx, colIdx),
                );
              }),
            ),
          );
        }),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.touch_app, size: 10, color: AppColors.textMuted),
            const SizedBox(width: 3),
            Text(
              lang.t('legend.longPress'),
              style: AppFonts.dot(fontSize: 9, color: AppColors.textMuted),
            ),
          ],
        ),
        if (_taken) ...[
          const SizedBox(height: 8),
          _note(lang.t('legend.colorTaken'), color: AppColors.btnResetText),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // The order of the colours (chantier 5)
  // ---------------------------------------------------------------------------

  /// The warm hue of the mockups' warning (histoire 6): a template's legend
  /// changed, without anything blocked.
  static const _warning = Color(0xFFF0A85A);

  /// A box of text framed in [hue], its ground the hue toward the shell
  /// (mockups of 2026-11-24): the order to check, a template's legend left.
  Widget _box(String key, String text, Color hue) => Container(
        key: Key(key),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: Color.lerp(hue, AppColors.shell, 0.85),
          border: Border.all(color: hue, width: 1.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(text, textAlign: TextAlign.start, style: AppFonts.dot(fontSize: 12.5, color: AppColors.text)),
      );

  /// A short line under the list.
  Widget _note(String text, {Color? color}) => Text(
        text,
        textAlign: TextAlign.center,
        style: AppFonts.dot(fontSize: 11, color: color ?? AppColors.textMuted),
      );

  /// TOP on the first colour of the scale, BOTTOM on its last, APART on a
  /// colour out of it; nothing when the colours are not a scale.
  String? _markerOf(LegendModel legend, LanguageProvider lang) {
    if (_page?.scale != true) return null;
    if (!legend.inScale) return lang.t('legend.apart');
    final inScale = [for (final l in _models) if (l.inScale) l.id];
    if (legend.id == inScale.first) return lang.t('legend.top');
    if (legend.id == inScale.last) return lang.t('legend.bottom');
    return null;
  }

  /// The question of the second colour: until answered, at each opening.
  Widget _buildOrderCard(LanguageProvider lang) {
    Widget option(String title, String hint, bool scale) => Expanded(
          child: PressScale(
            behavior: HitTestBehavior.opaque,
            onTap: () => _answerOrder(scale),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.inputBg,
                border: Border.all(color: AppColors.inputBorder),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                children: [
                  Text(title, textAlign: TextAlign.center, style: AppFonts.pixel(fontSize: 10, color: AppColors.text)),
                  const SizedBox(height: 4),
                  Text(hint, textAlign: TextAlign.center, style: AppFonts.dot(fontSize: 10, color: AppColors.textMuted)),
                ],
              ),
            ),
          ),
        );
    final first = _models[0].label, second = _models[1].label;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.sectionBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          // First, what the card is for: the same title as the Stats page's
          // question (Charles, 2026-12-10).
          Text(
            lang.t('statsPage.form.title'),
            textAlign: TextAlign.center,
            style: AppFonts.pixel(fontSize: 10, color: AppColors.title),
          ),
          const SizedBox(height: 6),
          Text(
            lang.t('legend.order.question').replaceAll('{a}', first).replaceAll('{b}', second),
            textAlign: TextAlign.center,
            style: AppFonts.dot(fontSize: 12, color: AppColors.text),
          ),
          const SizedBox(height: 8),
          // The two answers as tall as each other, whichever wraps more.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                option(lang.t('legend.order.scale'), lang.t('legend.order.scaleHint'), true),
                const SizedBox(width: 8),
                option(lang.t('legend.order.kinds'), lang.t('legend.order.kindsHint'), false),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _note(lang.t('tracker.changeAnytime')),
        ],
      ),
    );
  }

  /// The line of a template whose legend lost its shape: its words become
  /// general; removing the colour added, when that alone brings the shape
  /// back, says so.
  String? _shapeLine(LanguageProvider lang) {
    final page = _page;
    if (page == null) return null;
    final shape = shapeOf(page, _models);
    if (shape.badge != ShapeBadge.left) return null;
    var line = lang.t(page.estimate ? 'legend.shapeLostEstimate' : 'legend.shapeLost').replaceAll('{template}', shape.template!.title(lang.lang));
    for (final l in _models) {
      if (shapeOf(page, [for (final o in _models) if (o.id != l.id) o]).badge == ShapeBadge.template) {
        line = '$line ${lang.t('legend.shapeBack').replaceAll('{label}', l.label)}';
        break;
      }
    }
    return line;
  }
}

/// Color picker dialog with hex and RGB input.
class _ColorPickerDialog extends StatefulWidget {
  final Color initialColor;
  final void Function(String hex) onColorSelected;

  const _ColorPickerDialog({
    required this.initialColor,
    required this.onColorSelected,
  });

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late TextEditingController _hexController;
  late TextEditingController _rController;
  late TextEditingController _gController;
  late TextEditingController _bController;
  late double _hue;
  late double _saturation;
  late double _value;
  bool _updatingFields = false;

  @override
  void initState() {
    super.initState();
    final hsv = HSVColor.fromColor(widget.initialColor);
    _hue = hsv.hue;
    _saturation = hsv.saturation;
    _value = hsv.value;
    _hexController = TextEditingController(text: _colorToHex(_currentColor));
    _rController = TextEditingController(
      text: '${(_currentColor.r * 255).round()}',
    );
    _gController = TextEditingController(
      text: '${(_currentColor.g * 255).round()}',
    );
    _bController = TextEditingController(
      text: '${(_currentColor.b * 255).round()}',
    );
  }

  Color get _currentColor =>
      HSVColor.fromAHSV(1, _hue, _saturation, _value).toColor();

  @override
  void dispose() {
    _hexController.dispose();
    _rController.dispose();
    _gController.dispose();
    _bController.dispose();
    super.dispose();
  }

  String _colorToHex(Color c) {
    final r = (c.r * 255).round();
    final g = (c.g * 255).round();
    final b = (c.b * 255).round();
    return '#${r.toRadixString(16).padLeft(2, '0')}'
        '${g.toRadixString(16).padLeft(2, '0')}'
        '${b.toRadixString(16).padLeft(2, '0')}';
  }

  void _syncFields() {
    _updatingFields = true;
    final c = _currentColor;
    _hexController.text = _colorToHex(c);
    _rController.text = '${(c.r * 255).round()}';
    _gController.text = '${(c.g * 255).round()}';
    _bController.text = '${(c.b * 255).round()}';
    _updatingFields = false;
  }

  void _setFromColor(Color color) {
    final hsv = HSVColor.fromColor(color);
    setState(() {
      _hue = hsv.hue;
      _saturation = hsv.saturation;
      _value = hsv.value;
      _syncFields();
    });
  }

  void _onHexChanged(String text) {
    if (_updatingFields) return;
    final hex = text.replaceFirst('#', '').trim();
    if (hex.length != 6) return;
    final val = int.tryParse(hex, radix: 16);
    if (val == null) return;
    _setFromColor(Color(0xFF000000 | val));
  }

  void _onRgbChanged() {
    if (_updatingFields) return;
    final r = int.tryParse(_rController.text);
    final g = int.tryParse(_gController.text);
    final b = int.tryParse(_bController.text);
    if (r != null &&
        g != null &&
        b != null &&
        r >= 0 &&
        r <= 255 &&
        g >= 0 &&
        g <= 255 &&
        b >= 0 &&
        b <= 255) {
      _setFromColor(Color.fromARGB(255, r, g, b));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Preview + title
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _currentColor,
                    border: Border.all(
                      color: AppColors.shellBorder,
                      width: 1.5,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Color Picker',
                  style: AppFonts.pixel(fontSize: 14, color: AppColors.title),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // SV picker area
            SizedBox(
              height: 150,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return GestureDetector(
                    onPanDown: (d) => _onSVPick(d.localPosition, constraints),
                    onPanUpdate: (d) => _onSVPick(d.localPosition, constraints),
                    child: CustomPaint(
                      size: Size(constraints.maxWidth, 150),
                      painter: _SVPainter(hue: _hue),
                      child: Stack(
                        children: [
                          Positioned(
                            left: (_saturation * constraints.maxWidth - 8)
                                .clamp(0, constraints.maxWidth - 16),
                            top: ((1 - _value) * 150 - 8).clamp(0, 134),
                            child: Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    blurRadius: 2,
                                    color: Colors.black26,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),

            // Hue slider
            SizedBox(
              height: 20,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return GestureDetector(
                    onPanDown: (d) =>
                        _onHuePick(d.localPosition.dx, constraints.maxWidth),
                    onPanUpdate: (d) =>
                        _onHuePick(d.localPosition.dx, constraints.maxWidth),
                    child: CustomPaint(
                      size: Size(constraints.maxWidth, 20),
                      painter: _HuePainter(),
                      child: Stack(
                        children: [
                          Positioned(
                            left: (_hue / 360 * constraints.maxWidth - 4).clamp(
                              0,
                              constraints.maxWidth - 8,
                            ),
                            top: 2,
                            child: Container(
                              width: 8,
                              height: 16,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    blurRadius: 2,
                                    color: Colors.black26,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),

            // Hex input
            Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Text(
                    'HEX',
                    style: AppFonts.pixel(
                      fontSize: 9,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: _hexController,
                    style: AppFonts.dot(
                      fontSize: 13,
                      color: AppColors.inputText,
                    ),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      isDense: true,
                    ),
                    onChanged: _onHexChanged,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // RGB inputs
            Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Text(
                    'RGB',
                    style: AppFonts.pixel(
                      fontSize: 9,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                _rgbField(_rController, 'R'),
                const SizedBox(width: 4),
                _rgbField(_gController, 'G'),
                const SizedBox(width: 4),
                _rgbField(_bController, 'B'),
              ],
            ),
            const SizedBox(height: 16),

            // Buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                PressScale(
                  onTap: () => Navigator.of(context).pop(),
                  child: Text(
                    context.read<LanguageProvider>().t('common.cancel'),
                    style: AppFonts.pixel(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                PressScale(
                  onTap: () {
                    widget.onColorSelected(_colorToHex(_currentColor));
                    Navigator.of(context).pop();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.btnAdd,
                      border: Border.all(color: AppColors.btnAddBorder),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      context.read<LanguageProvider>().t('common.ok'),
                      style: AppFonts.pixel(
                        fontSize: 12,
                        color: AppColors.btnAddText,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _onSVPick(Offset pos, BoxConstraints constraints) {
    setState(() {
      _saturation = (pos.dx / constraints.maxWidth).clamp(0, 1);
      _value = (1 - pos.dy / 150).clamp(0, 1);
      _syncFields();
    });
  }

  void _onHuePick(double dx, double width) {
    setState(() {
      _hue = (dx / width * 360).clamp(0, 360);
      _syncFields();
    });
  }

  Widget _rgbField(TextEditingController controller, String label) {
    return Expanded(
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        style: AppFonts.dot(fontSize: 13, color: AppColors.inputText),
        decoration: InputDecoration(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 6,
          ),
          isDense: true,
          hintText: label,
          hintStyle: AppFonts.dot(fontSize: 13, color: AppColors.textMuted),
        ),
        onChanged: (_) => _onRgbChanged(),
      ),
    );
  }
}

/// Paints the saturation/value gradient for a given hue.
class _SVPainter extends CustomPainter {
  final double hue;
  _SVPainter({required this.hue});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);

    // White to hue (horizontal)
    final hueColor = HSVColor.fromAHSV(1, hue, 1, 1).toColor();
    final horizontal = LinearGradient(
      colors: [Colors.white, hueColor],
    ).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = horizontal);

    // Transparent to black (vertical)
    final vertical = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Colors.transparent, Colors.black],
    ).createShader(rect);
    canvas.drawRect(rect, Paint()..shader = vertical);
  }

  @override
  bool shouldRepaint(_SVPainter old) => old.hue != hue;
}

/// Paints the hue rainbow bar.
class _HuePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);
    final colors = List.generate(7, (i) {
      return HSVColor.fromAHSV(1, i * 60.0, 1, 1).toColor();
    });
    final gradient = LinearGradient(colors: colors).createShader(rect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(4)),
      Paint()..shader = gradient,
    );
  }

  @override
  bool shouldRepaint(_HuePainter old) => false;
}

/// A single legend tile that supports drag-to-reorder and inline label editing.
/// One legend row: drag handle, dot, label, delete. Reorders like the
/// tracker list: drag the handle (a copy of the row follows the finger),
/// the row under it highlights, the dragged row greys out. Tapping the dot
/// + label opens the legend's editor (label + color).
class _DraggableLegendTile extends StatelessWidget {
  final int index;
  final dynamic legend;

  /// TOP, BOTTOM or APART (a scale); null otherwise.
  final String? marker;
  final bool isDragging;
  final Color Function(String) parseHex;
  final VoidCallback onDragStarted;
  final VoidCallback onDragEnd;
  final void Function(int fromIndex) onAccept;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  /// « Delete Great »: what VoiceOver reads on ×.
  final String deleteLabel;

  const _DraggableLegendTile({
    required this.index,
    required this.legend,
    this.marker,
    required this.isDragging,
    required this.parseHex,
    required this.onDragStarted,
    required this.onDragEnd,
    required this.onAccept,
    required this.onTap,
    required this.onDelete,
    required this.deleteLabel,
  });

  /// Three hit zones: the handle (drag at once), the dot + label (tap =
  /// open the editor), the cross (delete). Each zone carries its own
  /// padding, so a touch near the handle or the cross never opens the editor.
  ///
  /// [static] renders a plain copy (no Draggable inside): the drag feedback,
  /// sized to [width] so it looks like the row it came from.
  Widget _buildContent(
    BuildContext context, {
    bool static = false,
    double? width,
  }) {
    final ghost = isDragging && !static;
    // A painted (transparent) box: the whole rectangle is the hit zone,
    // not just the icon — a bare Padding would ignore touches around it.
    final handleBox = Container(
      color: Colors.transparent,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Icon(Icons.drag_handle, size: 20, color: AppColors.textMuted),
    );
    return Container(
      key: const Key('legend.row'),
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: ghost ? AppColors.dotEmpty : AppColors.inputBg,
        border: Border.all(
          color: ghost ? AppColors.dotBorder : AppColors.inputBorder,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Opacity(
        opacity: ghost ? 0.3 : 1.0,
        child: Row(
          children: [
            // The handle drags at once; it stays mounted while its row is
            // the ghost (swapping it out mid-drag would never end the drag).
            if (static)
              handleBox
            else
              Draggable<int>(
                data: index,
                onDragStarted: onDragStarted,
                onDragEnd: (_) => onDragEnd(),
                feedback: DragFeedback(
                  width: width ?? 300,
                  radius: 6,
                  child: _buildContent(context, static: true),
                ),
                childWhenDragging: handleBox,
                child: handleBox,
              ),
            // One line: the dot, the name and, in a scale, its tag; tap: the
            // colour's window, where it is put in or out of the scale.
            // ✎ and × on the name's axis (Charles, 2026-12-10).
            Expanded(
              child: Semantics(
                button: true,
                child: PressScale(
                  behavior: HitTestBehavior.opaque,
                  onTap: ghost ? null : onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 0, 8),
                    child: Row(
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: parseHex(legend.color),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: MarqueeText(
                            text: legend.label,
                            style: AppFonts.dot(
                              fontSize: 13,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                        // A scale: TOP, BOTTOM or APART, a tag on the name.
                        if (marker != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.accent),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(marker!, style: AppFonts.pixel(fontSize: 8, color: AppColors.accent)),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // ✎ opens the editor too (the name's line says it to a screen
            // reader already).
            ExcludeSemantics(
              child: PressScale(
                behavior: HitTestBehavior.opaque,
                onTap: ghost ? null : onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 14, 4, 14),
                  child: Icon(Icons.edit, size: 12, color: AppColors.accent),
                ),
              ),
            ),
            Semantics(
              button: true,
              label: deleteLabel,
              excludeSemantics: true,
              onTap: ghost ? null : onDelete,
              child: PressScale(
                behavior: HitTestBehavior.opaque,
                onTap: ghost ? null : onDelete,
                child: Padding(
                  padding: const EdgeInsets.all(14), // 44 × 44
                  child: Icon(
                    Icons.close,
                    size: 16,
                    color: AppColors.btnResetText,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => DragTarget<int>(
        onWillAcceptWithDetails: (details) {
          final accepts = details.data != index;
          if (accepts) context.read<AudioService?>()?.play(SoundCue.dragHover);
          return accepts;
        },
        onAcceptWithDetails: (details) => onAccept(details.data),
        builder: (context, candidateData, rejectedData) {
          final isOver = candidateData.isNotEmpty;
          return Stack(
            children: [
              _buildContent(context, width: constraints.maxWidth),
              // Drop highlight over the row under the finger (same as the
              // tracker list), inside the row's bottom margin.
              if (isOver)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  bottom: 4,
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: AppColors.accent.withValues(alpha: 0.5),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _DashedHLinePainter extends CustomPainter {
  final Color color;
  _DashedHLinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 0.5;
    double x = 0;
    const dash = 4.0;
    const gap = 3.0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, 0),
        Offset((x + dash).clamp(0, size.width), 0),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_DashedHLinePainter old) => old.color != color;
}
