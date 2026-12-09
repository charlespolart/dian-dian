import '../models/page_model.dart';
import '../models/tracker_settings.dart';

/// The home-screen widgets' links (chantier 12, spec « Le toucher »):
/// `mydiandian://widget/<today|month|year|list|day>?w=<kind>[&t=<trackerId>]`.
enum WidgetKind { today, trackers, month, year, lock, color }

/// `day` (lot 2): today's window on the tracker, whatever today holds —
/// widget 5's « … » and a commented day's current colour.
enum WidgetTarget { today, month, year, list, day }

class WidgetLink {
  final WidgetKind kind;
  final WidgetTarget target;
  final String? trackerId;

  const WidgetLink(this.kind, this.target, this.trackerId);

  /// Null for anything that is not one of the widgets' links.
  static WidgetLink? parse(Uri uri) {
    if (uri.scheme != 'mydiandian' || uri.host != 'widget' || uri.pathSegments.length != 1) return null;
    final target = WidgetTarget.values.asNameMap()[uri.pathSegments.single];
    final kind = WidgetKind.values.asNameMap()[uri.queryParameters['w']];
    if (target == null || kind == null) return null;
    final t = uri.queryParameters['t'];
    return WidgetLink(kind, target, t == null || t.isEmpty ? null : t);
  }
}

/// Where a tap lands: a tracker ([pageId]; null = the list), today's window
/// on it, or its Month view of this month (else its year, this year).
class WidgetOpen {
  final String? pageId;
  final bool todayWindow;
  final bool month;

  const WidgetOpen({this.pageId, this.todayWindow = false, this.month = false});
}

/// The spec's table: « À colorier » (a daily tracker without today's dot,
/// with a legend to colour it) opens today's window; otherwise the tracker
/// on the year, or on this month for widget 3. A tracker gone or locked:
/// the list.
WidgetOpen widgetOpenFor(
  WidgetLink link, {
  required List<PageModel> pages,
  required Set<String> locked,
  required bool Function(String pageId) hasLegend,
  required bool Function(String pageId) colouredToday,
}) {
  final id = link.trackerId;
  if (link.target == WidgetTarget.list || id == null || locked.contains(id)) return const WidgetOpen();
  final page = pages.where((p) => p.id == id).firstOrNull;
  if (page == null) return const WidgetOpen();
  return switch (link.target) {
    WidgetTarget.today => WidgetOpen(
        pageId: id,
        todayWindow: page.cadence != Cadence.occasional && !colouredToday(id) && hasLegend(id),
      ),
    WidgetTarget.month => WidgetOpen(pageId: id, month: true),
    WidgetTarget.day => WidgetOpen(pageId: id, todayWindow: hasLegend(id)),
    _ => WidgetOpen(pageId: id),
  };
}
