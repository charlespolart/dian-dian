import 'dart:convert';

/// The tips (chantier 8, spec `2026-11-25-feature-tips-design.md`): the
/// hidden features shown one at a time, in context, each ending when the
/// person does the gesture. This file is pure: the tips, the usage names,
/// the per-account record (« le relevé ») and the rules of the rhythm.

/// What the phone keeps of an account's tips (spec, « Le relevé »): they go
/// with a deleted account.
List<String> tipKeys(String userId) => ['features_used_$userId', 'tips_$userId', 'usage_days_$userId', 'tips_last_tracker_$userId'];

/// The names of the record (spec, « Le relevé »): what the person did.
abstract final class Usage {
  static const fillGrid = 'fill.grid';
  static const fillBrush = 'fill.brush';
  static const fillToday = 'fill.today';
  static const commentAdd = 'comment.add';
  static const legendEditor = 'legend.editor';
  static const trackerSettings = 'tracker.settings';
  static const trackerCreate = 'tracker.create';
  static const dateSwipe = 'editor.date_swipe';
  static const reorder = 'tracker.reorder';
  static const rename = 'tracker.rename';
  static const backEdge = 'nav.back_edge';
  // The zoom (chantier 7), for the tips of lot 2: what the person already does.
  static const zoomPinch = 'zoom.pinch';
  static const zoomSelector = 'zoom.selector';
  static const zoomLetter = 'zoom.letter';
  static const pageSwipe = 'page.swipe';
  static const pageArrows = 'page.arrows';
  static const sidebarSwipe = 'sidebar.swipe';
  static const sidebarChevron = 'sidebar.chevron';
  static const viewZoomed = 'view.zoomed';
}

/// The tips of the path, in its order, then the four gestures off the path
/// (shown only from the notebook). Lot 2 (the zoom) put `open_month`,
/// `page_swipe` and `sidebar_swipe` between `comment` and `tracker_settings`.
enum TipId {
  /// A tracker without a legend: where its colours are made (Charles,
  /// 2026-12-10, instead of a legend window over the list).
  legend('legend', [Usage.legendEditor]),
  otherDay('other_day', [Usage.fillGrid, Usage.fillBrush]),
  todayButton('today_button', [Usage.fillToday]),
  brush('brush', [Usage.fillBrush]),
  comment('comment', [Usage.commentAdd]),
  openMonth('open_month', [Usage.zoomPinch]),
  pageSwipe('page_swipe', [Usage.pageSwipe]),
  sidebarSwipe('sidebar_swipe', [Usage.sidebarSwipe]),
  trackerSettings('tracker_settings', [Usage.trackerSettings]),
  secondTracker('second_tracker', [Usage.trackerCreate]),
  dateSwipe('date_swipe', [Usage.dateSwipe]),
  reorder('reorder', [Usage.reorder]),
  rename('rename', [Usage.rename]),
  backEdge('back_edge', [Usage.backEdge]);

  const TipId(this.wire, this.finalUsages);

  /// The name in the events and the record.
  final String wire;

  /// A usage among these ends the tip (in success while it shows).
  final List<String> finalUsages;

  static const path = [legend, otherDay, todayButton, brush, comment, openMonth, pageSwipe, sidebarSwipe, trackerSettings, secondTracker];
  static const gestures = [dateSwipe, reorder, rename, backEdge];

  static TipId? ofWire(String wire) => values.where((t) => t.wire == wire).firstOrNull;
}

/// How a tip ended for good: its gesture done, or « Compris ».
enum TipEnd { done, dismissed }

/// One tip in the record: how many times it showed, the last time, how it ended.
class TipState {
  final int shows;
  final DateTime? lastShown;
  final TipEnd? end;
  const TipState({this.shows = 0, this.lastShown, this.end});

  Map<String, dynamic> toJson() => {
        'shows': shows,
        if (lastShown != null) 'last': lastShown!.toIso8601String(),
        if (end != null) 'end': end!.name,
      };

  static TipState fromJson(Map<String, dynamic> j) => TipState(
        shows: (j['shows'] as num?)?.toInt() ?? 0,
        lastShown: DateTime.tryParse(j['last'] as String? ?? ''),
        end: TipEnd.values.where((e) => e.name == j['end']).firstOrNull,
      );
}

DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// Calendar days from [a]'s day to [b]'s day (DST-safe).
int _daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// The per-account record (« le relevé »), immutable: every change gives a
/// new one. Kept on the phone (Task 2), never sent.
class TipRecord {
  /// Usage name → count, capped at 99.
  final Map<String, int> used;
  final Map<TipId, TipState> tips;

  /// Calendar days the app was opened, and the last one (a day counts once).
  final int usageDays;
  final DateTime? lastUsageDay;

  /// Tips held known by the old-accounts rule (spec, « Les comptes anciens »).
  final Set<TipId> assumed;

  /// The old-accounts rule ran for this account on this phone.
  final bool seeded;

  TipRecord({
    Map<String, int>? used,
    Map<TipId, TipState>? tips,
    this.usageDays = 0,
    this.lastUsageDay,
    Set<TipId>? assumed,
    this.seeded = false,
  })  : used = Map.unmodifiable(used ?? const {}),
        tips = Map.unmodifiable(tips ?? const {}),
        assumed = Set.unmodifiable(assumed ?? const {});

  TipRecord _copy({Map<String, int>? used, Map<TipId, TipState>? tips, int? usageDays, DateTime? lastUsageDay, Set<TipId>? assumed, bool? seeded}) => TipRecord(
        used: used ?? this.used,
        tips: tips ?? this.tips,
        usageDays: usageDays ?? this.usageDays,
        lastUsageDay: lastUsageDay ?? this.lastUsageDay,
        assumed: assumed ?? this.assumed,
        seeded: seeded ?? this.seeded,
      );

  int count(String usage) => used[usage] ?? 0;
  TipState state(TipId id) => tips[id] ?? const TipState();

  TipRecord noteUsage(String usage) => _copy(used: {...used, usage: (count(usage) + 1).clamp(1, 99)});

  /// The app opened on [now]'s day: counted once per calendar day.
  TipRecord noteDay(DateTime now) {
    final today = _dayOf(now);
    if (lastUsageDay != null && _dayOf(lastUsageDay!) == today) return this;
    return _copy(usageDays: usageDays + 1, lastUsageDay: today);
  }

  TipRecord shown(TipId id, DateTime at) {
    final s = state(id);
    return _copy(tips: {...tips, id: TipState(shows: s.shows + 1, lastShown: at, end: s.end)});
  }

  /// [id]'s state put back (a showing undone).
  TipRecord withState(TipId id, TipState state) => _copy(tips: {...tips, id: state});

  TipRecord ended(TipId id, TipEnd end) {
    final s = state(id);
    return _copy(tips: {...tips, id: TipState(shows: s.shows, lastShown: s.lastShown, end: end)});
  }

  /// The old-accounts rule, once: what the account's data already says
  /// (more than 30 cells, a comment, two trackers or more).
  TipRecord seed({required int cellsTotal, required bool hasComment, required int trackers}) {
    if (seeded) return this;
    return _copy(seeded: true, assumed: {
      ...assumed,
      if (hasComment) TipId.comment,
      if (trackers >= 2) TipId.secondTracker,
      if (cellsTotal > 30) ...[TipId.legend, TipId.otherDay, TipId.todayButton, TipId.brush, TipId.trackerSettings],
    });
  }

  /// The person knows it: one of its final usages is in the record (from a
  /// tip or not), or the old-accounts rule holds it known.
  bool known(TipId id) => assumed.contains(id) || id.finalUsages.any((u) => count(u) > 0);

  Map<String, dynamic> toJson() => {
        'used': used,
        'tips': {for (final e in tips.entries) e.key.wire: e.value.toJson()},
        'days': usageDays,
        if (lastUsageDay != null) 'lastDay': lastUsageDay!.toIso8601String(),
        'assumed': [for (final t in assumed) t.wire]..sort(),
        'seeded': seeded,
      };

  /// From what the phone kept (a map, or its JSON text); anything else: empty.
  factory TipRecord.fromJson(Object? source) {
    try {
      final j = (source is String ? jsonDecode(source) : source) as Map<String, dynamic>;
      return TipRecord(
        used: {for (final e in (j['used'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt().clamp(0, 99)},
        tips: {
          for (final e in (j['tips'] as Map? ?? const {}).entries)
            if (TipId.ofWire(e.key as String) != null) TipId.ofWire(e.key as String)!: TipState.fromJson(Map<String, dynamic>.from(e.value as Map)),
        },
        usageDays: (j['days'] as num?)?.toInt() ?? 0,
        lastUsageDay: DateTime.tryParse(j['lastDay'] as String? ?? ''),
        assumed: {for (final w in (j['assumed'] as List? ?? const [])) ?TipId.ofWire(w as String)},
        seeded: j['seeded'] == true,
      );
    } catch (_) {
      return TipRecord();
    }
  }
}

/// Where a tip may show.
enum TipScreen { list, tracker, dayWindow }

/// The tracker's view (the zoom, chantier 7): this file stays free of it.
enum TipView { year, month, week }

/// What the screen and the account say, for the rules. A tracker's facts
/// read every year of the phone's full copy.
class TipFacts {
  final TipScreen screen;

  /// The tracker's view, and whether it shows this year (the Year view).
  final TipView view;
  final bool currentYear;

  /// This tracker's coloured days of today's month, and whether one of them
  /// has a comment (tip 5: the Month view has something to show).
  final int monthColoured;
  final bool monthComment;

  /// A comment preview is cut on screen (tip 7: the bar's room is wanted).
  final bool commentsCut;

  /// The bar is unfolded.
  final bool barUnfolded;

  /// The tracker is « tous les jours » (or its habit was never asked).
  final bool daily;

  /// The tracker has a legend: without one, a touched day asks for a legend
  /// first (tips 1 and 2 would teach nothing).
  final bool hasLegend;

  /// The empty days from yesterday back to seven days ago (yesterday first),
  /// visible in the year on screen.
  final List<DateTime> recentEmpty;

  /// The empty days of today and the six before, after the tracker's first
  /// point (the latest first): the brush's targets (the mock-ups frame today).
  final List<DateTime> brushDays;

  /// Coloured days of this tracker, every year.
  final int colouredDays;
  final bool todayEmpty;

  /// The legend of the tracker's last coloured day (the brush's colour).
  final String? lastColour;

  /// The account: cells (every tracker, every year), a comment, trackers.
  final int cellsTotal;
  final bool hasComment;
  final int trackers;

  const TipFacts({
    required this.screen,
    this.daily = true,
    this.hasLegend = true,
    this.recentEmpty = const [],
    this.brushDays = const [],
    this.colouredDays = 0,
    this.todayEmpty = false,
    this.lastColour,
    this.cellsTotal = 0,
    this.hasComment = false,
    this.trackers = 0,
    this.view = TipView.year,
    this.currentYear = true,
    this.monthColoured = 0,
    this.monthComment = false,
    this.commentsCut = false,
    this.barUnfolded = true,
  });
}

/// The tip that may show now, or null (spec, « Les neuf astuces du chemin »
/// and « Le rythme »): the first of the path whose conditions hold, unless
/// this opening had its tip, another window showed today (tip 1 passes
/// under [firstDayException]), the record says no, or the screen cannot
/// show it now ([skip]: its target out of sight). The legend tip of
/// 2026-12-10, a step rather than a lesson, has an opening of its own
/// ([stepTaken]: it came in this one) and passes the rest of the rhythm: a
/// window today, two showings two days apart.
TipId? nextTip({
  required TipFacts facts,
  required TipRecord record,
  required DateTime now,
  required bool openingTaken,
  bool stepTaken = false,
  DateTime? otherWindowOn,
  bool firstDayException = false,
  Set<TipId> skip = const {},
}) {
  final windowToday = otherWindowOn != null && _dayOf(otherWindowOn) == _dayOf(now);
  for (final id in TipId.path) {
    // The legend tip is a step the tracker needs, not a lesson: past the
    // rhythm, as long as the tracker has no legend (Charles, 2026-12-10).
    final step = id == TipId.legend;
    if (step && stepTaken) continue;
    if (openingTaken && !step) return null;
    if (windowToday && !step && !(firstDayException && id == TipId.otherDay)) continue;
    if (skip.contains(id) || record.known(id)) continue;
    final s = record.state(id);
    if (s.end != null) continue;
    if (!step && s.shows >= 2) continue;
    if (!step && s.shows == 1 && (s.lastShown == null || _daysBetween(s.lastShown!, now) < 2)) continue;
    if (_holds(id, facts, record)) return id;
  }
  return null;
}

bool _holds(TipId id, TipFacts f, TipRecord r) => switch (id) {
      TipId.legend => f.screen == TipScreen.tracker && !f.hasLegend,
      TipId.otherDay => f.screen == TipScreen.tracker && f.daily && f.hasLegend && f.recentEmpty.isNotEmpty,
      TipId.todayButton => f.screen == TipScreen.tracker && f.daily && f.hasLegend && r.usageDays >= 2 && f.todayEmpty,
      TipId.brush => f.screen == TipScreen.tracker && f.daily && f.lastColour != null && (f.brushDays.length >= 2 || r.count(Usage.fillGrid) >= 3),
      TipId.comment => f.screen == TipScreen.dayWindow && f.cellsTotal >= 5 && !f.hasComment,
      TipId.openMonth => f.screen == TipScreen.tracker && f.view == TipView.year && f.currentYear && (f.monthColoured >= 7 || f.monthComment),
      TipId.pageSwipe => f.screen == TipScreen.tracker && f.view != TipView.year && r.count(Usage.pageArrows) >= 2,
      TipId.sidebarSwipe =>
        f.screen == TipScreen.tracker && f.view != TipView.year && f.barUnfolded && f.commentsCut && r.count(Usage.viewZoomed) >= 3,
      TipId.trackerSettings => f.screen == TipScreen.tracker && f.colouredDays >= 10 && r.usageDays >= 4,
      TipId.secondTracker => f.screen == TipScreen.list && r.usageDays >= 3 && f.cellsTotal >= 5 && f.trackers == 1,
      _ => false,
    };

/// The notebook's « Montrer » on a tracker: one without a legend shows the
/// legend tip only — the others teach days it cannot colour yet (its days
/// ask for a legend first); for them, the list.
bool notebookOnTracker(TipId id, {required bool hasLegend}) => hasLegend || id == TipId.legend;

/// Where the notebook's « Montrer » plays a tip (spec, « Le carnet »): the
/// tracker on this year, today's window, the list, or this month's Month view.
enum TipPlace { tracker, list, todayWindow, month }

TipPlace placeOf(TipId id) => switch (id) {
      TipId.comment || TipId.dateSwipe => TipPlace.todayWindow,
      TipId.secondTracker || TipId.reorder => TipPlace.list,
      TipId.pageSwipe || TipId.sidebarSwipe => TipPlace.month,
      _ => TipPlace.tracker,
    };

/// The tracker « Montrer » opens: the last one opened if it is still there
/// and free (a locked one leads to the paywall), else the first free one.
String? notebookTracker({required String? last, required List<String> pageIds, required Set<String> locked}) {
  if (last != null && pageIds.contains(last) && !locked.contains(last)) return last;
  return pageIds.where((id) => !locked.contains(id)).firstOrNull;
}

