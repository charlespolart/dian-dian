import 'package:flutter/foundation.dart';

import '../data/zoom.dart';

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
