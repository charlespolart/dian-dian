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
import '../providers/pages_provider.dart';
import 'tip_host.dart';
import 'tip_overlay.dart';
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
                      // The legend tip's gesture, by the day's way (review of 2026-12-10).
                      Provider.of<TipJournal?>(context, listen: false)?.note(Usage.legendEditor);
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
  /// The day's own year: the arrows cross 31 December (chantier 7).
  late int _year;
  final _commentController = TextEditingController();
  String? _selectedColor;
  String? _selectedLegendId;
  bool _hasCell = false;
  bool _editingComment = false;

  // The tips (chantier 8): tip 4 and the date's gesture live in this window.
  final _commentKey = GlobalKey();
  final _rowsKey = GlobalKey();
  final _footerKey = GlobalKey();
  final _okKey = GlobalKey();
  final _dateKey = GlobalKey();
  final _tipsArrived = ValueNotifier(false);
  Animation<double>? _entrance;

  void _entranceDone(AnimationStatus s) {
    if (s == AnimationStatus.completed) _tipsArrived.value = true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entrance != null) return;
    // Arrived once the window's entrance is over (tip 4 comes at once then).
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      _tipsArrived.value = true;
    } else {
      _entrance = animation..addStatusListener(_entranceDone);
    }
  }

  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  TipFacts _tipFacts() {
    final journal = Provider.of<TipJournal?>(context, listen: false);
    return TipFacts(
      screen: TipScreen.dayWindow,
      cellsTotal: journal?.cellsTotal ?? 0,
      hasComment: journal?.hasComment ?? false,
      trackers: context.read<PagesProvider>().pages.length,
    );
  }

  TipTarget? _tipTarget(TipId id) {
    final lang = context.read<LanguageProvider>();
    switch (id) {
      case TipId.comment:
        final field = _rectOf(_commentKey);
        if (field == null) return null;
        final footer = _rectOf(_footerKey);
        final rows = _rectOf(_rowsKey);
        final date = _rectOf(_dateKey);
        // A new day: the colours come first. The bubble goes under the
        // buttons, never over the colours; no room there (a small phone):
        // not now — the tip waits for another opening (final review, I2).
        if (rows != null && footer != null) {
          final media = MediaQuery.of(context);
          final below = media.size.height - media.padding.bottom - 8 - footer.bottom;
          if (below < 150) return null;
        }
        return TipTarget(
          avoid: [?rows, ?date],
          rects: [field],
          radius: 6,
          side: AxisDirection.down,
          sentence: lang.t('tip.comment'),
          // The colour rows are this window's first step, OK its last: never
          // « elsewhere » (Cancel, the date, the barrier are).
          neutral: [?rows, ?_rectOf(_okKey)],
          placeAround: [field, ?footer],
        );
      case TipId.dateSwipe:
        final date = _rectOf(_dateKey);
        if (date == null) return null;
        return TipTarget(
          rects: [date],
          radius: 6,
          side: AxisDirection.down,
          sentence: lang.t('tip.dateSwipe'),
          finger: TipFinger.swipe(from: date.centerRight - const Offset(30, 0), to: date.centerLeft + const Offset(30, 0)),
        );
      default:
        return null;
    }
  }

  /// The day as this window last read it: a change made elsewhere (the
  /// widget, another phone) is followed, never under someone at work in it
  /// (a comment being typed, an empty day with a colour picked or a word
  /// typed), nor once this window writes and leaves.
  late final CellsProvider _cells;
  String? _shownColor;
  String _shownComment = '';
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _month = widget.month;
    _day = widget.day;
    _year = widget.year;
    _cells = context.read<CellsProvider>()..addListener(_cellsChanged);
    _loadCellData();
  }

  void _cellsChanged() {
    if (!mounted || _leaving || _editingComment) return;
    if (!_hasCell && (_selectedLegendId != null || _commentController.text.isNotEmpty)) return;
    final cell = _cells.getCell(_month, _day, year: _year);
    if (cell?.color == _shownColor && (cell?.comment ?? '') == _shownComment) return;
    setState(_loadCellData);
  }

  void _loadCellData() {
    final cell = _cells.getCell(_month, _day, year: _year);
    _shownColor = cell?.color;
    _shownComment = cell?.comment ?? '';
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

  /// The next or previous real day: no 31 February, and past 31 December
  /// into the next year (chantier 7).
  void _navigateDay(int delta) {
    final next = stepDay(_year, _month, _day, delta);
    context.read<AudioService?>()?.play(delta > 0 ? SoundCue.stepNext : SoundCue.stepPrev);
    setState(() {
      _year = next.year;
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
    _cells.removeListener(_cellsChanged);
    _commentController.dispose();
    _entrance?.removeStatusListener(_entranceDone);
    _tipsArrived.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.read<LanguageProvider>();
    final legends = context.watch<LegendsProvider>().legends;

    return TipHost(
      ids: const {TipId.comment, TipId.dateSwipe},
      immediate: true,
      arrived: _tipsArrived,
      facts: _tipFacts,
      target: _tipTarget,
      child: AppDialog(
      // Buttons stay put under the body (never scroll away or get cut).
      footer: KeyedSubtree(key: _footerKey, child: _hasCell ? _buildViewFooter(lang) : _buildEditFooter(lang)),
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
    ),
    );
  }

  Widget _buildDateNav() {
    return SwipeNav(
      key: _dateKey,
      arrowSize: 16,
      arrowColor: AppColors.accent,
      onSwiped: () => Provider.of<TipJournal?>(context, listen: false)?.note(Usage.dateSwipe),
      onPrev: () => _navigateDay(-1),
      onNext: () => _navigateDay(1),
      center: Text(
        LanguageProvider.formatDayWithYear(context.read<LanguageProvider>().lang, DateTime(_year, _month, _day)),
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
            key: _commentKey,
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
              key: _commentKey,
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
              key: _commentKey,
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
              // The day as it is now: its comment, and its colour if it
              // changed elsewhere while they typed.
              setState(() {
                _editingComment = false;
                _loadCellData();
              });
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
            key: _okKey,
            onTap: () async {
              final cells = context.read<CellsProvider>();
              final tips = Provider.of<TipJournal?>(context, listen: false);
              final before = cells.getCell(_month, _day, year: _year)?.comment ?? '';
              final newComment = _commentController.text.trim();
              await cells.setCell(
                _month, _day, _selectedColor!,
                comment: newComment.isNotEmpty ? newComment : null,
                year: _year,
              );
              // A comment written (not the colour again: no fill.grid here).
              if (newComment.isNotEmpty && newComment != before) tips?.note(Usage.commentAdd);
              if (!mounted) return;
              setState(() {
                _editingComment = false;
                _loadCellData(); // its own write: what it shows now
              });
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
            _leaving = true;
            await cells.deleteCell(_month, _day, year: _year);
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
          key: _okKey,
          onTap: !canSave
              ? null
              : () async {
                  final cells = context.read<CellsProvider>();
                  final tips = Provider.of<TipJournal?>(context, listen: false);
                  final navigator = Navigator.of(context);
                  final comment = _commentController.text.trim();
                  _leaving = true;
                  await cells.setCell(
                    _month,
                    _day,
                    _selectedColor!,
                    comment: comment.isNotEmpty ? comment : null,
                    year: _year,
                  );
                  if (widget.fromDay) tips?.note(Usage.fillGrid);
                  if (comment.isNotEmpty) tips?.note(Usage.commentAdd);
                  // Tip 4 just succeeded here: the window waits for its success (M2).
                  final s = tips?.showing;
                  if (s != null && s.id == TipId.comment && s.success) {
                    FocusManager.instance.primaryFocus?.unfocus();
                    await tips!.whenSettled(const Duration(seconds: 3));
                  }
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
          key: _rowsKey,
          mainAxisSize: MainAxisSize.min,
          children: legends.map((legend) {
            return _buildLegendRow(legend);
          }).toList(),
        ),

        const SizedBox(height: 16),

        // Comment field
        TextField(
          key: _commentKey,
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
