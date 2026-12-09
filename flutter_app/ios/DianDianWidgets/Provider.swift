import AppIntents
import WidgetKit

/// A moment of a widget: the summary as the app last wrote it, the tracker
/// chosen (widgets 1, 3 and 4).
struct SummaryEntry: TimelineEntry {
  let date: Date
  let summary: WidgetSummary?
  let trackerId: String?

  /// Today where the phone is, at that moment.
  var today: DateComponents { WidgetSummary.today(now: date) }
}

enum Timelines {
  /// Now, then the next local midnight: the date, today's dot, the week and
  /// the month move on without the app (spec « Le résumé partagé »).
  static func timeline(now: Date = Date(), trackerId: String?) -> Timeline<SummaryEntry> {
    let summary = WidgetSummary.load()
    let calendar = Calendar.current
    let midnight = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
    return Timeline(entries: [
      SummaryEntry(date: now, summary: summary, trackerId: trackerId),
      SummaryEntry(date: midnight, summary: summary, trackerId: trackerId),
    ], policy: .atEnd)
  }

  static func entry(trackerId: String?) -> SummaryEntry {
    SummaryEntry(date: Date(), summary: WidgetSummary.load(), trackerId: trackerId)
  }
}

/// Widgets 2 and 6: nothing to choose.
struct StaticProvider: TimelineProvider {
  func placeholder(in context: Context) -> SummaryEntry { Timelines.entry(trackerId: nil) }
  func getSnapshot(in context: Context, completion: @escaping (SummaryEntry) -> Void) { completion(Timelines.entry(trackerId: nil)) }
  func getTimeline(in context: Context, completion: @escaping (Timeline<SummaryEntry>) -> Void) {
    completion(Timelines.timeline(trackerId: nil))
  }
}

/// Widgets 1, 3 and 4: the tracker chosen by « Modifier le widget ».
struct TrackerProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> SummaryEntry { Timelines.entry(trackerId: nil) }
  func snapshot(for configuration: SelectTrackerIntent, in context: Context) async -> SummaryEntry {
    Timelines.entry(trackerId: configuration.tracker?.id)
  }
  func timeline(for configuration: SelectTrackerIntent, in context: Context) async -> Timeline<SummaryEntry> {
    Timelines.timeline(trackerId: configuration.tracker?.id)
  }
}
