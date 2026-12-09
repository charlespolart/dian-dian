import SwiftUI
import WidgetKit

// The home-screen and Lock Screen widgets (chantier 12), drawn from the
// summary the app writes; widget 5 (lot 2) colours a day without opening
// the app. iOS 17 and later.
@main
struct DianDianWidgetsBundle: WidgetBundle {
  var body: some Widget {
    TodayWidget()
    TrackersWidget()
    MonthWidget()
    YearWidget()
    LockWidget()
    ColorWidget()
  }
}

private extension SummaryEntry {
  var theme: WidgetTheme { summary.map(WidgetTheme.init) ?? .fallback }
}

struct TodayWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "DianDianToday", intent: SelectTrackerIntent.self, provider: TrackerProvider()) { entry in
      TodayView(summary: entry.summary, trackerId: entry.trackerId, today: entry.today).widgetShell(entry.theme)
    }
    .configurationDisplayName("Today")
    .description("Today's dot of one tracker, and its week.")
    .supportedFamilies([.systemSmall])
    .contentMarginsDisabled()
  }
}

struct TrackersWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "DianDianTrackers", provider: StaticProvider()) { entry in
      TrackersView(summary: entry.summary, today: entry.today).widgetShell(entry.theme)
    }
    .configurationDisplayName("My trackers")
    .description("Up to four trackers and their week.")
    .supportedFamilies([.systemMedium])
    .contentMarginsDisabled()
  }
}

struct MonthWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "DianDianMonth", intent: SelectTrackerIntent.self, provider: TrackerProvider()) { entry in
      MonthView(summary: entry.summary, trackerId: entry.trackerId, today: entry.today).widgetShell(entry.theme)
    }
    .configurationDisplayName("The month")
    .description("One tracker's current month.")
    .supportedFamilies([.systemSmall])
    .contentMarginsDisabled()
  }
}

struct YearWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "DianDianYear", intent: SelectTrackerIntent.self, provider: TrackerProvider()) { entry in
      YearView(summary: entry.summary, trackerId: entry.trackerId, today: entry.today).widgetShell(entry.theme)
    }
    .configurationDisplayName("The year")
    .description("One tracker's whole year.")
    .supportedFamilies([.systemLarge])
    .contentMarginsDisabled()
  }
}

struct ColorWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "DianDianColor", intent: SelectTrackerIntent.self, provider: TrackerProvider()) { entry in
      ColorView(summary: entry.summary, trackerId: entry.trackerId, today: entry.today) { legend, label in
        // The tracker the view shows, on the day it shows.
        let tracker = entry.summary?.tracker(id: entry.trackerId)?.id ?? ""
        let day = String(format: "%04d-%02d-%02d", entry.today.year ?? 0, entry.today.month ?? 0, entry.today.day ?? 0)
        return AnyView(Button(intent: ColorIntent(tracker: tracker, legend: legend, day: day)) { label }.buttonStyle(.plain))
      }
      .widgetShell(entry.theme)
    }
    .configurationDisplayName("Color without opening")
    .description("Color today in one tap, without opening the app.")
    .supportedFamilies([.systemMedium])
    .contentMarginsDisabled()
  }
}

/// The circle and the band of the Lock Screen.
struct LockView: View {
  @Environment(\.widgetFamily) private var family
  let entry: SummaryEntry

  var body: some View {
    if family == .accessoryCircular {
      LockCircleView(summary: entry.summary, today: entry.today)
        .containerBackground(for: .widget) { AccessoryWidgetBackground() }
    } else {
      LockBandView(summary: entry.summary, today: entry.today)
        .containerBackground(for: .widget) { Color.clear }
    }
  }
}

struct LockWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "DianDianLock", provider: StaticProvider()) { entry in
      LockView(entry: entry)
    }
    .configurationDisplayName("Lock Screen")
    .description("How many trackers are colored in today.")
    .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    .contentMarginsDisabled()
  }
}
