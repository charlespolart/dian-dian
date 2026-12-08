import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/zoom.dart';
import '../models/cell_change.dart';
import '../providers/language_provider.dart';
import '../theme/app_theme.dart';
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

  /// A path playing, or a pinch or a swipe under the fingers and its end:
  /// nothing else changes the period meanwhile (amendment 9d).
  bool _playing = false;
  bool _held = false;
  bool get busy => _playing || _held;

  /// A finger has moved past 9 px in this sequence, a second one has
  /// landed, or the sequence began while [busy]: no tap on a day or a
  /// letter until all its fingers are up. Always while [busy].
  bool _tapsBlocked = false;
  bool get tapsBlocked => _tapsBlocked || busy;

  void _hold(bool held) {
    if (_held == held || _disposed) return;
    _held = held;
    notifyListeners();
  }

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

/// What a sequence of fingers has become: not yet decided (one finger under
/// 9 px), a page swipe, a pinch, or nothing until all are up.
enum _Touch { none, pending, swipe, pinch, dead }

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
  // The year path's labels, kept while their style and scaler hold: the
  // painter is made anew when the stage's width changes along the path.
  PathLabels? _labels;

  // The fingers on the stage, by pointer, where they are.
  final Map<int, Offset> _fingers = {};
  // This sequence began while busy: ignored whole (amendment 9d).
  bool _ignored = false;
  _Touch _touch = _Touch.none;
  Offset _downAt = Offset.zero;
  VelocityTracker? _tracker;

  // The page under the finger: its offset, the page it moves (null: at
  // rest), the side the next one comes from once released, the stage's width.
  late final AnimationController _slide = AnimationController.unbounded(vsync: this);
  // The way the finger had gone when its swipe was recognised: the page
  // starts from there (no jump of the 9 px), the turn counts it.
  double _slip = 0;
  ZoomPeriod? _from;
  int? _side;
  double _width = 0;
  Size _size = Size.zero;

  // The pinch: its two fingers, the spread it started from, the targets
  // picked once under their midpoint, the way its path goes (1 toward the
  // closer level, −1 toward the wider, null not yet), whether that way is
  // an end with no path, and how far along it is.
  int? _pa;
  int? _pb;
  // A trackpad's pinch (an iPad's keyboard): its pointer, while it lasts.
  int? _pad;
  double _d0 = 1;
  int _targetMonth = 1;
  DateTime _targetMonday = DateTime.utc(2000);
  int? _pinchWay;
  bool _pinchEnd = false;
  double _q = 0;

  // The hint over the stage (null: none); « on » once past half.
  String? _hint;
  bool _hintOn = false;
  Timer? _hintTimer;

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
    _slide.dispose();
    _hintTimer?.cancel();
    _painter?.dispose();
    _labels?.dispose();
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
      // The arrows and Aujourd'hui slide; a swipe has moved the page itself
      // and mounts the new one when it settles.
      if (c.lastCause case ZoomCause.pinch || ZoomCause.selector || ZoomCause.letter) _jumps++;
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

  /// A day touched: nothing while the fingers have done something else in
  /// this sequence, or while a path plays.
  void _onDay(DateTime day, Offset at) {
    if (!widget.controller.tapsBlocked) widget.onDay(day, at);
  }

  void _down(PointerDownEvent e) {
    final c = widget.controller;
    if (_fingers.isEmpty) {
      _ignored = c.busy;
      c._tapsBlocked = _ignored;
      _touch = _Touch.pending;
      _downAt = e.localPosition;
      _tracker = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, e.position);
    }
    _fingers[e.pointer] = e.localPosition;
    if (_ignored) return;
    if (_fingers.length > 1) c._tapsBlocked = true;
    if (_fingers.length == 2) _secondFinger();
  }

  void _move(PointerMoveEvent e) {
    if (!_fingers.containsKey(e.pointer)) return;
    _fingers[e.pointer] = e.localPosition;
    if (_ignored) return;
    final c = widget.controller;
    switch (_touch) {
      case _Touch.pending when _fingers.length == 1:
        _tracker?.addPosition(e.timeStamp, e.position);
        final d = e.localPosition - _downAt;
        if (d.distance <= 9) return;
        c._tapsBlocked = true;
        // Sideways turns the page; any other way, nothing at all. Nor while
        // a path plays that began after this finger landed (the selector).
        if (d.dx.abs() > d.dy.abs() && !c._playing) {
          _touch = _Touch.swipe;
          _from = c.period;
          _side = null;
          _slip = d.dx;
          c._hold(true);
          _slide.value = 0;
        } else {
          _touch = _Touch.dead;
        }
      case _Touch.swipe:
        _tracker?.addPosition(e.timeStamp, e.position);
        _slide.value = (e.localPosition - _downAt).dx - _slip;
      case _Touch.pinch when e.pointer == _pa || e.pointer == _pb:
        _pinchTo((_fingers[_pa]! - _fingers[_pb]!).distance / _d0);
      default:
    }
  }

  void _up(PointerEvent e) {
    if (_fingers.remove(e.pointer) == null) return;
    if (!_ignored && _touch == _Touch.swipe) _releaseSwipe(cancelled: e is PointerCancelEvent);
    if (!_ignored && _touch == _Touch.pinch && (e.pointer == _pa || e.pointer == _pb)) _releasePinch(cancelled: e is PointerCancelEvent);
    if (_fingers.isEmpty) {
      _ignored = false;
      _touch = _Touch.none;
      // The sequence's own taps fire during this up's dispatch (the arena's
      // sweep, after this listener): once they have, a tap from a screen
      // reader or switch access — no finger — goes through again.
      final c = widget.controller;
      scheduleMicrotask(() {
        if (_fingers.isEmpty) c._tapsBlocked = false;
      });
    }
  }

  /// A trackpad's pinch: its scale is the fingers' spread over the start's,
  /// as on the screen. Nothing while fingers are down or the zoom is busy.
  void _padStart(PointerPanZoomStartEvent e) {
    final c = widget.controller;
    if (_fingers.isNotEmpty || _pad != null || c.busy) return;
    _pad = e.pointer;
    _touch = _Touch.pinch;
    _pick(e.localPosition);
    _pinchWay = null;
    _pinchEnd = false;
    _q = 0;
    c._hold(true);
  }

  void _padUpdate(PointerPanZoomUpdateEvent e) {
    if (e.pointer == _pad) _pinchTo(e.scale);
  }

  void _padEnd(PointerPanZoomEndEvent e) {
    if (e.pointer != _pad) return;
    _pad = null;
    _releasePinch(cancelled: false);
    if (_fingers.isEmpty) _touch = _Touch.none;
  }

  /// A second finger: the page under the first goes back at once, and a
  /// pinch begins — unless the first had already gone some other way.
  void _secondFinger() {
    final was = _touch;
    if (was == _Touch.swipe) _dropSwipe();
    // A path playing that began after the first finger landed (the
    // selector, a letter): the sequence does nothing.
    if ((was != _Touch.pending && was != _Touch.swipe) || widget.controller._playing) {
      _touch = _Touch.dead;
      return;
    }
    _touch = _Touch.pinch;
    final ids = _fingers.keys.toList();
    _pa = ids[0];
    _pb = ids[1];
    final a = _fingers[_pa]!, b = _fingers[_pb]!;
    _d0 = math.max(24.0, (a - b).distance);
    _pick((a + b) / 2);
    _pinchWay = null;
    _pinchEnd = false;
    _q = 0;
    widget.controller._hold(true);
  }

  /// The targets under the fingers' midpoint, chosen once: the month's
  /// column in the year, the week of the row's day in the month.
  void _pick(Offset mid) {
    final p = widget.controller.period;
    switch (p.level) {
      case ZoomLevel.year:
        final g = TrackerGrid.layout(BoxConstraints.loose(_size), MediaQuery.textScalerOf(context)).geometry;
        final left = (_size.width - g.size.width) / 2 + g.labelColWidth;
        _targetMonth = (((mid.dx - left) / g.cellSize).floor() + 1).clamp(1, 12);
      case ZoomLevel.month:
        final n = daysInMonth(p.month, p.year);
        final row = ((mid.dy / MonthListLayout.of(_size, n).rowHeight).floor() + 1).clamp(1, n);
        _targetMonday = mondayOf(dayOf(p.year, p.month, row));
      case ZoomLevel.week:
    }
  }

  /// Where a pinch leads: toward the closer level ([way] 1), its target;
  /// toward the wider (−1), the month the week came from or the year.
  ZoomPeriod _pinchTarget(int way) {
    final p = widget.controller.period;
    if (way == 1) {
      return p.level == ZoomLevel.year
          ? ZoomPeriod.month(p.year, _targetMonth)
          : ZoomPeriod.week(_targetMonday, year: p.year, month: p.month);
    }
    return p.level == ZoomLevel.week ? ZoomPeriod.month(p.year, p.month) : ZoomPeriod.year(p.year);
  }

  /// The spread over the spread at the start: only that counts.
  void _pinchTo(double s) {
    final c = widget.controller;
    final dir = pinchDirection(s);
    // Past the start and the dead zone the other way: this path ends,
    // nothing acquired, and the other one starts where it exists.
    if (_pinchWay != null && dir != null && dir != _pinchWay) {
      _endPinchPath();
      _pinchWay = null;
    }
    if (_pinchWay == null) {
      if (dir == null) return;
      _pinchWay = dir;
      final level = c.period.level;
      _pinchEnd = (dir == 1 && level == ZoomLevel.week) || (dir == -1 && level == ZoomLevel.year);
      if (_pinchEnd) {
        _say(dir == 1 ? 'zoom.closest' : 'zoom.wholeYear');
        return;
      }
      if (!AppMotion.reduced(context)) _beginPinchPath(dir);
    }
    if (_pinchEnd) return;
    final q = dir == _pinchWay ? pinchProgress(s) : 0.0;
    if ((q >= 0.5) != (_q >= 0.5)) c.onHalf?.call();
    _q = q;
    final t = _pinchWay == 1 ? q : 1 - q;
    if (_way == _Way.year) _yearT.value = t;
    if (_way == _Way.month) _monthT.value = t;
    _sayProgress();
  }

  void _beginPinchPath(int dir) {
    final p = widget.controller.period;
    final to = _pinchTarget(dir);
    final (wide, close) = dir == 1 ? (p, to) : (to, p);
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
      _lit = dir == 1 ? _on : _off;
    });
    (_way == _Way.year ? _yearT : _monthT).value = dir == 1 ? 0 : 1;
  }

  void _endPinchPath() {
    _q = 0;
    _pinchEnd = false;
    _hint = null;
    if (_way != null) setState(() => _way = null);
    widget.controller._wideness.value = widget.controller.period.level == ZoomLevel.year ? 0 : 1;
  }

  /// The hint for the pinch's way and progress.
  void _sayProgress() {
    final lang = Provider.of<LanguageProvider>(context, listen: false).lang;
    final p = widget.controller.period;
    final on = _q >= 0.5;
    if (_pinchWay == 1) {
      final target = p.level == ZoomLevel.year
          ? monthName(lang, _targetMonth)
          : LanguageProvider.textOf(lang, 'zoom.hint.weekOf')!.replaceAll('{date}', weekOfLabel(lang, _targetMonday));
      _say(on ? 'zoom.hint.intoRelease' : 'zoom.hint.into', target: target, on: on);
    } else {
      final back = p.level == ZoomLevel.week ? 'zoom.hint.backMonth' : 'zoom.hint.backYear';
      _say(on ? '${back}Release' : back, on: on);
    }
  }

  void _say(String key, {String target = '', bool on = false}) {
    final lang = Provider.of<LanguageProvider>(context, listen: false).lang;
    final text = LanguageProvider.textOf(lang, key)!.replaceAll('{target}', target);
    _hintTimer?.cancel();
    if (text == _hint && on == _hintOn) return;
    setState(() {
      _hint = text;
      _hintOn = on;
    });
  }

  /// A pinch finger lifted: past half, the new period is acquired and the
  /// path finishes from where it is; else it goes back, nothing acquired —
  /// as for a cancelled pointer. An end's hint lingers a while.
  void _releasePinch({required bool cancelled}) {
    final c = widget.controller;
    _touch = _Touch.dead;
    if (_pinchEnd) {
      _hintTimer?.cancel();
      _hintTimer = Timer(AppMotion.hintLinger, () {
        if (mounted) setState(() => _hint = null);
      });
      c._hold(false);
      return;
    }
    setState(() => _hint = null);
    final way = _pinchWay;
    if (way == null) {
      c._hold(false);
      return;
    }
    final done = !cancelled && _q >= 0.5;
    if (done) c._acquire(_pinchTarget(way), ZoomCause.pinch);
    final end = c.period.level == ZoomLevel.year ? 0.0 : 1.0;
    final ctrl = switch (_way) {
      _Way.year => _yearT,
      _Way.month => _monthT,
      null => null,
    };
    if (ctrl == null) {
      // Reduced motion: no path was drawn; the new view at once.
      c._wideness.value = end;
      c._hold(false);
      return;
    }
    final closer = way == 1 ? done : !done;
    if (way == 1 && !done) {
      // Coming back from toward the target: its light goes with it.
      final from = ctrl.value;
      setState(() => _lit = (e) => from > 0 ? (e / from).clamp(0.0, 1.0) : 0);
    }
    ctrl
        .animateTo(closer ? 1 : 0, duration: AppMotion.of(context, AppMotion.zoomRelease(done ? 1 - _q : _q)), curve: Curves.easeOutCubic)
        .whenCompleteOrCancel(() {
      if (!mounted) return;
      setState(() => _way = null);
      c._wideness.value = end;
      c._hold(false);
    });
  }

  void _dropSwipe() {
    _slide.stop();
    _slide.value = 0;
    _from = null;
    _side = null;
    widget.controller._hold(false);
  }

  /// The finger lifted: the page turns past 30 % of the width, or past 30 px
  /// thrown the same way; else it comes back. A cancelled pointer comes back.
  void _releaseSwipe({required bool cancelled}) {
    final c = widget.controller;
    final x = _slide.value;
    // The finger's whole way decides (the spec's 30 % and 30 px).
    final travel = x + _slip;
    final side = travel < 0 ? 1 : -1;
    _side = side;
    _touch = _Touch.dead;
    final velocity = cancelled ? 0.0 : (_tracker?.getVelocity().pixelsPerSecond.dx ?? 0) / 1000;
    final TickerFuture done;
    if (!cancelled && _width > 0 && pageTurns(offset: travel, width: _width, velocity: velocity)) {
      c._arrowDirection = side;
      c._acquire(_from!.shifted(side), ZoomCause.swipe);
      final remaining = 1 - (x.abs() / _width).clamp(0.0, 1.0);
      done = _slide.animateTo(-side * _width, duration: AppMotion.of(context, AppMotion.pageSettle(remaining)), curve: Curves.easeOutCubic);
    } else {
      done = _slide.animateTo(0, duration: AppMotion.of(context, AppMotion.pageBack), curve: Curves.easeOutCubic);
    }
    done.whenCompleteOrCancel(_settled);
  }

  /// The page has settled: the new one alone at rest, mounted again so that
  /// it does not slide in a second time.
  void _settled() {
    if (!mounted || _from == null) return;
    setState(() {
      _from = null;
      _side = null;
      _slide.value = 0;
      _jumps++;
    });
    widget.controller._hold(false);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final today = c.now();
    // The fingers, above whatever the page does with a touch.
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      onPointerPanZoomStart: _padStart,
      onPointerPanZoomUpdate: _padUpdate,
      onPointerPanZoomEnd: _padEnd,
      child: ClipRect(
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
          ignoring: c.busy,
          child: LayoutBuilder(
            builder: (context, box) {
              final size = box.biggest;
              _width = size.width;
              _size = size;
              return switch (_way) {
                _Way.year => _yearPath(context, size, today),
                _Way.month => _monthPath(size, today),
                null => _pages(context, size, today),
              };
            },
          ),
        ),
            if (_hint case final hint?) Positioned(top: 8, left: 8, right: 8, child: IgnorePointer(child: Center(child: _pill(hint, _hintOn)))),
          ],
        ),
      ),
    );
  }

  /// At rest, or under the finger with the next page beside it (the side it
  /// was let go to, once released). Each page is built once per build of
  /// the stage, not at every frame of the finger: only their offsets move.
  Widget _pages(BuildContext context, Size size, DateTime today) {
    final c = widget.controller;
    final current = _from ?? c.period;
    final page = KeyedSubtree(
      key: ValueKey(_jumps),
      child: SlideSwitcher(
        direction: c.arrowDirection,
        expand: true,
        child: KeyedSubtree(key: ValueKey(current), child: _view(context, current, today, true)),
      ),
    );
    final beside = <int, Widget>{};
    return AnimatedBuilder(
      animation: _slide,
      builder: (context, _) {
        final x = _slide.value;
        final side = _side ?? (x < 0 ? 1 : -1);
        return Stack(
          fit: StackFit.expand,
          children: [
            Transform.translate(offset: Offset(x, 0), child: page),
            if (_from != null && x != 0)
              Transform.translate(
                offset: Offset(x + side * size.width, 0),
                child: beside[side] ??= _view(context, current.shifted(side), today, false),
              ),
          ],
        );
      },
    );
  }

  /// The hint: the shell's colour with the screen's border; in accent
  /// once letting go would finish the path.
  Widget _pill(String text, bool on) => Semantics(
        liveRegion: true,
        child: Container(
          key: const Key('zoom.hint'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: on ? AppColors.accent : AppColors.shell,
            border: Border.all(color: on ? AppColors.accent : AppColors.screenBorder),
            borderRadius: BorderRadius.circular(10),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(text, maxLines: 1, softWrap: false, style: AppFonts.pixel(fontSize: 9.5, color: on ? AppColors.backdrop : AppColors.text)),
          ),
        ),
      );

  /// A page at rest; [live] is the one shown, not the neighbour coming in.
  Widget _view(BuildContext context, ZoomPeriod p, DateTime today, bool live) {
    final pop = live ? widget.pop : null;
    return switch (p.level) {
      ZoomLevel.year => Center(child: widget.yearView(context, p.year, live)),
      ZoomLevel.month => MonthList(
          year: p.year,
          month: p.month,
          read: widget.read,
          today: today,
          onDay: _onDay,
          pop: pop,
          dayLook: widget.dayLook,
          outlined: widget.outlined,
          outlineColor: widget.outlineColor,
        ),
      ZoomLevel.week => WeekList(
          monday: p.monday,
          read: widget.read,
          today: today,
          onDay: _onDay,
          pop: pop,
          dayLook: widget.dayLook,
          outlined: widget.outlined,
          outlineColor: widget.outlineColor,
        ),
    };
  }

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
    final labelStyle = ZoomStage.labelStyleOf(context, widget.labelStyle(layout.labelSize));
    final kept = _labels;
    final labels = kept != null && kept.fits(labelStyle, scaler) ? kept : _labels = PathLabels(labelStyle, scaler);
    if (kept != null && kept != labels) WidgetsBinding.instance.addPostFrameCallback((_) => kept.dispose());
    final old = _painter;
    final painter = _painter = YearPathPainter(
      t: _yearT,
      path: (_) => path,
      year: _year,
      read: widget.read,
      today: today,
      labelStyle: labelStyle,
      textScaler: scaler,
      labels: labels,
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
              onDay: _onDay,
              parts: path.parts(_yearT.value),
              dots: path.dots(_yearT.value),
              dayLook: widget.dayLook,
              outlined: widget.outlined,
              outlineColor: widget.outlineColor,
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
                onDay: _onDay,
                rowMotion: (d) => path.row(d, e, lit: lit),
                dayLook: widget.dayLook,
                outlined: widget.outlined,
                outlineColor: widget.outlineColor,
              ),
            ),
            Positioned.fill(
              child: WeekList(
                monday: _monday,
                read: widget.read,
                today: today,
                onDay: _onDay,
                parts: path.parts(e),
                dots: path.dots(e),
                solo: path.solo,
                dayLook: widget.dayLook,
                outlined: widget.outlined,
                outlineColor: widget.outlineColor,
              ),
            ),
          ],
        );
      },
    );
  }
}
