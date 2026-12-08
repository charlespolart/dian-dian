import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/zoom.dart';
import '../models/cell_change.dart';
import '../theme/motion.dart';
import 'day_lists.dart';
import 'grid_geometry.dart';
import 'slide_switcher.dart';
import 'tracker_grid.dart';
import 'zoom_paths.dart';

/// The zoom of a tracker (chantier 7): which period is shown, and the stage
/// that shows it — the year grid, a month list or a week list — and plays
/// the path from one level to the next.

/// What changed the period.
enum ZoomCause { pinch, selector, letter, swipe, arrows, today }

/// One acquired change of period.
class ZoomChange {
  final ZoomPeriod from;
  final ZoomPeriod to;
  final ZoomCause cause;

  const ZoomChange(this.from, this.to, this.cause);

  @override
  String toString() => 'ZoomChange($from → $to, ${cause.name})';
}

/// What plays a path between two periods (the stage, once attached).
abstract interface class _ZoomPlayer {
  Future<void> play(ZoomPeriod from, ZoomPeriod to);
}


/// The period shown and how it changes. [period] is the acquired one: it
/// changes — and [onChanged] fires once — at the touch of the selector, a
/// letter, an arrow or Aujourd'hui, and at a release that finishes a pinch
/// or a swipe; the path that follows is only drawn.
class ZoomController extends ChangeNotifier {
  ZoomController(ZoomPeriod initial, {required this.pageId, required this.now})
      : _period = initial,
        _wideness = ValueNotifier(initial.level == ZoomLevel.year ? 0 : 1) {
    _remember(initial);
  }

  /// The tracker shown: each one remembers its own months.
  final String pageId;
  final DateTime Function() now;

  ZoomPeriod _period;
  ZoomPeriod get period => _period;

  /// 0 at the year, 1 at the month and the week, the path's `t` between the
  /// year and the month: the shell's width reads it.
  final ValueNotifier<double> _wideness;
  ValueListenable<double> get wideness => _wideness;

  /// A path playing: nothing else changes the period meanwhile.
  bool _playing = false;
  bool get busy => _playing;

  /// The fingers have moved in this sequence: no tap on a day or a letter.
  bool get tapsBlocked => false;

  /// What changed the period last.
  ZoomCause? _cause;
  ZoomCause? get lastCause => _cause;

  /// The sign of the last page change (the arrows, Aujourd'hui, a swipe).
  int _arrowDirection = 0;
  int get arrowDirection => _arrowDirection;

  void Function(ZoomChange change)? onChanged;

  /// A pinch has just passed half its path (a light haptic).
  VoidCallback? onHalf;

  _ZoomPlayer? _player;
  bool _disposed = false;

  /// The last month opened in each year of each tracker, since the app
  /// started (memory only).
  static final Map<String, Map<int, int>> _opened = {};

  @visibleForTesting
  static void debugForget() => _opened.clear();

  void _remember(ZoomPeriod p) {
    if (p.level != ZoomLevel.year) (_opened[pageId] ??= {})[p.year] = p.month;
  }

  ZoomPeriod _target(ZoomLevel level, int? month) {
    final p = _period;
    final today = now();
    // From the year: the letter's month, else the last opened in that year,
    // else today's month number in it.
    final (y, m) = p.level == ZoomLevel.year ? (p.year, month ?? _opened[pageId]?[p.year] ?? today.month) : (p.year, p.month);
    return switch (level) {
      ZoomLevel.year => ZoomPeriod.year(p.year),
      ZoomLevel.month => ZoomPeriod.month(y, m),
      ZoomLevel.week => ZoomPeriod.week(defaultWeek(y, m, today), year: y, month: m),
    };
  }

  void _acquire(ZoomPeriod to, ZoomCause cause) {
    final from = _period;
    _period = to;
    _cause = cause;
    _remember(to);
    onChanged?.call(ZoomChange(from, to, cause));
    notifyListeners();
  }

  /// To [level]: from the year, [month] (a letter) or the month it
  /// remembers; from the month, its default week; from the week, the month
  /// it came from. Two levels pass through the month. Nothing while [busy]
  /// or at the same level.
  void zoomTo(ZoomLevel level, {ZoomCause cause = ZoomCause.selector, int? month}) {
    if (busy || level == _period.level) return;
    final from = _period;
    final to = _target(level, month);
    _acquire(to, cause);
    final player = _player;
    final end = to.level == ZoomLevel.year ? 0.0 : 1.0;
    if (player == null) {
      _wideness.value = end;
      return;
    }
    _playing = true;
    notifyListeners();
    player.play(from, to).whenComplete(() {
      if (_disposed) return;
      _playing = false;
      _wideness.value = end;
      notifyListeners();
    });
  }

  /// The next or previous page of the same level (the period's arrows).
  void shift(int dir) {
    if (busy || dir == 0) return;
    _arrowDirection = dir.sign;
    _acquire(_period.shifted(dir), ZoomCause.arrows);
  }

  /// Straight to [to] (Aujourd'hui), sliding the way it lies.
  void goTo(ZoomPeriod to) {
    if (busy || to == _period) return;
    _arrowDirection = pageDirection(_period, to);
    _acquire(to, ZoomCause.today);
    _wideness.value = to.level == ZoomLevel.year ? 0 : 1;
  }

  @override
  void dispose() {
    _disposed = true;
    _wideness.dispose();
    super.dispose();
  }
}

enum _Way { year, month }

/// What the zoom shows, inside its box: the year grid, a month list or a
/// week list at rest — the page sliding when the arrows or Aujourd'hui turn
/// it — and, between two levels, the path that joins them.
class ZoomStage extends StatefulWidget {
  final ZoomController controller;

  /// The year's grid; [live] is the page shown (anchors, chrome, pop), not
  /// a neighbour coming in under the finger.
  final Widget Function(BuildContext context, int year, bool live) yearView;
  final DayReader read;
  final void Function(DateTime day, Offset global) onDay;

  /// The grid's label style at a size (the stage merges it with the
  /// ambient one, as a `Text` does).
  final TextStyle Function(double size) labelStyle;
  final CellChange? pop;
  final bool Function(DateTime day)? outlined;
  final Color? outlineColor;
  final DayLook Function(DateTime day)? dayLook;

  /// The grid's chrome (its reveal after the morph); null: visible.
  final Animation<double>? chrome;

  const ZoomStage({
    super.key,
    required this.controller,
    required this.yearView,
    required this.read,
    required this.onDay,
    required this.labelStyle,
    this.pop,
    this.outlined,
    this.outlineColor,
    this.dayLook,
    this.chrome,
  });

  /// [style] as a `Text` here would draw it: merged with the ambient style.
  static TextStyle labelStyleOf(BuildContext context, TextStyle style) => DefaultTextStyle.of(context).style.merge(style);

  @override
  State<ZoomStage> createState() => ZoomStageState();
}

class ZoomStageState extends State<ZoomStage> with TickerProviderStateMixin implements _ZoomPlayer {
  // One controller per path: year ↔ month, month ↔ week.
  late final AnimationController _yearT = AnimationController(vsync: this)..addListener(_followYear);
  late final AnimationController _monthT = AnimationController(vsync: this);

  /// The path on screen (null: a page at rest), its month and week.
  _Way? _way;
  int _year = 0;
  int _month = 1;
  DateTime _monday = DateTime.utc(2000);

  /// The target's light along the path: on the way in only.
  double Function(double e) _lit = _on;
  static double _on(double e) => 1;
  static double _off(double e) => 0;

  /// Bumped at each change of page that must not slide (amendment 10): the
  /// switcher is mounted again, with the new page alone.
  int _jumps = 0;
  late ZoomPeriod _shown;
  YearPathPainter? _painter;

  /// The path's `t` while a path is on screen, else null.
  @visibleForTesting
  double? get debugPath => switch (_way) {
        _Way.year => _yearT.value,
        _Way.month => _monthT.value,
        null => null,
      };

  @override
  void initState() {
    super.initState();
    _attach(widget.controller);
  }

  @override
  void didUpdateWidget(ZoomStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _detach(oldWidget.controller);
      _yearT.stop();
      _monthT.stop();
      _way = null;
      _attach(widget.controller);
    }
  }

  @override
  void dispose() {
    _detach(widget.controller);
    _yearT.dispose();
    _monthT.dispose();
    _painter?.dispose();
    super.dispose();
  }

  void _attach(ZoomController c) {
    c._player = this;
    c.addListener(_onController);
    _shown = c.period;
  }

  void _detach(ZoomController c) {
    if (c._player == this) c._player = null;
    c.removeListener(_onController);
  }

  void _onController() {
    final c = widget.controller;
    if (c.period != _shown) {
      if (c.lastCause != ZoomCause.arrows && c.lastCause != ZoomCause.today) _jumps++;
      _shown = c.period;
    }
    setState(() {});
  }

  void _followYear() {
    if (_way == _Way.year) widget.controller._wideness.value = _yearT.value;
  }

  @override
  Future<void> play(ZoomPeriod from, ZoomPeriod to) async {
    // Reduced motion: the new view at once.
    if (!mounted || AppMotion.reduced(context)) return;
    final two = (from.level.depth - to.level.depth).abs() == 2;
    final close = from.level == ZoomLevel.week ? from : to;
    final mid = ZoomPeriod.month(close.year, close.month);
    final steps = two ? [(from, mid), (mid, to)] : [(from, to)];
    try {
      for (var i = 0; i < steps.length; i++) {
        // One level: 440 ms in and out; two: 320 ms speeding up to the
        // month, 320 ms slowing down beyond it.
        final (duration, curve) = two ? (AppMotion.zoomStep, i == 0 ? Curves.easeInCubic : Curves.easeOutCubic) : (AppMotion.zoomPath, Curves.easeInOutCubic);
        await _step(steps[i].$1, steps[i].$2, duration, curve);
        if (!mounted) return;
      }
    } on TickerCanceled {
      return;
    } finally {
      if (mounted) setState(() => _way = null);
    }
  }

  Future<void> _step(ZoomPeriod a, ZoomPeriod b, Duration duration, Curve curve) {
    final inward = b.level.depth > a.level.depth;
    final wide = inward ? a : b;
    final close = inward ? b : a;
    setState(() {
      if (wide.level == ZoomLevel.year) {
        _way = _Way.year;
        _year = close.year;
        _month = close.month;
      } else {
        _way = _Way.month;
        _year = wide.year;
        _month = wide.month;
        _monday = close.monday;
      }
      _lit = inward ? _on : _off;
    });
    final t = _way == _Way.year ? _yearT : _monthT;
    t.value = inward ? 0 : 1;
    return t.animateTo(inward ? 1 : 0, duration: duration, curve: curve).orCancel;
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final today = c.now();
    // The fingers come in task 8, through this listener, above whatever the
    // page does with a touch.
    return Listener(
      behavior: HitTestBehavior.translucent,
      child: ClipRect(
        child: IgnorePointer(
          ignoring: c.busy,
          child: LayoutBuilder(
            builder: (context, box) {
              final size = box.biggest;
              return switch (_way) {
                _Way.year => _yearPath(context, size, today),
                _Way.month => _monthPath(size, today),
                null => KeyedSubtree(
                    key: ValueKey(_jumps),
                    child: SlideSwitcher(
                      direction: c.arrowDirection,
                      expand: true,
                      child: KeyedSubtree(key: ValueKey(c.period), child: _page(context, c.period, today)),
                    ),
                  ),
              };
            },
          ),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, ZoomPeriod p, DateTime today) => switch (p.level) {
        ZoomLevel.year => Center(child: widget.yearView(context, p.year, true)),
        ZoomLevel.month => MonthList(year: p.year, month: p.month, read: widget.read, today: today, onDay: widget.onDay, pop: widget.pop, dayLook: widget.dayLook),
        ZoomLevel.week => WeekList(monday: p.monday, read: widget.read, today: today, onDay: widget.onDay, pop: widget.pop, dayLook: widget.dayLook),
      };

  Widget _yearPath(BuildContext context, Size size, DateTime today) {
    final scaler = MediaQuery.textScalerOf(context);
    final layout = TrackerGrid.layout(BoxConstraints.loose(size), scaler);
    final g = layout.geometry;
    final path = YearMonthPath(
      grid: g,
      labelSize: layout.labelSize,
      origin: Offset((size.width - g.size.width) / 2, (size.height - g.size.height) / 2),
      list: MonthListLayout.of(size, daysInMonth(_month, _year)),
      month: _month,
      width: size.width,
    );
    final old = _painter;
    final painter = _painter = YearPathPainter(
      t: _yearT,
      path: (_) => path,
      year: _year,
      read: widget.read,
      today: today,
      labelStyle: ZoomStage.labelStyleOf(context, widget.labelStyle(layout.labelSize)),
      textScaler: scaler,
      outlined: widget.outlined,
      outlineColor: widget.outlineColor,
      dayLook: widget.dayLook,
      chrome: widget.chrome,
      lit: _lit,
    );
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    return Stack(
      children: [
        Positioned.fill(child: CustomPaint(key: const Key('zoom.path.year'), painter: painter)),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _yearT,
            builder: (context, _) => MonthList(
              year: _year,
              month: _month,
              read: widget.read,
              today: today,
              onDay: widget.onDay,
              parts: path.parts(_yearT.value),
              dots: path.dots(_yearT.value),
              dayLook: widget.dayLook,
            ),
          ),
        ),
      ],
    );
  }

  Widget _monthPath(Size size, DateTime today) {
    final path = MonthWeekPath(month: MonthListLayout.of(size, daysInMonth(_month, _year)), year: _year, monthNo: _month, week: WeekListLayout.of(size), monday: _monday);
    return AnimatedBuilder(
      animation: _monthT,
      builder: (context, _) {
        final e = _monthT.value;
        final lit = _lit(e);
        return Stack(
          key: const Key('zoom.path.month'),
          children: [
            Positioned.fill(
              child: MonthList(
                year: _year,
                month: _month,
                read: widget.read,
                today: today,
                onDay: widget.onDay,
                rowMotion: (d) => path.row(d, e, lit: lit),
                dayLook: widget.dayLook,
              ),
            ),
            Positioned.fill(
              child: WeekList(
                monday: _monday,
                read: widget.read,
                today: today,
                onDay: widget.onDay,
                parts: path.parts(e),
                dots: path.dots(e),
                solo: path.solo,
                dayLook: widget.dayLook,
              ),
            ),
          ],
        );
      },
    );
  }
}
