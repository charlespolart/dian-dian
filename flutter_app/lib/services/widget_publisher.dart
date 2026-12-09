import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/widget_summary.dart';
import '../providers/cells_provider.dart';
import '../providers/language_provider.dart';
import '../providers/legends_provider.dart';
import '../providers/pages_provider.dart';
import '../providers/premium_provider.dart';
import '../providers/theme_provider.dart';
import '../theme/app_theme.dart';
import 'events_service.dart';
import 'widget_bridge.dart';
import 'widget_gestures.dart';

/// The widgets' summary kept up to date (chantier 12, spec « Le résumé
/// partagé »): written once the phone has its full copy, again one debounce
/// after a change of days, trackers, legends, free limit, theme or language
/// — only when it differs from the last one written — and removed when the
/// session ends. Once a day, the kinds installed are reported.
class WidgetPublisher {
  WidgetPublisher({
    required WidgetBridge bridge,
    required PagesProvider pages,
    required CellsProvider cells,
    required LegendsProvider legends,
    required PremiumProvider premium,
    required LanguageProvider language,
    required ThemeProvider theme,
    DateTime Function()? clock,
    Future<bool> Function(String event)? track,
    Duration debounce = const Duration(seconds: 1),
    Future<void> Function(String account)? reportDays,
    WidgetGestures? gestures,
  })  : _reportDays = reportDays,
        _gestures = gestures,
        _bridge = bridge,
        _pages = pages,
        _cells = cells,
        _legends = legends,
        _premium = premium,
        _language = language,
        _theme = theme,
        _clock = clock ?? DateTime.now,
        _track = track ?? EventsService().track,
        _debounce = debounce;

  final WidgetBridge _bridge;
  final PagesProvider _pages;
  final CellsProvider _cells;
  final LegendsProvider _legends;
  final PremiumProvider _premium;
  final LanguageProvider _language;
  final ThemeProvider _theme;
  final DateTime Function() _clock;
  final Future<bool> Function(String event) _track;
  final Duration _debounce;

  /// Reports the days coloured from widget 5 not reported yet (lot 2).
  final Future<void> Function(String account)? _reportDays;

  /// Widget 5's gestures (lot 2): those the app shows go once a summary
  /// holding them is saved, never before (final review, I1).
  final WidgetGestures? _gestures;
  StreamSubscription<void>? _shown;

  static const _reportedKey = 'widgets_reported_day';

  String? _userId;
  Timer? _timer;
  String? _written;
  bool _listening = false;
  int _session = 0;
  Future<void> _queue = Future.value();

  List<Listenable> get _sources => [_pages, _cells, _legends, _premium, _language, _theme];

  Future<void> _serial(Future<void> Function() work) {
    final next = _queue.then((_) => work());
    _queue = next.catchError((Object e) => debugPrint('Widgets: $e'));
    return next;
  }

  /// A session started: written at once if its full copy is there, else as
  /// soon as it arrives; the kinds installed reported.
  Future<void> sessionStarted(String userId) {
    _session++;
    _userId = userId;
    _written = null;
    if (!_listening) {
      _listening = true;
      for (final s in _sources) {
        s.addListener(_changed);
      }
      _shown = _gestures?.shown.listen((_) => unawaited(gesturesShown()));
    }
    return opened();
  }

  /// The session ended: the widgets showed its trackers — the summary goes.
  Future<void> sessionEnded() {
    _session++;
    _userId = null;
    _timer?.cancel();
    if (_listening) {
      _listening = false;
      for (final s in _sources) {
        s.removeListener(_changed);
      }
      unawaited(_shown?.cancel());
      _shown = null;
    }
    return _serial(() async {
      _written = null;
      await _bridge.save(null);
      await _bridge.refresh();
    });
  }

  /// An opening (a launch or a return): the summary — a new day can move
  /// it to a new year — and the day's report. The report waits on the
  /// network, so it stays out of the queue: a slow one must hold back
  /// neither a write, the flush on hiding, nor the removal at a sign-out
  /// (final review, I1).
  Future<void> opened() {
    final userId = _userId;
    if (userId == null) return _queue;
    return Future.wait([_serial(_write), _reportOnce(), ?_reportDays?.call(userId)]);
  }

  Future<void>? _reporting;

  /// One report at a time: an opening during a slow one does not add another.
  Future<void> _reportOnce() => _reporting ??= _report().catchError((Object e) => debugPrint('Widgets: $e')).whenComplete(() => _reporting = null);

  /// Going to the background: a write still waiting goes now, so a day
  /// coloured just before shows on the home screen.
  Future<void> flush() {
    if (!(_timer?.isActive ?? false)) return _queue;
    _timer!.cancel();
    return _serial(_write);
  }

  /// The app shows a copy holding widget 5's gestures: a summary now, so
  /// their entries can go.
  Future<void> gesturesShown() {
    if (_userId == null) return _queue;
    _timer?.cancel();
    return _serial(_write);
  }

  void _changed() {
    if (_userId == null) return;
    _timer?.cancel();
    _timer = Timer(_debounce, () => unawaited(_serial(_write)));
  }

  Future<void> _report() async {
    final now = _clock();
    final day = DateTime(now.year, now.month, now.day).toIso8601String().substring(0, 10);
    final p = await SharedPreferences.getInstance();
    if (p.getString(_reportedKey) == day) return;
    var all = true;
    for (final kind in await _bridge.installedKinds()) {
      if (!await _track('widget.installed.$kind')) all = false;
    }
    // Kept only once the server has them, as the day's `app.open`.
    if (all) await p.setString(_reportedKey, day);
  }

  Future<void> _write() async {
    if (_userId == null) return;
    final session = _session;
    final now = _clock();
    if (!_cells.isYearLoaded(now.year) || !_cells.isYearLoaded(now.year - 1)) return;
    // Read just before the summary is built from the same providers: each
    // of these gestures is in it.
    final shown = _gestures?.shownFor(_userId!) ?? const <String>{};
    final json = jsonEncode(widgetSummary(
      account: _userId!,
      pages: _pages.pages,
      cellsOf: (id) => [for (final y in _cells.yearsOf(id).values) ...y.values],
      legendsOf: _legends.legendsFor,
      locked: _premium.lockedTrackerIds(_pages.pages),
      theme: AppColors.colorsFor(_theme.currentTheme),
      lang: _language.lang,
      today: DateTime(now.year, now.month, now.day),
    ));
    if (json != _written) {
      await _bridge.save(json);
      if (session != _session) return;
      _written = json;
      await _bridge.refresh();
    }
    // The summary the widgets read holds them now: their entries go.
    await _gestures?.removeWritten(shown);
  }
}
