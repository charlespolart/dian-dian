import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/audio_service.dart';
import '../models/legend_model.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../theme/app_theme.dart';
import 'app_dialog.dart';
import 'legend_editor_dialog.dart';
import 'swipe_nav.dart';
import 'press_scale.dart';
import 'utf16_length_limit.dart';
import 'grid_geometry.dart';
import '../data/tips.dart';
import '../services/tip_journal.dart';
import '../data/legend_colors.dart';

class CellEditorDialog extends StatefulWidget {
  final int month;
  final int day;
  final int year;

  /// Opened by touching this day on a grid: a colour set here is the
  /// tips' `fill.grid` (chantier 8); from Aujourd'hui or a reminder, not.
  final bool fromDay;

  const CellEditorDialog({
    super.key,
    required this.month,
    required this.day,
    required this.year,
    this.fromDay = false,
  });

  static Future<void> show(
    BuildContext context, {
    required int month,
    required int day,
    required int year,
    Offset? origin,
    bool fromDay = false,
  }) {
    final legends = context.read<LegendsProvider>().legends;
    if (legends.isEmpty) {
      final lang = context.read<LanguageProvider>();
      final pageId = context.read<CellsProvider>().currentPageId;
      return showAppDialog(
        context: context,
        origin: origin,
        builder: (ctx) => AppDialog(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  lang.t('tracker.addLegendsHint'),
                  style: AppFonts.dot(fontSize: 14, color: AppColors.text),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                PressScale(
                  onTap: () {
                    Navigator.of(ctx).pop();
                    if (pageId != null) {
                      LegendEditorDialog.show(context, pageId: pageId);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.btnAdd,
                      border: Border.all(color: AppColors.btnAddBorder),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      lang.t('tracker.editLegends'),
                      style: AppFonts.pixel(fontSize: 12, color: AppColors.btnAddText),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return showAppDialog(
      context: context,
      origin: origin,
      builder: (_) => CellEditorDialog(month: month, day: day, year: year, fromDay: fromDay),
    );
  }

  @override
  State<CellEditorDialog> createState() => _CellEditorDialogState();
}

class _CellEditorDialogState extends State<CellEditorDialog> {
  late int _month;
  late int _day;
  final _commentController = TextEditingController();
  String? _selectedColor;
  String? _selectedLegendId;
  bool _hasCell = false;
  bool _editingComment = false;

  static const List<String> _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  void initState() {
    super.initState();
    _month = widget.month;
    _day = widget.day;
    _loadCellData();
  }

  void _loadCellData() {
    final cells = context.read<CellsProvider>();
    final cell = cells.getCell(_month, _day);
    if (cell != null) {
      _selectedColor = cell.color;
      _selectedLegendId = null;
      _commentController.text = cell.comment ?? '';
      _hasCell = true;
      _editingComment = false;
    } else {
      _selectedColor = null;
      _selectedLegendId = null;
      _commentController.text = '';
      _hasCell = false;
      _editingComment = false;
    }
  }

  /// The next or previous real day of the year; nothing at 1 January and
  /// 31 December (no 31 February, no wrap to the same year's other end).
  void _navigateDay(int delta) {
    final next = stepDay(widget.year, _month, _day, delta);
    if (next == null) return;
    context.read<AudioService?>()?.play(delta > 0 ? SoundCue.stepNext : SoundCue.stepPrev);
    setState(() {
      _month = next.month;
      _day = next.day;
      _loadCellData();
    });
  }

  Color _parseHex(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    return Color(int.parse('FF$cleaned', radix: 16));
  }

  /// The first legend of that colour names the day (two identical colours
  /// count as the first one's — chantier 5, as the stats count them).
  String? _legendLabelForColor(String color, List<LegendModel> legends) => legendOfColor(legends, color)?.label;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<LanguageProvider>();
    final legends = context.watch<LegendsProvider>().legends;

    return AppDialog(
      // Buttons stay put under the body (never scroll away or get cut).
      footer: _hasCell ? _buildViewFooter(lang) : _buildEditFooter(lang),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Date navigation
            _buildDateNav(),
            const SizedBox(height: 8),

            if (_hasCell)
              _buildViewMode(lang, legends)
            else
              _buildEditMode(lang, legends),
          ],
        ),
      ),
    );
  }

  Widget _buildDateNav() {
    return SwipeNav(
      arrowSize: 16,
      arrowColor: AppColors.accent,
      onPrev: () => _navigateDay(-1),
      onNext: () => _navigateDay(1),
      center: Text(
        '$_day ${_monthNames[_month - 1]} ${widget.year}',
        style: AppFonts.pixel(fontSize: 14, color: AppColors.title),
      ),
    );
  }

  /// View mode: cell exists — show color, legend label, comment (editable), delete button
  Widget _buildViewMode(LanguageProvider lang, List<LegendModel> legends) {
    final legendLabel = _legendLabelForColor(_selectedColor!, legends);
    final comment = _commentController.text;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Color + legend
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _parseHex(_selectedColor!),
              ),
            ),
            if (legendLabel != null) ...[
              const SizedBox(width: 10),
              Text(
                legendLabel,
                style: AppFonts.dot(fontSize: 14, color: AppColors.text),
              ),
            ],
          ],
        ),

        const SizedBox(height: 12),

        // Comment: view or edit
        if (_editingComment) ...[
          TextField(
            controller: _commentController,
            autofocus: true,
            maxLength: 200,
            inputFormatters: const [Utf16LengthLimit(200)], // as the server counts
            maxLines: 2,
            style: AppFonts.dot(fontSize: 13, color: AppColors.inputText),
            decoration: InputDecoration(
              hintText: '${lang.t('common.comment')}...',
              hintStyle: AppFonts.dot(fontSize: 13, color: AppColors.textMuted),
              counterStyle: AppFonts.dot(fontSize: 10, color: AppColors.textMuted),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
          ),
        ] else ...[
          // Show comment block with edit icon, or small "add" button if no comment
          if (comment.isNotEmpty)
            Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.dotBorder, width: 0.5),
                  ),
                  child: Text(
                    comment,
                    style: AppFonts.dot(fontSize: 12, color: AppColors.subtitle),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 2),
                PressScale(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _editingComment = true),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(Icons.edit_outlined, size: 13, color: AppColors.textMuted),
                  ),
                ),
              ],
            )
          else
            PressScale(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _editingComment = true),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add, size: 12, color: AppColors.textMuted),
                    const SizedBox(width: 4),
                    Text(
                      lang.t('common.comment'),
                      style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
            ),

        ],
      ],
    );
  }

  /// View mode buttons: Cancel / OK while the comment is being edited,
  /// Back / Delete otherwise.
  Widget _buildViewFooter(LanguageProvider lang) {
    if (_editingComment) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          PressScale(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              // Reload original comment
              final cells = context.read<CellsProvider>();
              final cell = cells.getCell(_month, _day);
              _commentController.text = cell?.comment ?? '';
              setState(() => _editingComment = false);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Text(
                lang.t('common.cancel'),
                style: AppFonts.pixel(fontSize: 12, color: AppColors.textMuted),
              ),
            ),
          ),
          const SizedBox(width: 20),
          PressScale(
            onTap: () async {
              final cells = context.read<CellsProvider>();
              final newComment = _commentController.text.trim();
              await cells.setCell(
                _month, _day, _selectedColor!,
                comment: newComment.isNotEmpty ? newComment : null,
              );
              setState(() => _editingComment = false);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        PressScale(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(
              lang.t('settings.back'),
              style: AppFonts.pixel(fontSize: 12, color: AppColors.textMuted),
            ),
          ),
        ),
        const SizedBox(width: 20),
        PressScale(
          onTap: () async {
            final cells = context.read<CellsProvider>();
            final navigator = Navigator.of(context);
            await cells.deleteCell(_month, _day);
            navigator.pop();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.btnReset,
              border: Border.all(color: AppColors.btnResetBorder),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.delete_outline, size: 14, color: AppColors.btnResetText),
                const SizedBox(width: 6),
                Text(
                  lang.t('common.delete'),
                  style: AppFonts.pixel(fontSize: 12, color: AppColors.btnResetText),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Edit mode buttons: Cancel / OK (OK needs a legend picked).
  Widget _buildEditFooter(LanguageProvider lang) {
    final canSave = _selectedColor != null;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        PressScale(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text(
              lang.t('common.cancel'),
              style: AppFonts.pixel(fontSize: 12, color: AppColors.textMuted),
            ),
          ),
        ),
        const SizedBox(width: 20),
        PressScale(
          onTap: !canSave
              ? null
              : () async {
                  final cells = context.read<CellsProvider>();
                  final tips = Provider.of<TipJournal?>(context, listen: false);
                  final navigator = Navigator.of(context);
                  final comment = _commentController.text.trim();
                  await cells.setCell(
                    _month,
                    _day,
                    _selectedColor!,
                    comment: comment.isNotEmpty ? comment : null,
                  );
                  if (widget.fromDay) tips?.note(Usage.fillGrid);
                  if (comment.isNotEmpty) tips?.note(Usage.commentAdd);
                  navigator.pop();
                },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: canSave ? AppColors.btnAdd : AppColors.dotEmpty,
              border: Border.all(color: canSave ? AppColors.btnAddBorder : AppColors.dotBorder),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              lang.t('common.ok'),
              style: AppFonts.pixel(
                fontSize: 12,
                color: canSave ? AppColors.btnAddText : AppColors.textMuted,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Edit mode: cell is empty — select legend, add comment, confirm
  Widget _buildEditMode(LanguageProvider lang, List<LegendModel> legends) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Legend selection (the dialog grows with it; AppDialog scrolls
        // the body only once the screen is full)
        Column(
          mainAxisSize: MainAxisSize.min,
          children: legends.map((legend) {
            return _buildLegendRow(legend);
          }).toList(),
        ),

        const SizedBox(height: 16),

        // Comment field
        TextField(
          controller: _commentController,
          maxLength: 200,
          inputFormatters: const [Utf16LengthLimit(200)], // as the server counts
          maxLines: 2,
          style: AppFonts.dot(fontSize: 13, color: AppColors.inputText),
          decoration: InputDecoration(
            hintText: '${lang.t('common.comment')}...',
            hintStyle: AppFonts.dot(
              fontSize: 13,
              color: AppColors.textMuted,
            ),
            counterStyle: AppFonts.dot(
              fontSize: 10,
              color: AppColors.textMuted,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
          ),
        ),

      ],
    );
  }

  Widget _buildLegendRow(LegendModel legend) {
    final selected = _selectedLegendId == legend.id;
    return PressScale(
      onTap: () {
        setState(() {
          _selectedColor = legend.color;
          _selectedLegendId = legend.id;
        });
        context.read<AudioService?>()?.play(SoundCue.select);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.screen : Colors.transparent,
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.screenBorder,
            width: selected ? 1.5 : 0.5,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _parseHex(legend.color),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                legend.label,
                style: AppFonts.dot(fontSize: 13, color: AppColors.text),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
