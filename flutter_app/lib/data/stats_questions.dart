import '../models/page_model.dart';
import '../models/tracker_settings.dart';

// The questions at the top of the Stats page (chantier 5, lot 2, task 8):
// the existing-trackers card and the safety net. Pure: the screen asks them.

/// Whether the existing-trackers card asks [page]: its filling never set
/// (a tracker made before the update, or by an app 1.4.0, not recognised).
bool neverAsked(PageModel page) => page.cadence == null;

/// The safety net's question: [other], the tracker coloured most often on
/// the days this one stayed empty, and on how many of the three weeks' days.
class SafetyNet {
  final PageModel other;
  final int days;
  const SafetyNet(this.other, this.days);
}

/// [page] needs the safety net on [today] (spec « Le filet de sécurité »):
/// set to every day (a tracker never asked has the other card), its filling
/// never confirmed, at least 21 days old (its creation, in UTC, made a local
/// day), at least 3 cells in the 21 days ending yesterday, and empty on at
/// least 7 of those days when another of [pages] was coloured. [daysOf]: a
/// tracker's coloured days (local days, every year).
SafetyNet? safetyNet({
  required PageModel page,
  required List<PageModel> pages,
  required Iterable<DateTime> Function(String pageId) daysOf,
  required DateTime today,
}) {
  if (page.cadence != Cadence.daily || page.fillConfirmedAt != null) return null;
  final created = DateTime.tryParse(page.createdAt)?.toLocal();
  if (created == null) return null;
  DateTime day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
  final now = day(today);
  if (now.difference(day(created)).inDays < 21) return null;
  final window = {for (var i = 1; i <= 21; i++) DateTime.utc(now.year, now.month, now.day - i)};
  Set<DateTime> inWindow(String id) => {for (final d in daysOf(id)) if (window.contains(day(d))) day(d)};
  final own = inWindow(page.id);
  if (own.length < 3) return null;
  final empty = window.difference(own);
  final emptyWithOther = <DateTime>{};
  PageModel? named;
  var most = 0;
  for (final p in pages) {
    // Its own days are not empty ones: it never names itself.
    final days = inWindow(p.id).intersection(empty);
    emptyWithOther.addAll(days);
    // A tie goes to the first in order.
    if (days.length > most) (named, most) = (p, days.length);
  }
  if (emptyWithOther.length < 7 || named == null) return null;
  return SafetyNet(named, most);
}
