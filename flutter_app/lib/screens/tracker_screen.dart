import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/page_model.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../providers/pages_provider.dart';
import '../providers/premium_provider.dart';
import '../services/audio_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../widgets/cell_editor_dialog.dart';
import 'stats_screen.dart';
import '../data/stats.dart';
import '../data/stats_cards.dart';
import '../models/cell_change.dart';
import '../data/stats_phrases.dart';
import '../widgets/export_image_builder.dart';
import '../widgets/marquee_text.dart';
import '../widgets/dashed_border.dart';
import '../widgets/legend_editor_dialog.dart';
import '../widgets/paywall_dialog.dart';
import '../widgets/message_dialog.dart';
import '../widgets/slide_switcher.dart';
import '../widgets/morph_anchors.dart';
import '../widgets/ad_banner.dart';
import '../widgets/swipe_nav.dart';
import '../widgets/tracker_grid.dart';
import '../widgets/press_scale.dart';
import '../widgets/utf16_length_limit.dart';
import '../widgets/tracker_settings_sheet.dart';
import '../data/legend_colors.dart';
import '../data/rhythm.dart';
import '../data/tips.dart';
import '../services/tip_journal.dart';
import '../widgets/grid_geometry.dart';
import '../widgets/tip_host.dart';
import '../widgets/tip_overlay.dart';
import '../models/tracker_settings.dart';
import '../data/zoom.dart';
import '../models/legend_model.dart';
import '../models/year_cells.dart';
import '../widgets/day_lists.dart';
import '../widgets/zoom_stage.dart';

/// How the tracker arrives: by the open morph — its chrome (labels, sidebar,
/// bar) then reveals itself once the stage hands over — or any other way,
/// whole at once.
enum TrackerEntrance { morph, none }

class TrackerScreen extends StatefulWidget {
  /// A brush is selected in the tracker on screen: the shell offers no
  /// Premium pop-up in the middle of a catch-up (chantier 6).
  static final brushing = ValueNotifier<bool>(false);

  /// Whether a global point lands on the tracker's folded bar (chantier 7):
  /// the edge's way back leaves it to the bar, which unfolds from there.
  /// Set by the screen on screen, cleared by it alone.
  static bool Function(Offset global)? foldedBarHit;

  final String pageId;
  final int initialYear;
  final VoidCallback onBack;
  final VoidCallback onOpenSettings;
  final ValueChanged<int>? onYearChanged;
  /// The key the card → tracker morph measures the book shell with.
  final MorphAnchors? anchors;
  /// Read once, when the screen mounts.
  final TrackerEntrance entrance;

  const TrackerScreen({
    super.key,
    required this.pageId,
    required this.initialYear,
    required this.onBack,
    required this.onOpenSettings,
    this.onYearChanged,
    this.anchors,
    this.entrance = TrackerEntrance.none,
    this.now = DateTime.now,
    this.openToday = 0,
    this.startOnMonth = false,
    this.openPeriodTap = 0,
    this.openPeriod,
    this.highlight,
  });

  /// Opened on this month's Month view, not the year (the notebook's
  /// « Montrer » of tips 6 and 7). Read once, when the screen mounts.
  final bool startOnMonth;

  /// Opened from a tapped reminder (chantier 4): today's day editor opens at
  /// once — the reminder asked for one colour. A count of the taps, 0 for
  /// none: each new one opens it, also on the tracker already open the
  /// next day; a mere rebuild never does.
  final int openToday;

  /// Opened from a home-screen widget (chantier 12): [openPeriod], this
  /// month or this year, shown — also on the tracker already open, on
  /// another year or level. A count of the taps, 0 for none, as [openToday].
  final int openPeriodTap;
  final ZoomPeriod? openPeriod;

  /// Opened from « Mes stats » with the days a Stats page handed back
  /// (« Voir ces jours dans la grille › »): put forward at once. Read once,
  /// when the screen mounts.
  final GridHighlight? highlight;

  /// Today, for the STATS block of a tracker « seulement quand » (tests).
  final DateTime Function() now;

  @override
  State<TrackerScreen> createState() => _TrackerScreenState();
}

class _TrackerScreenState extends State<TrackerScreen> with TickerProviderStateMixin {
  /// Width the landscape title's pencil can take beside the text (gap + the
  /// largest pencil): the font fit leaves it out of the text's width.
  static const double _pencilRoom = 28;

  /// The landscape pencil grows with the title: 14 px was lost next to 36 px.
  static double _pencilSize(double fontSize) => (fontSize * 0.55).clamp(14.0, 22.0);

  static const _sidebarExpandedLandscape = 150.0;
  static const _sidebarExpandedPortrait = 90.0;
  static const _sidebarExpandedTabletPortrait = 140.0;
  static const _sidebarCollapsed = 32.0;

  bool _editingTitle = false;
  /// The bar's content laid out unfolded: [_fold] past its half.
  bool _showLegendLabels = true;
  /// The legend selected as the brush (a tap fills a day without the editor).
  String? get _selectedLegendId => _brush;
  set _selectedLegendId(String? id) {
    _brush = id;
    TrackerScreen.brushing.value = id != null;
  }

  String? _brush;
  late TextEditingController _titleController;

  /// The period shown (chantier 7): the year, a month or a week. The year
  /// shown is its year — « l'année suit ».
  late final ZoomController _zoom;
  int get _year => _zoom.period.year;

  /// The bar's width, 1 unfolded, 0 folded: every width reads it
  /// (amendment 2); [_showLegendLabels] only lays out its content.
  late final AnimationController _fold;

  /// A card's days put forward in the grid (« Voir ces jours dans la
  /// grille › », chantier 5): kept from one year to the other, gone at its ×
  /// or when the tracker is left.
  GridHighlight? _highlight;

  /// The estimate's window in the grid (chantier 5, lot 3): the gaps the
  /// person counted back on the Stats page (« Le compter »), read from the
  /// phone at the start and again on return from it; the window kept while
  /// its inputs stay the same objects.
  Set<DateTime> _counted = const {};
  ({List<Object?> inputs, Set<DateTime> days, Color? color})? _window;

  // The reveal after the open morph: one clock for the screen, three slices
  // — the grid's chrome, then the sidebar, then the bar — each a short
  // entrance (`quick`: the dots have just landed, the rest must feel part of
  // that landing, not a second act), a stagger apart, the first starting
  // where the stage hands over to the real tracker. The clock belongs to
  // the screen, so a year change (a new grid) never replays it.
  /// Landscape: the shell's left edge in this screen's coordinates, measured
  /// after layout; the ad banner's slot ends there.
  double? _shellLeft;

  late final AnimationController _reveal;

  // The tips (chantier 8): where their targets are, and the arrival's end.
  final _tipsArrived = ValueNotifier(false);

  /// Calm: the arrival over, no path nor gesture holding the zoom, the bar
  /// not folding — a tip comes, and is drawn, only then (lot 2).
  final _tipsCalm = ValueNotifier(false);
  void _updateCalm() => _tipsCalm.value = _tipsArrived.value && !_zoom.busy && !_fold.isAnimating;

  /// Entering a Month or Week view brings tips 6 and 7 at once.
  final _tipsPrompt = ValueNotifier(0);

  /// The tip drawn now: tip 5's column is lit with its bubble, not under a
  /// window nor while a finger holds it.
  final _tipDrawn = ValueNotifier<TipShowing?>(null);

  /// The stage's own context (no GlobalKey: it moves between the portrait
  /// and landscape trees).
  BuildContext? _stageContext;

  static const _tipIds = {
    TipId.otherDay,
    TipId.todayButton,
    TipId.brush,
    TipId.openMonth,
    TipId.pageSwipe,
    TipId.sidebarSwipe,
    TipId.trackerSettings,
    TipId.rename,
    TipId.backEdge,
  };
  final _todayKey = GlobalKey();
  final _wheelKey = GlobalKey();
  final _titleKey = GlobalKey();
  final _chipKeys = <String, GlobalKey>{};
  (BuildContext, TrackerGridGeometry, int)? _gridBox;
  GlobalKey _chipKey(String legendId) => _chipKeys.putIfAbsent(legendId, GlobalKey.new);
  late final Animation<double> _revealGrid;
  late final Animation<double> _revealSidebar;
  late final Animation<double> _revealBar;
  // Landscape only: the left panel comes in by steps after its back button.
  late final Animation<double> _revealYear;
  late final Animation<double> _revealStars;
  late final Animation<double> _revealActions;
  bool _revealArmed = false;

  /// From the start of the open morph to where the real tracker takes over.
  static Duration get revealDelay => AppMotion.screen * AppMotion.debugMorphSlowdown * AppMotion.morphHandover;
  /// From the start of the open morph to the end of the last group's entrance.
  static Duration get revealTotal => revealDelay + AppMotion.stagger * 5 + AppMotion.quick;

  Animation<double> _revealSlice(int group) {
    final total = revealTotal.inMicroseconds.toDouble();
    final start = revealDelay + AppMotion.stagger * group;
    return CurvedAnimation(
      parent: _reveal,
      curve: Interval(start.inMicroseconds / total, (start + AppMotion.quick).inMicroseconds / total, curve: AppMotion.enter),
    );
  }

  /// Registers [child] for the card → tracker morph when the shell owns anchors.
  Widget _anchor(String key, Widget child) {
    final anchors = widget.anchors;
    return anchors == null ? child : MorphAnchor(anchors: anchors, anchorKey: key, child: child);
  }

  /// The landscape title's anchor, with how it is set.
  Widget _anchorTitle(MorphTitleEnd end, Widget child) {
    final anchors = widget.anchors;
    return anchors == null ? child : MorphAnchor.title(anchors: anchors, end: end, child: child);
  }

  PageModel get _page {
    final pages = context.read<PagesProvider>().pages;
    return pages.firstWhere((p) => p.id == widget.pageId);
  }

  @override
  void initState() {
    super.initState();
    _highlight = widget.highlight;
    final now = widget.now();
    final start = widget.openPeriodTap != 0 && widget.openPeriod != null
        ? widget.openPeriod!
        : widget.startOnMonth
            ? ZoomPeriod.month(now.year, now.month)
            : ZoomPeriod.year(widget.initialYear);
    _zoom = ZoomController(start, pageId: widget.pageId, now: widget.now)
      ..onChanged = _onZoom
      ..onHalf = _onHalf;
    _fold = AnimationController(vsync: this, value: 1)
      ..addListener(_onFold)
      ..addListener(_updateCalm)
      ..addStatusListener((_) => _updateCalm());
    _zoom.addListener(_updateCalm);
    _tipsArrived.addListener(_updateCalm);
    _barFade = _FoldFade(_fold);
    TrackerScreen.foldedBarHit = _barHit;
    final pages = context.read<PagesProvider>().pages;
    final page = pages.firstWhere((p) => p.id == widget.pageId);
    _titleController = TextEditingController(text: page.title);
    _reveal = AnimationController(vsync: this, duration: revealTotal)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _tipsArrived.value = true;
      });
    _revealGrid = _revealSlice(0);
    _revealSidebar = _revealSlice(1);
    _revealBar = _revealSlice(2);
    _revealYear = _revealSlice(3);
    _revealStars = _revealSlice(4);
    _revealActions = _revealSlice(5);
    unawaited(_readCounted());
  }

  Future<void> _readCounted() async {
    final saved = (await SharedPreferences.getInstance()).getStringList('stats_counted_${widget.pageId}') ?? const [];
    if (!mounted) return;
    setState(() => _counted = {
          for (final s in saved)
            if (DateTime.tryParse(s) case final d?) DateTime.utc(d.year, d.month, d.day),
        });
  }

  /// The window's days to come and the subject's colour: only Premium (else
  /// it would give a Premium value away), the estimate on, a regular window
  /// not passed — none otherwise.
  ({Set<DateTime> days, Color? color}) _estimateWindow(CellsProvider cells, bool premium) {
    final page = _page;
    if (!premium || !page.estimate || page.cadence != Cadence.occasional) return (days: const {}, color: null);
    final legends = context.read<LegendsProvider>().legendsFor(page.id);
    final byYear = cells.yearsOf(page.id);
    final now = widget.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final inputs = <Object?>[page, legends, for (final y in (byYear.keys.toList()..sort())) byYear[y], today, _counted];
    final w = _window;
    if (w != null && w.inputs.length == inputs.length && [for (var i = 0; i < inputs.length; i++) inputs[i] == w.inputs[i]].every((same) => same)) {
      return (days: w.days, color: w.color);
    }
    final t = TrackerDays.of(page: page, legends: legends, cellsByYear: byYear, today: now);
    final e = estimate(t, counted: _counted);
    final days = e == null ? const <DateTime>{} : windowDays(e, today);
    final subject = e?.subject ?? const [];
    final color = subject.isEmpty ? null : _parseHex(subject.first.color);
    _window = (inputs: inputs, days: days, color: color);
    return (days: days, color: color);
  }

  /// The period changed (an acquired one: the selector, a letter, an
  /// arrow, Aujourd'hui, a pinch or a swipe let go past its end): its
  /// sound, its usages, and the year that follows.
  void _onZoom(ZoomChange c) {
    final deeper = c.to.level.depth - c.from.level.depth;
    context.read<AudioService?>()?.play(switch (deeper) {
      > 0 => SoundCue.panelOpen,
      < 0 => SoundCue.panelClose,
      _ => pageDirection(c.from, c.to) < 0 ? SoundCue.stepPrev : SoundCue.stepNext,
    });
    final usage = switch (c.cause) {
      ZoomCause.pinch => Usage.zoomPinch,
      ZoomCause.selector => Usage.zoomSelector,
      ZoomCause.letter => Usage.zoomLetter,
      ZoomCause.swipe => Usage.pageSwipe,
      ZoomCause.arrows => Usage.pageArrows,
      ZoomCause.today => null, // the button notes its own
    };
    if (usage != null) _note(usage);
    final entered = c.to.level != ZoomLevel.year && c.to.level != c.from.level;
    // « Une entrée dans la vue Mois ou Semaine »: not a page turned there.
    if (entered) {
      _note(Usage.viewZoomed);
      // Tips 6 and 7 at once — after the frame that lays the view out
      // (under reduced motion there is no path to wait for).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tipsPrompt.value++;
      });
    }
    // Once the path this change starts (set after this call) has played.
    _leaveIfGone(() => Future.microtask(_whenFree));
    setState(() {});
    if (c.to.year == c.from.year) return;
    // The year follows. The page paints from the store at once: every year
    // is on the phone once it has its full copy; before it, ensureYear fills
    // it in.
    context.read<CellsProvider>().setYear(c.to.year);
    unawaited(context.read<SyncService>().ensureYear(c.to.year));
    widget.onYearChanged?.call(c.to.year);
  }

  /// The view moved under a tip of this screen (a period, the bar): once it
  /// has settled, the tip leaves if its target is gone — a tip whose target
  /// is still there (tip 1 in a month, tip 6 from the month to the week)
  /// stays. Its success, if this was its gesture, is already noted.
  void _leaveIfGone(Future<void> Function() settled) {
    final journal = Provider.of<TipJournal?>(context, listen: false);
    final s = journal?.showing;
    if (journal == null || s == null || s.success || !_tipIds.contains(s.id)) return;
    unawaited(settled().then((_) {
      if (mounted && identical(journal.showing, s) && _tipTarget(s.id) == null) journal.ignored();
    }));
  }

  /// A pinch passed half its path.
  void _onHalf() => context.read<AudioService?>()?.feel(Haptic.light);

  /// A day touched — in the year's grid, a month's rows or a week's: the
  /// brush colours an empty one, else the editor opens on it, in its own
  /// year (a week across New Year). Nothing once the fingers did something
  /// else in this touch, or while a path plays.
  void _onDay(DateTime day, Offset at) {
    if (_zoom.tapsBlocked) return;
    final cells = context.read<CellsProvider>();
    final brush = _selectedLegendId;
    if (brush != null && cells.getCell(day.month, day.day, year: day.year) == null) {
      final legend = context.read<LegendsProvider>().legends.where((l) => l.id == brush).firstOrNull;
      if (legend == null) {
        // The legend was deleted: put the brush down.
        setState(() => _selectedLegendId = null);
        return;
      }
      cells.setCell(day.month, day.day, legend.color, year: day.year);
      _note(Usage.fillBrush);
      return;
    }
    CellEditorDialog.show(context, month: day.month, day: day.day, year: day.year, origin: at, fromDay: true);
  }

  /// "Today": the cell editor on today's date, from any period: the view
  /// goes to today's at its level first. When the phone has no full copy
  /// yet, the first sync is awaited first so the editor shows today's real
  /// cell, not an empty one.
  /// Aujourd'hui: today's period at the level shown, then today's editor.
  /// Touched while a path or a gesture holds the zoom, nothing (as the
  /// selector and the arrows); from a reminder, once the zoom is free.
  Future<void> _openToday({bool wait = false}) async {
    if (_zoom.busy) {
      if (!wait) return;
      await _whenFree();
      if (!mounted) return;
    }
    final today = widget.now();
    final target = todayPeriod(_zoom.period.level, today);
    if (target != _zoom.period) {
      _zoom.goTo(target);
      await context.read<SyncService>().ensureYear(today.year);
      if (!mounted) return;
    }
    CellEditorDialog.show(context, month: today.month, day: today.day, year: today.year);
  }

  @override
  void didUpdateWidget(TrackerScreen old) {
    super.didUpdateWidget(old);
    // A reminder tapped while this tracker was already open.
    if (widget.openToday != 0 && widget.openToday != old.openToday) WidgetsBinding.instance.addPostFrameCallback((_) => _openTodayFromReminder());
    // A widget tapped while this tracker was already open (amendment A1).
    final period = widget.openPeriod;
    if (widget.openPeriodTap != 0 && widget.openPeriodTap != old.openPeriodTap && period != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_showPeriod(period)));
    }
  }

  /// [period] shown, once the zoom is free (a path or a gesture under way).
  Future<void> _showPeriod(ZoomPeriod period) async {
    if (!mounted) return;
    await _whenFree();
    if (!mounted || period == _zoom.period) return;
    _zoom.goTo(period);
    await context.read<SyncService>().ensureYear(period.year);
  }

  void _openTodayFromReminder() {
    if (mounted) unawaited(_openToday(wait: true));
  }

  /// Completes once no path nor gesture holds the zoom.
  Future<void> _whenFree() {
    final free = Completer<void>();
    void check() {
      if (_zoom.busy || free.isCompleted) return;
      _zoom.removeListener(check);
      free.complete();
    }

    _zoom.addListener(check);
    check();
    return free.future;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_revealArmed) {
      if (widget.openToday != 0) WidgetsBinding.instance.addPostFrameCallback((_) => _openTodayFromReminder());
      _revealArmed = true;
      if (widget.entrance == TrackerEntrance.morph && !AppMotion.reduced(context)) {
        _reveal.forward();
      } else {
        _reveal.value = 1;
        _tipsArrived.value = true;
      }
    }
  }

  @override
  void dispose() {
    TrackerScreen.brushing.value = false;
    _zoom.dispose();
    if (identical(TrackerScreen.foldedBarHit, _barHit)) TrackerScreen.foldedBarHit = null;
    _fold.dispose();
    _reveal.dispose();
    _tipsArrived.dispose();
    _tipsCalm.dispose();
    _tipsPrompt.dispose();
    _tipDrawn.dispose();
    _titleController.dispose();
    super.dispose();
  }

  void _saveTitle() {
    final newTitle = _titleController.text.trim();
    if (newTitle.isNotEmpty && newTitle != _page.title) {
      context.read<PagesProvider>().updatePage(_page.id, {'title': newTitle});
      _note(Usage.rename);
    }
    setState(() => _editingTitle = false);
  }

  /// The STATS block of a tracker « seulement quand », computed again only
  /// when what it reads changed: the tracker, its legend, its days, the year
  /// shown, the date.
  ({int count, RhythmUnit unit, int? since})? _occasionalStats() {
    final page = _page;
    if (page.cadence != Cadence.occasional) return null;
    final legends = context.read<LegendsProvider>().legendsFor(page.id);
    final years = context.read<CellsProvider>().yearsOf(page.id);
    final now = widget.now();
    final today = DateTime(now.year, now.month, now.day);
    final inputs = <Object?>[page, legends, _year, today, ...years.values];
    final memo = _occasionalMemo;
    if (memo != null && memo.$1.length == inputs.length && [for (var i = 0; i < inputs.length; i++) _same(memo.$1[i], inputs[i])].every((s) => s)) {
      return memo.$2;
    }
    final stats = occasionalStats(page: page, legends: legends, cellsByYear: years, year: _year, today: today);
    _occasionalMemo = (inputs, stats);
    return stats;
  }

  (List<Object?>, ({int count, RhythmUnit unit, int? since}))? _occasionalMemo;

  /// The same object (a tracker, a legend list, a year of days: each is
  /// replaced when it changes), or an equal value (the year, the date).
  static bool _same(Object? a, Object? b) => identical(a, b) || (a is int || a is DateTime) && a == b;

  /// The tracker settings panel (chantier 5).
  void _openSettings() {
    _note(Usage.trackerSettings);
    TrackerSettingsSheet.show(context, pageId: _page.id);
  }

  /// A usage for the tips (chantier 8), when the app has them.
  void _note(String usage) => Provider.of<TipJournal?>(context, listen: false)?.note(usage);

  /// What this tracker says to the tips: every year of its days; the
  /// account's part only when a tip is asked for, not for each re-measure
  /// of a target (final review, M10).
  TipFacts _tipFacts({bool account = true}) {
    final page = _page;
    final legends = context.read<LegendsProvider>().legendsFor(page.id);
    final years = context.read<CellsProvider>().yearsOf(page.id);
    final journal = Provider.of<TipJournal?>(context, listen: false);
    bool filled(DateTime d) => years[d.year]?.get(d.month, d.day) != null;
    final now = widget.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime? first;
    DateTime? last;
    String? lastColour;
    var coloured = 0;
    var monthColoured = 0;
    var monthComment = false;
    for (final y in years.values) {
      for (final c in y.values) {
        coloured++;
        if (c.year == today.year && c.month == today.month) {
          monthColoured++;
          if ((c.comment ?? '').isNotEmpty) monthComment = true;
        }
        final d = DateTime(c.year, c.month, c.day);
        if (first == null || d.isBefore(first)) first = d;
        if (last == null || d.isAfter(last)) {
          last = d;
          lastColour = c.color;
        }
      }
    }
    return TipFacts(
      screen: TipScreen.tracker,
      daily: page.cadence != Cadence.occasional,
      hasLegend: legends.isNotEmpty,
      recentEmpty: [
        for (var i = 1; i <= 7; i++)
          if (DateTime(today.year, today.month, today.day - i) case final d when _shows(d) && !filled(d)) d,
      ],
      brushDays: [
        for (var i = 0; i <= 6; i++)
          if (DateTime(today.year, today.month, today.day - i) case final d when _shows(d) && !filled(d) && first != null && !d.isBefore(first)) d,
      ],
      colouredDays: coloured,
      todayEmpty: !filled(today),
      lastColour: lastColour == null ? null : legendOfColor(legends, lastColour)?.id,
      cellsTotal: account ? journal?.cellsTotal ?? 0 : 0,
      hasComment: account && (journal?.hasComment ?? false),
      trackers: context.read<PagesProvider>().pages.length,
      view: switch (_zoom.period.level) {
        ZoomLevel.year => TipView.year,
        ZoomLevel.month => TipView.month,
        ZoomLevel.week => TipView.week,
      },
      currentYear: _zoom.period.year == today.year,
      monthColoured: monthColoured,
      monthComment: monthComment,
      // Measured only when a tip is asked for: it walks the stage.
      commentsCut: account && _commentsCut(),
      barUnfolded: _fold.value > 0.99,
    );
  }

  /// A day of the year shown, or of the period shown (a week across New
  /// Year shows both years' days).
  bool _shows(DateTime d) => d.year == _year || _zoom.period.contains(d);

  bool _commentsCut() {
    final stage = _stageContext;
    final area = stage == null ? null : _rectOfContext(stage);
    return stage != null && area != null && _zoom.period.level != ZoomLevel.year && !_zoom.busy && commentsCut(stage, area);
  }

  /// Seen on screen: not scrolled out of its view (a legend chip — M4).
  Rect? _rectOf(GlobalKey key) => visibleRectOf(key.currentContext);

  /// A day's dot on screen, when the period shown has it: the year's grid,
  /// or by the lists' own geometry (read during a build: no element walk),
  /// none while a path or a gesture moves the stage.
  Rect? _dotRect(DateTime d) {
    final p = _zoom.period;
    if (p.level != ZoomLevel.year) {
      final stage = _stageContext == null ? null : _rectOfContext(_stageContext!);
      if (stage == null || _zoom.busy || !p.contains(d)) return null;
      final (centre, size) = switch (p.level) {
        ZoomLevel.month => (() {
            final l = MonthListLayout.of(stage.size, daysInMonth(p.month, p.year));
            return (l.dotCentre(d.day), l.dotSize);
          })(),
        _ => (() {
            final l = WeekListLayout.of(stage.size);
            return (l.dotCentre(DateTime.utc(d.year, d.month, d.day).difference(p.monday).inDays), l.dotSize);
          })(),
      };
      return Rect.fromCenter(center: stage.topLeft + centre, width: size, height: size);
    }
    final grid = _gridBox;
    if (grid == null || grid.$3 != _year || d.year != _year || !grid.$1.mounted) return null;
    final box = grid.$1.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    final centre = box.localToGlobal(grid.$2.center(month: d.month, day: d.day));
    return Rect.fromCenter(center: centre, width: grid.$2.dotSize, height: grid.$2.dotSize);
  }

  AxisDirection _besideOf(Rect r) => r.center.dx > MediaQuery.sizeOf(context).width / 2 ? AxisDirection.left : AxisDirection.right;

  /// The latest empty day of the period shown before today; null if none.
  DateTime? _latestEmptyShown() {
    final p = _zoom.period;
    final years = context.read<CellsProvider>().yearsOf(_page.id);
    final now = widget.now();
    for (var i = 1; i <= 400; i++) {
      final d = DateTime(now.year, now.month, now.day - i);
      if (!p.contains(d)) {
        if (DateTime.utc(d.year, d.month, d.day).isBefore(p.start)) break;
        continue;
      }
      if (years[d.year]?.get(d.month, d.day) == null) return d;
    }
    return null;
  }

  /// The tip on screen is [id], in its success.
  bool _inSuccess(TipId id) {
    final s = Provider.of<TipJournal?>(context, listen: false)?.showing;
    return s != null && s.id == id && s.success;
  }

  /// Tips 5, 6 and 7 are gestures of fingers: with VoiceOver or TalkBack,
  /// whose fingers are the reader's, only from the notebook (their
  /// equivalents — a letter, the arrows, the chevron — are buttons).
  bool _gestureTipsOff(TipId id) {
    if (!MediaQuery.accessibleNavigationOf(context)) return false;
    final s = Provider.of<TipJournal?>(context, listen: false)?.showing;
    return !(s != null && s.id == id && s.notebook);
  }
  /// Where each of this screen's tips points now (null: out of sight).
  TipTarget? _tipTarget(TipId id) {
    final lang = context.read<LanguageProvider>();
    final facts = _tipFacts(account: false);
    final now = widget.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final grid = _gridBox == null ? null : _rectOfContext(_gridBox!.$1);
    final stage = _stageContext == null ? null : _rectOfContext(_stageContext!);
    final level = _zoom.period.level;
    switch (id) {
      case TipId.otherDay:
        // A recent empty day the view shows, the latest first (yesterday);
        // none: it waits for a view that shows one. From the notebook, a
        // full week: the latest empty day the view shows before today,
        // else today.
        final shown = Provider.of<TipJournal?>(context, listen: false)?.showing;
        final notebook = shown != null && shown.id == id && shown.notebook;
        final day = [
          ...facts.recentEmpty,
          if (notebook) ...[?_latestEmptyShown(), DateTime(now.year, now.month, now.day)],
        ].where((d) => _dotRect(d) != null).firstOrNull;
        if (day == null) return null;
        final r = _dotRect(day)!;
        // « Touchez un jour »: any day of the view is the gesture (M5); the
        // success frames the day coloured, not the next empty one (I1).
        final change = context.read<CellsProvider>().lastChange;
        final coloured = change != null && change.pageId == _page.id && _zoom.period.contains(DateTime(change.year, change.month, change.day)) && !change.erased
            ? _dotRect(DateTime(change.year, change.month, change.day))
            : null;
        return TipTarget(
          rects: [r],
          zones: [stage ?? grid ?? TipTarget.grown(r)],
          radius: r.width / 2,
          side: _besideOf(r),
          sentence: lang.t(day == yesterday ? 'tip.otherDay.yesterday' : 'tip.otherDay.past'),
          successRects: coloured == null ? null : [coloured],
        );
      case TipId.todayButton:
        final r = _rectOf(_todayKey);
        return r == null ? null : TipTarget(rects: [r], radius: 6, side: AxisDirection.right, sentence: lang.t('tip.todayButton'));
      case TipId.brush:
        final legends = context.read<LegendsProvider>().legendsFor(_page.id);
        final chips = {for (final l in legends) l.id: _rectOf(_chipKey(l.id))};
        final selected = _selectedLegendId;
        if (selected == null) {
          final framed = chips[facts.lastColour] ?? (legends.isEmpty ? null : chips[legends.first.id]);
          if (framed == null) return null;
          return TipTarget(
            rects: [framed],
            zones: [for (final r in chips.values) if (r != null) TipTarget.grown(r)],
            radius: 6,
            side: AxisDirection.right,
            step: '1/2',
            sentence: lang.t('tip.brush.1'),
          );
        }
        // Step 2: the days the brush is for that the view shows; else the
        // latest empty day it shows before today.
        var rects = [for (final d in facts.brushDays) ?_dotRect(d)].take(3).toList();
        if (rects.isEmpty) {
          final d = _latestEmptyShown();
          rects = [?(d == null ? null : _dotRect(d))];
        }
        final chip = chips[selected];
        final label = legends.where((l) => l.id == selected).firstOrNull?.label ?? '';
        final successSentence = lang.t('tip.brush.done').replaceAll('{color}', label.trim().isEmpty ? lang.t('tip.brush.thisColor') : label);
        // Its success is the chip's, whatever days are left (M3).
        if (rects.isEmpty || stage == null) {
          return chip == null
              ? null
              : TipTarget(rects: [chip], radius: 6, side: AxisDirection.right, step: '2/2', sentence: lang.t('tip.brush.2'), successRects: [chip], successSentence: successSentence);
        }
        return TipTarget(
          rects: rects,
          zones: [stage],
          radius: rects.first.width / 2,
          side: _besideOf(rects.first),
          step: '2/2',
          sentence: lang.t('tip.brush.2'),
          successRects: chip == null ? null : [chip],
          successSentence: successSentence,
        );
      case TipId.openMonth:
        if (_gestureTipsOff(id) || stage == null) return null;
        final journal = Provider.of<TipJournal?>(context, listen: false);
        if (_inSuccess(id)) {
          // The month open: by today's dot if it is today's month, else the
          // stage's middle; no frame.
          final today = _dotRect(DateTime(now.year, now.month, now.day));
          return TipTarget(
            rects: const [],
            placeAround: [today ?? Rect.fromCenter(center: stage.center, width: 1, height: 1)],
            side: today == null ? AxisDirection.up : _besideOf(today),
            sentence: lang.t('tip.openMonth'),
          );
        }
        // The year of today, its grid at rest: two fingers on today's month.
        final g = _gridBox;
        final today = DateTime(now.year, now.month, now.day);
        if (level != ZoomLevel.year || _zoom.busy || g == null || _year != now.year) return null;
        final r = _dotRect(today);
        final box = g.$1.mounted ? g.$1.findRenderObject() as RenderBox? : null;
        if (r == null || box == null || !box.attached) return null;
        final geo = g.$2;
        final letter = box.localToGlobal(Offset(geo.labelColWidth + (now.month - 1) * geo.cellSize, 0)) & Size(geo.cellSize, geo.rowHeight);
        final faster = (journal?.record.count(Usage.zoomSelector) ?? 0) + (journal?.record.count(Usage.zoomLetter) ?? 0) > 0;
        return TipTarget(
          rects: const [],
          placeAround: [Rect.fromCenter(center: r.center, width: 124, height: 124)],
          avoid: [letter],
          zones: [stage],
          side: _besideOf(r),
          sentence: lang.t(faster ? 'tip.openMonth.faster' : 'tip.openMonth'),
          finger: TipFinger.pinch(centre: r.center),
        );
      case TipId.pageSwipe:
        if (_gestureTipsOff(id) || stage == null || level == ZoomLevel.year || _zoom.busy) return null;
        // A course centred on the stage, at 62 % of its height, right to left.
        final y = stage.top + 0.62 * stage.height;
        final d = math.min(156.0, 0.6 * stage.width);
        final from = Offset(stage.center.dx + d / 2, y);
        final to = Offset(stage.center.dx - d / 2, y);
        return TipTarget(
          rects: const [],
          placeAround: [Rect.fromPoints(from, to).inflate(16)],
          zones: [stage],
          side: AxisDirection.up,
          sentence: lang.t(level == ZoomLevel.week ? 'tip.pageSwipe.week' : 'tip.pageSwipe.month'),
          finger: TipFinger.swipe(from: from, to: to),
        );
      case TipId.sidebarSwipe:
        if (_gestureTipsOff(id) || level == ZoomLevel.year) return null;
        final bar = _barKey.currentContext == null ? null : _rectOfContext(_barKey.currentContext!);
        if (bar == null) return null;
        final journal = Provider.of<TipJournal?>(context, listen: false);
        final sentence = lang.t((journal?.record.count(Usage.sidebarChevron) ?? 0) > 0 ? 'tip.sidebarSwipe.chevron' : 'tip.sidebarSwipe');
        if (_inSuccess(id)) {
          return TipTarget(rects: const [], placeAround: [Rect.fromCenter(center: bar.center, width: 1, height: 1)], side: AxisDirection.right, sentence: sentence);
        }
        if (_fold.value <= 0.99) return null;
        // From 85 % of the bar's width, 46 pt to the left, at its middle.
        final from = Offset(bar.left + 0.85 * bar.width, bar.center.dy);
        final to = from - const Offset(46, 0);
        return TipTarget(
          rects: const [],
          placeAround: [Rect.fromPoints(from, to).inflate(16)],
          zones: [bar],
          side: AxisDirection.right,
          sentence: sentence,
          finger: TipFinger.swipe(from: from, to: to),
        );
      case TipId.trackerSettings:
        final r = _rectOf(_wheelKey);
        return r == null ? null : TipTarget(rects: [r], radius: 8, side: AxisDirection.down, sentence: lang.t('tip.trackerSettings'));
      case TipId.rename:
        final r = _rectOf(_titleKey);
        return r == null ? null : TipTarget(rects: [r], radius: 6, side: AxisDirection.down, sentence: lang.t('tip.rename'));
      case TipId.backEdge:
        // Not over a bar that is not unfolded: from the edge, a swipe on it
        // unfolds it (amendment 13).
        if (_fold.value < 1) return null;
        final size = MediaQuery.sizeOf(context);
        final edge = Rect.fromLTWH(0, size.height * 0.3, 20, size.height * 0.4);
        return TipTarget(
          rects: [edge],
          zones: [Rect.fromLTWH(0, 0, 40, size.height)],
          radius: 4,
          side: AxisDirection.right,
          sentence: lang.t('tip.backEdge'),
          finger: TipFinger.swipe(from: Offset(18, size.height / 2), to: Offset(140, size.height / 2)),
        );
      default:
        return null;
    }
  }

  Rect? _rectOfContext(BuildContext c) {
    if (!c.mounted) return null;
    final box = c.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// The Stats page, for everyone (chantier 5, lot 2): the free cards and
  /// what Premium adds, or every card.
  void _showDetailedStats() => unawaited(_openStats());

  Future<void> _openStats() async {
    final highlight = await StatsScreen.open(context, pageId: widget.pageId, year: _year, now: widget.now);
    // « Le compter » may have changed the window.
    unawaited(_readCounted());
    if (highlight != null && mounted) setState(() => _highlight = highlight);
  }

  /// The banner over the grid: the card's days, this year's and the others'.
  Widget _highlightBanner(GridHighlight h) {
    final words = StatsWords(context.watch<LanguageProvider>().lang);
    return Container(
      key: const Key('grid.highlight'),
      margin: const EdgeInsets.fromLTRB(6, 6, 6, 0),
      padding: const EdgeInsets.fromLTRB(10, 4, 2, 4),
      decoration: BoxDecoration(
        color: AppColors.shell,
        border: Border.all(color: AppColors.shellBorder),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(child: Text(words.gridBanner(h, year: _year), style: AppFonts.dot(fontSize: 11, color: AppColors.text))),
          Semantics(
            button: true,
            label: words.t('statsPage.grid.close'),
            child: PressScale(
              key: const Key('grid.highlight.close'),
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _highlight = null),
              child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.close, size: 16, color: AppColors.textMuted)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _exportImage(BuildContext buttonContext) async {
    // iPad requires sharePositionOrigin to anchor the share popover —
    // capture before any awaits so the RenderBox is guaranteed alive.
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box != null && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;

    final premium = context.read<PremiumProvider>();
    if (!premium.isPremium) {
      await PaywallDialog.show(context, wall: Wall.export);
      return;
    }

    try {
      final cellsProv = context.read<CellsProvider>();
      final legends = context.read<LegendsProvider>().legends;

      final image = await ExportImageBuilder.capture(
        context: context,
        title: _page.title,
        year: _year,
        cells: cellsProv.cells,
        legends: legends,
      );
      if (image == null) return;

      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final bytes = byteData.buffer.asUint8List();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, name: '${_page.title}.png', mimeType: 'image/png')],
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      debugPrint('Export failed: $e');
    }
  }

  Color _parseHex(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    return Color(int.parse('FF$cleaned', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final cellsProv = context.watch<CellsProvider>();
    final legends = context.watch<LegendsProvider>().legends;
    // Watch pages so title updates are reflected — and leave if this tracker
    // vanished (deleted on another device, or the full copy replacing a stale
    // snapshot) instead of crashing on a missing page.
    final pagesProv = context.watch<PagesProvider>();
    if (!pagesProv.pages.any((p) => p.id == widget.pageId)) {
      final elsewhere = pagesProv.deletedElsewhere(widget.pageId);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onBack();
        // Deleted on another device: said, not a silent jump (case 53).
        if (elsewhere) MessageDialog.show(context, message: lang.t('tracker.deletedElsewhere'));
      });
      return const SizedBox.shrink();
    }
    // Locked by the free tier (premium lapsed while open, or restored from
    // a stale state): leave and show the gate, instead of editing on.
    if (context.watch<PremiumProvider>().lockedTrackerIds(pagesProv.pages).contains(widget.pageId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.onBack();
        PaywallDialog.show(context, wall: Wall.lockedTracker);
      });
      return const SizedBox.shrink();
    }

    // Stats are memoized in the provider (recomputed only when cells change).
    final filledDays = cellsProv.filledDays;
    final streak = cellsProv.currentStreak;
    final daysInYear = _isLeapYear(_year) ? 366 : 365;
    final yearPercent =
        daysInYear > 0 ? (filledDays / daysInYear * 100).round() : 0;

    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final useWideLayout = isLandscape;
    // Landscape: the banner lives in the space left of the shell, centred
    // there and as wide as it; the shell's edge comes from its anchor once
    // laid out (one frame late, well before any ad loads).
    final screenWidth = MediaQuery.sizeOf(context).width;
    if (useWideLayout) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final box = context.findRenderObject();
        final shell = widget.anchors?.rect(MorphAnchors.shell, ancestor: box is RenderBox ? box : null);
        final left = shell?.left;
        if (left != _shellLeft) setState(() => _shellLeft = left);
      });
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: false,
      // The layout ignores the keyboard (removeViewInsets): a title being
      // edited does not squeeze the grid. The banner sits outside it, so its
      // system bar stays the real one (AdBannerFrame) while a keyboard is up.
      body: TipHost(
        ids: _tipIds,
        facts: _tipFacts,
        target: _tipTarget,
        arrived: _tipsCalm,
        prompt: _tipsPrompt,
        promptIds: const {TipId.pageSwipe, TipId.sidebarSwipe},
        drawn: _tipDrawn,
        reserveBottom: useWideLayout ? 0 : AdBannerWidget.reservedHeight(premium: context.watch<PremiumProvider>().isPremium),
        child: Stack(
        children: [
          MediaQuery.removeViewInsets(
            context: context,
            removeBottom: true,
            child: SafeArea(
              bottom: false,
              child: useWideLayout
                  ? _buildLandscapeLayout(lang, cellsProv, legends, filledDays, streak, yearPercent)
                  : _buildPortraitLayout(lang, cellsProv, legends, filledDays, streak, yearPercent),
            ),
          ),
          Positioned(
            left: 0,
            right: useWideLayout ? (_shellLeft == null ? null : screenWidth - _shellLeft!) : 0,
            bottom: 0,
            child: AdBannerWidget(width: useWideLayout ? _shellLeft : null),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 0, top: 0, bottom: 0),
      child: Row(
        children: [
          FadeTransition(
            opacity: _revealBar,
            child: PressScale(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onBack,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  '<',
                  style: AppFonts.pixel(
                    fontSize: 20,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _editingTitle
                ? TextField(
                    controller: _titleController,
                    autofocus: true,
                    maxLength: 35,
                    inputFormatters: const [Utf16LengthLimit(35)], // as the server counts
                    style: AppFonts.pixel(
                      fontSize: 16,
                      color: AppColors.title,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      counterText: '',
                    ),
                    onSubmitted: (_) => _saveTitle(),
                    onTapOutside: (_) => _saveTitle(),
                  )
                : PressScale(
                    key: _titleKey,
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _editingTitle = true),
                    // Pencil: the title is renamed by tapping it, which
                    // nothing showed before.
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: _anchor(
                            MorphAnchors.barTitle,
                            MarqueeText(
                              text: _page.title,
                              style: AppFonts.pixel(
                                fontSize: 16,
                                color: AppColors.title,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        FadeTransition(
                          opacity: _revealBar,
                          child: Icon(Icons.edit, size: 12, color: AppColors.accent),
                        ),
                      ],
                    ),
                  ),
          ),
          FadeTransition(
            opacity: _revealBar,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // The tracker's settings (chantier 5).
                PressScale(
                  key: _wheelKey,
                  behavior: HitTestBehavior.opaque,
                  onTap: _openSettings,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    child: Icon(Icons.tune, size: 18, color: AppColors.accent, semanticLabel: context.read<LanguageProvider>().t('trackerSettings.title')),
                  ),
                ),
                PressScale(
                  behavior: HitTestBehavior.opaque,
                  onTap: _showDetailedStats,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    child: Icon(Icons.bar_chart, size: 18, color: AppColors.accent, semanticLabel: context.read<LanguageProvider>().t('tracker.stats')),
                  ),
                ),
                Builder(
                  builder: (ctx) => PressScale(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _exportImage(ctx),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                      child: Icon(Icons.ios_share, size: 18, color: AppColors.accent),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGrid(CellsProvider cellsProv, List legends) {
    // The pop of a change on this tracker, whatever year it is of: a week
    // across New Year shows the 1st of January (amendment 8).
    final change = cellsProv.lastChange;
    final pop = change != null && change.pageId == _page.id ? change : null;
    final highlight = _highlight;
    final window = _estimateWindow(cellsProv, context.watch<PremiumProvider>().isPremium);
    return Expanded(
      child: Column(
        children: [
          if (highlight != null) _highlightBanner(highlight),
          Expanded(child: _gridArea(cellsProv, legends.cast<LegendModel>(), pop, highlight, window)),
        ],
      ),
    );
  }

  /// The stage (chantier 7): the year's grid, a month's rows or a week's,
  /// and the paths between them.
  Widget _gridArea(CellsProvider cellsProv, List<LegendModel> legends, CellChange? pop, GridHighlight? highlight, ({Set<DateTime> days, Color? color}) window) {
    final pageId = _page.id;
    final lang = context.read<LanguageProvider>();
    final today = widget.now();
    DayInfo read(DateTime day) {
      final c = cellsProv.cellsFor(pageId, day.year)?.get(day.month, day.day);
      if (c == null) return (color: null, label: null, comment: null);
      final comment = c.comment;
      return (color: c.color, label: legendOfColor(legends, c.color)?.label, comment: comment == null || comment.isEmpty ? null : comment);
    }

    final lit = highlight?.days;
    final ringed = window.days;
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Builder(builder: (stageContext) {
        _stageContext = stageContext;
        return ZoomStage(
        controller: _zoom,
        read: read,
        onDay: _onDay,
        labelStyle: (size) => AppFonts.pixel(fontSize: size, color: AppColors.textMuted),
        pop: pop,
        chrome: _revealGrid,
        dayLook: lit == null ? null : (day) => lit.contains(day) ? DayLook.plain : DayLook.faded,
        outlined: ringed.isEmpty ? null : ringed.contains,
        outlineColor: window.color,
        yearView: (context, year, live) {
          YearCells? days() => cellsProv.cellsFor(pageId, year);
          // Tip 5's light: today's month while its bubble is drawn, this year.
          int? litMonth() {
            final s = _tipDrawn.value;
            return live && s != null && s.id == TipId.openMonth && !s.success && year == today.year ? today.month : null;
          }

          Widget grid() => TrackerGrid(
            anchors: live ? widget.anchors : null,
            chrome: live ? _revealGrid : null,
            year: year,
            today: today,
            pop: live ? pop : null,
            onBox: live ? (box, geometry) => _gridBox = (box, geometry, year) : null,
            dayLook: lit == null ? null : (month, day) => lit.contains(DateTime.utc(year, month, day)) ? DayLook.plain : DayLook.faded,
            outlined: ringed.isEmpty ? null : (month, day) => ringed.contains(DateTime.utc(year, month, day)),
            outlineColor: window.color,
            getCellColor: (month, day) => days()?.get(month, day)?.color,
            hasComment: (month, day) => (days()?.get(month, day)?.comment ?? '').isNotEmpty,
            onCellPress: (month, day, at) => _onDay(DateTime.utc(year, month, day), at),
            // A letter opens its month, through the same guard as a day.
            onMonthTap: live
                ? (month) {
                    if (!_zoom.tapsBlocked) _zoom.zoomTo(ZoomLevel.month, cause: ZoomCause.letter, month: month);
                  }
                : null,
            monthTapLabel: (month) => lang.t('zoom.openMonth').replaceAll('{month}', monthName(lang.lang, month)),
            dayLabel: (month, day) => spokenDay(lang.lang, DateTime.utc(year, month, day), read(DateTime.utc(year, month, day))),
            litMonth: litMonth(),
          );
          return !live ? grid() : ValueListenableBuilder(valueListenable: _tipDrawn, builder: (_, _, _) => grid());
        },
      );
      }),
    );
  }

  Widget _buildBookShell({
    required LanguageProvider lang,
    required CellsProvider cellsProv,
    required List legends,
    required int filledDays,
    required int streak,
    required int yearPercent,
    bool landscape = false,
  }) {
    final shell = Container(
      key: const Key('tracker.shell'),
      decoration: BoxDecoration(
        color: AppColors.shell,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.shellBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            _anchor(
              MorphAnchors.screen,
              Container(
                decoration: BoxDecoration(
                  color: AppColors.screen,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    FadeTransition(
                      opacity: _revealSidebar,
                      child: _buildSidebar(
                        lang: lang,
                        legends: legends,
                        filledDays: filledDays,
                        streak: streak,
                        yearPercent: yearPercent,
                        isLandscape: landscape,
                      ),
                    ),
                    FadeTransition(
                      opacity: _revealGrid,
                      child: DashedVerticalDivider(
                        color: AppColors.screenBorder,
                        dashLength: 4,
                        gapLength: 3,
                      ),
                    ),
                    _buildGrid(cellsProv, legends),
                  ],
                ),
              ),
            ),
            // The screen's dashed edge, drawn over it: the morph's layer ends
            // with no edge, so it comes in with the grid's chrome.
            Positioned.fill(
              child: IgnorePointer(
                child: FadeTransition(
                  opacity: _revealGrid,
                  child: DashedBorder(
                    color: AppColors.screenBorder,
                    borderRadius: 10,
                    dashLength: 5,
                    gapLength: 3,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    // The morph measures the shell through this anchor.
    final anchors = widget.anchors;
    return anchors == null ? shell : MorphAnchor(anchors: anchors, anchorKey: MorphAnchors.shell, child: shell);
  }

  /// What fades as the bar folds or unfolds: what is going (legend, Éditer,
  /// Aujourd'hui, stats), by its distance from its own end.
  late final Animation<double> _barFade;

  /// The content swaps its layout at the half.
  void _onFold() {
    final unfolded = _fold.value >= 0.5;
    if (unfolded != _showLegendLabels) setState(() => _showLegendLabels = unfolded);
  }

  /// To the other end, from the chevron.
  void _toggleBar() {
    final unfold = !_showLegendLabels;
    final done = _fold.animateTo(unfold ? 1 : 0, duration: AppMotion.of(context, AppMotion.base));
    _note(Usage.sidebarChevron);
    _leaveIfGone(() {
      final settled = Completer<void>();
      done.whenCompleteOrCancel(settled.complete);
      return settled.future;
    });
    context.read<AudioService?>()?.play(unfold ? SoundCue.panelOpen : SoundCue.panelClose);
  }

  final _barKey = GlobalKey();
  final _periodBoxKey = GlobalKey();

  /// [TrackerScreen.foldedBarHit]: on the bar, while it is not unfolded.
  late final bool Function(Offset global) _barHit = _onFoldedBar;

  bool _onFoldedBar(Offset global) {
    final bar = _barKey.currentContext;
    if (!mounted || bar == null || _fold.value >= 0.5) return false;
    return _rectOfContext(bar)?.contains(global) ?? false;
  }

  // The bar under a finger: where it started, whether it follows (not from
  // the period row, whose own swipe turns the page).
  bool _barDragging = false;
  double _barFrom = 1;
  Offset _barDownAt = Offset.zero;
  // The way the finger had gone when the swipe was recognised, and the
  // bar's whole way: the decision counts the finger's way from its landing.
  double _barSlip = 0;
  double _barTravel = 1;

  void _barDragStart(DragStartDetails d, double travel) {
    final row = _periodBoxKey.currentContext;
    final r = row == null ? null : _rectOfContext(row);
    _barDragging = !(r?.contains(_barDownAt) ?? false);
    if (!_barDragging) return;
    _fold.stop();
    _barFrom = _fold.value >= 0.5 ? 1 : 0;
    _barSlip = d.globalPosition.dx - _barDownAt.dx;
    _barTravel = travel;
  }

  void _barDragUpdate(DragUpdateDetails d, double travel) {
    if (!_barDragging) return;
    _fold.value = (_fold.value + d.delta.dx / travel).clamp(0.0, 1.0);
  }

  void _barDragEnd(DragEndDetails d) {
    if (!_barDragging) return;
    _barDragging = false;
    final folding = _barFrom == 1;
    final shown = folding ? 1 - _fold.value : _fold.value;
    final finger = (_fold.value - _barFrom) + _barSlip / _barTravel;
    final moved = (folding ? -finger : finger).clamp(0.0, 1.0);
    final velocity = d.velocity.pixelsPerSecond.dx / 1000 * (folding ? -1 : 1);
    if (foldCommits(moved: moved, velocity: velocity)) {
      _fold.animateTo(folding ? 0 : 1, duration: AppMotion.of(context, AppMotion.pageSettle(1 - shown)), curve: Curves.easeOutCubic);
      _note(Usage.sidebarSwipe);
      context.read<AudioService?>()?.play(folding ? SoundCue.panelClose : SoundCue.panelOpen);
    } else {
      _fold.animateTo(_barFrom, duration: AppMotion.of(context, AppMotion.pageBack), curve: Curves.easeOutCubic);
    }
  }

  void _barDragCancel() {
    if (!_barDragging) return;
    _barDragging = false;
    _fold.animateTo(_barFrom, duration: AppMotion.of(context, AppMotion.pageBack), curve: Curves.easeOutCubic);
  }

  /// The bar's width now: folded, unfolded, or on its way.
  double _barWidth(double expanded) => ui.lerpDouble(_sidebarCollapsed, expanded, _fold.value)!;

  /// What moves the shell's width: the bar folding, the zoom widening.
  Listenable get _shellWidth => Listenable.merge([_fold, _zoom.wideness]);

  Widget _buildPortraitLayout(
    LanguageProvider lang,
    CellsProvider cellsProv,
    List legends,
    int filledDays,
    int streak,
    int yearPercent,
  ) {
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    // The grid ends above the system bar and, for a free account, above the
    // banner pinned on it (AdBannerFrame): otherwise it hides the 31st row.
    // viewPadding, read from this State's context (above the screen's
    // removeViewInsets): the system bar alone, never the keyboard, so the
    // grid neither jumps when a keyboard opens nor depends on the moment the
    // screen was built.
    final systemBar = MediaQuery.viewPaddingOf(context).bottom;
    final bannerRoom = AdBannerWidget.reservedHeight(premium: context.watch<PremiumProvider>().isPremium);
    return Padding(
      padding: EdgeInsets.only(bottom: systemBar + bannerRoom),
      child: Column(
      children: [
        _buildTopBar(),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final availH = constraints.maxHeight - 20;
              final gridCellH = availH / 32;
              final gridW = gridCellH * 13;
              final expandedW = isTablet ? _sidebarExpandedTabletPortrait : _sidebarExpandedPortrait;
              // The year's width around its grid; the month and the week
              // take the whole width (the path widens with its t).
              return AnimatedBuilder(
                animation: _shellWidth,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                  child: _buildBookShell(
                    lang: lang,
                    cellsProv: cellsProv,
                    legends: legends,
                    filledDays: filledDays,
                    streak: streak,
                    yearPercent: yearPercent,
                  ),
                ),
                builder: (context, child) {
                  final yearW = gridW + _barWidth(expandedW) + 50;
                  final maxW = ui.lerpDouble(yearW, constraints.maxWidth, _zoom.wideness.value)!;
                  return Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxW), child: child));
                },
              );
            },
          ),
        ),
      ],
    ),
    );
  }

  Widget _buildLandscapeLayout(
    LanguageProvider lang,
    CellsProvider cellsProv,
    List legends,
    int filledDays,
    int streak,
    int yearPercent,
  ) {
    // Left panel. The title is the morph's landing and never fades (the
    // layer hands over to it); the rest comes in by steps: back button
    // with the bar's group, then the year, the stars, the actions.
    final panel = SizedBox(
            width: 240,
            child: Column(
              children: [
                // Back button top-left
FadeTransition(opacity: _revealBar, child:                 Align(
                  alignment: Alignment.centerLeft,
                  child: PressScale(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onBack,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        '<',
                        style: AppFonts.pixel(fontSize: 20, color: AppColors.accent),
                      ),
                    ),
                  ),
                )),
                // Centered content
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PressScale(
                          key: _titleKey,
                          onTap: () => setState(() => _editingTitle = true),
                          child: _editingTitle
                              ? TextField(
                                  controller: _titleController,
                                  autofocus: true,
                                  maxLength: 35,
                                  inputFormatters: const [Utf16LengthLimit(35)], // as the server counts
                                  textAlign: TextAlign.center,
                                  style: AppFonts.pixel(fontSize: 36, color: AppColors.title).copyWith(letterSpacing: 2),
                                  decoration: const InputDecoration(
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: EdgeInsets.zero,
                                    counterText: '',
                                  ),
                                  onSubmitted: (_) => _saveTitle(),
                                  onTapOutside: (_) => _saveTitle(),
                                )
                              : LayoutBuilder(
                                  builder: (context, constraints) {
                                    const maxLines = 4;
                                    const sizes = [36.0, 30.0, 24.0, 20.0, 16.0];
                                    final scaler = MediaQuery.textScalerOf(context);

                                    // Pick the largest font size that fits in [maxLines].
                                    double fontSize = sizes.last;
                                    var lines = 1;
                                    for (final size in sizes) {
                                      final style = AppFonts.pixel(fontSize: size, color: AppColors.title).copyWith(letterSpacing: 2);
                                      final painter = TextPainter(
                                        text: TextSpan(text: _page.title, style: style),
                                        textDirection: TextDirection.ltr,
                                        textAlign: TextAlign.center,
                                        maxLines: maxLines,
                                        textScaler: scaler,
                                      )..layout(maxWidth: constraints.maxWidth - _pencilRoom);
                                      fontSize = size;
                                      lines = painter.computeLineMetrics().length;
                                      if (!painter.didExceedMaxLines) break;
                                    }
                                    // The morph's title lands here: this size, centred, and
                                    // whether it wraps (then the run dissolves into it).
                                    final titleEnd = MorphTitleEnd(fontSize: fontSize, letterSpacing: 2, centred: true, wraps: lines > 1);

                                    // Pencil on the title's line, to its right: the
                                    // title is renamed by tapping it. The fit above
                                    // keeps the pencil's room out of the text's width.
                                    return Row(
                                      mainAxisSize: MainAxisSize.min,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Flexible(
                                          child: _anchorTitle(
                                            titleEnd,
                                            Text(
                                              _page.title,
                                              style: AppFonts.pixel(fontSize: fontSize, color: AppColors.title).copyWith(letterSpacing: 2),
                                              textAlign: TextAlign.center,
                                              softWrap: true,
                                              maxLines: maxLines,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        FadeTransition(
                                          opacity: _revealBar,
                                          child: Icon(Icons.edit, size: _pencilSize(fontSize), color: AppColors.accent),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                        ),
                        const SizedBox(height: 12),
FadeTransition(opacity: _revealYear, child:                         Text(
                          '~ $_year ~',
                          style: AppFonts.dot(fontSize: 24, color: AppColors.subtitle, fontWeight: FontWeight.w500).copyWith(letterSpacing: 3),
                        )),
                        const SizedBox(height: 8),
FadeTransition(opacity: _revealStars, child:                         Row(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(5, (_) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: Icon(Icons.star_border, size: 26, color: AppColors.star),
                          )),
                        )),
                        const SizedBox(height: 16),
FadeTransition(opacity: _revealActions, child:                         Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PressScale(
                              key: _wheelKey,
                              behavior: HitTestBehavior.opaque,
                              onTap: _openSettings,
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(Icons.tune, size: 20, color: AppColors.accent, semanticLabel: context.read<LanguageProvider>().t('trackerSettings.title')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            PressScale(
                              behavior: HitTestBehavior.opaque,
                              onTap: _showDetailedStats,
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Icon(Icons.bar_chart, size: 20, color: AppColors.accent, semanticLabel: context.read<LanguageProvider>().t('tracker.stats')),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Builder(
                              builder: (ctx) => PressScale(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _exportImage(ctx),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Icon(Icons.ios_share, size: 20, color: AppColors.accent),
                                ),
                              ),
                            ),
                          ],
                        )),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
    final shell = _buildBookShell(
      lang: lang,
      cellsProv: cellsProv,
      legends: legends,
      filledDays: filledDays,
      streak: streak,
      yearPercent: yearPercent,
      landscape: true,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // The year's shell is as tall as the screen and as wide as its grid
        // (13 × 32) beside the bar.
        final gridW = (constraints.maxHeight - 8 - 16) * 13 / 32;
        double yearW(double bar) => math.max(200.0, gridW + bar + 1 + 12 + 16 + 18);
        // The panel keeps the x the year gives it, bar unfolded; the month
        // and the week grow the shell rightward only, to 4 px from the edge
        // (amendment 3): the banner's slot, left of the shell, never moves.
        final left = math.max(0.0, (constraints.maxWidth - 248 - yearW(_sidebarExpandedLandscape)) / 2);
        final widest = constraints.maxWidth - left - 248;
        return Row(
          children: [
            SizedBox(width: left),
            panel,
            AnimatedBuilder(
              animation: _shellWidth,
              child: shell,
              builder: (context, child) {
                final width = ui.lerpDouble(yearW(_barWidth(_sidebarExpandedLandscape)), widest, _zoom.wideness.value)!;
                return Padding(padding: const EdgeInsets.all(4), child: SizedBox(width: math.min(width, widest), child: child));
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildSidebar({
    required LanguageProvider lang,
    required List legends,
    required int filledDays,
    required int streak,
    required int yearPercent,
    bool isLandscape = false,
  }) {
    final showLabels = _showLegendLabels;
    final isTabletSidebar = MediaQuery.of(context).size.shortestSide >= 600;
    final expandedW = isLandscape ? _sidebarExpandedLandscape : isTabletSidebar ? _sidebarExpandedTabletPortrait : _sidebarExpandedPortrait;
    final collapsedW = _sidebarCollapsed;
    final isTablet = MediaQuery.of(context).size.shortestSide >= 600;
    final dotSize = isLandscape ? 16.0 : isTablet ? 18.0 : 14.0;
    final labelFs = isLandscape ? 13.0 : isTablet ? 14.0 : 9.0;
    final editFs = isLandscape ? 12.0 : isTablet ? 13.0 : 9.0;
    final sectionFs = isLandscape ? 11.0 : isTablet ? 12.0 : 8.0;

    // The bar's width follows [_fold]; its content is laid out unfolded at
    // the unfolded width (cut by the bar meanwhile), folded at the bar's
    // width (centred in it). A swipe across the bar folds or unfolds it
    // under the finger; beyond 9 px the first axis there wins, so the
    // legend's own scroll keeps the vertical starts.
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(gestureSettings: const DeviceGestureSettings(touchSlop: 9)),
      child: GestureDetector(
        key: _barKey,
        // A touch shortcut: the chevron is the bar's way for a screen reader.
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        // The bar starts where the swipe is recognised (no jump of the 9 px);
        // where the finger landed says whether it is the period row's.
        onHorizontalDragDown: (d) => _barDownAt = d.globalPosition,
        onHorizontalDragStart: (d) => _barDragStart(d, expandedW - collapsedW),
        onHorizontalDragUpdate: (d) => _barDragUpdate(d, expandedW - collapsedW),
        onHorizontalDragEnd: _barDragEnd,
        onHorizontalDragCancel: _barDragCancel,
        child: AnimatedBuilder(
          animation: _fold,
          builder: (context, child) {
            final w = _barWidth(expandedW);
            final laid = showLabels ? expandedW : w;
            return SizedBox(
              key: const Key('tracker.bar'),
              width: w,
              child: ClipRect(child: OverflowBox(alignment: Alignment.topLeft, minWidth: laid, maxWidth: laid, child: child)),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Column(
          children: [
            // Toggle labels button
            PressScale(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleBar,
              child: SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4, top: 2),
                  child: Icon(
                    showLabels ? Icons.chevron_left : Icons.chevron_right,
                    size: 14,
                    color: AppColors.textMuted,
                    semanticLabel: lang.t(showLabels ? 'tracker.foldPanel' : 'tracker.unfoldPanel'),
                  ),
                ),
              ),
            ),

            // The period, and under it the selector (chantier 7).
            KeyedSubtree(key: _periodBoxKey, child: _periodRow(lang, unfolded: showLabels)),
            const SizedBox(height: 6),
            _levels(lang, unfolded: showLabels, fontSize: editFs),
            const SizedBox(height: 8),

            // What goes when the bar folds or unfolds fades meanwhile.
            Expanded(
              child: FadeTransition(
                opacity: _barFade,
                child: Column(
                  children: [
            // Legend section title
            _buildSectionHeader(lang.t('tracker.legend'), showLabels, sectionFs),

            // Legend dots + edit button
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: showLabels ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                  children: [
                    // Empty state hint
                    if (legends.isEmpty && showLabels)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          lang.t('tracker.addLegendsHint'),
                          style: AppFonts.dot(
                            fontSize: labelFs,
                            color: AppColors.textMuted,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (legends.isEmpty && !showLabels)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Icon(
                          Icons.arrow_downward,
                          size: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ...legends.map<Widget>((legend) {
                      final isSelected = _selectedLegendId == legend.id;
                      return PressScale(
                        key: _chipKey(legend.id),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          setState(() {
                            _selectedLegendId = isSelected ? null : legend.id;
                          });
                          context.read<AudioService?>()?.play(SoundCue.select);
                        },
                        child: Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: showLabels
                            ? Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isSelected ? AppColors.accent.withValues(alpha: 0.12) : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                  border: isSelected ? Border.all(color: AppColors.accent, width: 1.5) : null,
                                ),
                                child: Row(
                                mainAxisSize: MainAxisSize.max,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Container(
                                    width: dotSize,
                                    height: dotSize,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _parseHex(legend.color),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: MarqueeText(
                                      text: legend.label,
                                      style: AppFonts.dot(
                                        fontSize: labelFs,
                                        color: AppColors.text,
                                      ).copyWith(height: 1.0),
                                    ),
                                  ),
                                ],
                              ))
                            : Container(
                                padding: const EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: isSelected ? Border.all(color: AppColors.accent, width: 2) : null,
                                ),
                                child: Container(
                                  width: dotSize,
                                  height: dotSize,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _parseHex(legend.color),
                                  ),
                                ),
                              ),
                      ),
                      );
                    }),
                    // Edit button right after legends
                    const SizedBox(height: 4),
                    Center(child: _MaybePulse(
                      pulse: legends.isEmpty,
                      child: PressScale(
                        onTapAt: (at) {
                          _note(Usage.legendEditor);
                          LegendEditorDialog.show(context, pageId: _page.id, origin: at);
                        },
                        child: DashedBorder(
                        color: AppColors.inputBorder,
                        borderRadius: 4,
                        dashLength: 3,
                        gapLength: 2,
                        padding: EdgeInsets.symmetric(
                          horizontal: showLabels ? 8 : 4,
                          vertical: 5,
                        ),
                        child: showLabels
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.edit,
                                    size: 10,
                                    color: AppColors.accent,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    lang.t('tracker.editLegends'),
                                    style: AppFonts.pixel(
                                      fontSize: editFs,
                                      color: AppColors.accent,
                                    ),
                                  ),
                                ],
                              )
                            : Icon(
                                Icons.edit,
                                size: 12,
                                color: AppColors.accent,
                              ),
                      ),
                    ))),
                  ],
                ),
              ),
            ),

            // Today's dot: the daily action, apart from the legend tools.
            // Empty (dashed, "+") until the day is set, then in its color
            // with the grid's "today" ring. Tap = editor on today's date.
            // Right under the legend tools, well apart from the stats.
            _todayDot(label: lang.t('tracker.today'), showLabel: showLabels, fontSize: editFs, dotSize: dotSize),
            const SizedBox(height: 20),

            // Stats at bottom
            _buildSectionHeader(lang.t('tracker.stats'), showLabels, sectionFs),
            // A tracker « seulement quand » (chantier 5): how many times, and
            // since when — a streak means nothing there.
            if (_occasionalStats() case final occ?) ...[
              if (showLabels)
                Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  spacing: 12,
                  children: [
                    KeyedSubtree(
                      key: const Key('stats.count'),
                      child: _buildStat('${occ.count}', lang.t(occ.unit == RhythmUnit.times ? 'tracker.statTimes' : 'tracker.statDays'),
                          fontSize: isTablet && !isLandscape ? 13.0 : 15.0),
                    ),
                    if (occ.since case final since?)
                      KeyedSubtree(
                        key: const Key('stats.since'),
                        child: _buildStat(
                          since == 0 ? lang.t('tracker.statSinceToday') : lang.t('tracker.statSinceDays').replaceAll('{n}', '$since'),
                          lang.t('tracker.statSince'),
                          fontSize: isTablet && !isLandscape ? 13.0 : 15.0,
                        ),
                      ),
                  ],
                )
              else ...[
                KeyedSubtree(key: const Key('stats.count'), child: _buildMiniStat(Icons.repeat, '${occ.count}')),
                if (occ.since case final since?) ...[
                  const SizedBox(height: 2),
                  CustomPaint(
                    size: const Size(double.infinity, 1),
                    painter: _DashedLinePainter(color: AppColors.screenBorder),
                  ),
                  const SizedBox(height: 2),
                  KeyedSubtree(key: const Key('stats.since'), child: _buildMiniStat(Icons.history, '$since')),
                ],
              ],
            ] else if (showLabels && (isLandscape || isTablet)) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildStat('$filledDays', lang.t('tracker.statDays'), fontSize: isTablet && !isLandscape ? 13.0 : 15.0),
                  _buildStat('$streak', lang.t('tracker.statStreak'), fontSize: isTablet && !isLandscape ? 13.0 : 15.0),
                  _buildStat('$yearPercent%', lang.t('tracker.statYear'), fontSize: isTablet && !isLandscape ? 13.0 : 15.0),
                ],
              ),
            ] else if (showLabels) ...[
              _buildStat('$filledDays', lang.t('tracker.statDays')),
              _buildStat('$streak', lang.t('tracker.statStreak')),
              _buildStat('$yearPercent%', lang.t('tracker.statYear')),
            ] else ...[
              _buildMiniStat(Icons.grid_view, '$filledDays'),
              const SizedBox(height: 2),
              CustomPaint(
                size: const Size(double.infinity, 1),
                painter: _DashedLinePainter(color: AppColors.screenBorder),
              ),
              const SizedBox(height: 2),
              _buildMiniStat(Icons.local_fire_department, '$streak'),
              const SizedBox(height: 2),
              CustomPaint(
                size: const Size(double.infinity, 1),
                painter: _DashedLinePainter(color: AppColors.screenBorder),
              ),
              const SizedBox(height: 2),
              _buildMiniStat(Icons.percent, '$yearPercent'),
            ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
        ),
      ),
    );
  }

  /// The period at the head of the bar. Unfolded: its lines between the
  /// arrows, each fitted on its own, never cut short (amendment 12).
  /// Folded: the same words on their side, without arrows — the page turns
  /// by a swipe on the grid then.
  Widget _periodRow(LanguageProvider lang, {required bool unfolded}) {
    final p = _zoom.period;
    final words = periodLabel(lang.lang, p);
    // The arrows and Aujourd'hui slide the label the way the page went; a
    // change of level does not.
    final direction = switch (_zoom.lastCause) {
      ZoomCause.arrows || ZoomCause.today || ZoomCause.swipe => _zoom.arrowDirection,
      _ => 0,
    };
    if (!unfolded) {
      return ConstrainedBox(
        key: const Key('zoom.period'),
        constraints: const BoxConstraints(maxHeight: 88),
        child: RotatedBox(
          quarterTurns: 3,
          child: SlideSwitcher(
            direction: direction,
            distance: 12,
            child: Semantics(
              key: ValueKey(p),
              container: true,
              label: words,
              excludeSemantics: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(words, maxLines: 1, softWrap: false, style: AppFonts.pixel(fontSize: 9, color: AppColors.subtitle)),
              ),
            ),
          ),
        ),
      );
    }
    final style = AppFonts.dot(fontSize: 12, color: AppColors.subtitle);
    return SwipeNav(
      key: const Key('zoom.period'),
      arrowSize: 11,
      arrowColor: AppColors.accent,
      arrowPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      prevLabel: lang.t('zoom.previous'),
      nextLabel: lang.t('zoom.next'),
      onPrev: () => _zoom.shift(-1),
      onNext: () => _zoom.shift(1),
      // The box is always three lines high, the most a period takes (a
      // week): the year's one line and the month's two sit in its middle,
      // so neither the arrows nor the selector under it move from a view to
      // another (Charles, 2026-12-10). Three real lines, never a height in
      // points: it follows the phone's text size.
      center: Flexible(
        child: Stack(
          alignment: Alignment.center,
          children: [
            ExcludeSemantics(
              child: Opacity(
                opacity: 0,
                child: Column(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < 3; i++) Text('0', maxLines: 1, style: style)]),
              ),
            ),
            SlideSwitcher(
              direction: direction,
              distance: 12,
              child: Semantics(
                key: ValueKey(p),
                container: true,
                label: words,
                excludeSemantics: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final line in periodLines(lang.lang, p))
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(line, maxLines: 1, softWrap: false, style: style),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The selector: ANNÉE · MOIS · SEMAINE stacked, A · M · S folded; the
  /// level shown marked as the app's active buttons are.
  Widget _levels(LanguageProvider lang, {required bool unfolded, required double fontSize}) {
    Widget level(ZoomLevel l, String word, String letter) {
      final on = _zoom.period.level == l;
      void go() => _zoom.zoomTo(l);
      return Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Semantics(
          key: Key('zoom.level.${l.name}'),
          container: true,
          button: true,
          selected: on,
          label: word,
          onTap: go,
          excludeSemantics: true,
          child: PressScale(
            behavior: HitTestBehavior.opaque,
            onTap: go,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? AppColors.tabActive : AppColors.tab,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: on ? AppColors.tabActiveBorder : AppColors.tabBorder, width: on ? 2 : 1),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(unfolded ? word : letter, maxLines: 1, softWrap: false,
                    style: AppFonts.pixel(fontSize: fontSize, color: on ? AppColors.accent : AppColors.textMuted)),
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: lang.t('zoom.levels'),
      child: Column(
        children: [
          level(ZoomLevel.year, lang.t('zoom.year'), lang.t('zoom.yearShort')),
          level(ZoomLevel.month, lang.t('zoom.month'), lang.t('zoom.monthShort')),
          level(ZoomLevel.week, lang.t('zoom.week'), lang.t('zoom.weekShort')),
        ],
      ),
    );
  }

  /// Today's dot, the sidebar's primary action. Shows the color set for
  /// today on this tracker (any displayed year), or an empty dashed dot
  /// with a "+" when nothing is set yet. Framed like Edit, bigger.
  Widget _todayDot({
    required String label,
    required bool showLabel,
    required double fontSize,
    required double dotSize,
  }) {
    final today = widget.now();
    final color = context
        .read<CellsProvider>()
        .cellsFor(_page.id, today.year)
        ?.get(today.month, today.day)
        ?.color;
    final big = showLabel ? dotSize * 1.8 : dotSize * 1.3;
    final dot = color != null
        ? Container(
            width: big + 6,
            height: big + 6,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.accent, width: 1.5),
            ),
            child: Container(
              decoration: BoxDecoration(shape: BoxShape.circle, color: _parseHex(color)),
            ),
          )
        : CustomPaint(
            painter: _DashedCirclePainter(color: AppColors.accent),
            child: Container(
              width: big + 6,
              height: big + 6,
              alignment: Alignment.center,
              child: Icon(Icons.add, size: big * 0.6, color: AppColors.accent),
            ),
          );
    return Semantics(
      key: _todayKey,
      button: true,
      child: PressScale(
        onTap: () {
          _note(Usage.fillToday); // the button itself, not a reminder's path
          unawaited(_openToday());
        },
        child: DashedBorder(
          color: AppColors.inputBorder,
          borderRadius: 6,
          dashLength: 3,
          gapLength: 2,
          // The same breath on all sides, plus a hair at the bottom: text under a
          // dot reads as sitting low, the eye wants a touch more below it.
          padding: showLabel ? const EdgeInsets.fromLTRB(8, 8, 8, 10) : const EdgeInsets.all(5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              dot,
              if (showLabel) ...[
                const SizedBox(height: 4),
                // Whole, shrunk to the box if need be: « Aujourd'hui » is wider
                // than a phone's sidebar in the pixel font.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    // A tight line box, or the theme's line height would leave
                    // more room under the glyphs than above the dot.
                    style: AppFonts.pixel(fontSize: fontSize, color: AppColors.accent).copyWith(height: 1.0),
                    maxLines: 1,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String label, bool expanded, [double fontSize = 9]) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        children: [
          if (expanded) ...[
            Text(
              label,
              style: AppFonts.pixel(
                fontSize: fontSize,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 3),
            FractionallySizedBox(
              widthFactor: 0.5,
              child: CustomPaint(
                size: const Size(double.infinity, 1),
                painter: _DashedLinePainter(color: AppColors.screenBorder),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMiniStat(IconData icon, String value) {
    return Column(
      children: [
        Icon(icon, size: 12, color: AppColors.textMuted),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppFonts.pixel(fontSize: 12, color: AppColors.title),
        ),
      ],
    );
  }

  Widget _buildStat(String value, String label, {double fontSize = 13}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Column(
        children: [
          // One line, shrunk to the column if need be: « aujourd'hui » in the
          // pixel font is wider than a phone's sidebar.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: AppFonts.pixel(fontSize: fontSize, color: AppColors.title),
            ),
          ),
          Text(
            label,
            style: AppFonts.dot(fontSize: fontSize * 0.7, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  bool _isLeapYear(int year) {
    return (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0);
  }
}

/// Pulses its child with a subtle opacity animation when [pulse] is true.
class _MaybePulse extends StatefulWidget {
  final bool pulse;
  final Widget child;

  const _MaybePulse({required this.pulse, required this.child});

  @override
  State<_MaybePulse> createState() => _MaybePulseState();
}

class _MaybePulseState extends State<_MaybePulse>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    if (widget.pulse) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _MaybePulse old) {
    super.didUpdateWidget(old);
    if (widget.pulse && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.pulse && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.pulse) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: 0.4 + 0.6 * (1 - _controller.value),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Dashed circle for the empty "today" dot (DashedBorder only does rounded rects).
class _DashedCirclePainter extends CustomPainter {
  final Color color;
  const _DashedCirclePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2 - 1;
    const dashes = 14;
    const gapRatio = 0.4;
    final step = 2 * math.pi / dashes;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        i * step,
        step * (1 - gapRatio),
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashedCirclePainter old) => old.color != color;
}

class _DashedLinePainter extends CustomPainter {
  final Color color;

  _DashedLinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 0.5;

    double x = 0;
    const dash = 3.0;
    const gap = 2.0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, 0), Offset((x + dash).clamp(0, size.width), 0), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_DashedLinePainter old) => old.color != color;
}

/// The fade of what goes as the bar folds or unfolds: whole at its own end,
/// gone at 45 % of the way from it (both sides of the half are empty).
class _FoldFade extends Animation<double> with AnimationWithParentMixin<double> {
  _FoldFade(this.parent);

  @override
  final Animation<double> parent;

  @override
  double get value {
    final f = parent.value;
    return 1 - smoothstep(0, 0.45, f >= 0.5 ? 1 - f : f);
  }
}
