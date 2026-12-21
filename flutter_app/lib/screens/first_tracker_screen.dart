import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/first_tracker_decision.dart';
import '../data/first_tracker_templates.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../providers/pages_provider.dart';
import '../services/audio_service.dart';
import '../theme/app_theme.dart';
import '../widgets/edge_scroll.dart';
import '../widgets/utf16_length_limit.dart';
import '../widgets/press_scale.dart';
import '../widgets/slide_switcher.dart';

/// First-tracker flow (1.4.0), shown instead of the page list to any account
/// the server reports with no cell at all (new or dormant).
///
/// Screen 1 picks a template (or a custom title, whose colours are made on a
/// screen of their own: Charles, 2026-12-10); the last screen creates the
/// page with its legends and sets today's cell in the account's real data. The
/// only exit that creates nothing is "Later". Finishing or skipping is
/// remembered per device and account ([isDone] / [markDone]).
class FirstTrackerScreen extends StatefulWidget {
  final String userId;
  final VoidCallback onLater;
  final void Function(String pageId, int year) onOpenTracker;

  /// Free-tier limit (999 for premium): when the account is at it, the flow
  /// may only replace an empty page, never add one that would be locked.
  final int maxTrackers;

  /// Clock, injectable in tests. Read at tap time, so a flow left open past
  /// midnight still writes the right day.
  final DateTime Function() now;

  const FirstTrackerScreen({
    super.key,
    required this.userId,
    required this.onLater,
    required this.onOpenTracker,
    required this.maxTrackers,
    this.now = DateTime.now,
  });

  static String _prefKey(String userId) => 'first_tracker_done_$userId';

  /// True once this device finished or skipped the flow for [userId].
  static Future<bool> isDone(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefKey(userId)) ?? false;
  }

  static Future<void> markDone(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey(userId), true);
  }

  @override
  State<FirstTrackerScreen> createState() => _FirstTrackerScreenState();
}

enum _Step { choose, colors, today }

class _FirstTrackerScreenState extends State<FirstTrackerScreen> {
  _Step _step = _Step.choose;
  FirstTrackerTemplate? _template;
  bool _titleOpen = false;
  final _titleController = TextEditingController();
  // « And today? »: the title is renamed by tapping it — the same gesture as in
  // the tracker, which nobody guesses otherwise.
  bool _renaming = false;
  final _renameController = TextEditingController();

  /// « Autre… »: the colours made on its screen, in order (12 at most, one
  /// colour each, as in the legend window).
  final List<({String color, String label})> _own = [];
  String? _pick;
  final _nameController = TextEditingController();
  final _inputKey = GlobalKey();

  /// A faded colour was touched: one line says another answer has it.
  bool _takenTouched = false;

  /// Page + legends once the server has them; created at most once.
  CreatedPage? _created;

  /// Idempotency key for the creation, one per flow: every retry sends the
  /// same one, so the server answers with the page it already made.
  final String _clientId = _uuidV4();
  String? _todayColor;
  bool _busy = false;

  /// The step has lasted long enough to be a wait: the dot shows its
  /// spinner. A point is written on the phone in a few milliseconds, and a
  /// spinner drawn for that long was a few stray pixels over the dot at
  /// each change of answer (Charles, 2026-12-21).
  bool _slow = false;
  Timer? _slowTimer;
  static const _spinnerAfter = Duration(milliseconds: 400);
  bool _error = false;
  Future<bool> Function()? _retry;

  @override
  void initState() {
    super.initState();
    // Continue enables as soon as the custom title is not blank, and on
    // « Your colors » as soon as a name is typed (it goes with Continue).
    _titleController.addListener(() => setState(() {}));
    _nameController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _titleController.dispose();
    _renameController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  /// The tracker title: what was typed (custom template, or a rename on
  /// screen 2), else the template name.
  String _title(LanguageProvider lang) {
    final typed = _titleController.text.trim();
    return typed.isNotEmpty ? typed : _template!.title(lang);
  }

  void _choose(FirstTrackerTemplate t) {
    setState(() {
      _template = t;
      _titleController.clear();
      if (t.customTitle) {
        _titleOpen = true;
      } else {
        _step = _Step.today;
      }
    });
  }

  void _startRename(LanguageProvider lang) {
    _renameController.text = _title(lang);
    setState(() => _renaming = true);
  }

  /// Keeps the previous title when the field is left blank; patches the
  /// page when it already exists on the server.
  Future<void> _commitRename(LanguageProvider lang) async {
    if (!_renaming) return;
    final typed = _renameController.text.trim();
    final previous = _title(lang);
    setState(() => _renaming = false);
    if (typed.isEmpty || typed == previous) return;
    _titleController.text = typed;
    final created = _created;
    if (created == null) return;
    final pages = context.read<PagesProvider>();
    await pages.updatePage(created.page.id, {'title': typed});
    if (!mounted) return;
    final updated =
        pages.pages.where((p) => p.id == created.page.id).firstOrNull ?? created.page;
    setState(() => _created = CreatedPage(page: updated, legends: created.legends));
  }

  void _continueWithTitle() {
    final title = _titleController.text.trim();
    if (title.isEmpty || title.length > 35) return;
    setState(() => _step = _Step.colors);
  }

  /// The legends this flow creates: the template's, or the ones made here.
  List<({String color, String label})> _drafts(LanguageProvider lang) =>
      _template!.customTitle ? _own : _template!.legends(lang);

  bool _taken(String color) => _own.any((l) => l.color == color);

  /// The colour the next answer gets: one of each hue first, never the
  /// palest (review of 2026-12-10).
  String? get _freeColor => AppTheme.firstFreeColor(_taken);

  /// The colour picked for the next answer: the one touched while it is
  /// free, else the next free one.
  String? get _picked {
    final pick = _pick;
    return pick != null && !_taken(pick) ? pick : _freeColor;
  }

  void _pickOwn(String color) {
    context.read<AudioService?>()?.play(SoundCue.select);
    // One colour per answer: a faded one is refused, a line says why.
    setState(() {
      _takenTouched = _taken(color);
      if (!_takenTouched) _pick = color;
    });
  }

  void _addOwn() {
    final label = _nameController.text.trim();
    final color = _picked;
    if (label.isEmpty || color == null || _own.length >= _maxOwn) return;
    context.read<AudioService?>()?.play(SoundCue.legendAdd);
    setState(() {
      _own.add((color: color, label: label));
      _nameController.clear();
      _pick = _freeColor;
      _takenTouched = false;
    });
    // The field moves down by the answer just shown: keep it above the
    // keyboard for the next name (after the caret's own reveal, which would
    // stop this scroll).
    WidgetsBinding.instance.addPostFrameCallback((_) => scheduleMicrotask(() {
          final input = _inputKey.currentContext;
          if (!mounted || input == null) return;
          Scrollable.ensureVisible(input,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200));
        }));
  }

  void _removeOwn(int index) {
    // PressScale already sounds the touch.
    setState(() {
      _own.removeAt(index);
      _takenTouched = false;
    });
  }

  /// A name typed and not added goes with Continue: nothing typed is lost.
  void _continueWithColors() {
    if (_nameController.text.trim().isNotEmpty) _addOwn();
    if (_own.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _step = _Step.today);
  }

  Future<void> _later() async {
    await FirstTrackerScreen.markDone(widget.userId);
    if (mounted) widget.onLater();
  }

  /// Runs one server-facing step. On failure the inline error shows and the
  /// step is kept for Retry, so only the failed step is replayed.
  Future<void> _run(Future<bool> Function() step) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = false;
      _retry = step;
    });
    _slowTimer = Timer(_spinnerAfter, () {
      if (mounted && _busy) setState(() => _slow = true);
    });
    final bool ok;
    try {
      ok = await step();
    } finally {
      _slowTimer?.cancel();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _slow = false;
      _error = !ok;
      if (ok) _retry = null;
    });
  }

  /// The page this flow would create, if it already exists: same title and
  /// exactly the legends it would make ([_drafts]). Happens when the copy
  /// already holds it — another device ran the flow, or an earlier run of
  /// this one — : adopt it rather than create a twin.
  CreatedPage? _adoptable(
    LanguageProvider lang,
    PagesProvider pages,
    LegendsProvider legends,
  ) {
    final title = _title(lang);
    final drafts = _drafts(lang);
    for (final page in pages.pages) {
      if (page.title != title) continue;
      final existing = legends.legendsFor(page.id);
      if (existing.length != drafts.length) continue;
      var same = true;
      for (var i = 0; i < drafts.length; i++) {
        if (existing[i].color != drafts[i].color ||
            existing[i].label != drafts[i].label) {
          same = false;
          break;
        }
      }
      if (same) return CreatedPage(page: page, legends: existing);
    }
    return null;
  }

  /// Creates the page with its legends, once. Later calls return the cached
  /// result, so a retry after a failed cell never creates a second page.
  Future<CreatedPage?> _ensureCreated() async {
    final existing = _created;
    if (existing != null) return existing;
    final lang = context.read<LanguageProvider>();
    final pages = context.read<PagesProvider>();
    final legends = context.read<LegendsProvider>();
    final created =
        _adoptable(lang, pages, legends) ??
        await pages.createFirstTracker(
          title: _title(lang),
          legends: _drafts(lang),
          settings: _template!.settings,
          replaces: replaceablePageId(pages.pages, legends.legendsFor),
          fallbackWithoutReplaces: pages.pages.length < widget.maxTrackers,
          clientId: _clientId,
        );
    if (created == null || !mounted) return created;
    // Point the store at the new page, as the page list would have. A
    // tracker found again by its id comes without legends: it keeps its own.
    if (created.legends.isNotEmpty) legends.setLegends(created.page.id, created.legends);
    legends.setPageId(created.page.id);
    context.read<CellsProvider>().setContext(
      pageId: created.page.id,
      year: widget.now().year,
    );
    _created = created;
    return created;
  }

  Future<void> _pickColor(String color) => _run(() async {
    // No await once the tracker exists: the fill then sounds in the tap's own
    // turn, and the button's tic yields to it — one await later it had
    // already played, tic and fill together.
    final created = _created ?? await _ensureCreated();
    if (created == null || !mounted) return false;
    final today = widget.now();
    final cells = context.read<CellsProvider>();
    cells.setContext(pageId: created.page.id, year: today.year);
    // Written on the phone at once, offline too; the server gets it with the queue.
    await cells.setCell(today.month, today.day, color);
    _todayColor = color;
    await FirstTrackerScreen.markDone(widget.userId);
    return true;
  });

  Future<void> _notToday() => _run(() async {
    final created = await _ensureCreated();
    if (created == null) return false;
    await FirstTrackerScreen.markDone(widget.userId);
    if (mounted) widget.onOpenTracker(created.page.id, widget.now().year);
    return true;
  });

  void _open() {
    final created = _created;
    if (created != null) {
      widget.onOpenTracker(created.page.id, widget.now().year);
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false, // the scroll runs to the edge (edgeScrollPadding)
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _ShellButton(
                  label: lang.t('firstTracker.later'),
                  onTap: _later,
                ),
              ),
            ),
            // Centered when it fits, scrollable when it does not (keyboard
            // open on "Other…", Larger Text).
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final padding = edgeScrollPadding(context, const EdgeInsets.fromLTRB(24, 0, 24, 24));
                  return SingleChildScrollView(
                  padding: padding,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight - padding.bottom),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: SlideSwitcher(
                          direction: 1,
                          child: KeyedSubtree(
                            key: ValueKey(_step),
                            child: switch (_step) {
                              _Step.choose => _buildChoose(lang),
                              _Step.colors => _buildColors(lang),
                              _Step.today => _buildToday(lang),
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChoose(LanguageProvider lang) {
    final columns = MediaQuery.of(context).size.width >= 600 ? 3 : 2;
    return _Card(
      children: [
        Text(
          lang.t('firstTracker.title'),
          style: AppFonts.pixel(fontSize: 18, color: AppColors.title),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          lang.t('firstTracker.subtitle'),
          style: AppFonts.dot(fontSize: 14, color: AppColors.textMuted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.5,
          children: [
            for (final t in firstTrackerTemplates)
              _Tile(
                label: t.title(lang),
                colors: t.colors,
                placeholder: t.customTitle,
                plusLabel: '+ ${lang.t('firstTracker.titleField')}',
                selected: _titleOpen && identical(t, _template),
                onTap: () => _choose(t),
              ),
          ],
        ),
        if (_titleOpen) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _titleController,
            autofocus: true,
            // Server limit, counted the server's way (UTF-16 units).
            inputFormatters: const [Utf16LengthLimit(35)],
            style: AppFonts.dot(fontSize: 14, color: AppColors.inputText),
            decoration: InputDecoration(
              hintText: lang.t('firstTracker.titleField'),
              counterText: '',
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              isDense: true,
            ),
            onSubmitted: (_) => _continueWithTitle(),
          ),
          const SizedBox(height: 12),
          _PrimaryButton(
            label: lang.t('firstTracker.continue'),
            enabled: _titleController.text.trim().isNotEmpty,
            onTap: _continueWithTitle,
          ),
        ],
      ],
    );
  }

  /// « Autre… »: its colours, one per answer, made here (Charles,
  /// 2026-12-10) — the palette, a name, « + Ajouter », and the ones made.
  Widget _buildColors(LanguageProvider lang) {
    final pick = _picked;
    final full = _own.length >= _maxOwn;
    var n = 0;
    return _Card(
      children: [
        Text(
          _title(lang),
          style: AppFonts.pixel(fontSize: 16, color: AppColors.title),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          lang.t('firstTracker.colors'),
          style: AppFonts.pixel(fontSize: 14, color: AppColors.text),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          // At twelve, the palette and the field are gone: the line says why.
          lang.t(full ? 'firstTracker.colorsMax' : 'legend.firstHint'),
          style: AppFonts.dot(fontSize: 12, color: AppColors.textMuted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        for (var i = 0; i < _own.length; i++)
          _OwnColor(
            key: ValueKey('own.$i.${_own[i].color}'),
            color: _own[i].color,
            label: _own[i].label,
            removeKey: Key('firstTracker.remove.$i'),
            removeLabel: '${lang.t('common.delete')} ${_own[i].label}',
            onRemove: () => _removeOwn(i),
          ),
        if (_own.isNotEmpty) const SizedBox(height: 8),
        if (!full) ...[
          for (final row in AppTheme.defaultPalette)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final c in row)
                    _PaletteDot(
                      key: Key('firstTracker.palette.$c'),
                      color: c,
                      label: lang.t('legend.colorN').replaceAll('{n}', '${++n}'),
                      selected: c == pick,
                      taken: _taken(c),
                      onTap: () => _pickOwn(c),
                    ),
                ],
              ),
            ),
          if (_takenTouched) ...[
            const SizedBox(height: 4),
            Text(
              lang.t('firstTracker.colorTaken'),
              style: AppFonts.dot(fontSize: 11, color: AppColors.btnResetText),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 12),
          IntrinsicHeight(
            key: _inputKey,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('firstTracker.colorName'),
                    controller: _nameController,
                    inputFormatters: const [Utf16LengthLimit(30)],
                    style: AppFonts.dot(fontSize: 14, color: AppColors.inputText),
                    decoration: InputDecoration(
                      hintText: lang.t('tracker.legendPlaceholder'),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      isDense: true,
                    ),
                    // ✓ adds the answer and keeps the keyboard for the next
                    // name; on an empty field it closes it.
                    onEditingComplete: () {
                      if (_nameController.text.trim().isEmpty) FocusManager.instance.primaryFocus?.unfocus();
                    },
                    onSubmitted: (_) => _addOwn(),
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  child: PressScale(
                    onTap: _addOwn,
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
                        style: AppFonts.pixel(fontSize: 12, color: AppColors.btnAddText),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        _PrimaryButton(
          label: lang.t('firstTracker.continue'),
          enabled: _own.isNotEmpty || _nameController.text.trim().isNotEmpty,
          onTap: _continueWithColors,
        ),
      ],
    );
  }

  Widget _buildToday(LanguageProvider lang) {
    final today = widget.now();
    final legends = _drafts(lang);
    return _Card(
      children: [
        if (_renaming)
          TextField(
            key: const Key('firstTracker.title'),
            controller: _renameController,
            autofocus: true,
            textAlign: TextAlign.center,
            inputFormatters: const [Utf16LengthLimit(35)],
            style: AppFonts.pixel(fontSize: 16, color: AppColors.title),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onSubmitted: (_) => _commitRename(lang),
            onTapOutside: (_) => _commitRename(lang),
          )
        else
          Semantics(
            button: true,
            child: PressScale(
              behavior: HitTestBehavior.opaque,
              onTap: _busy ? null : () => _startRename(lang),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      _title(lang),
                      style: AppFonts.pixel(fontSize: 16, color: AppColors.title),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.edit, size: 12, color: AppColors.accent),
                ],
              ),
            ),
          ),
        const SizedBox(height: 4),
        Text(
          lang.t('firstTracker.renameHint'),
          style: AppFonts.dot(fontSize: 11, color: AppColors.textMuted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          lang.longDate(today),
          style: AppFonts.dot(fontSize: 14, color: AppColors.textMuted),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Text(
          lang.t('firstTracker.today'),
          style: AppFonts.pixel(fontSize: 14, color: AppColors.text),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        Center(
          child: _BigDot(color: _todayColor, busy: _slow),
        ),
        const SizedBox(height: 20),
        for (final l in legends)
          _LegendButton(
            color: l.color,
            label: l.label,
            selected: _todayColor == l.color,
            enabled: !_busy,
            onTap: () => _pickColor(l.color),
          ),
        if (_error) ...[
          const SizedBox(height: 4),
          Text(
            lang.t('firstTracker.error'),
            style: AppFonts.dot(fontSize: 13, color: AppColors.btnResetText),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Center(
            child: _ShellButton(
              label: lang.t('firstTracker.retry'),
              onTap: () {
                final retry = _retry;
                if (retry != null) _run(retry);
              },
            ),
          ),
        ],
        const SizedBox(height: 16),
        // « Not today » is a button without fill, the size of « Open my
        // tracker » that replaces it: choosing a colour moves nothing on the
        // card (Charles, 2026-12-10).
        if (_todayColor != null)
          _PrimaryButton(
            label: lang.t('firstTracker.open'),
            enabled: !_busy,
            onTap: _open,
          )
        else
          _PrimaryButton(
            label: lang.t('firstTracker.notToday'),
            plain: true,
            enabled: !_busy,
            onTap: _notToday,
          ),
      ],
    );
  }
}

/// A random v4 uuid (no package needed).
String _uuidV4() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

Color _hex(String hex) =>
    Color(int.parse('FF${hex.replaceFirst('#', '')}', radix: 16));

/// The shell card used by every screen of the flow.
class _Card extends StatelessWidget {
  final List<Widget> children;
  const _Card({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.shell,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.shellBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Small bordered button in the shell colors ("Later", "Retry").
class _ShellButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _ShellButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: PressScale(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.shell,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppColors.shellBorder),
          ),
          child: Text(
            label,
            style: AppFonts.pixel(fontSize: 12, color: AppColors.accent),
          ),
        ),
      ),
    );
  }
}

/// Full-width accent button ("Continue", "Open my tracker").
class _PrimaryButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  /// No fill, no border, muted words — the same size as the filled one.
  final bool plain;
  const _PrimaryButton({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.plain = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: PressScale(
          onTap: enabled ? onTap : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: plain ? Colors.transparent : AppColors.btnAdd,
              border: Border.all(color: plain ? Colors.transparent : AppColors.btnAddBorder),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              label,
              style: AppFonts.pixel(fontSize: 12, color: plain ? AppColors.textMuted : AppColors.btnAddText),
            ),
          ),
        ),
      ),
    );
  }
}

/// Template tile: name + its legend dots; « Other… » has none, « + Title »
/// instead (its colours are made on « Your colors »).
class _Tile extends StatelessWidget {
  final String label;
  final List<String> colors;
  final bool placeholder;
  final String plusLabel;
  final bool selected;
  final VoidCallback onTap;

  const _Tile({
    required this.label,
    required this.colors,
    required this.placeholder,
    required this.plusLabel,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: PressScale(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.inputBg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? AppColors.accent : AppColors.inputBorder,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: AppFonts.pixel(fontSize: 11, color: AppColors.title),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (colors.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final c in colors)
                      Container(
                        width: 12,
                        height: 12,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(shape: BoxShape.circle, color: _hex(c)),
                      ),
                  ],
                ),
              ],
              if (placeholder) ...[
                const SizedBox(height: 6),
                Text(
                  plusLabel,
                  style: AppFonts.dot(fontSize: 11, color: AppColors.accent),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// As many answers as the legend window takes.
const _maxOwn = 12;

/// A colour of the palette on « Your colors »: the accent ring when picked,
/// faded when an answer has it (as in the legend window).
class _PaletteDot extends StatelessWidget {
  final String color;

  /// « Color 7 »: what VoiceOver reads, with its state.
  final String label;
  final bool selected;
  final bool taken;
  final VoidCallback onTap;

  const _PaletteDot({super.key, required this.color, required this.label, required this.selected, required this.taken, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      selected: selected,
      enabled: !taken,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
      // The whole box takes the touch, not only the circle.
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 1),
        padding: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.shell,
          border: Border.all(color: selected ? AppColors.accent : Colors.transparent, width: 2),
        ),
        child: Opacity(
          opacity: taken ? 0.3 : 1,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _hex(color),
              border: Border.all(color: AppColors.dotBorder, width: 0.5),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// An answer made on « Your colors »: its dot, its name, × to take it back.
class _OwnColor extends StatelessWidget {
  final String color;
  final String label;
  final Key removeKey;

  /// « Delete Enough »: what VoiceOver reads on ×.
  final String removeLabel;
  final VoidCallback onRemove;

  const _OwnColor({super.key, required this.color, required this.label, required this.removeKey, required this.removeLabel, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(
          color: AppColors.inputBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.inputBorder),
        ),
        child: Row(
          children: [
            Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: _hex(color))),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: AppFonts.dot(fontSize: 14, color: AppColors.text))),
            Semantics(
              button: true,
              label: removeLabel,
              excludeSemantics: true,
              onTap: onRemove,
              child: PressScale(
                key: removeKey,
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: Padding(
                  padding: const EdgeInsets.all(14), // 44 × 44
                  child: Icon(Icons.close, size: 16, color: AppColors.textMuted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Today's dot: empty, or colored with the grid's "today" ring.
class _BigDot extends StatelessWidget {
  final String? color;
  final bool busy;
  const _BigDot({required this.color, required this.busy});

  @override
  Widget build(BuildContext context) {
    final c = color;
    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c != null ? _hex(c) : AppColors.dotEmpty,
              border: c == null ? Border.all(color: AppColors.dotBorder) : null,
            ),
          ),
          if (c != null)
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.accent, width: 2),
              ),
            ),
          if (busy)
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: AppColors.accent,
              ),
            ),
        ],
      ),
    );
  }
}

/// One legend as a button: dot + label, highlighted when it is today's color.
class _LegendButton extends StatelessWidget {
  final String color;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _LegendButton({
    required this.color,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        enabled: enabled,
        child: PressScale(
          onTap: enabled ? onTap : null,
          child: Container(
            // The chosen answer's border is half a point thicker: its padding
            // gives that half point back, so nothing below moves.
            padding: EdgeInsets.symmetric(horizontal: selected ? 11.5 : 12, vertical: selected ? 9.5 : 10),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.accent.withValues(alpha: 0.12)
                  : AppColors.inputBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? AppColors.accent : AppColors.inputBorder,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _hex(color),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: AppFonts.dot(fontSize: 14, color: AppColors.text),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
